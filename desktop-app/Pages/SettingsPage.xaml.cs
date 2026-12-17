using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Navigation;
using PcController.Shared;
using PcController.WinUI.Models;

namespace PcController.WinUI.Pages;

public sealed partial class SettingsPage : Page
{
    private bool _suppressEvents;

    public SettingsPage()
    {
        InitializeComponent();
    }

    protected override void OnNavigatedTo(NavigationEventArgs e)
    {
        base.OnNavigatedTo(e);
        App.Ipc.SnapshotUpdated += OnSnapshotUpdated;
        App.Ipc.SettingsChanged += OnSettingsChanged;

        LoadFromSettings(App.Ipc.CurrentSnapshot.Settings);
        LoadDiagnostics();
    }

    protected override void OnNavigatedFrom(NavigationEventArgs e)
    {
        base.OnNavigatedFrom(e);
        App.Ipc.SnapshotUpdated -= OnSnapshotUpdated;
        App.Ipc.SettingsChanged -= OnSettingsChanged;
    }

    private void OnSnapshotUpdated(AgentStateSnapshot snapshot)
    {
        DispatcherQueue.TryEnqueue(() =>
        {
            LoadFromSettings(snapshot.Settings);
            LoadDiagnostics();
        });
    }

    private void OnSettingsChanged(AppSettings updated)
    {
        DispatcherQueue.TryEnqueue(() => LoadFromSettings(updated));
    }

    private void LoadFromSettings(AppSettings s)
    {
        _suppressEvents = true;
        try
        {
            OpenAtLoginToggle.IsOn = s.OpenAtLogin;
            MinimizeToTrayToggle.IsOn = s.MinimizeToTrayOnClose;
            TrustDevicesToggle.IsOn = s.TrustPairedDevices;
            RequireApprovalToggle.IsOn = s.RequirePairingApproval;
            PrivacyModeToggle.IsOn = s.PrivacyMode;
            AllowSystemKeysToggle.IsOn = s.AllowSystemKeys;
            AllowClipboardToggle.IsOn = s.AllowClipboardSync;

            SelectComboByTag(ThemeCombo, s.AppTheme);
            SelectComboByTag(PinRotationCombo, s.AutoPinRotation);
        }
        finally
        {
            _suppressEvents = false;
        }
    }

    private void LoadDiagnostics()
    {
        var snap = App.Ipc.CurrentSnapshot;
        DiagVersionText.Text = $"PC Controller  v{snap.AppVersion}";
        DiagIpText.Text = snap.LocalIp;
        DiagMacText.Text = string.IsNullOrWhiteSpace(snap.LocalMac) ? "Unavailable" : snap.LocalMac;
        DiagFingerprintText.Text = snap.Fingerprint;
    }

    private static void SelectComboByTag(ComboBox combo, string tag)
    {
        foreach (var item in combo.Items)
        {
            if (item is ComboBoxItem cbi && string.Equals(cbi.Tag as string, tag, StringComparison.OrdinalIgnoreCase))
            {
                combo.SelectedItem = cbi;
                return;
            }
        }
    }

    private void SettingToggle_Toggled(object sender, RoutedEventArgs e)
    {
        if (_suppressEvents) return;

        bool openAtLogin = OpenAtLoginToggle.IsOn;
        bool minimizeToTray = MinimizeToTrayToggle.IsOn;
        bool trustDevices = TrustDevicesToggle.IsOn;
        bool requireApproval = RequireApprovalToggle.IsOn;
        bool privacyMode = PrivacyModeToggle.IsOn;
        bool allowSystemKeys = AllowSystemKeysToggle.IsOn;
        bool allowClipboard = AllowClipboardToggle.IsOn;

        _ = App.Ipc.UpdateSettingsAsync(s =>
        {
            s.OpenAtLogin = openAtLogin;
            s.MinimizeToTrayOnClose = minimizeToTray;
            s.TrustPairedDevices = trustDevices;
            s.RequirePairingApproval = requireApproval;
            s.PrivacyMode = privacyMode;
            s.AllowSystemKeys = allowSystemKeys;
            s.AllowClipboardSync = allowClipboard;
        });
    }

    private void ThemeCombo_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_suppressEvents) return;
        if (ThemeCombo.SelectedItem is ComboBoxItem { Tag: string theme })
        {
            _ = App.Ipc.UpdateSettingsAsync(s => s.AppTheme = theme);
        }
    }

    private void PinRotationCombo_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_suppressEvents) return;
        if (PinRotationCombo.SelectedItem is ComboBoxItem { Tag: string rotation })
        {
            _ = App.Ipc.UpdateSettingsAsync(s => s.AutoPinRotation = rotation);
        }
    }
}
