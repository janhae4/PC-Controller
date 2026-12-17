using Microsoft.UI.Xaml;
using PcController.WinUI.Services;

namespace PcController.WinUI;

public partial class App : Application
{
    private const string UiSingleInstanceMutexName = "Local\\PcController_WinUI_SingleInstance_v2";
    private Mutex? _singleInstanceMutex;

    public static AgentIpcClient Ipc { get; } = new();
    public static MainWindow? MainWindowInstance { get; private set; }

    public App()
    {
        InitializeComponent();
    }

    protected override async void OnLaunched(LaunchActivatedEventArgs args)
    {
        // Single-instance guard for the on-demand UI window
        _singleInstanceMutex = new Mutex(initiallyOwned: true, UiSingleInstanceMutexName, out bool createdNew);
        if (!createdNew)
        {
            _singleInstanceMutex.Dispose();
            _singleInstanceMutex = null;

            // Tell the running Agent to activate the already-open WinUI window, then exit immediately
            await AgentIpcClient.TryNotifyShowUiAsync();
            Environment.Exit(0);
            return;
        }

        await Ipc.ConnectOrLaunchAgentAsync();

        MainWindowInstance = new MainWindow();
        MainWindowInstance.Activate();
    }

    public static void ReleaseSingleInstanceLock()
    {
        if (Current is App app && app._singleInstanceMutex != null)
        {
            try { app._singleInstanceMutex.ReleaseMutex(); } catch { }
            try { app._singleInstanceMutex.Dispose(); } catch { }
            app._singleInstanceMutex = null;
        }
    }
}
