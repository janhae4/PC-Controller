using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;
using PcController.Agent.Drivers;

namespace PcController.Agent.Services;

/// <summary>
/// High-frequency UDP Datagram server on port 8081 for ultra-low latency trackpad mouse move & scroll.
/// Packet format:
///   {"t":"m","x":dx,"y":dy,"k":"token"}
///   {"t":"s","y":dy,"k":"token"}
/// </summary>
public sealed class UdpInputService : IDisposable
{
    private readonly int _port;
    private readonly WindowsDriver _driver;
    private readonly SessionService _session;
    private readonly SettingsService _settings;

    private UdpClient? _udpClient;
    private CancellationTokenSource? _cts;

    public UdpInputService(int port, WindowsDriver driver, SessionService session, SettingsService settings)
    {
        _port = port;
        _driver = driver;
        _session = session;
        _settings = settings;
    }

    public void Start()
    {
        if (_udpClient != null) return;

        try
        {
            _cts = new CancellationTokenSource();
            var client = new UdpClient();
            client.Client.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.ReuseAddress, true);
            client.Client.Bind(new IPEndPoint(IPAddress.Any, _port));
            _udpClient = client;

            _ = Task.Run(() => ReceiveLoopAsync(client, _cts.Token));
        }
        catch
        {
            // Ignore bind failure if port is occupied
        }
    }

    public void Stop()
    {
        try { _cts?.Cancel(); } catch { }
        try { _udpClient?.Close(); } catch { }
        try { _udpClient?.Dispose(); } catch { }
        _udpClient = null;
        _cts?.Dispose();
        _cts = null;
    }

    public void Dispose() => Stop();

    private async Task ReceiveLoopAsync(UdpClient client, CancellationToken ct)
    {
        while (!ct.IsCancellationRequested)
        {
            try
            {
                var result = await client.ReceiveAsync(ct);
                HandlePacket(result.Buffer);
            }
            catch (OperationCanceledException)
            {
                break;
            }
            catch
            {
                // Discard noisy datagrams
            }
        }
    }

    private void HandlePacket(byte[] buffer)
    {
        if (_settings.Current.RemoteControlPaused) return;

        try
        {
            using var doc = JsonDocument.Parse(Encoding.UTF8.GetString(buffer));
            var root = doc.RootElement;
            if (root.ValueKind != JsonValueKind.Object) return;

            if (root.TryGetProperty("k", out var tokenProp) && tokenProp.ValueKind == JsonValueKind.String)
            {
                if (!_session.ValidateToken(tokenProp.GetString(), updateLastSeen: false))
                {
                    return;
                }
            }

            if (!root.TryGetProperty("t", out var typeProp) || typeProp.ValueKind != JsonValueKind.String)
                return;

            var t = typeProp.GetString();
            if (t == "m" &&
                root.TryGetProperty("x", out var xProp) && xProp.TryGetDouble(out double dx) &&
                root.TryGetProperty("y", out var yProp) && yProp.TryGetDouble(out double dy))
            {
                _driver.MouseMove(dx, dy);
            }
            else if (t == "s" &&
                     root.TryGetProperty("y", out var syProp) && syProp.TryGetDouble(out double sdy))
            {
                _driver.MouseScroll(sdy);
            }
        }
        catch
        {
            // Discard malformed UDP datagrams silently
        }
    }
}
