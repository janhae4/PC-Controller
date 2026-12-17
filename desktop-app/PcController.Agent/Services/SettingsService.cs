using System.Text.Json;
using Microsoft.Win32;
using PcController.WinUI.Models;

namespace PcController.Agent.Services;

public sealed class SettingsService
{
    private const string RunRegistryPath = @"Software\Microsoft\Windows\CurrentVersion\Run";
    private const string RunRegistryValueName = "PCControllerHost";

    private readonly string _dataDir;
    private readonly string _settingsPath;
    private readonly object _lock = new();
    private AppSettings _current = new();

    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        WriteIndented = true,
        PropertyNameCaseInsensitive = true
    };

    public event Action<AppSettings>? SettingsChanged;

    public string DataDirectory => _dataDir;

    public AppSettings Current
    {
        get
        {
            lock (_lock)
            {
                return new AppSettings
                {
                    OpenAtLogin = _current.OpenAtLogin,
                    MinimizeToTrayOnClose = _current.MinimizeToTrayOnClose,
                    RequirePairingApproval = _current.RequirePairingApproval,
                    TrustPairedDevices = _current.TrustPairedDevices,
                    AutoPinRotation = _current.AutoPinRotation,
                    AllowSystemKeys = _current.AllowSystemKeys,
                    AllowClipboardSync = _current.AllowClipboardSync,
                    PrivacyMode = _current.PrivacyMode,
                    AppTheme = _current.AppTheme,
                    RemoteControlPaused = _current.RemoteControlPaused
                };
            }
        }
    }

    public SettingsService(string? customDataDir = null)
    {
        _dataDir = string.IsNullOrWhiteSpace(customDataDir)
            ? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "PCController")
            : customDataDir;
        Directory.CreateDirectory(_dataDir);
        _settingsPath = Path.Combine(_dataDir, "settings.json");
        Load();
    }

    private void Load()
    {
        lock (_lock)
        {
            try
            {
                if (File.Exists(_settingsPath))
                {
                    var json = File.ReadAllText(_settingsPath);
                    var loaded = JsonSerializer.Deserialize<AppSettings>(json, JsonOptions);
                    if (loaded != null)
                    {
                        _current = loaded;
                    }
                }
                else
                {
                    SaveInternal();
                }
            }
            catch
            {
                _current = new AppSettings();
            }

            // Sync OpenAtLogin state with Windows Run registry
            try
            {
                _current.OpenAtLogin = IsStartupRegistryEnabled();
            }
            catch
            {
                // Keep loaded value if registry read fails
            }
        }
    }

    public void Update(Action<AppSettings> mutator)
    {
        AppSettings snapshot;
        bool openAtLoginChanged;
        bool newOpenAtLogin;

        lock (_lock)
        {
            var prevOpenAtLogin = _current.OpenAtLogin;
            mutator(_current);

            if (!IsValidPinRotation(_current.AutoPinRotation))
            {
                _current.AutoPinRotation = "24h";
            }

            if (_current.AppTheme is not ("System" or "Dark" or "Light"))
            {
                _current.AppTheme = "System";
            }

            openAtLoginChanged = prevOpenAtLogin != _current.OpenAtLogin;
            newOpenAtLogin = _current.OpenAtLogin;
            SaveInternal();
            snapshot = Current;
        }

        if (openAtLoginChanged)
        {
            ApplyStartupRegistry(newOpenAtLogin);
        }

        SettingsChanged?.Invoke(snapshot);
    }

    public void ReplaceAll(AppSettings incoming)
    {
        Update(s =>
        {
            s.OpenAtLogin = incoming.OpenAtLogin;
            s.MinimizeToTrayOnClose = incoming.MinimizeToTrayOnClose;
            s.RequirePairingApproval = incoming.RequirePairingApproval;
            s.TrustPairedDevices = incoming.TrustPairedDevices;
            s.AutoPinRotation = incoming.AutoPinRotation;
            s.AllowSystemKeys = incoming.AllowSystemKeys;
            s.AllowClipboardSync = incoming.AllowClipboardSync;
            s.PrivacyMode = incoming.PrivacyMode;
            s.AppTheme = incoming.AppTheme;
            s.RemoteControlPaused = incoming.RemoteControlPaused;
        });
    }

    public int? GetPinRotationMinutes()
    {
        return Current.AutoPinRotation switch
        {
            "5m" => 5,
            "1h" => 60,
            "24h" => 24 * 60,
            "7d" => 7 * 24 * 60,
            "never" => null,
            _ => 24 * 60
        };
    }

    private static bool IsValidPinRotation(string? value) =>
        value is "5m" or "1h" or "24h" or "7d" or "never";

    private void SaveInternal()
    {
        try
        {
            Directory.CreateDirectory(_dataDir);
            var json = JsonSerializer.Serialize(_current, JsonOptions);
            File.WriteAllText(_settingsPath, json);
        }
        catch
        {
            // Ignore disk write failure on shutdown
        }
    }

    private static bool IsStartupRegistryEnabled()
    {
        using var key = Registry.CurrentUser.OpenSubKey(RunRegistryPath, writable: false);
        var val = key?.GetValue(RunRegistryValueName) as string;
        return !string.IsNullOrWhiteSpace(val);
    }

    private static void ApplyStartupRegistry(bool enable)
    {
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(RunRegistryPath, writable: true)
                            ?? Registry.CurrentUser.CreateSubKey(RunRegistryPath, writable: true);
            if (key == null) return;

            if (enable)
            {
                var exePath = Environment.ProcessPath;
                if (!string.IsNullOrWhiteSpace(exePath))
                {
                    key.SetValue(RunRegistryValueName, $"\"{exePath}\" --minimized");
                }
            }
            else
            {
                key.DeleteValue(RunRegistryValueName, throwOnMissingValue: false);
            }
        }
        catch
        {
            // Ignore registry write failures in restricted environments
        }
    }
}
