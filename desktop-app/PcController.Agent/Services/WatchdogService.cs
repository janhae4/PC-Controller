using PcController.Agent.Drivers;

namespace PcController.Agent.Services;

public sealed class WatchdogService : IDisposable
{
    private readonly WindowsDriver _driver;
    private readonly SessionService _session;
    private Timer? _timer;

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

        int timeoutSec = _session.ArmTimeoutSec;
        long lastHb = _session.GetLastHeartbeatMs();
        double elapsedSec = (DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() - lastHb) / 1000.0;

        if (elapsedSec > timeoutSec)
        {
            _driver.LockWorkStationNative();
            _session.ResetArmed();
        }
    }

    public void Dispose()
    {
        Stop();
    }
}
