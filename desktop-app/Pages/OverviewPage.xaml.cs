using System.Collections.ObjectModel;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Navigation;
using PcController.Shared;
using PcController.WinUI.Models;
using PcController.WinUI.Services;
using Windows.ApplicationModel.DataTransfer;

namespace PcController.WinUI.Pages;

public sealed partial class OverviewPage : Page
{
    private readonly ObservableCollection<ActivityLogItem> _activities = new();
    private DispatcherTimer? _pinCountdownTimer;
    private bool _suppressToggleEvents;
    private string? _lastQrPayload;
    private long? _expiryRequestedForMs;

    public OverviewPage()
    {
        InitializeComponent();
        ActivityList.ItemsSource = _activities;
    }

    protected override void OnNavigatedTo(NavigationEventArgs e)
    {
        base.OnNavigatedTo(e);

        App.Ipc.SnapshotUpdated += OnSnapshotUpdated;
        App.Ipc.PinChanged += OnPinChanged;
        App.Ipc.TelemetryUpdated += OnTelemetryUpdated;
        App.Ipc.ActivityLogged += OnActivityLogged;
        App.Ipc.SettingsChanged += OnSettingsChanged;

        _pinCountdownTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        _pinCountdownTimer.Tick += (_, _) => UpdatePinCountdown();
        _pinCountdownTimer.Start();

        RefreshAll();
    }

    protected override void OnNavigatedFrom(NavigationEventArgs e)
    {
        base.OnNavigatedFrom(e);

        App.Ipc.SnapshotUpdated -= OnSnapshotUpdated;
        App.Ipc.PinChanged -= OnPinChanged;
        App.Ipc.TelemetryUpdated -= OnTelemetryUpdated;
        App.Ipc.ActivityLogged -= OnActivityLogged;
        App.Ipc.SettingsChanged -= OnSettingsChanged;

        _pinCountdownTimer?.Stop();
        _pinCountdownTimer = null;
    }

    private void RefreshAll()
    {
        var snap = App.Ipc.CurrentSnapshot;

        PinDisplayText.Text = snap.Pin;
        SasCodeText.Text = snap.SasCode;
        SasEmojisText.Text = snap.SasEmojis;
        EndpointUrlText.Text = snap.EndpointUrl;

        SyncSettingsToToggles(snap.Settings);
        UpdatePinCountdown();
        _ = UpdateQrCodeAsync(snap.QrPayload);

        ApplyTelemetry(snap.LatestTelemetry);

        _activities.Clear();
        foreach (var item in App.Ipc.GetRecentActivitySnapshot(8))
        {
            _activities.Add(item);
        }
        EmptyActivityText.Visibility = _activities.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
    }

    private async Task UpdateQrCodeAsync(string? payloadOverride = null)
    {
        try
        {
            var payload = payloadOverride ?? App.Ipc.CurrentSnapshot.QrPayload;
            if (string.IsNullOrWhiteSpace(payload) || payload == _lastQrPayload) return;

            _lastQrPayload = payload;
            var bmp = await QrCodeHelper.GenerateBitmapImageAsync(payload, pixelsPerModule: 8);
            QrCodeImage.Source = bmp;
        }
        catch { }
    }

    private void UpdatePinCountdown()
    {
        var expiresAt = App.Ipc.CurrentSnapshot.PinExpiresAtMs;
        if (expiresAt == null)
        {
            PinExpiryText.Text = "Never expires";
            return;
        }

        long remainingMs = expiresAt.Value - DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        if (remainingMs <= 0)
        {
            PinExpiryText.Text = "Rotating...";
            if (_expiryRequestedForMs != expiresAt.Value)
            {
                _expiryRequestedForMs = expiresAt.Value;
                _ = App.Ipc.RegeneratePinAsync();
            }
            return;
        }

        var ts = TimeSpan.FromMilliseconds(remainingMs);
        if (ts.TotalDays >= 1)
            PinExpiryText.Text = $"Rotates in {(int)ts.TotalDays}d {ts.Hours}h";
        else if (ts.TotalHours >= 1)
            PinExpiryText.Text = $"Rotates in {(int)ts.TotalHours}h {ts.Minutes}m";
        else
            PinExpiryText.Text = $"Rotates in {ts.Minutes:D2}:{ts.Seconds:D2}";
    }

    private void SyncSettingsToToggles(AppSettings settings)
    {
        _suppressToggleEvents = true;
        try
        {
            PauseRemoteToggle.IsOn = settings.RemoteControlPaused;
            PrivacyModeToggle.IsOn = settings.PrivacyMode;
            PauseSubtitleText.Text = settings.RemoteControlPaused
                ? "Remote input is PAUSED — phones cannot send commands"
                : "Temporarily block all remote input & commands without disconnecting";
        }
        finally
        {
            _suppressToggleEvents = false;
        }
    }

    private void OnSnapshotUpdated(AgentStateSnapshot snapshot)
    {
        DispatcherQueue.TryEnqueue(RefreshAll);
    }

    private void OnPinChanged(PinChangedPayload payload)
    {
        DispatcherQueue.TryEnqueue(() =>
        {
            PinDisplayText.Text = payload.Pin;
            UpdatePinCountdown();
            _ = UpdateQrCodeAsync(string.IsNullOrWhiteSpace(payload.QrPayload)
                ? App.Ipc.CurrentSnapshot.QrPayload
                : payload.QrPayload);
        });
    }

    private void OnSettingsChanged(AppSettings updated)
    {
        DispatcherQueue.TryEnqueue(() =>
        {
            SyncSettingsToToggles(updated);
            UpdatePinCountdown();
        });
    }

    private void OnTelemetryUpdated(SystemStats stats)
    {
        DispatcherQueue.TryEnqueue(() => ApplyTelemetry(stats));
    }

    private void ApplyTelemetry(SystemStats stats)
    {
        CpuValueText.Text = $"{stats.Cpu}%";
        CpuProgressBar.Value = stats.Cpu;

        RamValueText.Text = $"{stats.Ram}%";
        RamProgressBar.Value = stats.Ram;

        VolumeValueText.Text = stats.IsMuted ? "Muted" : $"{stats.Volume}%";
        VolumeProgressBar.Value = stats.IsMuted ? 0 : stats.Volume;
        VolumeIcon.Glyph = stats.IsMuted ? "\uE74F" : "\uE767";

        ActiveWindowText.Text = string.IsNullOrWhiteSpace(stats.ActiveApp) ? "Desktop" : stats.ActiveApp;

        if (stats.MediaInfo != null && !string.IsNullOrWhiteSpace(stats.MediaInfo.Title))
        {
            var artistPart = string.IsNullOrWhiteSpace(stats.MediaInfo.Artist) ? "" : $" — {stats.MediaInfo.Artist}";
            TelemetryMediaBadge.Text = $"♫ {stats.MediaInfo.Title}{artistPart}";
        }
        else
        {
            TelemetryMediaBadge.Text = string.Empty;
        }
    }

    private void OnActivityLogged(ActivityLogItem item)
    {
        DispatcherQueue.TryEnqueue(() =>
        {
            _activities.Insert(0, item);
            while (_activities.Count > 8)
            {
                _activities.RemoveAt(_activities.Count - 1);
            }
            EmptyActivityText.Visibility = Visibility.Collapsed;
        });
    }

    private async void CopyPinButton_Click(object sender, RoutedEventArgs e)
    {
        CopyToClipboard(App.Ipc.CurrentSnapshot.Pin);
        CopyPinLabel.Text = "Copied";
        CopyPinIcon.Glyph = "\uE73E";
        await Task.Delay(1500);
        CopyPinLabel.Text = "Copy PIN";
        CopyPinIcon.Glyph = "\uE8C8";
    }

    private void RegeneratePinButton_Click(object sender, RoutedEventArgs e)
    {
        _ = App.Ipc.RegeneratePinAsync();
    }

    private async void CopyEndpointButton_Click(object sender, RoutedEventArgs e)
    {
        CopyToClipboard(App.Ipc.CurrentSnapshot.EndpointUrl);
        CopyEndpointLabel.Text = "Copied";
        CopyEndpointIcon.Glyph = "\uE73E";
        await Task.Delay(1500);
        CopyEndpointLabel.Text = "Copy";
        CopyEndpointIcon.Glyph = "\uE8C8";
    }

    private void PauseRemoteToggle_Toggled(object sender, RoutedEventArgs e)
    {
        if (_suppressToggleEvents) return;
        bool paused = PauseRemoteToggle.IsOn;
        _ = App.Ipc.UpdateSettingsAsync(s => s.RemoteControlPaused = paused);
    }

    private void PrivacyModeToggle_Toggled(object sender, RoutedEventArgs e)
    {
        if (_suppressToggleEvents) return;
        bool privacy = PrivacyModeToggle.IsOn;
        _ = App.Ipc.UpdateSettingsAsync(s => s.PrivacyMode = privacy);
    }

    private static void CopyToClipboard(string text)
    {
        try
        {
            var dp = new DataPackage();
            dp.SetText(text);
            Clipboard.SetContent(dp);
        }
        catch { }
    }
}
