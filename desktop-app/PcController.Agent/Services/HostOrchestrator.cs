using System.Reflection;
using PcController.Agent.Drivers;

namespace PcController.Agent.Services;

/// <summary>
/// Central lifecycle & state coordinator for all resident background services in PcController.Agent.
/// </summary>
public sealed class HostOrchestrator : IAsyncDisposable
{
    public const int DefaultWsPort = 8080;
    public const int DefaultUdpPort = 8081;

    public int WsPort { get; }
    public int UdpPort { get; }
    public string AppVersion { get; }

    public SettingsService Settings { get; }
    public CertificateService Certificate { get; }
    public SessionService Session { get; }
    public WindowsDriver Driver { get; }
    public PowerSchedulerService Scheduler { get; }
    public WatchdogService Watchdog { get; }
    public MdnsService Mdns { get; }
    public UdpInputService UdpInput { get; }
    public HostServerService Server { get; }
    public TrayIconService TrayIcon { get; }

    public bool IsRunning { get; private set; }

    public HostOrchestrator(int wsPort = DefaultWsPort, int udpPort = DefaultUdpPort, string? customDataDir = null)
    {
        WsPort = wsPort;
        UdpPort = udpPort;

        var ver = Assembly.GetExecutingAssembly().GetName().Version;
        AppVersion = ver != null ? $"{ver.Major}.{ver.Minor}.{ver.Build}" : "2.0.0";

        Settings = new SettingsService(customDataDir);
        Certificate = new CertificateService(Settings.DataDirectory);
        Session = new SessionService(Settings);
        Driver = new WindowsDriver();
        Scheduler = new PowerSchedulerService(Driver);
        Watchdog = new WatchdogService(Driver, Session);
        Mdns = new MdnsService(wsPort, AppVersion, $"{Environment.MachineName} PC Controller");
        UdpInput = new UdpInputService(udpPort, Driver, Session, Settings);
        Server = new HostServerService(wsPort, AppVersion, Driver, Session, Scheduler, Certificate, Settings, Mdns);
        TrayIcon = new TrayIconService();
    }

    public async Task StartAsync(bool startMdns = true, bool startUdp = true)
    {
        if (IsRunning) return;

        Certificate.Initialize();
        Mdns.SetFingerprint(Certificate.Fingerprint);

        await Server.StartAsync();
        if (startUdp) UdpInput.Start();
        if (startMdns) Mdns.Start();
        Watchdog.Start();

        IsRunning = true;
    }

    public string GetCurrentQrPayload()
    {
        return PairingPayloadHelper.BuildPairingPayload(
            ip: Mdns.GetLocalIP(),
            port: Server.BoundPort,
            pin: Session.GetPin(),
            hostname: Environment.MachineName,
            fingerprint: Certificate.Fingerprint,
            mac: Mdns.GetLocalMac(),
            altIps: Mdns.GetAltIps());
    }

    public string GetEndpointUrl() => $"wss://{Mdns.GetLocalIP()}:{Server.BoundPort}/ws";

    public async ValueTask DisposeAsync()
    {
        IsRunning = false;
        TrayIcon.Dispose();
        Watchdog.Dispose();
        Mdns.Dispose();
        UdpInput.Dispose();
        await Server.DisposeAsync();
        Scheduler.Dispose();
        Driver.Dispose();
        Certificate.Dispose();
    }
}
