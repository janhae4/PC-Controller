using System.Diagnostics;
using System.IO.Pipes;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using PcController.Agent.Services;
using PcController.Shared;

namespace PcController.Agent;

internal static class Program
{
    private const uint WM_QUIT = 0x0012;

    [StructLayout(LayoutKind.Sequential)]
    private struct POINT
    {
        public int X;
        public int Y;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct MSG
    {
        public IntPtr hwnd;
        public uint message;
        public IntPtr wParam;
        public IntPtr lParam;
        public uint time;
        public POINT pt;
        public uint lPrivate;
    }

    [DllImport("user32.dll")]
    private static extern int GetMessageW(out MSG lpMsg, IntPtr hWnd, uint wMsgFilterMin, uint wMsgFilterMax);

    [DllImport("user32.dll")]
    private static extern bool TranslateMessage(ref MSG lpMsg);

    [DllImport("user32.dll")]
    private static extern IntPtr DispatchMessageW(ref MSG lpMsg);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool PostThreadMessageW(uint idThread, uint msg, IntPtr wParam, IntPtr lParam);

    [DllImport("kernel32.dll")]
    private static extern uint GetCurrentThreadId();

    private static long _lastUiLaunchTick;

    [STAThread]
    private static int Main(string[] args)
    {
        // 1. Built-in automated verification mode
        if (args.Any(a => a.Equals("--self-test", StringComparison.OrdinalIgnoreCase)))
        {
            var (passed, report) = Task.Run(SelfTests.RunAllAsync).GetAwaiter().GetResult();
            try
            {
                var reportDir = Path.Combine(
                    Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                    "PCController");
                Directory.CreateDirectory(reportDir);
                File.WriteAllText(Path.Combine(reportDir, "agent-self-test-report.txt"), report);
            }
            catch { }

            try { Console.WriteLine(report); } catch { }
            return passed ? 0 : 1;
        }

        bool startMinimized = args.Any(a => a.Equals("--minimized", StringComparison.OrdinalIgnoreCase));

        // 2. Single-instance Mutex guard
        using var singleInstanceMutex = new Mutex(initiallyOwned: true, IpcContract.AgentMutexName, out bool createdNew);
        if (!createdNew)
        {
            if (!startMinimized)
            {
                NotifyExistingAgentShowUi();
            }
            return 0;
        }

        // 3. Boot ultra-lightweight resident daemon & Win32 tray host
        uint mainThreadId = GetCurrentThreadId();
        int shutdownStarted = 0;

        var host = new HostOrchestrator();
        var ipc = new IpcServerService(host);

        // Zero-idle-work wiring: telemetry & SMTC sleep completely when 0 phones connected AND UI closed
        host.Server.HasUiListeners = () => ipc.HasConnectedClients;
        host.Driver.ShouldPollSmtc = () => host.Server.GetConnectedClientCount() > 0 || ipc.HasConnectedClients;

        void UpdateTrayTooltip()
        {
            bool paused = host.Settings.Current.RemoteControlPaused;
            int count = host.Server.GetConnectedClientCount();
            string status = paused
                ? "PC Controller — Paused"
                : count > 0
                    ? $"PC Controller — {count} device{(count == 1 ? "" : "s")} connected"
                    : "PC Controller — Ready";
            host.TrayIcon.UpdateTooltip(status);
        }

        void OpenOrActivateUi()
        {
            if (ipc.HasConnectedClients)
            {
                _ = ipc.BroadcastActivateWindowAsync();
            }
            else
            {
                LaunchUiProcess();
            }
        }

        void RequestShutdown()
        {
            if (Interlocked.Exchange(ref shutdownStarted, 1) != 0) return;
            PostThreadMessageW(mainThreadId, WM_QUIT, IntPtr.Zero, IntPtr.Zero);
        }

        void ScheduleMemoryTrim(int delayMs)
        {
            _ = Task.Run(async () =>
            {
                try
                {
                    await Task.Delay(delayMs);
                    if (!ipc.HasConnectedClients)
                    {
                        MemoryTrimmer.TrimWorkingSet();
                    }
                }
                catch { }
            });
        }

        // Wire Tray Icon actions
        host.TrayIcon.GetCurrentPin = () => host.Session.GetPin();
        host.TrayIcon.IsRemotePaused = () => host.Settings.Current.RemoteControlPaused;
        host.TrayIcon.GetConnectedCount = () => host.Server.GetConnectedClientCount();

        host.TrayIcon.OpenRequested += OpenOrActivateUi;
        host.TrayIcon.CopyPinRequested += () => host.Driver.SetClipboard(host.Session.GetPin());
        host.TrayIcon.RegeneratePinRequested += () => host.Session.RegeneratePin();
        host.TrayIcon.TogglePauseRequested += () =>
            host.Settings.Update(s => s.RemoteControlPaused = !s.RemoteControlPaused);
        host.TrayIcon.DisconnectClientsRequested += () =>
            _ = host.Server.DisconnectAllLiveClientsAsync(revokeTokens: false);
        host.TrayIcon.QuitRequested += RequestShutdown;

        // Keep tray tooltip fresh on client/settings transitions
        host.Server.ClientsChanged += UpdateTrayTooltip;
        host.Settings.SettingsChanged += _ => UpdateTrayTooltip();

        // Wire IPC lifecycle events
        ipc.ShowUiRequested += OpenOrActivateUi;
        ipc.QuitRequested += RequestShutdown;
        ipc.UiDisconnected += () => ScheduleMemoryTrim(1500);

        // Wire incoming phone pairing approval -> wake or launch WinUI 3 approval dialog
        host.Server.SetPairingApprovalCallback(req =>
            ipc.RequestPairingApprovalAsync(req, LaunchUiProcess));

        // Start backend services & IPC server
        Task.Run(() => host.StartAsync()).GetAwaiter().GetResult();
        ipc.Start();

        // Register Win32 Tray Icon on the STA message-loop thread
        host.TrayIcon.Initialize();
        UpdateTrayTooltip();

        // Periodic idle RAM trim timer (every 60s when UI is closed)
        using var ramTrimTimer = new Timer(_ =>
        {
            if (!ipc.HasConnectedClients)
            {
                MemoryTrimmer.TrimWorkingSet();
            }
        }, null, TimeSpan.FromSeconds(60), TimeSpan.FromSeconds(60));

        // Launch behavior: open WinUI unless explicitly started with --minimized
        if (!startMinimized)
        {
            LaunchUiProcess();
        }
        else
        {
            ScheduleMemoryTrim(2000);
        }

        // Native Win32 message loop for instantaneous tray icon interaction
        while (GetMessageW(out MSG msg, IntPtr.Zero, 0, 0) > 0)
        {
            TranslateMessage(ref msg);
            DispatchMessageW(ref msg);
        }

        // Graceful teardown
        Task.Run(async () =>
        {
            try { await ipc.BroadcastShuttingDownAsync(); } catch { }
            try { await Task.Delay(100); } catch { }
            try { await ipc.DisposeAsync(); } catch { }
            try { await host.DisposeAsync(); } catch { }
        }).GetAwaiter().GetResult();

        return 0;
    }

    private static void NotifyExistingAgentShowUi()
    {
        try
        {
            using var client = new NamedPipeClientStream(".", IpcContract.PipeName, PipeDirection.InOut, PipeOptions.Asynchronous);
            client.Connect(1500);
            using var writer = new StreamWriter(client, new UTF8Encoding(false), leaveOpen: true) { AutoFlush = true };
            var json = JsonSerializer.Serialize(new IpcMessage { Kind = IpcCommandTypes.ShowUi }, IpcContract.JsonOptions);
            writer.WriteLine(json);
            writer.Flush();
        }
        catch
        {
            // Existing agent may be starting up or shutting down
        }
    }

    private static void LaunchUiProcess()
    {
        var now = Environment.TickCount64;
        var prev = Interlocked.Read(ref _lastUiLaunchTick);
        if (now - prev < 1500) return;
        if (Interlocked.CompareExchange(ref _lastUiLaunchTick, now, prev) != prev) return;

        var uiExe = FindWinUiExecutable();
        if (uiExe == null) return;

        try
        {
            Process.Start(new ProcessStartInfo
            {
                FileName = uiExe,
                WorkingDirectory = Path.GetDirectoryName(uiExe) ?? AppContext.BaseDirectory,
                UseShellExecute = false
            });
        }
        catch
        {
            // Ignore launch failures
        }
    }

    private static string? FindWinUiExecutable()
    {
        var baseDir = AppContext.BaseDirectory;
        string[] candidates =
        [
            Path.Combine(baseDir, "PCController.exe"),
            Path.GetFullPath(Path.Combine(baseDir, "..", "..", "..", "..", "PCController.exe")),
            Path.GetFullPath(Path.Combine(baseDir, "..", "..", "..", "..", "bin", "Release", "net8.0-windows10.0.22621.0", "win-x64", "PCController.exe")),
            Path.GetFullPath(Path.Combine(baseDir, "..", "..", "..", "..", "bin", "Debug", "net8.0-windows10.0.22621.0", "win-x64", "PCController.exe")),
            Path.GetFullPath(Path.Combine(baseDir, "..", "..", "..", "..", "..", "bin", "Release", "net8.0-windows10.0.22621.0", "win-x64", "PCController.exe")),
            Path.GetFullPath(Path.Combine(baseDir, "..", "..", "..", "..", "..", "bin", "Debug", "net8.0-windows10.0.22621.0", "win-x64", "PCController.exe")),
            Path.GetFullPath(Path.Combine(baseDir, "..", "..", "..", "..", "..", "bin", "x64", "Release", "net8.0-windows10.0.22621.0", "win-x64", "PCController.exe")),
            Path.GetFullPath(Path.Combine(baseDir, "..", "..", "..", "..", "..", "bin", "x64", "Debug", "net8.0-windows10.0.22621.0", "win-x64", "PCController.exe"))
        ];

        return candidates.FirstOrDefault(File.Exists);
    }
}
