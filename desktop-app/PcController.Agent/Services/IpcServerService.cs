using System.Collections.Concurrent;
using System.IO.Pipes;
using System.Text;
using System.Text.Json;
using PcController.Shared;
using PcController.WinUI.Models;

namespace PcController.Agent.Services;

/// <summary>
/// Named Pipe IPC server bridging PcController.Agent (24/7 resident daemon)
/// and PcController.WinUI (on-demand Fluent UI client) using newline-delimited JSON.
/// </summary>
public sealed class IpcServerService : IAsyncDisposable
{
    private static readonly Encoding Utf8NoBom = new UTF8Encoding(encoderShouldEmitUTF8Identifier: false);

    private sealed class PipeClientSession : IDisposable
    {
        public Guid Id { get; } = Guid.NewGuid();
        public required NamedPipeServerStream Pipe { get; init; }
        public required StreamWriter Writer { get; init; }
        public SemaphoreSlim WriteLock { get; } = new(1, 1);

        public void Dispose()
        {
            try { Writer.Dispose(); } catch { }
            try { Pipe.Dispose(); } catch { }
            WriteLock.Dispose();
        }
    }

    private readonly HostOrchestrator _host;
    private readonly string _pipeName;
    private readonly ConcurrentDictionary<Guid, PipeClientSession> _clients = new();

    private readonly object _pairingLock = new();
    private PairingApprovalRequest? _pendingPairingRequest;
    private TaskCompletionSource<bool>? _pendingPairingTcs;

    private CancellationTokenSource? _cts;
    private Task? _acceptLoopTask;
    private bool _subscribed;

    public bool HasConnectedClients => !_clients.IsEmpty;
    public int ConnectedClientCount => _clients.Count;

    public event Action? ShowUiRequested;
    public event Action? QuitRequested;
    public event Action? UiConnected;
    public event Action? UiDisconnected;

    public IpcServerService(HostOrchestrator host, string pipeName = IpcContract.PipeName)
    {
        _host = host;
        _pipeName = pipeName;
    }

    public void Start()
    {
        if (_cts != null) return;

        SubscribeHostEvents();
        _cts = new CancellationTokenSource();
        _acceptLoopTask = Task.Run(() => AcceptLoopAsync(_cts.Token));
    }

    public async Task BroadcastActivateWindowAsync()
    {
        await BroadcastAsync(new IpcMessage { Kind = IpcEventTypes.ActivateWindow });
    }

    public async Task BroadcastShuttingDownAsync()
    {
        await BroadcastAsync(new IpcMessage { Kind = IpcEventTypes.AgentShuttingDown });
    }

    public async Task<bool> RequestPairingApprovalAsync(PairingApprovalRequest request, Action launchUiWhenDisconnected)
    {
        TaskCompletionSource<bool> tcs;
        lock (_pairingLock)
        {
            _pendingPairingTcs?.TrySetResult(false);
            _pendingPairingRequest = request;
            tcs = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
            _pendingPairingTcs = tcs;
        }

        try
        {
            if (HasConnectedClients)
            {
                await BroadcastAsync(new IpcMessage
                {
                    Kind = IpcEventTypes.PairingRequest,
                    PairingRequest = request
                });
                await BroadcastActivateWindowAsync();
            }
            else
            {
                launchUiWhenDisconnected();
            }

            var completed = await Task.WhenAny(tcs.Task, Task.Delay(30_000));
            return completed == tcs.Task && await tcs.Task;
        }
        finally
        {
            lock (_pairingLock)
            {
                if (_pendingPairingRequest?.Id == request.Id)
                {
                    _pendingPairingRequest = null;
                    _pendingPairingTcs = null;
                }
            }
        }
    }

    public void ResolvePairingApproval(string? requestId, bool approved)
    {
        TaskCompletionSource<bool>? tcs = null;
        lock (_pairingLock)
        {
            if (_pendingPairingRequest != null &&
                (string.IsNullOrEmpty(requestId) || string.Equals(_pendingPairingRequest.Id, requestId, StringComparison.Ordinal)))
            {
                tcs = _pendingPairingTcs;
                _pendingPairingRequest = null;
                _pendingPairingTcs = null;
            }
        }

        tcs?.TrySetResult(approved);
    }

    public AgentStateSnapshot BuildSnapshot(bool collectFreshTelemetry = false)
    {
        var telemetry = collectFreshTelemetry
            ? _host.Server.CollectSystemStats(applyPrivacyMask: false)
            : _host.Server.LatestTelemetry;

        PairingApprovalRequest? pendingPairing;
        lock (_pairingLock)
        {
            pendingPairing = _pendingPairingRequest;
        }

        return new AgentStateSnapshot
        {
            AppVersion = _host.AppVersion,
            WsPort = _host.Server.BoundPort,
            UdpPort = _host.UdpPort,
            LocalIp = _host.Mdns.GetLocalIP(),
            LocalMac = _host.Mdns.GetLocalMac(),
            EndpointUrl = _host.GetEndpointUrl(),
            Fingerprint = _host.Certificate.Fingerprint,
            SasCode = _host.Certificate.SasCode,
            SasEmojis = _host.Certificate.SasEmojis,
            Pin = _host.Session.GetPin(),
            PinExpiresAtMs = _host.Session.GetPinExpiresAtMs(),
            QrPayload = _host.GetCurrentQrPayload(),
            ConnectedCount = _host.Server.GetConnectedClientCount(),
            Settings = _host.Settings.Current,
            LatestTelemetry = telemetry,
            LiveClients = _host.Server.GetConnectedClients(),
            PairedDevices = _host.Session.GetPairedDevices(),
            RecentActivity = _host.Server.GetRecentActivity(16),
            PendingPairingRequest = pendingPairing
        };
    }

    private void SubscribeHostEvents()
    {
        if (_subscribed) return;
        _subscribed = true;

        _host.Server.TelemetryUpdated += OnTelemetryUpdated;
        _host.Server.ActivityLogged += OnActivityLogged;
        _host.Server.ClientsChanged += OnClientsChanged;
        _host.Session.PinChanged += OnPinChanged;
        _host.Session.PairedDevicesChanged += OnClientsChanged;
        _host.Settings.SettingsChanged += OnSettingsChanged;
    }

    private void UnsubscribeHostEvents()
    {
        if (!_subscribed) return;
        _subscribed = false;

        _host.Server.TelemetryUpdated -= OnTelemetryUpdated;
        _host.Server.ActivityLogged -= OnActivityLogged;
        _host.Server.ClientsChanged -= OnClientsChanged;
        _host.Session.PinChanged -= OnPinChanged;
        _host.Session.PairedDevicesChanged -= OnClientsChanged;
        _host.Settings.SettingsChanged -= OnSettingsChanged;
    }

    private void OnTelemetryUpdated(SystemStats stats)
    {
        if (!HasConnectedClients) return;
        _ = BroadcastAsync(new IpcMessage
        {
            Kind = IpcEventTypes.Telemetry,
            Telemetry = stats
        });
    }

    private void OnActivityLogged(ActivityLogItem item)
    {
        if (!HasConnectedClients) return;
        _ = BroadcastAsync(new IpcMessage
        {
            Kind = IpcEventTypes.Activity,
            Activity = item
        });
    }

    private void OnPinChanged(string pin, long? expiresAtMs)
    {
        if (!HasConnectedClients) return;
        _ = BroadcastAsync(new IpcMessage
        {
            Kind = IpcEventTypes.PinChanged,
            PinChanged = new PinChangedPayload
            {
                Pin = pin,
                ExpiresAtMs = expiresAtMs,
                QrPayload = _host.GetCurrentQrPayload()
            }
        });
    }

    private void OnSettingsChanged(AppSettings updated)
    {
        if (!HasConnectedClients) return;
        _ = BroadcastAsync(new IpcMessage
        {
            Kind = IpcEventTypes.SettingsChanged,
            Settings = updated
        });
    }

    private void OnClientsChanged()
    {
        if (!HasConnectedClients) return;
        _ = BroadcastAsync(new IpcMessage
        {
            Kind = IpcEventTypes.ClientsChanged,
            Snapshot = BuildSnapshot(collectFreshTelemetry: false)
        });
    }

    private async Task AcceptLoopAsync(CancellationToken ct)
    {
        while (!ct.IsCancellationRequested)
        {
            NamedPipeServerStream? pipe = null;
            try
            {
                pipe = new NamedPipeServerStream(
                    _pipeName,
                    PipeDirection.InOut,
                    NamedPipeServerStream.MaxAllowedServerInstances,
                    PipeTransmissionMode.Byte,
                    PipeOptions.Asynchronous);

                await pipe.WaitForConnectionAsync(ct);

                var connectedPipe = pipe;
                pipe = null;
                _ = Task.Run(() => HandleClientAsync(connectedPipe, ct), ct);
            }
            catch (OperationCanceledException)
            {
                pipe?.Dispose();
                break;
            }
            catch
            {
                pipe?.Dispose();
                if (ct.IsCancellationRequested) break;
                try { await Task.Delay(150, ct); } catch { break; }
            }
        }
    }

    private async Task HandleClientAsync(NamedPipeServerStream pipe, CancellationToken ct)
    {
        using var reader = new StreamReader(pipe, Utf8NoBom, detectEncodingFromByteOrderMarks: false, bufferSize: 4096, leaveOpen: true);
        var writer = new StreamWriter(pipe, Utf8NoBom, bufferSize: 4096, leaveOpen: true)
        {
            AutoFlush = true
        };

        var session = new PipeClientSession
        {
            Pipe = pipe,
            Writer = writer
        };

        bool wasEmpty = _clients.IsEmpty;
        _clients[session.Id] = session;
        if (wasEmpty)
        {
            UiConnected?.Invoke();
        }

        try
        {
            while (pipe.IsConnected && !ct.IsCancellationRequested)
            {
                var line = await reader.ReadLineAsync(ct);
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

                if (msg != null)
                {
                    await HandleCommandAsync(session, msg);
                }
            }
        }
        catch
        {
            // Pipe closed or cancelled
        }
        finally
        {
            _clients.TryRemove(session.Id, out _);
            session.Dispose();

            if (_clients.IsEmpty)
            {
                UiDisconnected?.Invoke();
            }
        }
    }

    private async Task HandleCommandAsync(PipeClientSession session, IpcMessage msg)
    {
        switch (msg.Kind)
        {
            case IpcCommandTypes.GetSnapshot:
                await SendToClientAsync(session, new IpcMessage
                {
                    Kind = IpcEventTypes.Snapshot,
                    Snapshot = BuildSnapshot(collectFreshTelemetry: true)
                });
                break;

            case IpcCommandTypes.RegeneratePin:
                _host.Session.RegeneratePin();
                break;

            case IpcCommandTypes.UpdateSettings:
                if (msg.Settings != null)
                {
                    _host.Settings.ReplaceAll(msg.Settings);
                }
                break;

            case IpcCommandTypes.DisconnectClient:
                if (!string.IsNullOrWhiteSpace(msg.StringArg))
                {
                    await _host.Server.DisconnectClientAsync(msg.StringArg, revokeToken: false);
                }
                break;

            case IpcCommandTypes.DisconnectAllLive:
                await _host.Server.DisconnectAllLiveClientsAsync(revokeTokens: false);
                break;

            case IpcCommandTypes.RevokeDevice:
                if (!string.IsNullOrWhiteSpace(msg.StringArg))
                {
                    await _host.Server.DisconnectClientAsync(msg.StringArg, revokeToken: true);
                }
                break;

            case IpcCommandTypes.RevokeAllDevices:
                await _host.Server.DisconnectAllLiveClientsAsync(revokeTokens: true);
                break;

            case IpcCommandTypes.RespondPairing:
                ResolvePairingApproval(msg.Id, msg.BoolArg ?? false);
                break;

            case IpcCommandTypes.ShowUi:
                ShowUiRequested?.Invoke();
                break;

            case IpcCommandTypes.QuitAgent:
                QuitRequested?.Invoke();
                break;
        }
    }

    private async Task BroadcastAsync(IpcMessage message)
    {
        if (_clients.IsEmpty) return;

        var json = JsonSerializer.Serialize(message, IpcContract.JsonOptions);
        foreach (var client in _clients.Values)
        {
            await SendRawLineAsync(client, json);
        }
    }

    private static Task SendToClientAsync(PipeClientSession client, IpcMessage message)
    {
        var json = JsonSerializer.Serialize(message, IpcContract.JsonOptions);
        return SendRawLineAsync(client, json);
    }

    private static async Task SendRawLineAsync(PipeClientSession client, string jsonLine)
    {
        if (!client.Pipe.IsConnected) return;

        try
        {
            await client.WriteLock.WaitAsync();
            try
            {
                if (client.Pipe.IsConnected)
                {
                    await client.Writer.WriteLineAsync(jsonLine);
                    await client.Writer.FlushAsync();
                }
            }
            finally
            {
                client.WriteLock.Release();
            }
        }
        catch
        {
            // Ignore write errors on disconnecting client
        }
    }

    public async ValueTask DisposeAsync()
    {
        UnsubscribeHostEvents();

        lock (_pairingLock)
        {
            _pendingPairingTcs?.TrySetResult(false);
            _pendingPairingRequest = null;
            _pendingPairingTcs = null;
        }

        try { _cts?.Cancel(); } catch { }

        foreach (var kv in _clients)
        {
            if (_clients.TryRemove(kv.Key, out var session))
            {
                session.Dispose();
            }
        }

        if (_acceptLoopTask != null)
        {
            try { await _acceptLoopTask.WaitAsync(TimeSpan.FromSeconds(1)); } catch { }
            _acceptLoopTask = null;
        }

        _cts?.Dispose();
        _cts = null;
    }
}
