using System.Diagnostics;
using System.IO.Pipes;
using System.Text;
using System.Text.Json;
using PcController.Shared;
using PcController.WinUI.Models;

namespace PcController.WinUI.Services;

/// <summary>
/// Named Pipe IPC client connecting the thin on-demand WinUI 3 window
/// to the 24/7 background PcController.Agent daemon.
/// </summary>
public sealed class AgentIpcClient : IDisposable
{
    private readonly SemaphoreSlim _writeLock = new(1, 1);
    private readonly object _activityLock = new();

    private NamedPipeClientStream? _pipe;
    private StreamReader? _reader;
    private StreamWriter? _writer;
    private CancellationTokenSource? _cts;
    private Task? _readLoopTask;
    private TaskCompletionSource<bool>? _initialSnapshotTcs;
    private volatile bool _disposed;

    public AgentStateSnapshot CurrentSnapshot { get; private set; } = new();
    public bool IsConnected => !_disposed && _pipe is { IsConnected: true };

    public event Action<AgentStateSnapshot>? SnapshotUpdated;
    public event Action<SystemStats>? TelemetryUpdated;
    public event Action<ActivityLogItem>? ActivityLogged;
    public event Action<PinChangedPayload>? PinChanged;
    public event Action<AppSettings>? SettingsChanged;
    public event Action<AgentStateSnapshot>? ClientsChanged;
    public event Action<PairingApprovalRequest>? PairingRequestReceived;
    public event Action? ActivateWindowRequested;
    public event Action? AgentShuttingDown;

    public async Task<bool> ConnectOrLaunchAgentAsync()
    {
        if (_disposed) return false;

        // 1. Fast path: connect to already-running Agent
        var pipe = await TryConnectPipeAsync(350);

        // 2. Cold path: locate & launch PcController.Agent.exe minimized, then retry for up to 8s
        if (pipe == null)
        {
            var agentPath = LocateAgentExecutable();
            if (!string.IsNullOrEmpty(agentPath))
            {
                try
                {
                    Process.Start(new ProcessStartInfo
                    {
                        FileName = agentPath,
                        Arguments = "--minimized",
                        WorkingDirectory = Path.GetDirectoryName(agentPath) ?? AppContext.BaseDirectory,
                        UseShellExecute = false,
                        CreateNoWindow = true
                    });
                }
                catch
                {
                    // Ignore launch error; still attempt to connect in case Agent started concurrently
                }
            }

            long deadline = Environment.TickCount64 + 8000;
            while (pipe == null && !_disposed && Environment.TickCount64 < deadline)
            {
                await Task.Delay(200);
                pipe = await TryConnectPipeAsync(250);
            }
        }

        if (pipe == null || _disposed)
        {
            pipe?.Dispose();
            return false;
        }

        _pipe = pipe;
        _reader = new StreamReader(pipe, Encoding.UTF8, detectEncodingFromByteOrderMarks: false, bufferSize: 16384, leaveOpen: true);
        _writer = new StreamWriter(pipe, new UTF8Encoding(encoderShouldEmitUTF8Identifier: false), bufferSize: 4096, leaveOpen: true)
        {
            AutoFlush = true
        };

        _cts = new CancellationTokenSource();
        _initialSnapshotTcs = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
        _readLoopTask = Task.Run(() => ReadLoopAsync(_cts.Token));

        // Fetch initial state immediately so UI renders populated
        await RequestSnapshotAsync();
        await Task.WhenAny(_initialSnapshotTcs.Task, Task.Delay(2000));
        return true;
    }

    public static async Task<bool> TryNotifyShowUiAsync(int timeoutMs = 500)
    {
        try
        {
            using var pipe = new NamedPipeClientStream(".", IpcContract.PipeName, PipeDirection.InOut, PipeOptions.Asynchronous);
            using var cts = new CancellationTokenSource(timeoutMs);
            await pipe.ConnectAsync(cts.Token);

            using var writer = new StreamWriter(pipe, new UTF8Encoding(false), bufferSize: 1024, leaveOpen: true)
            {
                AutoFlush = true
            };
            var json = JsonSerializer.Serialize(new IpcMessage { Kind = IpcCommandTypes.ShowUi }, IpcContract.JsonOptions);
            await writer.WriteLineAsync(json);
            return true;
        }
        catch
        {
            return false;
        }
    }

    public List<ActivityLogItem> GetRecentActivitySnapshot(int maxCount = 8)
    {
        lock (_activityLock)
        {
            var list = CurrentSnapshot.RecentActivity;
            if (list == null || list.Count == 0) return [];
            return list.Take(maxCount).ToList();
        }
    }

    public Task RequestSnapshotAsync() =>
        SendAsync(new IpcMessage { Kind = IpcCommandTypes.GetSnapshot });

    public Task RegeneratePinAsync() =>
        SendAsync(new IpcMessage { Kind = IpcCommandTypes.RegeneratePin });

    public async Task UpdateSettingsAsync(Action<AppSettings> mutator)
    {
        var clone = CloneSettings(CurrentSnapshot.Settings);
        mutator(clone);
        CurrentSnapshot.Settings = clone;
        SettingsChanged?.Invoke(clone);

        await SendAsync(new IpcMessage
        {
            Kind = IpcCommandTypes.UpdateSettings,
            Settings = clone
        });
    }

    public Task DisconnectClientAsync(string id) =>
        SendAsync(new IpcMessage
        {
            Kind = IpcCommandTypes.DisconnectClient,
            Id = id,
            StringArg = id
        });

    public Task DisconnectAllLiveAsync() =>
        SendAsync(new IpcMessage { Kind = IpcCommandTypes.DisconnectAllLive });

    public Task RevokeDeviceAsync(string token) =>
        SendAsync(new IpcMessage
        {
            Kind = IpcCommandTypes.RevokeDevice,
            Id = token,
            StringArg = token
        });

    public Task RevokeAllDevicesAsync() =>
        SendAsync(new IpcMessage { Kind = IpcCommandTypes.RevokeAllDevices });

    public Task RespondPairingAsync(string id, bool accepted)
    {
        if (CurrentSnapshot.PendingPairingRequest?.Id == id)
        {
            CurrentSnapshot.PendingPairingRequest = null;
        }

        return SendAsync(new IpcMessage
        {
            Kind = IpcCommandTypes.RespondPairing,
            Id = id,
            BoolArg = accepted
        });
    }

    public Task QuitAgentAsync() =>
        SendAsync(new IpcMessage { Kind = IpcCommandTypes.QuitAgent });

    public static string CleanIp(string? ip)
    {
        if (string.IsNullOrWhiteSpace(ip)) return "unknown";
        var cleaned = ip.Trim();
        if (cleaned.StartsWith("::ffff:", StringComparison.OrdinalIgnoreCase))
            cleaned = cleaned[7..];
        return cleaned;
    }

    private async Task SendAsync(IpcMessage message)
    {
        if (_disposed || _writer == null || !IsConnected) return;

        bool acquired = false;
        try
        {
            await _writeLock.WaitAsync();
            acquired = true;

            if (_disposed || _writer == null || !IsConnected) return;

            var json = JsonSerializer.Serialize(message, IpcContract.JsonOptions);
            await _writer.WriteLineAsync(json);
        }
        catch
        {
            // Pipe may have closed while writing
        }
        finally
        {
            if (acquired)
            {
                try { _writeLock.Release(); } catch { }
            }
        }
    }

    private async Task ReadLoopAsync(CancellationToken ct)
    {
        try
        {
            while (!ct.IsCancellationRequested && _reader != null && _pipe is { IsConnected: true })
            {
                string? line;
                try
                {
                    line = await _reader.ReadLineAsync(ct);
                }
                catch (OperationCanceledException)
                {
                    break;
                }
                catch (IOException)
                {
                    break;
                }
                catch (ObjectDisposedException)
                {
                    break;
                }

                if (line == null) break;
                if (string.IsNullOrWhiteSpace(line)) continue;

                IpcMessage? msg;
                try
                {
                    msg = JsonSerializer.Deserialize<IpcMessage>(line, IpcContract.JsonOptions);
                }
                catch
                {
                    continue;
                }

                if (msg == null) continue;
                if (DispatchMessage(msg)) break;
            }
        }
        finally
        {
            _initialSnapshotTcs?.TrySetResult(false);
        }
    }

    private bool DispatchMessage(IpcMessage msg)
    {
        switch (msg.Kind)
        {
            case IpcEventTypes.Snapshot:
                if (msg.Snapshot != null)
                {
                    lock (_activityLock)
                    {
                        CurrentSnapshot = msg.Snapshot;
                    }
                    _initialSnapshotTcs?.TrySetResult(true);
                    SnapshotUpdated?.Invoke(msg.Snapshot);
                }
                return false;

            case IpcEventTypes.Telemetry:
                if (msg.Telemetry != null)
                {
                    CurrentSnapshot.LatestTelemetry = msg.Telemetry;
                    TelemetryUpdated?.Invoke(msg.Telemetry);
                }
                return false;

            case IpcEventTypes.Activity:
                if (msg.Activity != null)
                {
                    lock (_activityLock)
                    {
                        CurrentSnapshot.RecentActivity ??= [];
                        CurrentSnapshot.RecentActivity.Insert(0, msg.Activity);
                        while (CurrentSnapshot.RecentActivity.Count > 24)
                        {
                            CurrentSnapshot.RecentActivity.RemoveAt(CurrentSnapshot.RecentActivity.Count - 1);
                        }
                    }
                    ActivityLogged?.Invoke(msg.Activity);
                }
                return false;

            case IpcEventTypes.PinChanged:
                if (msg.PinChanged != null)
                {
                    CurrentSnapshot.Pin = msg.PinChanged.Pin;
                    CurrentSnapshot.PinExpiresAtMs = msg.PinChanged.ExpiresAtMs;
                    if (!string.IsNullOrEmpty(msg.PinChanged.QrPayload))
                    {
                        CurrentSnapshot.QrPayload = msg.PinChanged.QrPayload;
                    }
                    PinChanged?.Invoke(msg.PinChanged);
                }
                return false;

            case IpcEventTypes.SettingsChanged:
                if (msg.Settings != null)
                {
                    CurrentSnapshot.Settings = msg.Settings;
                    SettingsChanged?.Invoke(msg.Settings);
                }
                return false;

            case IpcEventTypes.ClientsChanged:
                if (msg.Snapshot != null)
                {
                    lock (_activityLock)
                    {
                        CurrentSnapshot = msg.Snapshot;
                    }
                    ClientsChanged?.Invoke(msg.Snapshot);
                }
                return false;

            case IpcEventTypes.PairingRequest:
                if (msg.PairingRequest != null)
                {
                    CurrentSnapshot.PendingPairingRequest = msg.PairingRequest;
                    PairingRequestReceived?.Invoke(msg.PairingRequest);
                }
                return false;

            case IpcEventTypes.ActivateWindow:
                ActivateWindowRequested?.Invoke();
                return false;

            case IpcEventTypes.AgentShuttingDown:
                AgentShuttingDown?.Invoke();
                return true;

            default:
                return false;
        }
    }

    private static async Task<NamedPipeClientStream?> TryConnectPipeAsync(int timeoutMs)
    {
        var pipe = new NamedPipeClientStream(".", IpcContract.PipeName, PipeDirection.InOut, PipeOptions.Asynchronous);
        try
        {
            using var cts = new CancellationTokenSource(timeoutMs);
            await pipe.ConnectAsync(cts.Token);
            return pipe;
        }
        catch
        {
            pipe.Dispose();
            return null;
        }
    }

    private static string? LocateAgentExecutable()
    {
        // 1. Installed / published layout: next to PCController.exe
        var sibling = Path.Combine(AppContext.BaseDirectory, "PCController.Agent.exe");
        if (File.Exists(sibling)) return sibling;

        // 2. Development layout: search relative to BaseDirectory and CurrentDirectory, walking up to 6 parent levels
        string[] relativeCandidates =
        [
            Path.Combine("PcController.Agent", "bin", "x64", "Release", "net8.0-windows10.0.22621.0", "win-x64", "PCController.Agent.exe"),
            Path.Combine("PcController.Agent", "bin", "Release", "net8.0-windows10.0.22621.0", "win-x64", "PCController.Agent.exe"),
            Path.Combine("PcController.Agent", "bin", "x64", "Debug", "net8.0-windows10.0.22621.0", "win-x64", "PCController.Agent.exe"),
            Path.Combine("PcController.Agent", "bin", "Debug", "net8.0-windows10.0.22621.0", "win-x64", "PCController.Agent.exe")
        ];

        string[] startDirs = [AppContext.BaseDirectory, Directory.GetCurrentDirectory()];

        foreach (var startDir in startDirs)
        {
            var dir = new DirectoryInfo(startDir);
            for (int depth = 0; depth <= 6 && dir != null; depth++, dir = dir.Parent)
            {
                foreach (var rel in relativeCandidates)
                {
                    var candidate = Path.Combine(dir.FullName, rel);
                    if (File.Exists(candidate)) return candidate;
                }
            }
        }

        return null;
    }

    private static AppSettings CloneSettings(AppSettings source)
    {
        return new AppSettings
        {
            OpenAtLogin = source.OpenAtLogin,
            MinimizeToTrayOnClose = source.MinimizeToTrayOnClose,
            RequirePairingApproval = source.RequirePairingApproval,
            TrustPairedDevices = source.TrustPairedDevices,
            AutoPinRotation = source.AutoPinRotation,
            AllowSystemKeys = source.AllowSystemKeys,
            AllowClipboardSync = source.AllowClipboardSync,
            PrivacyMode = source.PrivacyMode,
            AppTheme = source.AppTheme,
            RemoteControlPaused = source.RemoteControlPaused
        };
    }

    public void Dispose()
    {
        if (_disposed) return;
        _disposed = true;

        try { _cts?.Cancel(); } catch { }
        try { _writer?.Dispose(); } catch { }
        try { _reader?.Dispose(); } catch { }
        try { _pipe?.Dispose(); } catch { }
        try { _cts?.Dispose(); } catch { }
        try { _writeLock.Dispose(); } catch { }

        _writer = null;
        _reader = null;
        _pipe = null;
        _cts = null;
    }
}
