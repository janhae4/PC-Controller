using System.Runtime.InteropServices;
using Microsoft.UI;
using Microsoft.UI.Composition.SystemBackdrops;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Animation;
using Microsoft.UI.Xaml.Media.Imaging;
using PcController.Shared;
using PcController.WinUI.Models;
using PcController.WinUI.Pages;
using Windows.Graphics;
using Windows.UI;
using WinRT.Interop;

namespace PcController.WinUI;

public sealed partial class MainWindow : Window
{
    [DllImport("user32.dll")]
    private static extern bool SetForegroundWindow(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

    private const int SW_RESTORE = 9;

    private readonly IntPtr _hwnd;
    private readonly AppWindow _appWindow;
    private readonly TaskCompletionSource<bool> _rootLoadedTcs = new(TaskCreationOptions.RunContinuationsAsynchronously);

    private bool _isExplicitQuit;
    private bool _isApprovalDialogOpen;
    private string? _lastHandledPairingId;

    public MainWindow()
    {
        InitializeComponent();

        // Enable Windows 11 Mica Alt backdrop underneath translucent Studio Deck layers
        try
        {
            SystemBackdrop = new MicaBackdrop { Kind = MicaKind.BaseAlt };
        }
        catch { }
        ExtendsContentIntoTitleBar = true;
        SetTitleBar(AppTitleBar);

        _hwnd = WindowNative.GetWindowHandle(this);
        var windowId = Win32Interop.GetWindowIdFromWindow(_hwnd);
        _appWindow = AppWindow.GetFromWindowId(windowId);
        _appWindow.TitleBar.PreferredHeightOption = TitleBarHeightOption.Tall;

        ConfigureWindowIcon();
        ConfigureWindowSizing();
        _appWindow.Closing += AppWindow_Closing;

        RootGrid.Loaded += (_, _) => _rootLoadedTcs.TrySetResult(true);

        // Subscribe to IPC daemon events
        App.Ipc.SnapshotUpdated += OnSnapshotUpdated;
        App.Ipc.SettingsChanged += OnSettingsChanged;
        App.Ipc.ClientsChanged += OnClientsChanged;
        App.Ipc.PinChanged += OnPinChanged;
        App.Ipc.PairingRequestReceived += OnPairingRequestReceived;
        App.Ipc.ActivateWindowRequested += OnActivateWindowRequested;
        App.Ipc.AgentShuttingDown += OnAgentShuttingDown;

        // Apply initial state from Agent snapshot
        var snap = App.Ipc.CurrentSnapshot;
        VersionBadgeText.Text = $"v{snap.AppVersion}";
        ApplyTheme(snap.Settings.AppTheme);
        UpdateStatusBar();

        // Navigate to Overview page by default
        NavigateToPage("overview", suppressTransition: true);

        // If the Agent launched the UI specifically to approve a pending pairing request, show it now
        if (snap.PendingPairingRequest != null)
        {
            _ = HandlePairingRequestAsync(snap.PendingPairingRequest);
        }
    }

    private void ConfigureWindowIcon()
    {
        try
        {
            var icoPath = Path.Combine(AppContext.BaseDirectory, "Assets", "icon.ico");
            if (File.Exists(icoPath))
            {
                _appWindow.SetIcon(icoPath);
            }

            var pngPath = Path.Combine(AppContext.BaseDirectory, "Assets", "icon.png");
            if (File.Exists(pngPath))
            {
                TitleBarAppIcon.Source = new BitmapImage(new Uri(pngPath));
            }
        }
        catch { }
    }

    private void ConfigureWindowSizing()
    {
        // Default 1060x710 for persistent Origin Atomic sidebar + 2-column Bento layout
        _appWindow.Resize(new SizeInt32(1060, 710));
        _appWindow.Changed += (_, args) =>
        {
            if (args.DidSizeChange)
            {
                var size = _appWindow.Size;
                if (size.Width < 860 || size.Height < 560)
                {
                    _appWindow.Resize(new SizeInt32(Math.Max(860, size.Width), Math.Max(560, size.Height)));
                }
            }
        };

        // Center window on primary display
        var displayArea = DisplayArea.GetFromWindowId(_appWindow.Id, DisplayAreaFallback.Primary);
        if (displayArea != null)
        {
            var workArea = displayArea.WorkArea;
            int x = workArea.X + Math.Max(0, (workArea.Width - 1060) / 2);
            int y = workArea.Y + Math.Max(0, (workArea.Height - 710) / 2);
            _appWindow.Move(new PointInt32(x, y));
        }
    }

    public void RestoreAndActivate()
    {
        _appWindow.Show();
        ShowWindow(_hwnd, SW_RESTORE);
        Activate();
        SetForegroundWindow(_hwnd);
    }

    private async void AppWindow_Closing(AppWindow sender, AppWindowClosingEventArgs args)
    {
        if (_isExplicitQuit)
        {
            return;
        }

        args.Cancel = true;
        _isExplicitQuit = true;
        UnsubscribeIpc();

        if (App.Ipc.CurrentSnapshot.Settings.MinimizeToTrayOnClose)
        {
            // Level 3 On-Demand UI: Exit WinUI 3 COMPLETELY (0 MB RAM) while PcController.Agent.exe stays in System Tray
            App.Ipc.Dispose();
            App.ReleaseSingleInstanceLock();
            Close();
            Application.Current.Exit();
            Environment.Exit(0);
            return;
        }

        // MinimizeToTrayOnClose == false: shut down both the Agent daemon and this UI process
        await App.Ipc.QuitAgentAsync();
        App.Ipc.Dispose();
        App.ReleaseSingleInstanceLock();
        Close();
        Application.Current.Exit();
        Environment.Exit(0);
    }

    private void UnsubscribeIpc()
    {
        App.Ipc.SnapshotUpdated -= OnSnapshotUpdated;
        App.Ipc.SettingsChanged -= OnSettingsChanged;
        App.Ipc.ClientsChanged -= OnClientsChanged;
        App.Ipc.PinChanged -= OnPinChanged;
        App.Ipc.PairingRequestReceived -= OnPairingRequestReceived;
        App.Ipc.ActivateWindowRequested -= OnActivateWindowRequested;
        App.Ipc.AgentShuttingDown -= OnAgentShuttingDown;
    }

    private string _activePageTag = "overview";

    private void NavOverviewButton_Click(object sender, RoutedEventArgs e) => NavigateToPage("overview");
    private void NavDevicesButton_Click(object sender, RoutedEventArgs e) => NavigateToPage("devices");
    private void NavSettingsButton_Click(object sender, RoutedEventArgs e) => NavigateToPage("settings");

    private void NavigateToPage(string tag, bool suppressTransition = false)
    {
        _activePageTag = tag;
        UpdateSidebarSelection();

        Type? pageType = tag switch
        {
            "overview" => typeof(OverviewPage),
            "devices" => typeof(DevicesPage),
            "settings" => typeof(SettingsPage),
            _ => null
        };

        if (pageType != null && ContentFrame.CurrentSourcePageType != pageType)
        {
            NavigationTransitionInfo transition = suppressTransition
                ? new SuppressNavigationTransitionInfo()
                : new EntranceNavigationTransitionInfo();
            ContentFrame.Navigate(pageType, null, transition);
        }
    }

    private void UpdateSidebarSelection()
    {
        if (NavOverviewButton == null || NavDevicesButton == null || NavSettingsButton == null)
        {
            return;
        }

        bool isDark = RootGrid.RequestedTheme == ElementTheme.Dark ||
                      (RootGrid.RequestedTheme == ElementTheme.Default && RootGrid.ActualTheme == ElementTheme.Dark);

        // Studio Deck: clean neutral surface key with crisp hairline + Studio Ember icon
        var activeBg = new SolidColorBrush(isDark
            ? Color.FromArgb(255, 0x21, 0x25, 0x2D)
            : Color.FromArgb(255, 0xFF, 0xFF, 0xFF));
        var activeBorder = new SolidColorBrush(isDark
            ? Color.FromArgb(0x18, 0xFF, 0xFF, 0xFF)
            : Color.FromArgb(0x18, 0x0F, 0x17, 0x2A));
        var accentBrush = new SolidColorBrush(isDark
            ? Color.FromArgb(255, 0xFF, 0x64, 0x38)
            : Color.FromArgb(255, 0xD9, 0x46, 0x1A));
        var primaryBrush = new SolidColorBrush(isDark
            ? Color.FromArgb(255, 0xF3, 0xF4, 0xF6)
            : Color.FromArgb(255, 0x11, 0x18, 0x27));
        var secondaryBrush = new SolidColorBrush(isDark
            ? Color.FromArgb(255, 0x9C, 0xA3, 0xAF)
            : Color.FromArgb(255, 0x4B, 0x55, 0x63));
        var transparent = new SolidColorBrush(Colors.Transparent);

        void ApplyNavStyle(Button btn, FontIcon icon, TextBlock label, bool active)
        {
            btn.Background = active ? activeBg : transparent;
            btn.BorderBrush = active ? activeBorder : transparent;
            icon.Foreground = active ? accentBrush : secondaryBrush;
            label.Foreground = active ? primaryBrush : secondaryBrush;
        }

        ApplyNavStyle(NavOverviewButton, NavOverviewIcon, NavOverviewText, _activePageTag == "overview");
        ApplyNavStyle(NavDevicesButton, NavDevicesIcon, NavDevicesText, _activePageTag == "devices");
        ApplyNavStyle(NavSettingsButton, NavSettingsIcon, NavSettingsText, _activePageTag == "settings");
    }

    private void OnSnapshotUpdated(AgentStateSnapshot snapshot)
    {
        DispatcherQueue.TryEnqueue(() =>
        {
            VersionBadgeText.Text = $"v{snapshot.AppVersion}";
            ApplyTheme(snapshot.Settings.AppTheme);
            UpdateStatusBar();

            if (snapshot.PendingPairingRequest != null)
            {
                _ = HandlePairingRequestAsync(snapshot.PendingPairingRequest);
            }
        });
    }

    private void OnSettingsChanged(AppSettings updated)
    {
        DispatcherQueue.TryEnqueue(() =>
        {
            ApplyTheme(updated.AppTheme);
            UpdateStatusBar();
        });
    }

    private void OnClientsChanged(AgentStateSnapshot snapshot)
    {
        DispatcherQueue.TryEnqueue(UpdateStatusBar);
    }

    private void OnPinChanged(PinChangedPayload payload)
    {
        DispatcherQueue.TryEnqueue(UpdateStatusBar);
    }

    private void OnPairingRequestReceived(PairingApprovalRequest req)
    {
        DispatcherQueue.TryEnqueue(() => _ = HandlePairingRequestAsync(req));
    }

    private void OnActivateWindowRequested()
    {
        DispatcherQueue.TryEnqueue(RestoreAndActivate);
    }

    private void OnAgentShuttingDown()
    {
        DispatcherQueue.TryEnqueue(() =>
        {
            if (_isExplicitQuit) return;
            _isExplicitQuit = true;
            UnsubscribeIpc();
            App.Ipc.Dispose();
            App.ReleaseSingleInstanceLock();
            Close();
            Application.Current.Exit();
            Environment.Exit(0);
        });
    }

    private void ApplyTheme(string theme)
    {
        var requested = theme switch
        {
            "Dark" => ElementTheme.Dark,
            "Light" => ElementTheme.Light,
            _ => ElementTheme.Default
        };

        RootGrid.RequestedTheme = requested;

        // Sync titlebar caption buttons & toggle glyph for light/dark readability
        bool isDark = requested == ElementTheme.Dark ||
                      (requested == ElementTheme.Default && RootGrid.ActualTheme == ElementTheme.Dark);

        if (ThemeToggleIcon != null)
        {
            // Sun icon when Dark (click for Light), Moon icon when Light (click for Dark)
            ThemeToggleIcon.Glyph = isDark ? "\uE706" : "\uE708";
        }
        UpdateSidebarSelection();

        if (AppWindowTitleBar.IsCustomizationSupported())
        {
            var titleBar = _appWindow.TitleBar;
            titleBar.ButtonBackgroundColor = Colors.Transparent;
            titleBar.ButtonInactiveBackgroundColor = Colors.Transparent;

            titleBar.ButtonForegroundColor = isDark ? Colors.White : Colors.Black;
            titleBar.ButtonInactiveForegroundColor = isDark
                ? Color.FromArgb(255, 160, 160, 160)
                : Color.FromArgb(255, 110, 110, 110);
        }
    }

    private async void ThemeToggleButton_Click(object sender, RoutedEventArgs e)
    {
        bool currentlyDark = RootGrid.RequestedTheme == ElementTheme.Dark ||
                             (RootGrid.RequestedTheme == ElementTheme.Default && RootGrid.ActualTheme == ElementTheme.Dark);
        string nextTheme = currentlyDark ? "Light" : "Dark";
        ApplyTheme(nextTheme);

        try
        {
            await App.Ipc.UpdateSettingsAsync(s => s.AppTheme = nextTheme);
        }
        catch { }
    }

    private void UpdateStatusBar()
    {
        var snap = App.Ipc.CurrentSnapshot;
        int connected = snap.ConnectedCount;
        bool paused = snap.Settings.RemoteControlPaused;

        DaemonIpText.Text = snap.LocalIp;
        DaemonPortText.Text = $":{snap.WsPort}";

        if (!App.Ipc.IsConnected)
        {
            var offlineBrush = new SolidColorBrush(Color.FromArgb(255, 0x6E, 0x76, 0x84));
            StatusDot.Fill = offlineBrush;
            DaemonLedDot.Fill = offlineBrush;
            StatusClientsText.Text = "Agent offline";
        }
        else if (paused)
        {
            var pausedBrush = new SolidColorBrush(Color.FromArgb(255, 0xF5, 0x9E, 0x0B));
            StatusDot.Fill = pausedBrush;
            DaemonLedDot.Fill = pausedBrush;
            StatusClientsText.Text = $"Paused ({connected})";
        }
        else if (connected > 0)
        {
            var onlineBrush = new SolidColorBrush(Color.FromArgb(255, 0x34, 0xD3, 0x99));
            StatusDot.Fill = onlineBrush;
            DaemonLedDot.Fill = onlineBrush;
            StatusClientsText.Text = connected == 1 ? "1 connected" : $"{connected} connected";
        }
        else
        {
            var readyBrush = new SolidColorBrush(Color.FromArgb(255, 0x34, 0xD3, 0x99));
            StatusDot.Fill = readyBrush;
            DaemonLedDot.Fill = readyBrush;
            StatusClientsText.Text = "Ready";
        }

        DevicesCountText.Text = connected.ToString();
        DevicesCountPill.Visibility = connected > 0 ? Visibility.Visible : Visibility.Collapsed;
    }

    private async Task HandlePairingRequestAsync(PairingApprovalRequest req)
    {
        if (string.IsNullOrEmpty(req.Id) || _lastHandledPairingId == req.Id)
        {
            return;
        }

        _lastHandledPairingId = req.Id;
        bool accepted = await ShowPairingApprovalDialogAsync(req);
        await App.Ipc.RespondPairingAsync(req.Id, accepted);
    }

    private async Task<bool> ShowPairingApprovalDialogAsync(PairingApprovalRequest req)
    {
        if (_isApprovalDialogOpen)
        {
            return false;
        }

        // Wait until RootGrid has an attached XamlRoot (important when launched directly into a pairing prompt)
        if (RootGrid.XamlRoot == null)
        {
            await Task.WhenAny(_rootLoadedTcs.Task, Task.Delay(3000));
            if (RootGrid.XamlRoot == null) return false;
        }

        _isApprovalDialogOpen = true;
        try
        {
            RestoreAndActivate();

            var snap = App.Ipc.CurrentSnapshot;
            int remaining = 30;
            var countdownText = new TextBlock
            {
                Text = $"Expires in {remaining}s",
                FontSize = 12,
                Opacity = 0.75
            };
            var countdownBar = new ProgressBar
            {
                Minimum = 0,
                Maximum = 30,
                Value = 30
            };

            var body = new StackPanel { Spacing = 12, MinWidth = 360 };
            body.Children.Add(new TextBlock
            {
                Text = "A mobile device is requesting permission to pair with and control this PC.",
                TextWrapping = TextWrapping.Wrap
            });

            var infoCard = new Border
            {
                CornerRadius = new CornerRadius(8),
                Padding = new Thickness(14, 12, 14, 12),
                Background = (Brush)Application.Current.Resources["LayerFillColorAltBrush"],
                BorderBrush = (Brush)Application.Current.Resources["CardStrokeColorDefaultBrush"],
                BorderThickness = new Thickness(1)
            };

            var infoStack = new StackPanel { Spacing = 6 };
            infoStack.Children.Add(new TextBlock
            {
                Text = req.ClientName,
                FontSize = 16,
                FontWeight = Microsoft.UI.Text.FontWeights.SemiBold
            });
            infoStack.Children.Add(new TextBlock
            {
                Text = $"IP Address: {req.Ip}",
                FontFamily = new FontFamily("Consolas"),
                FontSize = 12,
                Opacity = 0.8
            });
            infoStack.Children.Add(new MenuFlyoutSeparator());
            infoStack.Children.Add(new TextBlock
            {
                Text = $"TLS Safety Code:  {snap.SasCode}",
                FontFamily = new FontFamily("Consolas"),
                FontSize = 13,
                FontWeight = Microsoft.UI.Text.FontWeights.SemiBold
            });
            infoCard.Child = infoStack;
            body.Children.Add(infoCard);

            var timerStack = new StackPanel { Spacing = 4 };
            timerStack.Children.Add(countdownText);
            timerStack.Children.Add(countdownBar);
            body.Children.Add(timerStack);

            var dialog = new ContentDialog
            {
                Title = "Incoming Pairing Request",
                Content = body,
                PrimaryButtonText = "Authorize",
                CloseButtonText = "Decline",
                DefaultButton = ContentDialogButton.Primary,
                XamlRoot = RootGrid.XamlRoot
            };

            var timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
            timer.Tick += (_, _) =>
            {
                remaining--;
                countdownBar.Value = Math.Max(0, remaining);
                countdownText.Text = $"Expires in {Math.Max(0, remaining)}s";
                if (remaining <= 0)
                {
                    timer.Stop();
                    dialog.Hide();
                }
            };
            timer.Start();

            var result = await dialog.ShowAsync();
            timer.Stop();
            return result == ContentDialogResult.Primary;
        }
        catch
        {
            return false;
        }
        finally
        {
            _isApprovalDialogOpen = false;
        }
    }
}
