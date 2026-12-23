using System.Collections.Concurrent;
using System.Net;
using System.Net.Security;
using System.Net.Sockets;
using System.Net.WebSockets;
using System.Runtime.InteropServices;
using System.Security.Authentication;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Text.Json;
using PcController.Agent.Drivers;
using PcController.WinUI.Models;

namespace PcController.Agent.Services;

/// <summary>
/// Pure .NET 8 BCL TLS 1.2/1.3 + RFC 6455 WebSocket + HTTP/1.1 REST Server (ZERO Kestrel / ASP.NET Core).
/// 100% wire-compatible with mobile-app protocol while using minimal resident RAM.
/// </summary>
public sealed class HostServerService : IAsyncDisposable
{
    private const int MaxHttpHeaderBytes = 16 * 1024;
    private const string WebSocketGuid = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";

    private sealed class ClientConnection
    {
        public required string Id { get; init; }
        public required WebSocket Socket { get; init; }
        public required string Ip { get; init; }
        public string ClientName { get; set; } = "Mobile Phone";
        public string Os { get; set; } = "Mobile";
        public bool Authenticated { get; set; }
        public long ConnectedAt { get; init; }
        public long LastActiveAt { get; set; }
        public long LastReceivedSeq { get; set; }
        public string? Token { get; set; }
        public SemaphoreSlim SendLock { get; } = new(1, 1);
    }

    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        PropertyNameCaseInsensitive = true
    };

    private readonly int _port;
    private readonly string _version;
    private readonly WindowsDriver _driver;
    private readonly SessionService _session;
    private readonly PowerSchedulerService _scheduler;
    private readonly CertificateService _certService;
    private readonly SettingsService _settings;
    private readonly MdnsService _mdns;

    private readonly ConcurrentDictionary<string, ClientConnection> _clients = new();
    private readonly ConcurrentDictionary<string, Spake2PlusService.Spake2PlusServerSession> _spakeSessions = new();
    private readonly ConcurrentQueue<ActivityLogItem> _activityLog = new();

    private TcpListener? _listener;
    private CancellationTokenSource? _cts;
    private Task? _acceptLoopTask;
    private Timer? _telemetryTimer;
    private int _telemetryTickRunning;
    private Func<PairingApprovalRequest, Task<bool>>? _pairingApprovalCallback;

    public Func<bool>? HasUiListeners { get; set; }
    public SystemStats LatestTelemetry { get; private set; } = new();
    public int BoundPort => (_listener?.LocalEndpoint as IPEndPoint)?.Port ?? _port;

    public event Action? ClientsChanged;
    public event Action<ActivityLogItem>? ActivityLogged;
    public event Action<SystemStats>? TelemetryUpdated;

    public HostServerService(
        int port,
        string version,
        WindowsDriver driver,
        SessionService session,
        PowerSchedulerService scheduler,
        CertificateService certService,
        SettingsService settings,
        MdnsService mdns)
    {
        _port = port;
        _version = version;
        _driver = driver;
        _session = session;
        _scheduler = scheduler;
        _certService = certService;
        _settings = settings;
        _mdns = mdns;
    }

    public void SetPairingApprovalCallback(Func<PairingApprovalRequest, Task<bool>> callback)
    {
        _pairingApprovalCallback = callback;
    }

    public int GetConnectedClientCount() => _clients.Values.Count(c => c.Authenticated);

    public List<ConnectedClientInfo> GetConnectedClients() =>
        _clients.Values.Select(c => new ConnectedClientInfo
        {
            Id = c.Id,
            Ip = c.Ip,
            ClientName = c.ClientName,
            Os = c.Os,
            Authenticated = c.Authenticated,
            ConnectedAt = c.ConnectedAt,
            LastActiveAt = c.LastActiveAt,
            Token = c.Token
        }).ToList();

    public List<ActivityLogItem> GetRecentActivity(int max = 8) =>
        _activityLog.Reverse().Take(max).ToList();

    public Task StartAsync()
    {
        if (_listener != null) return Task.CompletedTask;

        _cts = new CancellationTokenSource();
        var listener = new TcpListener(IPAddress.Any, _port);
        listener.Start(backlog: 64);
        _listener = listener;

        _acceptLoopTask = Task.Run(() => AcceptLoopAsync(listener, _cts.Token));
        _telemetryTimer = new Timer(_ => _ = BroadcastTelemetryTickAsync(), null, 1500, 1500);
        return Task.CompletedTask;
    }

    public async Task StopAsync()
    {
        _telemetryTimer?.Dispose();
        _telemetryTimer = null;

        try { _cts?.Cancel(); } catch { }

        await DisconnectAllLiveClientsAsync(revokeTokens: false, "PC host shutting down.");

        if (_listener != null)
        {
            try { _listener.Stop(); } catch { }
            _listener = null;
        }

        if (_acceptLoopTask != null)
        {
            try { await _acceptLoopTask.WaitAsync(TimeSpan.FromSeconds(2)); } catch { }
            _acceptLoopTask = null;
        }

        _cts?.Dispose();
        _cts = null;
    }

    public async ValueTask DisposeAsync() => await StopAsync();

    private async Task AcceptLoopAsync(TcpListener listener, CancellationToken ct)
    {
        while (!ct.IsCancellationRequested)
        {
            TcpClient tcpClient;
            try
            {
                tcpClient = await listener.AcceptTcpClientAsync(ct);
            }
            catch (OperationCanceledException)
            {
                break;
            }
            catch (ObjectDisposedException)
            {
                break;
            }
            catch (SocketException)
            {
                if (ct.IsCancellationRequested) break;
                continue;
            }
            catch
            {
                if (ct.IsCancellationRequested) break;
                continue;
            }

            _ = Task.Run(() => HandleTcpConnectionAsync(tcpClient, ct), ct);
        }
    }

    private async Task HandleTcpConnectionAsync(TcpClient tcpClient, CancellationToken ct)
    {
        using (tcpClient)
        {
            try
            {
                tcpClient.NoDelay = true;
                var remoteIp = SessionService.CleanIp((tcpClient.Client.RemoteEndPoint as IPEndPoint)?.Address.ToString());

                using var sslStream = new SslStream(tcpClient.GetStream(), leaveInnerStreamOpen: false);
                using (var handshakeCts = CancellationTokenSource.CreateLinkedTokenSource(ct))
                {
                    handshakeCts.CancelAfter(TimeSpan.FromSeconds(10));
                    await sslStream.AuthenticateAsServerAsync(
                        new SslServerAuthenticationOptions
                        {
                            ServerCertificate = _certService.Certificate,
                            ClientCertificateRequired = false,
                            EnabledSslProtocols = SslProtocols.Tls12 | SslProtocols.Tls13,
                            CertificateRevocationCheckMode = X509RevocationMode.NoCheck
                        },
                        handshakeCts.Token);
                }

                // Read HTTP/1.1 request headers byte-by-byte up to \r\n\r\n (zero over-read past header boundary)
                var headerBuf = new byte[MaxHttpHeaderBytes];
                int totalRead = 0;
                bool headerComplete = false;

                using (var headerCts = CancellationTokenSource.CreateLinkedTokenSource(ct))
                {
                    headerCts.CancelAfter(TimeSpan.FromSeconds(10));
                    while (totalRead < MaxHttpHeaderBytes)
                    {
                        int n = await sslStream.ReadAsync(headerBuf.AsMemory(totalRead, 1), headerCts.Token);
                        if (n == 0)
                        {
                            return; // Client closed before completing HTTP request
                        }

                        totalRead += n;
                        if (totalRead >= 4 &&
                            headerBuf[totalRead - 4] == (byte)'\r' &&
                            headerBuf[totalRead - 3] == (byte)'\n' &&
                            headerBuf[totalRead - 2] == (byte)'\r' &&
                            headerBuf[totalRead - 1] == (byte)'\n')
                        {
                            headerComplete = true;
                            break;
                        }
                    }
                }

                if (!headerComplete)
                {
                    await WriteHttpJsonAsync(sslStream, 431, "Request Header Fields Too Large", new { error = "HTTP headers exceed 16 KB limit." }, ct);
                    return;
                }

                var headerText = Encoding.ASCII.GetString(headerBuf, 0, totalRead - 4);
                var lines = headerText.Split("\r\n", StringSplitOptions.None);
                if (lines.Length == 0) return;

                var requestParts = lines[0].Split(' ', StringSplitOptions.RemoveEmptyEntries);
                if (requestParts.Length < 2)
                {
                    await WriteHttpJsonAsync(sslStream, 400, "Bad Request", new { error = "Malformed HTTP request line." }, ct);
                    return;
                }

                var method = requestParts[0].Trim();
                var rawTarget = requestParts[1].Trim();

                var (path, queryParams) = SplitPathAndQuery(rawTarget);

                var headers = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                for (int i = 1; i < lines.Length; i++)
                {
                    int colon = lines[i].IndexOf(':');
                    if (colon <= 0) continue;
                    var key = lines[i][..colon].Trim();
                    var val = lines[i][(colon + 1)..].Trim();
                    headers[key] = val;
                }

                // Handle CORS preflight
                if (method.Equals("OPTIONS", StringComparison.OrdinalIgnoreCase))
                {
                    await WriteOptionsNoContentAsync(sslStream, ct);
                    return;
                }

                // WebSocket Upgrade on /ws
                if (path.Equals("/ws", StringComparison.OrdinalIgnoreCase))
                {
                    bool hasUpgrade = headers.TryGetValue("Upgrade", out var upgradeVal) &&
                                      upgradeVal.Equals("websocket", StringComparison.OrdinalIgnoreCase);
                    bool hasWsKey = headers.TryGetValue("Sec-WebSocket-Key", out var wsKey) &&
                                    !string.IsNullOrWhiteSpace(wsKey);

                    if (!hasUpgrade || !hasWsKey)
                    {
                        await WriteHttpJsonAsync(sslStream, 400, "Bad Request", new { error = "Expected WebSocket upgrade." }, ct);
                        return;
                    }

                    // CSWSH Defense: Reject untrusted browser cross-site WebSocket origins
                    if (headers.TryGetValue("Origin", out var origin) &&
                        !string.IsNullOrEmpty(origin) &&
                        origin != "null" &&
                        !origin.StartsWith("vscode-", StringComparison.OrdinalIgnoreCase) &&
                        !origin.StartsWith("http://localhost", StringComparison.OrdinalIgnoreCase) &&
                        !origin.StartsWith("https://localhost", StringComparison.OrdinalIgnoreCase) &&
                        !origin.StartsWith("http://127.0.0.1", StringComparison.OrdinalIgnoreCase) &&
                        !origin.StartsWith("https://127.0.0.1", StringComparison.OrdinalIgnoreCase))
                    {
                        await WriteHttpJsonAsync(sslStream, 403, "Forbidden", new { error = "Cross-site WebSocket origin rejected." }, ct);
                        return;
                    }

                    var acceptHash = SHA1.HashData(Encoding.ASCII.GetBytes(wsKey!.Trim() + WebSocketGuid));
                    var acceptKey = Convert.ToBase64String(acceptHash);
                    var upgradeResponse =
                        $"HTTP/1.1 101 Switching Protocols\r\n" +
                        $"Upgrade: websocket\r\n" +
                        $"Connection: Upgrade\r\n" +
                        $"Sec-WebSocket-Accept: {acceptKey}\r\n\r\n";

                    await sslStream.WriteAsync(Encoding.ASCII.GetBytes(upgradeResponse), ct);
                    await sslStream.FlushAsync(ct);

                    queryParams.TryGetValue("token", out var tokenParam);
                    using var ws = WebSocket.CreateFromStream(
                        sslStream,
                        new WebSocketCreationOptions
                        {
                            IsServer = true,
                            KeepAliveInterval = TimeSpan.FromSeconds(25)
                        });

                    await HandleWebSocketSessionAsync(ws, remoteIp, tokenParam, ct);
                    return;
                }

                // Authenticated Native Home Widget POST Endpoint
                if (method.Equals("POST", StringComparison.OrdinalIgnoreCase) &&
                    path.Equals("/api/v1/widget/action", StringComparison.OrdinalIgnoreCase))
                {
                    await HandleWidgetActionHttpAsync(sslStream, headers, ct);
                    return;
                }

                // HTTP GET Endpoints
                if (!method.Equals("GET", StringComparison.OrdinalIgnoreCase))
                {
                    await WriteHttpJsonAsync(sslStream, 405, "Method Not Allowed", new { error = "Method not allowed." }, ct);
                    return;
                }

                if (path.Equals("/health", StringComparison.OrdinalIgnoreCase))
                {
                    await WriteHttpJsonAsync(sslStream, 200, "OK", new
                    {
                        status = "healthy",
                        timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds()
                    }, ct);
                    return;
                }

                if (path.Equals("/api/v1/info", StringComparison.OrdinalIgnoreCase))
                {
                    await WriteHttpJsonAsync(sslStream, 200, "OK", new
                    {
                        name = Environment.MachineName,
                        hostname = Environment.MachineName,
                        version = _version,
                        os = "win32",
                        arch = RuntimeInformation.ProcessArchitecture.ToString().ToLowerInvariant(),
                        is_armed = _session.IsArmed,
                        trust_paired_devices = _settings.Current.TrustPairedDevices,
                        paired_devices_count = _session.GetPairedDeviceCount(),
                        remote_paused = _settings.Current.RemoteControlPaused,
                        timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds()
                    }, ct);
                    return;
                }

                if (path.Equals("/api/version", StringComparison.OrdinalIgnoreCase) ||
                    path.Equals("/api/v1/version", StringComparison.OrdinalIgnoreCase))
                {
                    await WriteVersionResponseAsync(sslStream, ct);
                    return;
                }

                if (path.Equals("/download/mobile-app", StringComparison.OrdinalIgnoreCase) ||
                    path.Equals("/download/app-release.apk", StringComparison.OrdinalIgnoreCase))
                {
                    await WriteApkDownloadResponseAsync(sslStream, ct);
                    return;
                }

                await WriteHttpJsonAsync(sslStream, 404, "Not Found", new { error = "Not Found" }, ct);
            }
            catch
            {
                // Client disconnected, TLS handshake failed, or malformed traffic
            }
        }
    }

    private async Task HandleWidgetActionHttpAsync(Stream stream, Dictionary<string, string> headers, CancellationToken ct)
    {
        // 1. Authenticate using the same DPAPI paired device token as WebSocket
        string? token = null;
        if (headers.TryGetValue("Authorization", out var authHeader) &&
            authHeader.StartsWith("Bearer ", StringComparison.OrdinalIgnoreCase))
        {
            token = authHeader[7..].Trim();
        }
        else if (headers.TryGetValue("X-Auth-Token", out var xToken))
        {
            token = xToken.Trim();
        }

        if (string.IsNullOrWhiteSpace(token) || !_session.ValidateToken(token))
        {
            await WriteHttpJsonAsync(stream, 401, "Unauthorized", new { error = "Invalid or missing session token." }, ct);
            return;
        }

        // 2. Read bounded JSON request body (max 4 KB)
        int contentLength = 0;
        if (headers.TryGetValue("Content-Length", out var clStr))
        {
            int.TryParse(clStr, out contentLength);
        }
        if (contentLength < 0 || contentLength > 4096)
        {
            await WriteHttpJsonAsync(stream, 413, "Payload Too Large", new { error = "Request body too large." }, ct);
            return;
        }

        string bodyText = "{}";
        if (contentLength > 0)
        {
            var bodyBuf = new byte[contentLength];
            int read = 0;
            while (read < contentLength)
            {
                int n = await stream.ReadAsync(bodyBuf.AsMemory(read, contentLength - read), ct);
                if (n == 0) break;
                read += n;
            }
            bodyText = Encoding.UTF8.GetString(bodyBuf, 0, read);
        }

        JsonElement payload;
        try
        {
            using var doc = JsonDocument.Parse(bodyText);
            payload = doc.RootElement.Clone();
        }
        catch
        {
            await WriteHttpJsonAsync(stream, 400, "Bad Request", new { error = "Invalid JSON payload." }, ct);
            return;
        }

        string action = (GetString(payload, "action") ?? "status").Trim().ToLowerInvariant();
        string deviceName = _session.GetPairedDeviceByToken(token)?.DeviceName ?? "Widget";

        if (action != "status" && _settings.Current.RemoteControlPaused)
        {
            await WriteHttpJsonAsync(stream, 423, "Locked", new { error = "Remote control is paused on PC." }, ct);
            return;
        }

        _session.UpdateHeartbeat();
        bool triggerSleep = false;

        switch (action)
        {
            case "status":
                break;
            case "lock":
                _driver.LockWorkStationNative();
                LogActivity(deviceName, "Widget: Locked Workstation", "System");
                break;
            case "sleep":
                LogActivity(deviceName, "Widget: Put PC to Sleep", "System");
                triggerSleep = true;
                break;
            case "shutdown":
                _driver.Shutdown(0, force: false);
                LogActivity(deviceName, "Widget: Initiated Shutdown", "System");
                break;
            case "mute":
                _driver.ToggleMute();
                LogActivity(deviceName, "Widget: Toggled Mute", "Audio");
                break;
            case "set_volume":
                int lvl = Math.Clamp(GetInt(payload, "level", 50), 0, 100);
                _driver.SetVolume(lvl);
                LogActivity(deviceName, $"Widget: Volume → {lvl}%", "Audio");
                break;
            case "media_play_pause":
            case "media":
                _driver.MediaPlayPause();
                LogActivity(deviceName, "Widget: Media Play / Pause", "Media");
                break;
            case "media_next":
                _driver.MediaNext();
                LogActivity(deviceName, "Widget: Next Track", "Media");
                break;
            case "media_prev":
                _driver.MediaPrev();
                LogActivity(deviceName, "Widget: Previous Track", "Media");
                break;
            case "schedule_power":
                var mode = GetString(payload, "mode") ?? "sleep";
                int dur = Math.Clamp(GetInt(payload, "duration_seconds", 1800), 60, 86400);
                _scheduler.SchedulePower(mode, dur);
                LogActivity(deviceName, $"Widget: Timer {mode} ({dur / 60}m)", "System");
                break;
            case "cancel_power":
                _scheduler.CancelScheduledPower();
                LogActivity(deviceName, "Widget: Cancelled Timer", "System");
                break;
            default:
                await WriteHttpJsonAsync(stream, 400, "Bad Request", new { error = $"Unsupported widget action: {action}" }, ct);
                return;
        }

        var stats = CollectSystemStats(applyPrivacyMask: true);
        await WriteHttpJsonAsync(stream, 200, "OK", new
        {
            success = true,
            host_name = stats.HostName,
            volume = stats.Volume,
            is_muted = stats.IsMuted,
            media = stats.MediaInfo,
            scheduled_power = stats.ScheduledPower,
            timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds()
        }, ct);

        _ = BroadcastTelemetryTickAsync();
        if (triggerSleep)
        {
            _ = Task.Run(async () => { await Task.Delay(220); _driver.Sleep(); });
        }
    }

    private static (string Path, Dictionary<string, string> Query) SplitPathAndQuery(string rawTarget)
    {
        var query = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        int qIdx = rawTarget.IndexOf('?');
        string pathPart = qIdx >= 0 ? rawTarget[..qIdx] : rawTarget;

        // Handle full URI targets defensively
        if (Uri.TryCreate(pathPart, UriKind.Absolute, out var absUri))
        {
            pathPart = absUri.AbsolutePath;
        }

        if (pathPart.Length > 1 && pathPart.EndsWith('/'))
        {
            pathPart = pathPart.TrimEnd('/');
        }

        if (qIdx >= 0 && qIdx + 1 < rawTarget.Length)
        {
            var queryString = rawTarget[(qIdx + 1)..];
            foreach (var pair in queryString.Split('&', StringSplitOptions.RemoveEmptyEntries))
            {
                int eq = pair.IndexOf('=');
                if (eq > 0)
                {
                    var k = Uri.UnescapeDataString(pair[..eq].Replace('+', ' '));
                    var v = Uri.UnescapeDataString(pair[(eq + 1)..].Replace('+', ' '));
                    query[k] = v;
                }
                else
                {
                    query[Uri.UnescapeDataString(pair.Replace('+', ' '))] = string.Empty;
                }
            }
        }

        return (pathPart, query);
    }

    private static async Task WriteOptionsNoContentAsync(Stream stream, CancellationToken ct)
    {
        var headers =
            "HTTP/1.1 204 No Content\r\n" +
            "Access-Control-Allow-Origin: *\r\n" +
            "Access-Control-Allow-Methods: GET, OPTIONS\r\n" +
            "Access-Control-Allow-Headers: Content-Type, Authorization\r\n" +
            "Content-Length: 0\r\n" +
            "Connection: close\r\n\r\n";

        await stream.WriteAsync(Encoding.ASCII.GetBytes(headers), ct);
        await stream.FlushAsync(ct);
    }

    private static async Task WriteHttpJsonAsync(Stream stream, int statusCode, string reasonPhrase, object body, CancellationToken ct)
    {
        var jsonBytes = JsonSerializer.SerializeToUtf8Bytes(body);
        var headerText =
            $"HTTP/1.1 {statusCode} {reasonPhrase}\r\n" +
            "Content-Type: application/json; charset=utf-8\r\n" +
            $"Content-Length: {jsonBytes.Length}\r\n" +
            "Access-Control-Allow-Origin: *\r\n" +
            "Access-Control-Allow-Methods: GET, OPTIONS\r\n" +
            "Access-Control-Allow-Headers: Content-Type, Authorization\r\n" +
            "Connection: close\r\n\r\n";

        await stream.WriteAsync(Encoding.ASCII.GetBytes(headerText), ct);
        await stream.WriteAsync(jsonBytes, ct);
        await stream.FlushAsync(ct);
    }

    private Task WriteVersionResponseAsync(Stream stream, CancellationToken ct)
    {
        var apkPath = FindMobileApkPath();
        long apkSize = 0;
        bool apkAvailable = false;
        if (apkPath != null)
        {
            try
            {
                apkSize = new FileInfo(apkPath).Length;
                apkAvailable = true;
            }
            catch { }
        }

        return WriteHttpJsonAsync(stream, 200, "OK", new
        {
            desktop = new
            {
                name = "PC Controller Desktop",
                version = _version,
                os = "win32",
                arch = RuntimeInformation.ProcessArchitecture.ToString().ToLowerInvariant()
            },
            mobile = new
            {
                name = "PC Controller Mobile",
                version = _version,
                apkAvailable,
                sizeBytes = apkSize,
                downloadUrl = "/download/mobile-app",
                releaseNotes = "Native WinUI 3 host, SPAKE2+ protocol, TLS 1.3 & low-latency UDP trackpad"
            },
            timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds()
        }, ct);
    }

    private static async Task WriteApkDownloadResponseAsync(Stream stream, CancellationToken ct)
    {
        var apkPath = FindMobileApkPath();
        if (apkPath == null)
        {
            await WriteHttpJsonAsync(stream, 404, "Not Found", new { error = "Mobile APK not found on PC host." }, ct);
            return;
        }

        await using var fs = new FileStream(apkPath, FileMode.Open, FileAccess.Read, FileShare.Read, 64 * 1024, useAsync: true);
        var headerText =
            "HTTP/1.1 200 OK\r\n" +
            "Content-Type: application/vnd.android.package-archive\r\n" +
            $"Content-Length: {fs.Length}\r\n" +
            "Content-Disposition: attachment; filename=\"PC_Controller_Mobile.apk\"\r\n" +
            "Access-Control-Allow-Origin: *\r\n" +
            "Access-Control-Allow-Methods: GET, OPTIONS\r\n" +
            "Access-Control-Allow-Headers: Content-Type, Authorization\r\n" +
            "Connection: close\r\n\r\n";

        await stream.WriteAsync(Encoding.ASCII.GetBytes(headerText), ct);
        await fs.CopyToAsync(stream, 64 * 1024, ct);
        await stream.FlushAsync(ct);
    }

    private static string? FindMobileApkPath()
    {
        var baseDir = AppContext.BaseDirectory;
        var cwd = Directory.GetCurrentDirectory();
        var candidates = new[]
        {
            Path.Combine(baseDir, "app-release.apk"),
            Path.Combine(cwd, "app-release.apk"),
            Path.Combine(cwd, "..", "mobile-app", "build", "app", "outputs", "flutter-apk", "app-release.apk"),
            Path.Combine(baseDir, "..", "..", "..", "..", "..", "..", "mobile-app", "build", "app", "outputs", "flutter-apk", "app-release.apk")
        };

        return candidates.FirstOrDefault(File.Exists);
    }

    public async Task<bool> DisconnectClientAsync(string clientIdOrToken, bool revokeToken = false, string reason = "You have been disconnected from PC.")
    {
        var matches = _clients.Values
            .Where(c => c.Id == clientIdOrToken || c.Ip == clientIdOrToken || c.Token == clientIdOrToken)
            .ToList();

        bool found = false;
        foreach (var client in matches)
        {
            found = true;
            if (revokeToken && !string.IsNullOrEmpty(client.Token))
            {
                _session.RevokePairedDevice(client.Token);
            }

            var kickEnv = new OutgoingEnvelope
            {
                Id = Guid.NewGuid().ToString(),
                Type = MessageTypes.Error,
                Topic = Topics.Auth,
                Action = Actions.Kicked,
                Payload = new { code = "ERR_KICKED", message = reason },
                Timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds()
            };

            await SendJsonAsync(client, kickEnv);

            try
            {
                if (client.Socket.State == WebSocketState.Open)
                {
                    await client.Socket.CloseAsync((WebSocketCloseStatus)4003, "Kicked by PC host", CancellationToken.None);
                }
            }
            catch { }

            _clients.TryRemove(client.Id, out _);
            _spakeSessions.TryRemove(client.Id, out _);
        }

        if (revokeToken && !found)
        {
            _session.RevokePairedDevice(clientIdOrToken);
        }

        ClientsChanged?.Invoke();
        return found;
    }

    public async Task DisconnectAllLiveClientsAsync(bool revokeTokens, string reason = "Disconnected by PC host.")
    {
        var ids = _clients.Keys.ToList();
        foreach (var id in ids)
        {
            await DisconnectClientAsync(id, revokeToken: revokeTokens, reason: reason);
        }
        if (revokeTokens)
        {
            _session.RevokeAllPairedDevices();
        }
    }

    private async Task HandleWebSocketSessionAsync(WebSocket ws, string ip, string? tokenParam, CancellationToken ct)
    {
        bool isAuthenticated = false;
        string clientName = "Mobile Phone";

        if (!string.IsNullOrWhiteSpace(tokenParam) && _session.ValidateToken(tokenParam))
        {
            isAuthenticated = true;
            var dev = _session.GetPairedDeviceByToken(tokenParam);
            if (dev != null) clientName = dev.DeviceName;
            _session.UpdateHeartbeat();
        }

        var now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        var client = new ClientConnection
        {
            Id = Guid.NewGuid().ToString("N")[..12],
            Socket = ws,
            Ip = ip,
            ClientName = clientName,
            Os = "Mobile",
            Authenticated = isAuthenticated,
            ConnectedAt = now,
            LastActiveAt = now,
            Token = string.IsNullOrWhiteSpace(tokenParam) ? null : tokenParam
        };

        _clients[client.Id] = client;
        ClientsChanged?.Invoke();

        if (isAuthenticated)
        {
            LogActivity(client.ClientName, "Reconnected (Remembered)", "Auth");
            await SendInitialTelemetryAsync(client);
        }

        var buffer = new byte[64 * 1024];
        try
        {
            while (ws.State == WebSocketState.Open && !ct.IsCancellationRequested)
            {
                using var ms = new MemoryStream();
                WebSocketReceiveResult result;
                do
                {
                    result = await ws.ReceiveAsync(buffer, ct);
                    if (result.MessageType == WebSocketMessageType.Close)
                    {
                        break;
                    }
                    ms.Write(buffer, 0, result.Count);
                } while (!result.EndOfMessage);

                if (result.MessageType == WebSocketMessageType.Close)
                {
                    if (string.Equals(client.Ip, _session.ArmedClientIp, StringComparison.OrdinalIgnoreCase))
                    {
                        _session.ResetArmed();
                    }
                    try
                    {
                        if (ws.State == WebSocketState.CloseReceived)
                        {
                            await ws.CloseOutputAsync(WebSocketCloseStatus.NormalClosure, "Closing", CancellationToken.None);
                        }
                    }
                    catch { }
                    break;
                }

                if (result.MessageType == WebSocketMessageType.Text && ms.Length > 0)
                {
                    var text = Encoding.UTF8.GetString(ms.GetBuffer(), 0, (int)ms.Length);
                    try
                    {
                        var env = JsonSerializer.Deserialize<Envelope>(text, JsonOptions);
                        if (env != null)
                        {
                            await HandleEnvelopeAsync(client, env);
                        }
                    }
                    catch
                    {
                        // Ignore malformed JSON frames
                    }
                }
            }
        }
        catch
        {
            // Connection dropped or cancelled
        }
        finally
        {
            _clients.TryRemove(client.Id, out _);
            _spakeSessions.TryRemove(client.Id, out _);
            ClientsChanged?.Invoke();
        }
    }

    private async Task HandleEnvelopeAsync(ClientConnection client, Envelope env)
    {
        client.LastActiveAt = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();

        // 0. Anti-Replay Guardrail
        if (env.Seq.HasValue)
        {
            if (env.Seq.Value <= client.LastReceivedSeq)
            {
                return;
            }
            client.LastReceivedSeq = env.Seq.Value;
        }

        // 1. Auth Topic (allowed before authentication)
        if (string.Equals(env.Topic, Topics.Auth, StringComparison.OrdinalIgnoreCase))
        {
            await HandleAuthCommandAsync(client, env);
            return;
        }

        // 2. Require Authentication
        if (!client.Authenticated)
        {
            await SendErrorAsync(client, env, "ERR_AUTH_REQUIRED", "Authentication required. Please pair with PIN.");
            return;
        }

        _session.UpdateHeartbeat();

        // 3. Session topic is always permitted (even when paused) so heartbeat keeps connection alive
        if (string.Equals(env.Topic, Topics.Session, StringComparison.OrdinalIgnoreCase))
        {
            await HandleSessionCommandAsync(client, env);
            return;
        }

        // 4. Master Pause Remote Control emergency switch
        if (_settings.Current.RemoteControlPaused)
        {
            if (env.Action is not (Actions.MouseMove or Actions.MouseScroll))
            {
                await SendErrorAsync(client, env, "ERR_REMOTE_PAUSED", "Remote control is currently paused on PC.");
            }
            return;
        }

        // 5. Dispatch Authenticated Commands
        switch (env.Topic)
        {
            case Topics.System:
                await HandleSystemCommandAsync(client, env);
                break;
            case Topics.Audio:
                await HandleAudioCommandAsync(client, env);
                break;
            case Topics.Media:
                await HandleMediaCommandAsync(client, env);
                break;
            case Topics.Input:
                await HandleInputCommandAsync(client, env);
                break;
            case Topics.Clipboard:
                await HandleClipboardCommandAsync(client, env);
                break;
            case Topics.Process:
                await HandleProcessCommandAsync(client, env);
                break;
            default:
                await SendErrorAsync(client, env, "ERR_CMD_NOT_SUPPORTED", $"Unsupported topic: {env.Topic}");
                break;
        }
    }

    private async Task HandleAuthCommandAsync(ClientConnection client, Envelope env)
    {
        switch (env.Action)
        {
            case Actions.SpakeInit:
            {
                var (lockedOut, waitSec) = _session.CheckIpLockout(client.Ip);
                if (lockedOut)
                {
                    await SendErrorAsync(client, env, "ERR_AUTH_RATE_LIMITED", $"Too many failed PIN attempts. Locked out for {waitSec}s.");
                    return;
                }

                var shareA = GetString(env.Payload, "shareA");
                if (string.IsNullOrWhiteSpace(shareA))
                {
                    var salt = _session.GetSpakeSalt();
                    await SendAckAsync(client, env, new { success = true, salt });
                    return;
                }

                var spakeSession = _session.CreateSpakeSession();
                if (spakeSession == null)
                {
                    await SendErrorAsync(client, env, "ERR_AUTH_TOKEN_EXPIRED", "PIN expired or not initialized");
                    return;
                }

                _spakeSessions[client.Id] = spakeSession;
                try
                {
                    var res = spakeSession.HandleClientShare(shareA);
                    await SendAckAsync(client, env, new
                    {
                        success = true,
                        shareB = res.ShareB,
                        confirmB = res.ConfirmB,
                        salt = res.Salt
                    });
                }
                catch
                {
                    await SendErrorAsync(client, env, "ERR_AUTH_INVALID_PIN", "Invalid SPAKE2+ public share");
                }
                break;
            }

            case Actions.SpakeConfirm:
            {
                var confirmA = GetString(env.Payload, "confirmA");
                var os = GetString(env.Payload, "os") ?? "Mobile";
                var clientName = GetString(env.Payload, "client_name")
                                 ?? GetString(env.Payload, "device_name")
                                 ?? $"{os.ToUpperInvariant()} Phone";
                var clientDeviceId = GetString(env.Payload, "client_device_id") ?? GetString(env.Payload, "device_id");

                if (!_spakeSessions.TryRemove(client.Id, out var spakeSession))
                {
                    await SendErrorAsync(client, env, "ERR_AUTH_REQUIRED", "No active SPAKE2+ handshake found");
                    return;
                }

                if (!spakeSession.VerifyClientConfirm(confirmA))
                {
                    _session.RecordFailedAttempt(client.Ip);
                    await Task.Delay(500);
                    await SendErrorAsync(client, env, "ERR_AUTH_INVALID_PIN", "SPAKE2+ confirmation failed. Invalid PIN.");
                    return;
                }

                _session.ClearFailedAttempts(client.Ip);

                if (_settings.Current.RequirePairingApproval && _pairingApprovalCallback != null)
                {
                    bool accepted = await RequestApprovalWithTimeoutAsync(new PairingApprovalRequest
                    {
                        Id = env.Id,
                        ClientName = clientName,
                        Ip = client.Ip,
                        Pin = "****",
                        Timestamp = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()
                    });

                    if (!accepted)
                    {
                        await SendErrorAsync(client, env, "ERR_AUTH_REJECTED", "Connection request was declined on PC.");
                        return;
                    }
                }

                var token = _session.RegisterPairedDevice(clientName, client.Ip, clientDeviceId);
                client.Authenticated = true;
                client.ClientName = clientName;
                client.Os = os;
                client.Token = token;

                if (_settings.GetPinRotationMinutes() != null)
                {
                    _session.RegeneratePin();
                }

                await SendAckAsync(client, env, new
                {
                    success = true,
                    token,
                    mac = _mdns.GetLocalMac(),
                    expires_in = 2592000,
                    message = "SPAKE2+ Zero-Knowledge Mutual Authentication Successful!"
                });

                LogActivity(clientName, "Paired via SPAKE2+", "Auth");
                ClientsChanged?.Invoke();
                await SendInitialTelemetryAsync(client);
                break;
            }

            case Actions.Pair:
            {
                var os = GetString(env.Payload, "os") ?? "Mobile";
                var clientName = GetString(env.Payload, "client_name")
                                 ?? GetString(env.Payload, "device_name")
                                 ?? $"{os.ToUpperInvariant()} Phone";
                var clientDeviceId = GetString(env.Payload, "client_device_id") ?? GetString(env.Payload, "device_id");
                var pin = GetString(env.Payload, "pin");

                var res = await _session.VerifyPinAsync(pin, clientName, client.Ip, clientDeviceId);
                if (!res.Success || string.IsNullOrEmpty(res.Token))
                {
                    await SendErrorAsync(client, env, "ERR_AUTH_INVALID_PIN", res.Error ?? "Invalid PIN provided");
                    return;
                }

                if (_settings.Current.RequirePairingApproval && _pairingApprovalCallback != null)
                {
                    bool accepted = await RequestApprovalWithTimeoutAsync(new PairingApprovalRequest
                    {
                        Id = env.Id,
                        ClientName = clientName,
                        Ip = client.Ip,
                        Pin = pin ?? "****",
                        Timestamp = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()
                    });

                    if (!accepted)
                    {
                        _session.RevokePairedDevice(res.Token);
                        await SendErrorAsync(client, env, "ERR_AUTH_REJECTED", "Connection request was declined on PC.");
                        return;
                    }
                }

                client.Authenticated = true;
                client.ClientName = clientName;
                client.Os = os;
                client.Token = res.Token;

                await SendAckAsync(client, env, new
                {
                    success = true,
                    token = res.Token,
                    mac = _mdns.GetLocalMac(),
                    host_name = Environment.MachineName,
                    expires_in = 2592000,
                    message = "Pairing approved and successful"
                });

                LogActivity(clientName, "Paired via PIN", "Auth");
                ClientsChanged?.Invoke();
                await SendInitialTelemetryAsync(client);
                break;
            }

            case Actions.Authenticate:
            {
                var token = GetString(env.Payload, "token");
                if (_session.ValidateToken(token))
                {
                    client.Authenticated = true;
                    var dev = _session.GetPairedDeviceByToken(token!);
                    if (dev != null) client.ClientName = dev.DeviceName;
                    client.Token = token;
                    _session.UpdateHeartbeat();

                    await SendAckAsync(client, env, new
                    {
                        success = true,
                        host_name = Environment.MachineName,
                        mac = _mdns.GetLocalMac(),
                        message = "Authenticated"
                    });
                    LogActivity(client.ClientName, "Authenticated (Token)", "Auth");
                    ClientsChanged?.Invoke();
                    await SendInitialTelemetryAsync(client);
                }
                else
                {
                    await SendErrorAsync(client, env, "ERR_AUTH_TOKEN_EXPIRED", "Invalid or expired session token");
                }
                break;
            }

            default:
                await SendErrorAsync(client, env, "ERR_CMD_NOT_SUPPORTED", $"Unsupported auth action: {env.Action}");
                break;
        }
    }

    private async Task<bool> RequestApprovalWithTimeoutAsync(PairingApprovalRequest req)
    {
        if (_pairingApprovalCallback == null) return true;
        try
        {
            var approvalTask = _pairingApprovalCallback(req);
            var completed = await Task.WhenAny(approvalTask, Task.Delay(30_000));
            return completed == approvalTask && await approvalTask;
        }
        catch
        {
            return false;
        }
    }

    private async Task HandleSystemCommandAsync(ClientConnection client, Envelope env)
    {
        switch (env.Action)
        {
            case Actions.PowerLock:
                _driver.LockWorkStationNative();
                LogActivity(client.ClientName, "Locked Workstation", "System");
                await SendAckAsync(client, env, new { success = true });
                break;

            case Actions.PowerSleep:
                LogActivity(client.ClientName, "Put PC to Sleep", "System");
                await SendAckAsync(client, env, new { success = true });
                _ = Task.Run(async () => { await Task.Delay(200); _driver.Sleep(); });
                break;

            case Actions.PowerShutdown:
                int delay = GetInt(env.Payload, "delay_seconds", 0);
                bool force = GetBool(env.Payload, "force", false);
                _driver.Shutdown(delay, force);
                LogActivity(client.ClientName, "Initiated Shutdown", "System");
                await SendAckAsync(client, env, new { success = true });
                break;

            case Actions.GetScreenPreview:
                var preview = _driver.CaptureScreenPreview();
                await SendAckAsync(client, env, new
                {
                    image_base64 = preview.Base64Image,
                    width = preview.Width,
                    height = preview.Height
                });
                break;

            case Actions.SchedulePower:
                var mode = GetString(env.Payload, "mode") ?? "sleep";
                int dur = GetInt(env.Payload, "duration_seconds", 1800);
                var scheduled = _scheduler.SchedulePower(mode, dur);
                LogActivity(client.ClientName, $"Scheduled {mode} ({dur}s)", "System");
                await SendAckAsync(client, env, scheduled);
                break;

            case Actions.CancelScheduledPower:
                _scheduler.CancelScheduledPower();
                LogActivity(client.ClientName, "Cancelled Power Timer", "System");
                await SendAckAsync(client, env, new { success = true });
                break;

            default:
                await SendErrorAsync(client, env, "ERR_CMD_NOT_SUPPORTED", $"Unsupported system action: {env.Action}");
                break;
        }
    }

    private async Task HandleAudioCommandAsync(ClientConnection client, Envelope env)
    {
        switch (env.Action)
        {
            case Actions.SetVolume:
                int level = GetInt(env.Payload, "level", 50);
                _driver.SetVolume(level);
                LogActivity(client.ClientName, $"Set Volume → {level}%", "Audio");
                await SendAckAsync(client, env, new { success = true, level });
                _ = BroadcastTelemetryTickAsync();
                break;

            case Actions.GetVolume:
                var (vol, muted) = _driver.GetVolume();
                await SendAckAsync(client, env, new { volume = vol, is_muted = muted });
                break;

            case Actions.ToggleMute:
                _driver.ToggleMute();
                LogActivity(client.ClientName, "Toggled Mute", "Audio");
                await SendAckAsync(client, env, new { success = true });
                _ = BroadcastTelemetryTickAsync();
                break;

            case Actions.GetAudioDevices:
                var devices = _driver.GetAudioDevices();
                await SendAckAsync(client, env, new { devices });
                break;

            case Actions.SetAudioDevice:
                var devId = GetString(env.Payload, "device_id");
                _driver.SetAudioDevice(devId);
                LogActivity(client.ClientName, "Switched Audio Output", "Audio");
                await SendAckAsync(client, env, new { success = true });
                break;

            default:
                await SendErrorAsync(client, env, "ERR_CMD_NOT_SUPPORTED", $"Unsupported audio action: {env.Action}");
                break;
        }
    }

    private async Task HandleMediaCommandAsync(ClientConnection client, Envelope env)
    {
        switch (env.Action)
        {
            case Actions.MediaPlayPause:
                _driver.MediaPlayPause();
                LogActivity(client.ClientName, "Media Play / Pause", "Media");
                await SendAckAsync(client, env, new { success = true });
                break;

            case Actions.MediaNext:
                _driver.MediaNext();
                LogActivity(client.ClientName, "Media Next Track", "Media");
                await SendAckAsync(client, env, new { success = true });
                break;

            case Actions.MediaPrev:
                _driver.MediaPrev();
                LogActivity(client.ClientName, "Media Previous Track", "Media");
                await SendAckAsync(client, env, new { success = true });
                break;

            case Actions.MediaStop:
                _driver.MediaStop();
                LogActivity(client.ClientName, "Media Stop", "Media");
                await SendAckAsync(client, env, new { success = true });
                break;

            case Actions.MediaSeekForward:
                int fwd = GetInt(env.Payload, "seconds", 5);
                _driver.MediaSeek(fwd);
                LogActivity(client.ClientName, $"Seek +{fwd}s", "Media");
                await SendAckAsync(client, env, new { success = true });
                break;

            case Actions.MediaSeekBackward:
                int bwd = GetInt(env.Payload, "seconds", 5);
                _driver.MediaSeek(-bwd);
                LogActivity(client.ClientName, $"Seek -{bwd}s", "Media");
                await SendAckAsync(client, env, new { success = true });
                break;

            case Actions.MediaSeekTo:
            {
                double pos = GetDouble(env.Payload, "position", 0);
                bool seekOk = await _driver.MediaSeekToPositionAsync(pos);
                LogActivity(client.ClientName, $"Seek to {TimeSpan.FromSeconds(Math.Max(0, pos)):mm\\:ss}", "Media");
                await SendAckAsync(client, env, new { success = seekOk, position = pos });
                break;
            }

            case Actions.MediaRepeat:
            {
                string mode = await _driver.MediaCycleRepeatAsync();
                LogActivity(client.ClientName, $"Repeat: {mode}", "Media");
                await SendAckAsync(client, env, new { success = true, repeat_mode = mode });
                break;
            }

            case Actions.MediaShuffle:
            {
                bool shuf = await _driver.MediaToggleShuffleAsync();
                LogActivity(client.ClientName, shuf ? "Shuffle On" : "Shuffle Off", "Media");
                await SendAckAsync(client, env, new { success = true, is_shuffle = shuf });
                break;
            }

            case Actions.GetScreenPreview:
                var preview = _driver.CaptureScreenPreview();
                await SendAckAsync(client, env, new
                {
                    image_base64 = preview.Base64Image,
                    width = preview.Width,
                    height = preview.Height
                });
                break;

            default:
                await SendErrorAsync(client, env, "ERR_CMD_NOT_SUPPORTED", $"Unsupported media action: {env.Action}");
                break;
        }
    }

    private async Task HandleSessionCommandAsync(ClientConnection client, Envelope env)
    {
        switch (env.Action)
        {
            case Actions.ArmAutoLock:
                bool enabled = GetBool(env.Payload, "enabled", true);
                int timeout = GetInt(env.Payload, "timeout_sec", 10);
                _session.SetArmed(enabled, timeout, client.Ip);
                LogActivity(client.ClientName, enabled ? $"Armed Auto-Sleep ({timeout}s)" : "Disarmed Auto-Sleep", "Session");
                await SendAckAsync(client, env, new { armed = enabled, timeout_sec = timeout });
                break;

            case Actions.Heartbeat:
                _session.UpdateHeartbeat();
                await SendAckAsync(client, env, new { timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds() });
                break;

            default:
                await SendErrorAsync(client, env, "ERR_CMD_NOT_SUPPORTED", $"Unsupported session action: {env.Action}");
                break;
        }
    }

    private async Task HandleInputCommandAsync(ClientConnection client, Envelope env)
    {
        switch (env.Action)
        {
            case Actions.MouseMove:
                _driver.MouseMove(GetDouble(env.Payload, "dx", 0), GetDouble(env.Payload, "dy", 0));
                break;

            case Actions.MouseClick:
                var btn = GetString(env.Payload, "button") ?? "left";
                bool isDouble = GetBool(env.Payload, "double", false);
                _driver.MouseClick(btn, isDouble);
                await SendAckAsync(client, env, new { success = true });
                break;

            case Actions.MouseDown:
                _driver.MouseDown(GetString(env.Payload, "button") ?? "left");
                await SendAckAsync(client, env, new { success = true });
                break;

            case Actions.MouseUp:
                _driver.MouseUp(GetString(env.Payload, "button") ?? "left");
                await SendAckAsync(client, env, new { success = true });
                break;

            case Actions.MouseScroll:
                _driver.MouseScroll(GetDouble(env.Payload, "dy", 0));
                break;

            case Actions.KeyboardType:
                var text = GetString(env.Payload, "text");
                if (text != null)
                {
                    _driver.InjectText(text);
                    LogActivity(client.ClientName, $"Typed text ({text.Length} chars)", "Input");
                }
                await SendAckAsync(client, env, new { success = true });
                break;

            case Actions.KeyboardKey:
                var key = GetString(env.Payload, "key");
                if (!string.IsNullOrEmpty(key))
                {
                    var mods = GetStringList(env.Payload, "modifiers");
                    bool hasWin = mods.Any(m => m.Equals("win", StringComparison.OrdinalIgnoreCase) || m.Equals("meta", StringComparison.OrdinalIgnoreCase))
                                  || key.Equals("win", StringComparison.OrdinalIgnoreCase)
                                  || key.Equals("meta", StringComparison.OrdinalIgnoreCase);

                    if (hasWin && !_settings.Current.AllowSystemKeys)
                    {
                        LogActivity(client.ClientName, $"Blocked Win+{key}", "Security");
                        await SendErrorAsync(client, env, "ERR_PERMISSION_DENIED", "Remote System / Win key execution is disabled in PC Settings.");
                        return;
                    }

                    _driver.InjectKey(key, mods);
                    var combo = mods.Count > 0 ? $"{string.Join('+', mods)}+{key}" : key;
                    LogActivity(client.ClientName, $"Key: {combo}", "Input");
                }
                await SendAckAsync(client, env, new { success = true });
                break;

            default:
                await SendErrorAsync(client, env, "ERR_CMD_NOT_SUPPORTED", $"Unsupported input action: {env.Action}");
                break;
        }
    }

    private async Task HandleClipboardCommandAsync(ClientConnection client, Envelope env)
    {
        if (!_settings.Current.AllowClipboardSync)
        {
            await SendErrorAsync(client, env, "ERR_PERMISSION_DENIED", "Remote Clipboard Sync is disabled in PC Settings.");
            return;
        }

        switch (env.Action)
        {
            case Actions.SetClipboard:
                var text = GetString(env.Payload, "text") ?? string.Empty;
                _driver.SetClipboard(text);
                LogActivity(client.ClientName, $"Pushed Clipboard ({text.Length} chars)", "Clipboard");
                await SendAckAsync(client, env, new { success = true, length = text.Length });
                break;

            case Actions.GetClipboard:
                var clip = _driver.GetClipboard();
                LogActivity(client.ClientName, "Read PC Clipboard", "Clipboard");
                await SendAckAsync(client, env, new { text = clip });
                break;

            case Actions.SetClipboardImage:
                var b64Img = GetString(env.Payload, "image_base64") ?? string.Empty;
                if (string.IsNullOrWhiteSpace(b64Img))
                {
                    await SendErrorAsync(client, env, "ERR_BAD_REQUEST", "Missing image_base64 payload.");
                    break;
                }
                try
                {
                    var imgBytes = Convert.FromBase64String(b64Img);
                    var saved = _driver.SetClipboardImage(imgBytes);
                    if (saved == null)
                    {
                        await SendErrorAsync(client, env, "ERR_INTERNAL", "Failed to decode or copy image to PC clipboard.");
                        break;
                    }
                    LogActivity(client.ClientName, $"Received Image ({imgBytes.Length / 1024} KB) → Clipboard", "Clipboard");
                    await SendAckAsync(client, env, new { success = true, path = saved });
                }
                catch
                {
                    await SendErrorAsync(client, env, "ERR_BAD_REQUEST", "Invalid base64 image data.");
                }
                break;

            case Actions.GetScreenshot:
                var shot = _driver.CaptureFullScreenshot();
                if (string.IsNullOrEmpty(shot.Base64Image))
                {
                    await SendErrorAsync(client, env, "ERR_INTERNAL", "Could not capture PC screenshot.");
                    break;
                }
                LogActivity(client.ClientName, $"Captured Screenshot ({shot.Width}x{shot.Height})", "Clipboard");
                await SendAckAsync(client, env, new
                {
                    image_base64 = shot.Base64Image,
                    width = shot.Width,
                    height = shot.Height
                });
                break;

            default:
                await SendErrorAsync(client, env, "ERR_CMD_NOT_SUPPORTED", $"Unsupported clipboard action: {env.Action}");
                break;
        }
    }

    private async Task HandleProcessCommandAsync(ClientConnection client, Envelope env)
    {
        switch (env.Action)
        {
            case Actions.LaunchApp:
                var appId = GetString(env.Payload, "app_id") ?? GetString(env.Payload, "app") ?? string.Empty;
                if (_driver.LaunchApp(appId))
                {
                    LogActivity(client.ClientName, $"Launched {appId}", "Process");
                    await SendAckAsync(client, env, new { success = true, app = appId });
                }
                else
                {
                    await SendErrorAsync(client, env, "ERR_CMD_NOT_SUPPORTED", $"Application '{appId}' is not allowlisted.");
                }
                break;

            case Actions.GetWindowList:
                var windows = _settings.Current.PrivacyMode
                    ? new List<WindowItem>()
                    : _driver.GetWindowList()
                        .Where(w => !Drivers.WindowsDriver.IsIncognitoWindowTitle(w.Title))
                        .ToList();
                await SendAckAsync(client, env, new { windows });
                break;

            case Actions.FocusWindow:
                long hWnd = GetLong(env.Payload, "id", GetLong(env.Payload, "hwnd", 0));
                bool ok = _driver.FocusWindow(hWnd);
                LogActivity(client.ClientName, "Focused Window", "Process");
                await SendAckAsync(client, env, new { success = ok });
                break;

            default:
                await SendErrorAsync(client, env, "ERR_CMD_NOT_SUPPORTED", $"Unsupported process action: {env.Action}");
                break;
        }
    }

    public SystemStats CollectSystemStats(bool applyPrivacyMask)
    {
        var (vol, muted) = _driver.GetVolume();
        int cpu = _driver.GetCpuUsage();
        int ram = _driver.GetRamUsage();
        string rawActive = _driver.GetActiveWindow();
        bool isIncognito = Drivers.WindowsDriver.IsIncognitoWindowTitle(rawActive);
        bool mask = (applyPrivacyMask && _settings.Current.PrivacyMode) || isIncognito;

        string activeWindow = mask
            ? "Private Window"
            : (string.IsNullOrWhiteSpace(rawActive) ? "Desktop" : rawActive);

        var media = _driver.GetActiveMediaInfo(privacyMode: mask);
        var scheduled = _scheduler.GetScheduledState();

        return new SystemStats
        {
            HostName = Environment.MachineName,
            Cpu = cpu,
            Ram = ram,
            ActiveApp = activeWindow,
            Volume = vol,
            IsMuted = muted,
            MediaInfo = media,
            ScheduledPower = scheduled.IsActive ? scheduled : null
        };
    }

    private async Task SendInitialTelemetryAsync(ClientConnection client)
    {
        var stats = CollectSystemStats(applyPrivacyMask: true);
        var env = new OutgoingEnvelope
        {
            Id = Guid.NewGuid().ToString(),
            Type = MessageTypes.Telemetry,
            Topic = Topics.Telemetry,
            Action = Actions.SystemStats,
            Payload = stats,
            Timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds()
        };
        await SendJsonAsync(client, env);
    }

    private async Task BroadcastTelemetryTickAsync()
    {
        // Smart Idle Telemetry: ZERO work and ZERO allocations when 0 phones connected AND UI closed!
        int connectedCount = GetConnectedClientCount();
        bool hasUi = HasUiListeners?.Invoke() ?? false;
        if (connectedCount == 0 && !hasUi)
        {
            return;
        }

        if (Interlocked.CompareExchange(ref _telemetryTickRunning, 1, 0) != 0)
        {
            return;
        }

        try
        {
            var localStats = CollectSystemStats(applyPrivacyMask: false);
            LatestTelemetry = localStats;
            TelemetryUpdated?.Invoke(localStats);

            if (connectedCount == 0) return;

            bool maskRemote = _settings.Current.PrivacyMode ||
                              Drivers.WindowsDriver.IsIncognitoWindowTitle(localStats.ActiveApp);
            var remoteStats = maskRemote
                ? new SystemStats
                {
                    HostName = Environment.MachineName,
                    Cpu = localStats.Cpu,
                    Ram = localStats.Ram,
                    ActiveApp = "Private Window",
                    Volume = localStats.Volume,
                    IsMuted = localStats.IsMuted,
                    MediaInfo = null,
                    ScheduledPower = localStats.ScheduledPower
                }
                : localStats;

            var env = new OutgoingEnvelope
            {
                Id = Guid.NewGuid().ToString(),
                Type = MessageTypes.Telemetry,
                Topic = Topics.Telemetry,
                Action = Actions.SystemStats,
                Payload = remoteStats,
                Timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds()
            };

            var bytes = JsonSerializer.SerializeToUtf8Bytes(env);
            foreach (var client in _clients.Values)
            {
                if (client.Authenticated && client.Socket.State == WebSocketState.Open)
                {
                    await SendBytesAsync(client, bytes);
                }
            }
        }
        catch { }
        finally
        {
            Interlocked.Exchange(ref _telemetryTickRunning, 0);
        }
    }

    private Task SendAckAsync(ClientConnection client, Envelope original, object payload) =>
        SendJsonAsync(client, new OutgoingEnvelope
        {
            Id = original.Id,
            Type = MessageTypes.Ack,
            Topic = original.Topic,
            Action = original.Action,
            Payload = payload,
            Timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds()
        });

    private Task SendErrorAsync(ClientConnection client, Envelope original, string code, string message) =>
        SendJsonAsync(client, new OutgoingEnvelope
        {
            Id = original.Id,
            Type = MessageTypes.Error,
            Topic = original.Topic,
            Action = original.Action,
            Payload = new { code, message },
            Timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds()
        });

    private static Task SendJsonAsync(ClientConnection client, OutgoingEnvelope env)
    {
        var bytes = JsonSerializer.SerializeToUtf8Bytes(env);
        return SendBytesAsync(client, bytes);
    }

    private static async Task SendBytesAsync(ClientConnection client, byte[] bytes)
    {
        if (client.Socket.State != WebSocketState.Open) return;
        await client.SendLock.WaitAsync();
        try
        {
            if (client.Socket.State == WebSocketState.Open)
            {
                await client.Socket.SendAsync(bytes, WebSocketMessageType.Text, true, CancellationToken.None);
            }
        }
        catch { }
        finally
        {
            client.SendLock.Release();
        }
    }

    private void LogActivity(string deviceName, string summary, string category)
    {
        var item = new ActivityLogItem
        {
            Timestamp = DateTimeOffset.Now,
            DeviceName = deviceName,
            ActionSummary = summary,
            Category = category
        };
        _activityLog.Enqueue(item);
        while (_activityLog.Count > 24)
        {
            _activityLog.TryDequeue(out _);
        }
        ActivityLogged?.Invoke(item);
    }

    #region JSON Payload Helpers

    private static string? GetString(JsonElement? payload, string key)
    {
        if (payload is not { ValueKind: JsonValueKind.Object } obj) return null;
        if (obj.TryGetProperty(key, out var val) && val.ValueKind == JsonValueKind.String)
            return val.GetString();
        return null;
    }

    private static int GetInt(JsonElement? payload, string key, int fallback)
    {
        if (payload is not { ValueKind: JsonValueKind.Object } obj) return fallback;
        if (obj.TryGetProperty(key, out var val))
        {
            if (val.ValueKind == JsonValueKind.Number && val.TryGetInt32(out int i)) return i;
            if (val.ValueKind == JsonValueKind.Number && val.TryGetDouble(out double d)) return (int)Math.Round(d);
        }
        return fallback;
    }

    private static long GetLong(JsonElement? payload, string key, long fallback)
    {
        if (payload is not { ValueKind: JsonValueKind.Object } obj) return fallback;
        if (obj.TryGetProperty(key, out var val))
        {
            if (val.ValueKind == JsonValueKind.Number && val.TryGetInt64(out long l)) return l;
            if (val.ValueKind == JsonValueKind.String && long.TryParse(val.GetString(), out long parsed)) return parsed;
        }
        return fallback;
    }

    private static double GetDouble(JsonElement? payload, string key, double fallback)
    {
        if (payload is not { ValueKind: JsonValueKind.Object } obj) return fallback;
        if (obj.TryGetProperty(key, out var val) && val.ValueKind == JsonValueKind.Number && val.TryGetDouble(out double d))
            return d;
        return fallback;
    }

    private static bool GetBool(JsonElement? payload, string key, bool fallback)
    {
        if (payload is not { ValueKind: JsonValueKind.Object } obj) return fallback;
        if (obj.TryGetProperty(key, out var val))
        {
            if (val.ValueKind == JsonValueKind.True) return true;
            if (val.ValueKind == JsonValueKind.False) return false;
        }
        return fallback;
    }

    private static List<string> GetStringList(JsonElement? payload, string key)
    {
        var list = new List<string>();
        if (payload is not { ValueKind: JsonValueKind.Object } obj) return list;
        if (obj.TryGetProperty(key, out var val) && val.ValueKind == JsonValueKind.Array)
        {
            foreach (var item in val.EnumerateArray())
            {
                if (item.ValueKind == JsonValueKind.String)
                {
                    var s = item.GetString();
                    if (!string.IsNullOrEmpty(s)) list.Add(s);
                }
            }
        }
        return list;
    }

    #endregion
}
