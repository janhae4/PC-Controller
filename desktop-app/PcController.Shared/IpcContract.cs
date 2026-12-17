using System.Text.Json;
using System.Text.Json.Serialization;
using PcController.WinUI.Models;

namespace PcController.Shared;

/// <summary>
/// Line-delimited JSON Named Pipe IPC protocol between PcController.Agent (24/7 daemon)
/// and PcController.WinUI (on-demand Fluent UI client).
/// </summary>
public static class IpcContract
{
    public const string PipeName = "PcController_Agent_IPC_v2";
    public const string AgentMutexName = "Local\\PcController_Agent_SingleInstance_v2";

    public static readonly JsonSerializerOptions JsonOptions = new()
    {
        PropertyNameCaseInsensitive = true,
        DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull
    };
}

public static class IpcCommandTypes
{
    public const string GetSnapshot = "get_snapshot";
    public const string RegeneratePin = "regenerate_pin";
    public const string UpdateSettings = "update_settings";
    public const string DisconnectClient = "disconnect_client";
    public const string DisconnectAllLive = "disconnect_all_live";
    public const string RevokeDevice = "revoke_device";
    public const string RevokeAllDevices = "revoke_all_devices";
    public const string RespondPairing = "respond_pairing";
    public const string ShowUi = "show_ui";
    public const string QuitAgent = "quit_agent";
}

public static class IpcEventTypes
{
    public const string Snapshot = "snapshot";
    public const string Telemetry = "telemetry";
    public const string Activity = "activity";
    public const string PinChanged = "pin_changed";
    public const string SettingsChanged = "settings_changed";
    public const string ClientsChanged = "clients_changed";
    public const string PairingRequest = "pairing_request";
    public const string ActivateWindow = "activate_window";
    public const string AgentShuttingDown = "agent_shutting_down";
}

public sealed class IpcMessage
{
    public string Kind { get; set; } = string.Empty;
    public string? Id { get; set; }
    public string? StringArg { get; set; }
    public bool? BoolArg { get; set; }
    public AppSettings? Settings { get; set; }
    public AgentStateSnapshot? Snapshot { get; set; }
    public SystemStats? Telemetry { get; set; }
    public ActivityLogItem? Activity { get; set; }
    public PairingApprovalRequest? PairingRequest { get; set; }
    public PinChangedPayload? PinChanged { get; set; }
}

public sealed class PinChangedPayload
{
    public string Pin { get; set; } = string.Empty;
    public long? ExpiresAtMs { get; set; }
    public string QrPayload { get; set; } = string.Empty;
}

public sealed class AgentStateSnapshot
{
    public string AppVersion { get; set; } = "2.0.0";
    public int WsPort { get; set; } = 8080;
    public int UdpPort { get; set; } = 8081;
    public string LocalIp { get; set; } = "127.0.0.1";
    public string LocalMac { get; set; } = string.Empty;
    public string EndpointUrl { get; set; } = "wss://127.0.0.1:8080/ws";
    public string Fingerprint { get; set; } = string.Empty;
    public string SasCode { get; set; } = "--- - ---";
    public string SasEmojis { get; set; } = "🔒 🛡️ 🔑 ⚡";
    public string Pin { get; set; } = "----";
    public long? PinExpiresAtMs { get; set; }
    public string QrPayload { get; set; } = string.Empty;
    public int ConnectedCount { get; set; }
    public AppSettings Settings { get; set; } = new();
    public SystemStats LatestTelemetry { get; set; } = new();
    public List<ConnectedClientInfo> LiveClients { get; set; } = new();
    public List<PairedDevice> PairedDevices { get; set; } = new();
    public List<ActivityLogItem> RecentActivity { get; set; } = new();
    public PairingApprovalRequest? PendingPairingRequest { get; set; }
}
