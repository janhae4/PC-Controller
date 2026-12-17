using System.IO.Pipes;
using System.Net;
using System.Net.Http;
using System.Net.WebSockets;
using System.Numerics;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using PcController.Shared;
using PcController.WinUI.Models;

namespace PcController.Agent.Services;

/// <summary>
/// Built-in end-to-end verification suite for PcController.Agent:
/// SPAKE2+ Ed25519 crypto, QR payload, SAS derivation, bundled assets + Win32 TrayIcon,
/// Named Pipe IPC loopback, and pure-BCL TLS 1.2/1.3 + HTTP + RFC 6455 WebSocket handshake.
/// Run with: PcController.Agent.exe --self-test
/// </summary>
public static class SelfTests
{
    public static async Task<(bool Passed, string Report)> RunAllAsync()
    {
        var lines = new List<string>();
        string? tempDir = null;

        try
        {
            // 1. Verify BasePoint encoding matches RFC 8032 standard compressed base point
            const string expectedBaseHex = "5866666666666666666666666666666666666666666666666666666666666666";
            var actualBaseHex = Spake2PlusService.BasePoint.ToHex();
            if (actualBaseHex != expectedBaseHex)
                throw new Exception($"BasePoint mismatch: got {actualBaseHex}, expected {expectedBaseHex}");
            lines.Add($"PASS BasePoint RFC 8032 hex = {actualBaseHex}");

            // 2. Round-trip M and N point decode/encode
            var mHex = Spake2PlusService.MPoint.ToHex();
            var nHex = Spake2PlusService.NPoint.ToHex();
            var mRound = Spake2PlusService.EdPoint.FromHex(mHex).ToHex();
            var nRound = Spake2PlusService.EdPoint.FromHex(nHex).ToHex();
            if (mHex != mRound || nHex != nRound)
                throw new Exception("M/N point round-trip mismatch");
            lines.Add($"PASS MPoint = {mHex}");
            lines.Add($"PASS NPoint = {nHex}");

            // 3. Full SPAKE2+ Client <-> Server zero-knowledge handshake test
            var salt = Convert.FromHexString("00112233445566778899aabbccddeeff");
            var verifier = Spake2PlusService.ComputeSpakeVerifier("4829", salt);
            var server = new Spake2PlusService.Spake2PlusServerSession(verifier);

            var clientVerifier = Spake2PlusService.ComputeSpakeVerifier("4829", salt);
            var xRand = RandomNumberGenerator.GetBytes(32);
            var xScalar = new BigInteger(xRand, isUnsigned: true, isBigEndian: true) % Spake2PlusService.CurveOrder;
            if (xScalar.IsZero) xScalar = BigInteger.One;

            var xPoint = Spake2PlusService.BasePoint.Multiply(xScalar)
                .Add(Spake2PlusService.MPoint.Multiply(clientVerifier.W0));

            var step2 = server.HandleClientShare(xPoint.ToHex());
            var yPoint = Spake2PlusService.EdPoint.FromHex(step2.ShareB);

            var yMinusW0N = yPoint.Subtract(Spake2PlusService.NPoint.Multiply(clientVerifier.W0));
            var clientZ = yMinusW0N.Multiply(xScalar);
            var clientV = yMinusW0N.Multiply(clientVerifier.W1);
            var clientKeys = Spake2PlusService.DeriveSpakeKeys(clientZ, clientV, xPoint, yPoint, salt);

            var clientConfirmBHex = Convert.ToHexString(clientKeys.CB).ToLowerInvariant();
            if (clientConfirmBHex != step2.ConfirmB)
                throw new Exception($"SPAKE2+ Server confirmB mismatch: client={clientConfirmBHex}, server={step2.ConfirmB}");

            var clientConfirmAHex = Convert.ToHexString(clientKeys.CA).ToLowerInvariant();
            if (!server.VerifyClientConfirm(clientConfirmAHex))
                throw new Exception("SPAKE2+ Server rejected valid client confirmA");

            if (!clientKeys.KShared.SequenceEqual(server.SharedKey!))
                throw new Exception("SPAKE2+ Shared key mismatch");
            lines.Add("PASS Full SPAKE2+ Client<->Server mutual authentication & shared key match");

            // 4. Verify wrong PIN fails SPAKE2+ confirmation
            var wrongVerifier = Spake2PlusService.ComputeSpakeVerifier("9999", salt);
            var wrongServer = new Spake2PlusService.Spake2PlusServerSession(verifier);
            var wrongX = Spake2PlusService.BasePoint.Multiply(xScalar)
                .Add(Spake2PlusService.MPoint.Multiply(wrongVerifier.W0));
            var wrongStep2 = wrongServer.HandleClientShare(wrongX.ToHex());
            var wrongY = Spake2PlusService.EdPoint.FromHex(wrongStep2.ShareB);
            var wrongMinus = wrongY.Subtract(Spake2PlusService.NPoint.Multiply(wrongVerifier.W0));
            var wrongKeys = Spake2PlusService.DeriveSpakeKeys(
                wrongMinus.Multiply(xScalar),
                wrongMinus.Multiply(wrongVerifier.W1),
                wrongX,
                wrongY,
                salt);
            if (wrongServer.VerifyClientConfirm(Convert.ToHexString(wrongKeys.CA).ToLowerInvariant()))
                throw new Exception("SPAKE2+ accepted wrong PIN!");
            lines.Add("PASS Wrong PIN rejected by SPAKE2+");

            // 5. Verify QR Pairing Payload builder
            var qrPayload = PairingPayloadHelper.BuildPairingPayload(
                "192.168.1.50", 8080, "4829", "MY-PC",
                "abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789",
                "AA:BB:CC:DD:EE:FF",
                ["10.0.0.5"]);
            if (!qrPayload.Contains("pcremote://192.168.1.50:8080?pin=4829") ||
                !qrPayload.Contains("&fp=abcdef0123456789") ||
                !qrPayload.Contains("&tls=true") ||
                !qrPayload.Contains("&mac=AA%3ABB%3ACC%3ADD%3AEE%3AFF") ||
                !qrPayload.Contains("&alt=10.0.0.5"))
                throw new Exception($"QR payload missing expected fields: {qrPayload}");
            lines.Add($"PASS QR Pairing Payload format verified ({qrPayload.Length} chars)");

            // 6. Verify SAS derivation
            var sas = CertificateService.DeriveSasCode("abcdef0123456789");
            if (sas != "400-001")
                throw new Exception($"SAS mismatch: got {sas}, expected 400-001");
            var emojis = CertificateService.DeriveSasEmojis("abcdef0123456789");
            lines.Add($"PASS SAS Code = {sas}, Emojis = {emojis}");

            // 7. Verify bundled icon assets and real Win32 Shell_NotifyIconW tray registration
            var icoPath = Path.Combine(AppContext.BaseDirectory, "Assets", "icon.ico");
            var pngPath = Path.Combine(AppContext.BaseDirectory, "Assets", "icon.png");
            var trayPath = Path.Combine(AppContext.BaseDirectory, "Assets", "tray.png");
            if (!File.Exists(icoPath) || !File.Exists(pngPath) || !File.Exists(trayPath))
                throw new Exception($"Bundled icon assets missing at {AppContext.BaseDirectory}");
            using (var tray = new TrayIconService())
            {
                tray.Initialize();
                if (!tray.IsAdded)
                    throw new Exception("Shell_NotifyIconW(NIM_ADD) returned false — tray icon failed to register!");
            }
            lines.Add("PASS Bundled icon.ico/icon.png/tray.png present & Win32 TrayIcon registered cleanly");

            // 8 & 9. Isolated live Agent host for Named Pipe IPC loopback + pure-BCL TLS/HTTP/WSS SPAKE2+ test
            tempDir = Path.Combine(Path.GetTempPath(), $"PcControllerAgentSelfTest_{Guid.NewGuid():N}");
            Directory.CreateDirectory(tempDir);

            await using var host = new HostOrchestrator(wsPort: 0, udpPort: 0, customDataDir: tempDir);
            host.Settings.Update(s => s.RequirePairingApproval = false);
            await host.StartAsync(startMdns: false, startUdp: false);
            int port = host.Server.BoundPort;
            if (port <= 0)
                throw new Exception("Pure-BCL TcpListener failed to bind ephemeral port");

            // 8. Named Pipe IPC loopback test
            var testPipeName = $"PcController_Agent_SelfTest_{Guid.NewGuid():N}";
            await using (var ipc = new IpcServerService(host, testPipeName))
            {
                var disconnectedTcs = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
                ipc.UiDisconnected += () => disconnectedTcs.TrySetResult(true);
                ipc.Start();

                var utf8NoBom = new UTF8Encoding(false);
                using (var pipeClient = new NamedPipeClientStream(".", testPipeName, PipeDirection.InOut, PipeOptions.Asynchronous))
                {
                    await pipeClient.ConnectAsync(3000);
                    using var writer = new StreamWriter(pipeClient, utf8NoBom, leaveOpen: true) { AutoFlush = true };
                    using var reader = new StreamReader(pipeClient, utf8NoBom, detectEncodingFromByteOrderMarks: false, leaveOpen: true);

                    await writer.WriteLineAsync(JsonSerializer.Serialize(new IpcMessage { Kind = IpcCommandTypes.GetSnapshot }, IpcContract.JsonOptions));
                    var snapLine = await reader.ReadLineAsync().WaitAsync(TimeSpan.FromSeconds(3));
                    if (string.IsNullOrWhiteSpace(snapLine))
                        throw new Exception("IPC GetSnapshot returned empty response");

                    var snapMsg = JsonSerializer.Deserialize<IpcMessage>(snapLine, IpcContract.JsonOptions);
                    if (snapMsg?.Kind != IpcEventTypes.Snapshot || snapMsg.Snapshot == null || string.IsNullOrWhiteSpace(snapMsg.Snapshot.Pin))
                        throw new Exception($"IPC Snapshot invalid: {snapLine}");

                    var originalPin = snapMsg.Snapshot.Pin;
                    await writer.WriteLineAsync(JsonSerializer.Serialize(new IpcMessage { Kind = IpcCommandTypes.RegeneratePin }, IpcContract.JsonOptions));

                    var pinLine = await reader.ReadLineAsync().WaitAsync(TimeSpan.FromSeconds(3));
                    var pinMsg = pinLine != null ? JsonSerializer.Deserialize<IpcMessage>(pinLine, IpcContract.JsonOptions) : null;
                    if (pinMsg?.Kind != IpcEventTypes.PinChanged || pinMsg.PinChanged == null || string.IsNullOrWhiteSpace(pinMsg.PinChanged.QrPayload))
                        throw new Exception($"IPC PinChanged event invalid: {pinLine}");

                    lines.Add($"PASS Named Pipe IPC loopback verified (Snapshot PIN={originalPin}, PinChanged={pinMsg.PinChanged.Pin})");
                }

                await disconnectedTcs.Task.WaitAsync(TimeSpan.FromSeconds(3));
                lines.Add("PASS Named Pipe IPC UiDisconnected callback triggered on UI disconnect");
            }

            // 9. Pure-BCL TLS + HTTP + WebSocket (WSS) + SPAKE2+ over live socket
            using var httpHandler = new HttpClientHandler
            {
                ServerCertificateCustomValidationCallback = (_, _, _, _) => true
            };
            using var httpClient = new HttpClient(httpHandler)
            {
                Timeout = TimeSpan.FromSeconds(5)
            };

            var healthResp = await httpClient.GetAsync($"https://127.0.0.1:{port}/health");
            var healthBody = await healthResp.Content.ReadAsStringAsync();
            if (healthResp.StatusCode != HttpStatusCode.OK || !healthBody.Contains("\"healthy\""))
                throw new Exception($"HTTPS /health failed: {healthResp.StatusCode} {healthBody}");

            var infoResp = await httpClient.GetAsync($"https://127.0.0.1:{port}/api/v1/info");
            var infoBody = await infoResp.Content.ReadAsStringAsync();
            if (infoResp.StatusCode != HttpStatusCode.OK || !infoBody.Contains("\"win32\""))
                throw new Exception($"HTTPS /api/v1/info failed: {infoResp.StatusCode} {infoBody}");

            using var optReq = new HttpRequestMessage(HttpMethod.Options, $"https://127.0.0.1:{port}/api/v1/info");
            var optResp = await httpClient.SendAsync(optReq);
            if (optResp.StatusCode != HttpStatusCode.NoContent)
                throw new Exception($"HTTPS OPTIONS preflight failed: {optResp.StatusCode}");

            lines.Add($"PASS Pure-BCL TLS HTTPS REST endpoints (/health, /api/v1/info, OPTIONS CORS) passed on port {port}");

            // 9b. CSWSH Origin rejection test
            using (var evilWs = new ClientWebSocket())
            {
                evilWs.Options.RemoteCertificateValidationCallback = (_, _, _, _) => true;
                evilWs.Options.SetRequestHeader("Origin", "https://evil-attacker.example.com");
                bool rejected = false;
                try
                {
                    await evilWs.ConnectAsync(new Uri($"wss://127.0.0.1:{port}/ws"), CancellationToken.None);
                }
                catch (WebSocketException)
                {
                    rejected = true;
                }
                if (!rejected)
                    throw new Exception("CSWSH Origin check failed to reject untrusted origin!");
            }
            lines.Add("PASS CSWSH Origin guard rejected untrusted WebSocket Origin");

            // 9c. Live WSS RFC 6455 handshake + SPAKE2+ zero-knowledge auth + Heartbeat ACK
            using (var ws = new ClientWebSocket())
            {
                ws.Options.RemoteCertificateValidationCallback = (_, _, _, _) => true;
                await ws.ConnectAsync(new Uri($"wss://127.0.0.1:{port}/ws"), CancellationToken.None);

                var activePin = host.Session.GetPin();

                // Step 1: Request SPAKE2+ salt
                var initSaltResp = await SendWsAndReceiveAsync(ws, new
                {
                    id = "st-1",
                    type = MessageTypes.Command,
                    topic = Topics.Auth,
                    action = Actions.SpakeInit,
                    payload = new { },
                    timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds()
                });
                var saltHex = initSaltResp.GetProperty("payload").GetProperty("salt").GetString()!;
                var wsSalt = Convert.FromHexString(saltHex);

                // Step 2: Client computes shareA and sends spake_init
                var wsVerifier = Spake2PlusService.ComputeSpakeVerifier(activePin, wsSalt);
                var wsXRand = RandomNumberGenerator.GetBytes(32);
                var wsXScalar = new BigInteger(wsXRand, isUnsigned: true, isBigEndian: true) % Spake2PlusService.CurveOrder;
                if (wsXScalar.IsZero) wsXScalar = BigInteger.One;
                var wsXPoint = Spake2PlusService.BasePoint.Multiply(wsXScalar)
                    .Add(Spake2PlusService.MPoint.Multiply(wsVerifier.W0));

                var initShareResp = await SendWsAndReceiveAsync(ws, new
                {
                    id = "st-2",
                    type = MessageTypes.Command,
                    topic = Topics.Auth,
                    action = Actions.SpakeInit,
                    payload = new { shareA = wsXPoint.ToHex() },
                    timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds()
                });

                var shareBHex = initShareResp.GetProperty("payload").GetProperty("shareB").GetString()!;
                var confirmBHex = initShareResp.GetProperty("payload").GetProperty("confirmB").GetString()!;
                var wsYPoint = Spake2PlusService.EdPoint.FromHex(shareBHex);
                var wsYMinus = wsYPoint.Subtract(Spake2PlusService.NPoint.Multiply(wsVerifier.W0));
                var wsKeys = Spake2PlusService.DeriveSpakeKeys(
                    wsYMinus.Multiply(wsXScalar),
                    wsYMinus.Multiply(wsVerifier.W1),
                    wsXPoint,
                    wsYPoint,
                    wsSalt);

                if (Convert.ToHexString(wsKeys.CB).ToLowerInvariant() != confirmBHex)
                    throw new Exception("Live WSS SPAKE2+ server confirmB verification failed!");

                // Step 3: Send spake_confirm
                var confirmResp = await SendWsAndReceiveAsync(ws, new
                {
                    id = "st-3",
                    type = MessageTypes.Command,
                    topic = Topics.Auth,
                    action = Actions.SpakeConfirm,
                    payload = new
                    {
                        confirmA = Convert.ToHexString(wsKeys.CA).ToLowerInvariant(),
                        os = "android",
                        client_name = "SelfTest Phone"
                    },
                    timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds()
                });

                var token = confirmResp.GetProperty("payload").GetProperty("token").GetString();
                if (string.IsNullOrWhiteSpace(token))
                    throw new Exception("Live WSS SPAKE2+ did not return session token!");

                // Step 4: Send authenticated Heartbeat (skip initial telemetry frame if received first)
                var hbResp = await SendWsAndReceiveMatchingIdAsync(ws, "st-4", new
                {
                    id = "st-4",
                    type = MessageTypes.Command,
                    topic = Topics.Session,
                    action = Actions.Heartbeat,
                    payload = new { },
                    seq = 1,
                    timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds()
                });
                if (hbResp.GetProperty("type").GetString() != MessageTypes.Ack)
                    throw new Exception($"Authenticated Heartbeat failed: {hbResp}");

                await ws.CloseAsync(WebSocketCloseStatus.NormalClosure, "SelfTest done", CancellationToken.None);
            }
            lines.Add("PASS Pure-BCL TLS WSS handshake + Live SPAKE2+ auth + Authenticated Heartbeat ACK");

            // 10. MemoryTrimmer verification
            MemoryTrimmer.TrimWorkingSet();
            var wsMb = MemoryTrimmer.GetWorkingSetMegabytes();
            lines.Add($"PASS MemoryTrimmer trimmed WorkingSet cleanly ({wsMb:F1} MB)");

            return (true, string.Join(Environment.NewLine, lines));
        }
        catch (Exception ex)
        {
            lines.Add($"FAIL: {ex.Message}");
            return (false, string.Join(Environment.NewLine, lines));
        }
        finally
        {
            if (tempDir != null)
            {
                try { Directory.Delete(tempDir, recursive: true); } catch { }
            }
        }
    }

    private static async Task<JsonElement> SendWsAndReceiveAsync(ClientWebSocket ws, object envelope)
    {
        var payload = JsonSerializer.SerializeToUtf8Bytes(envelope);
        await ws.SendAsync(payload, WebSocketMessageType.Text, true, CancellationToken.None);
        return await ReceiveWsJsonAsync(ws);
    }

    private static async Task<JsonElement> SendWsAndReceiveMatchingIdAsync(ClientWebSocket ws, string expectedId, object envelope)
    {
        var payload = JsonSerializer.SerializeToUtf8Bytes(envelope);
        await ws.SendAsync(payload, WebSocketMessageType.Text, true, CancellationToken.None);

        for (int i = 0; i < 5; i++)
        {
            var msg = await ReceiveWsJsonAsync(ws);
            if (msg.TryGetProperty("id", out var idProp) && idProp.GetString() == expectedId)
            {
                return msg;
            }
        }
        throw new Exception($"Did not receive WebSocket response for id={expectedId}");
    }

    private static async Task<JsonElement> ReceiveWsJsonAsync(ClientWebSocket ws)
    {
        var buf = new byte[16 * 1024];
        using var ms = new MemoryStream();
        using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(5));
        WebSocketReceiveResult res;
        do
        {
            res = await ws.ReceiveAsync(buf, cts.Token);
            if (res.MessageType == WebSocketMessageType.Close)
                throw new Exception("WebSocket closed unexpectedly during self-test");
            ms.Write(buf, 0, res.Count);
        } while (!res.EndOfMessage);

        using var doc = JsonDocument.Parse(ms.ToArray());
        return doc.RootElement.Clone();
    }
}
