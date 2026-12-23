using System.Net.NetworkInformation;
using PcController.Agent.Drivers;

namespace PcController.Agent.Services;

public sealed class WatchdogService : IDisposable
{
    private readonly WindowsDriver _driver;
    private readonly SessionService _session;
    private Timer? _timer;
    private int _checking;

    public WatchdogService(WindowsDriver driver, SessionService session)
    {
        _driver = driver;
        _session = session;
    }

    public void Start()
    {
        _timer ??= new Timer(_ => Check(), null, 1000, 1000);
    }

    public void Stop()
    {
        _timer?.Dispose();
        _timer = null;
    }

    public void Check()
    {
        if (!_session.IsArmed) return;
        if (Interlocked.Exchange(ref _checking, 1) == 1) return;

        try
        {
            int timeoutSec = _session.ArmTimeoutSec;
            long lastHb = _session.GetLastHeartbeatMs();
            double elapsedSec = (DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() - lastHb) / 1000.0;

            if (elapsedSec <= timeoutSec) return;

            // Verify phone actually left Wi-Fi before sleeping (Android suspends Dart timers
            // when the screen is off or app is backgrounded while still on the same LAN).
            string? clientIp = _session.ArmedClientIp;
            if (!string.IsNullOrWhiteSpace(clientIp) && IsHostReachableOnLan(clientIp))
            {
                _session.UpdateHeartbeat();
                return;
            }

            if (!_session.IsArmed) return;
            _session.ResetArmed();
            _driver.Sleep();
        }
        finally
        {
            Interlocked.Exchange(ref _checking, 0);
        }
    }

    private static bool IsHostReachableOnLan(string ip)
    {
        try
        {
            using var ping = new Ping();
            for (int attempt = 0; attempt < 3; attempt++)
            {
                var reply = ping.Send(ip, 1000);
                if (reply.Status == IPStatus.Success)
                {
                    return true;
                }
            }
        }
        catch
        {
            // Treat ping exceptions as unreachable
        }
        return false;
    }

    public void Dispose()
    {
        Stop();
    }
}
