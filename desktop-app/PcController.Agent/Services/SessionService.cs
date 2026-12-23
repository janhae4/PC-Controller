using System.Collections.Concurrent;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using PcController.WinUI.Models;

namespace PcController.Agent.Services;

public sealed class SessionService
{
    private const long TokenMaxLifetimeMs = 30L * 24 * 60 * 60 * 1000; // 30 days
    private const long TokenIdleTimeoutMs = 14L * 24 * 60 * 60 * 1000; // 14 days

    private sealed class FailedAttemptRecord
    {
        public int Count { get; set; }
        public long LockedUntilMs { get; set; }
        public long LastAttemptMs { get; set; }
    }

    private readonly SettingsService _settings;
    private readonly string _storagePath;
    private readonly object _pinLock = new();
    private readonly object _devicesLock = new();

    private string _pin = "1234";
    private long? _pinExpiresAtMs;
    private Spake2PlusService.SpakeVerifier? _spakeVerifier;

    private long _lastHeartbeatMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
    private volatile bool _isArmed;
    private volatile int _armTimeoutSec = 10;

    private readonly Dictionary<string, PairedDevice> _pairedDevices = new();
    private readonly ConcurrentDictionary<string, FailedAttemptRecord> _failedAttempts = new();

    public event Action<string, long?>? PinChanged;
    public event Action? PairedDevicesChanged;

    public SessionService(SettingsService settings)
    {
        _settings = settings;
        _storagePath = Path.Combine(settings.DataDirectory, "paired_devices.dat");
        LoadPairedDevices();
        RegeneratePin();

        _settings.SettingsChanged += OnSettingsChanged;
    }

    private void OnSettingsChanged(AppSettings updated)
    {
        lock (_pinLock)
        {
            var minutes = _settings.GetPinRotationMinutes();
            if (minutes == null)
            {
                _pinExpiresAtMs = null;
            }
            else
            {
                var now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                var target = now + minutes.Value * 60L * 1000L;
                if (_pinExpiresAtMs == null || _pinExpiresAtMs.Value > target)
                {
                    _pinExpiresAtMs = target;
                }
            }
        }
        PinChanged?.Invoke(_pin, _pinExpiresAtMs);
    }

    public string GetPin()
    {
        lock (_pinLock)
        {
            if (IsPinExpiredInternal())
            {
                RegeneratePinInternal();
            }
            return _pin;
        }
    }

    public long? GetPinExpiresAtMs()
    {
        lock (_pinLock)
        {
            return _pinExpiresAtMs;
        }
    }

    public bool IsPinExpired()
    {
        lock (_pinLock)
        {
            return IsPinExpiredInternal();
        }
    }

    private bool IsPinExpiredInternal()
    {
        if (_pinExpiresAtMs == null) return false;
        return DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() > _pinExpiresAtMs.Value;
    }

    public string RegeneratePin()
    {
        string newPin;
        long? expiresAt;
        lock (_pinLock)
        {
            newPin = RegeneratePinInternal();
            expiresAt = _pinExpiresAtMs;
        }
        PinChanged?.Invoke(newPin, expiresAt);
        return newPin;
    }

    private string RegeneratePinInternal()
    {
        int randomNum = RandomNumberGenerator.GetInt32(1000, 10000);
        _pin = randomNum.ToString("D4");
        var minutes = _settings.GetPinRotationMinutes();
        _pinExpiresAtMs = minutes.HasValue
            ? DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() + minutes.Value * 60L * 1000L
            : null;
        _spakeVerifier = Spake2PlusService.ComputeSpakeVerifier(_pin);
        return _pin;
    }

    public string GetSpakeSalt()
    {
        lock (_pinLock)
        {
            if (IsPinExpiredInternal() || _spakeVerifier == null)
            {
                RegeneratePinInternal();
            }
            return _spakeVerifier!.SaltHex;
        }
    }

    public Spake2PlusService.Spake2PlusServerSession? CreateSpakeSession()
    {
        lock (_pinLock)
        {
            if (IsPinExpiredInternal() || _spakeVerifier == null)
            {
                return null;
            }
            return new Spake2PlusService.Spake2PlusServerSession(_spakeVerifier);
        }
    }

    public (bool LockedOut, int WaitSeconds) CheckIpLockout(string ip)
    {
        var cleanIp = CleanIp(ip);
        if (_failedAttempts.TryGetValue(cleanIp, out var rec))
        {
            var now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
            if (now < rec.LockedUntilMs)
            {
                var waitSec = (int)Math.Ceiling((rec.LockedUntilMs - now) / 1000.0);
                return (true, Math.Max(1, waitSec));
            }
        }
        return (false, 0);
    }

    public void RecordFailedAttempt(string ip)
    {
        var cleanIp = CleanIp(ip);
        var now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        var rec = _failedAttempts.GetOrAdd(cleanIp, _ => new FailedAttemptRecord());
        lock (rec)
        {
            rec.Count++;
            rec.LastAttemptMs = now;
            if (rec.Count >= 5)
            {
                rec.LockedUntilMs = now + 10L * 60 * 1000;
            }
        }
    }

    public void ClearFailedAttempts(string ip)
    {
        _failedAttempts.TryRemove(CleanIp(ip), out _);
    }

    public async Task<(bool Success, string? Token, string? Error)> VerifyPinAsync(
        string? pin,
        string deviceName = "Mobile Device",
        string ip = "unknown",
        string? deviceId = null)
    {
        var (lockedOut, waitSec) = CheckIpLockout(ip);
        if (lockedOut)
        {
            return (false, null, $"ERR_AUTH_RATE_LIMITED: Too many failed PIN attempts. Locked out for {waitSec} seconds.");
        }

        bool isMatch = false;
        lock (_pinLock)
        {
            if (IsPinExpiredInternal())
            {
                return (false, null, "ERR_AUTH_TOKEN_EXPIRED: PIN has expired. Please regenerate PIN.");
            }

            if (!string.IsNullOrEmpty(pin) && pin.Length == _pin.Length)
            {
                var a = Encoding.UTF8.GetBytes(pin);
                var b = Encoding.UTF8.GetBytes(_pin);
                isMatch = CryptographicOperations.FixedTimeEquals(a, b);
            }
        }

        if (!isMatch)
        {
            RecordFailedAttempt(ip);
            await Task.Delay(500);
            return (false, null, "ERR_AUTH_INVALID_PIN: Invalid PIN provided.");
        }

        ClearFailedAttempts(ip);
        var token = RegisterPairedDevice(deviceName, ip, deviceId);
        if (_settings.GetPinRotationMinutes() != null)
        {
            RegeneratePin();
        }
        return (true, token, null);
    }

    public string RegisterPairedDevice(string deviceName, string ip, string? deviceId = null)
    {
        var cleanIp = CleanIp(ip);
        var token = Guid.NewGuid().ToString();
        var now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();

        lock (_devicesLock)
        {
            var toRemove = new List<string>();
            foreach (var kv in _pairedDevices)
            {
                var existing = kv.Value;
                var existingIp = CleanIp(existing.Ip);
                bool matchDeviceId = !string.IsNullOrEmpty(deviceId) && !string.IsNullOrEmpty(existing.DeviceId) && deviceId == existing.DeviceId;
                bool matchIp = cleanIp != "unknown" && cleanIp == existingIp;
                bool matchName = !string.IsNullOrEmpty(deviceName) &&
                                 string.Equals(deviceName, existing.DeviceName, StringComparison.OrdinalIgnoreCase);

                if (matchDeviceId || matchIp || matchName)
                {
                    toRemove.Add(kv.Key);
                }
            }
            foreach (var k in toRemove) _pairedDevices.Remove(k);

            _pairedDevices[token] = new PairedDevice
            {
                Token = token,
                DeviceName = string.IsNullOrWhiteSpace(deviceName) ? "Mobile Device" : deviceName,
                Ip = string.IsNullOrWhiteSpace(ip) ? "unknown" : ip,
                DeviceId = deviceId,
                PairedAt = now,
                LastConnectedAt = now
            };
            SavePairedDevicesInternal();
        }

        UpdateHeartbeat();
        PairedDevicesChanged?.Invoke();
        return token;
    }

    public bool ValidateToken(string? token, bool updateLastSeen = true)
    {
        if (string.IsNullOrWhiteSpace(token)) return false;
        if (!_settings.Current.TrustPairedDevices) return false;

        bool changed = false;
        bool valid = false;

        lock (_devicesLock)
        {
            if (_pairedDevices.TryGetValue(token, out var dev))
            {
                var now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                bool lifetimeExpired = dev.PairedAt > 0 && now > dev.PairedAt + TokenMaxLifetimeMs;
                bool idleExpired = dev.LastConnectedAt > 0 && now > dev.LastConnectedAt + TokenIdleTimeoutMs;

                if (lifetimeExpired || idleExpired)
                {
                    _pairedDevices.Remove(token);
                    SavePairedDevicesInternal();
                    changed = true;
                }
                else
                {
                    valid = true;
                    if (updateLastSeen && now - dev.LastConnectedAt > 30_000)
                    {
                        dev.LastConnectedAt = now;
                        SavePairedDevicesInternal();
                    }
                }
            }
        }

        if (changed) PairedDevicesChanged?.Invoke();
        return valid;
    }

    public List<PairedDevice> GetPairedDevices()
    {
        lock (_devicesLock)
        {
            return _pairedDevices.Values
                .OrderByDescending(d => d.LastConnectedAt)
                .ToList();
        }
    }

    public int GetPairedDeviceCount()
    {
        lock (_devicesLock) return _pairedDevices.Count;
    }

    public PairedDevice? GetPairedDeviceByToken(string token)
    {
        lock (_devicesLock)
        {
            return _pairedDevices.TryGetValue(token, out var dev) ? dev : null;
        }
    }

    public bool RevokePairedDevice(string token)
    {
        bool removed;
        lock (_devicesLock)
        {
            removed = _pairedDevices.Remove(token);
            if (removed) SavePairedDevicesInternal();
        }
        if (removed) PairedDevicesChanged?.Invoke();
        return removed;
    }

    public void RevokeAllPairedDevices()
    {
        lock (_devicesLock)
        {
            _pairedDevices.Clear();
            SavePairedDevicesInternal();
        }
        PairedDevicesChanged?.Invoke();
    }

    public void UpdateHeartbeat() =>
        Interlocked.Exchange(ref _lastHeartbeatMs, DateTimeOffset.UtcNow.ToUnixTimeMilliseconds());

    public long GetLastHeartbeatMs() => Interlocked.Read(ref _lastHeartbeatMs);

    public bool IsArmed => _isArmed;
    public int ArmTimeoutSec => _armTimeoutSec > 0 ? _armTimeoutSec : 10;
    public string? ArmedClientIp { get; private set; }

    public void SetArmed(bool armed, int timeoutSec = 10, string? clientIp = null)
    {
        if (timeoutSec > 0) _armTimeoutSec = timeoutSec;
        if (armed)
        {
            ArmedClientIp = string.IsNullOrWhiteSpace(clientIp) ? ArmedClientIp : clientIp;
            UpdateHeartbeat();
        }
        else
        {
            ArmedClientIp = null;
        }
        _isArmed = armed;
    }

    public void ResetArmed()
    {
        _isArmed = false;
        ArmedClientIp = null;
    }

    private void LoadPairedDevices()
    {
        lock (_devicesLock)
        {
            try
            {
                if (!File.Exists(_storagePath)) return;
                var raw = File.ReadAllBytes(_storagePath);
                byte[] decrypted;
                try
                {
                    decrypted = ProtectedData.Unprotect(raw, null, DataProtectionScope.CurrentUser);
                }
                catch
                {
                    decrypted = raw;
                }

                var json = Encoding.UTF8.GetString(decrypted);
                var list = JsonSerializer.Deserialize<List<PairedDevice>>(json);
                if (list == null) return;

                var now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                _pairedDevices.Clear();
                foreach (var item in list)
                {
                    if (string.IsNullOrEmpty(item.Token)) continue;
                    bool lifetimeExpired = item.PairedAt > 0 && now > item.PairedAt + TokenMaxLifetimeMs;
                    bool idleExpired = item.LastConnectedAt > 0 && now > item.LastConnectedAt + TokenIdleTimeoutMs;
                    if (!lifetimeExpired && !idleExpired)
                    {
                        _pairedDevices[item.Token] = item;
                    }
                }
            }
            catch
            {
                _pairedDevices.Clear();
            }
        }
    }

    private void SavePairedDevicesInternal()
    {
        try
        {
            var json = JsonSerializer.Serialize(_pairedDevices.Values.ToList());
            var plain = Encoding.UTF8.GetBytes(json);
            var protectedBytes = ProtectedData.Protect(plain, null, DataProtectionScope.CurrentUser);
            File.WriteAllBytes(_storagePath, protectedBytes);
        }
        catch
        {
            // Ignore write errors
        }
    }

    public static string CleanIp(string? ip)
    {
        if (string.IsNullOrWhiteSpace(ip)) return "unknown";
        var cleaned = ip.Trim();
        if (cleaned.StartsWith("::ffff:", StringComparison.OrdinalIgnoreCase))
            cleaned = cleaned[7..];
        return cleaned;
    }
}
