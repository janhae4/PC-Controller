using PcController.Agent.Drivers;
using PcController.WinUI.Models;

namespace PcController.Agent.Services;

public sealed class PowerSchedulerService : IDisposable
{
    private readonly WindowsDriver _driver;
    private readonly object _lock = new();
    private Timer? _timer;

    private bool _isActive;
    private string _mode = string.Empty;
    private int _durationSeconds;
    private int _remainingSeconds;
    private long _targetTime;

    public PowerSchedulerService(WindowsDriver driver)
    {
        _driver = driver;
    }

    public ScheduledPowerState SchedulePower(string mode, int durationSeconds)
    {
        lock (_lock)
        {
            CancelInternal();

            int safeDuration = Math.Max(1, durationSeconds);
            _isActive = true;
            _mode = string.IsNullOrWhiteSpace(mode) ? "sleep" : mode.ToLowerInvariant();
            _durationSeconds = safeDuration;
            _remainingSeconds = safeDuration;
            _targetTime = DateTimeOffset.UtcNow.ToUnixTimeSeconds() + safeDuration;

            _timer = new Timer(OnTick, null, 1000, 1000);
            return GetStateInternal();
        }
    }

    public void CancelScheduledPower()
    {
        lock (_lock)
        {
            CancelInternal();
        }
    }

    public ScheduledPowerState GetScheduledState()
    {
        lock (_lock)
        {
            return GetStateInternal();
        }
    }

    private ScheduledPowerState GetStateInternal() => new()
    {
        IsActive = _isActive,
        Mode = _mode,
        RemainingSeconds = _remainingSeconds,
        TotalSeconds = _durationSeconds,
        TargetTime = _targetTime
    };

    private void CancelInternal()
    {
        _timer?.Dispose();
        _timer = null;
        _isActive = false;
        _mode = string.Empty;
        _durationSeconds = 0;
        _remainingSeconds = 0;
        _targetTime = 0;
    }

    private void OnTick(object? state)
    {
        string? modeToExecute = null;
        lock (_lock)
        {
            if (!_isActive) return;
            _remainingSeconds--;
            if (_remainingSeconds <= 0)
            {
                modeToExecute = _mode;
                CancelInternal();
            }
        }

        if (modeToExecute != null)
        {
            switch (modeToExecute)
            {
                case "lock":
                    _driver.LockWorkStationNative();
                    break;
                case "sleep":
                    _driver.Sleep();
                    break;
                case "shutdown":
                    _driver.Shutdown(0, force: true);
                    break;
                default:
                    _driver.LockWorkStationNative();
                    break;
            }
        }
    }

    public void Dispose()
    {
        CancelScheduledPower();
    }
}
