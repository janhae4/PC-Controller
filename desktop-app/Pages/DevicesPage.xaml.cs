using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Navigation;
using PcController.Shared;
using PcController.WinUI.Services;

namespace PcController.WinUI.Pages;

public sealed partial class DevicesPage : Page
{
    public sealed class LiveClientRow
    {
        public required string Id { get; init; }
        public required string ClientName { get; init; }
        public required string StatusText { get; init; }
        public required string Subtitle { get; init; }
    }

    public sealed class PairedDeviceRow
    {
        public required string Token { get; init; }
        public required string DeviceName { get; init; }
        public required string Subtitle { get; init; }
        public required Visibility OnlineBadgeVisibility { get; init; }
    }

    private DispatcherTimer? _refreshTimer;

    public DevicesPage()
    {
        InitializeComponent();
    }

    protected override void OnNavigatedTo(NavigationEventArgs e)
    {
        base.OnNavigatedTo(e);
        App.Ipc.SnapshotUpdated += OnStateChanged;
        App.Ipc.ClientsChanged += OnStateChanged;

        _refreshTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(5) };
        _refreshTimer.Tick += (_, _) => RefreshLists();
        _refreshTimer.Start();

        RefreshLists();
    }

    protected override void OnNavigatedFrom(NavigationEventArgs e)
    {
        base.OnNavigatedFrom(e);
        App.Ipc.SnapshotUpdated -= OnStateChanged;
        App.Ipc.ClientsChanged -= OnStateChanged;

        _refreshTimer?.Stop();
        _refreshTimer = null;
    }

    private void OnStateChanged(AgentStateSnapshot snapshot)
    {
        DispatcherQueue.TryEnqueue(RefreshLists);
    }

    private void RefreshLists()
    {
        var snap = App.Ipc.CurrentSnapshot;
        var live = snap.LiveClients ?? [];
        var liveTokens = live.Where(c => !string.IsNullOrEmpty(c.Token)).Select(c => c.Token!).ToHashSet();

        var liveRows = live.Select(c => new LiveClientRow
        {
            Id = c.Id,
            ClientName = c.ClientName,
            StatusText = c.Authenticated ? "Authenticated" : "Handshaking",
            Subtitle = $"{AgentIpcClient.CleanIp(c.Ip)}  •  {c.Os}  •  Connected {FormatDuration(c.ConnectedAt)}"
        }).ToList();

        LiveClientsList.ItemsSource = liveRows;
        ActiveCountBadge.Text = liveRows.Count.ToString();
        EmptyActiveCard.Visibility = liveRows.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
        DisconnectAllLiveButton.Visibility = liveRows.Count > 0 ? Visibility.Visible : Visibility.Collapsed;

        var paired = snap.PairedDevices ?? [];
        var pairedRows = paired.Select(d => new PairedDeviceRow
        {
            Token = d.Token,
            DeviceName = d.DeviceName,
            Subtitle = $"{AgentIpcClient.CleanIp(d.Ip)}  •  Last seen {FormatTimeAgo(d.LastConnectedAt)}",
            OnlineBadgeVisibility = liveTokens.Contains(d.Token) ? Visibility.Visible : Visibility.Collapsed
        }).ToList();

        PairedDevicesList.ItemsSource = pairedRows;
        PairedCountBadge.Text = pairedRows.Count.ToString();
        EmptyPairedCard.Visibility = pairedRows.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
        RevokeAllButton.Visibility = pairedRows.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
    }

    private async void KickClientButton_Click(object sender, RoutedEventArgs e)
    {
        if (sender is Button { Tag: string id })
        {
            await App.Ipc.DisconnectClientAsync(id);
        }
    }

    private async void DisconnectAllLiveButton_Click(object sender, RoutedEventArgs e)
    {
        await App.Ipc.DisconnectAllLiveAsync();
    }

    private async void RevokeDeviceButton_Click(object sender, RoutedEventArgs e)
    {
        if (sender is Button { Tag: string token })
        {
            await App.Ipc.RevokeDeviceAsync(token);
        }
    }

    private async void RevokeAllButton_Click(object sender, RoutedEventArgs e)
    {
        var dialog = new ContentDialog
        {
            Title = "Revoke all remembered devices?",
            Content = "Every paired phone will be disconnected immediately and must re-pair with a fresh QR code or PIN to reconnect.",
            PrimaryButtonText = "Revoke All",
            CloseButtonText = "Cancel",
            DefaultButton = ContentDialogButton.Close,
            XamlRoot = XamlRoot
        };

        var result = await dialog.ShowAsync();
        if (result == ContentDialogResult.Primary)
        {
            await App.Ipc.RevokeAllDevicesAsync();
        }
    }

    private static string FormatDuration(long startMs)
    {
        var diffSec = Math.Max(0, (DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() - startMs) / 1000);
        if (diffSec < 60) return $"{diffSec}s";
        var mins = diffSec / 60;
        if (mins < 60) return $"{mins}m";
        var hours = mins / 60;
        return $"{hours}h {mins % 60}m";
    }

    private static string FormatTimeAgo(long timestampMs)
    {
        if (timestampMs <= 0) return "Never";
        var diffSec = Math.Max(0, (DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() - timestampMs) / 1000);
        if (diffSec < 15) return "Just now";
        if (diffSec < 60) return $"{diffSec}s ago";
        var mins = diffSec / 60;
        if (mins < 60) return $"{mins}m ago";
        var hours = mins / 60;
        if (hours < 24) return $"{hours}h ago";
        return $"{hours / 24}d ago";
    }
}
