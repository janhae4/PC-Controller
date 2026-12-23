using System.Text.Json;
using System.Text.Json.Serialization;

namespace PcController.WinUI.Models;

public static class MessageTypes
{
    public const string Command = "COMMAND";
    public const string Ack = "ACK";
    public const string Telemetry = "TELEMETRY";
    public const string Heartbeat = "HEARTBEAT";
    public const string Error = "ERROR";
}

public static class Topics
{
    public const string Auth = "auth";
    public const string System = "system";
    public const string Audio = "audio";
    public const string Media = "media";
    public const string Process = "process";
    public const string Session = "session";
    public const string Input = "input";
    public const string Clipboard = "clipboard";
    public const string Telemetry = "telemetry";
}

public static class Actions
{
    // Auth
    public const string Pair = "pair";
    public const string Authenticate = "authenticate";
    public const string SpakeInit = "spake_init";
    public const string SpakeRespond = "spake_respond";
    public const string SpakeConfirm = "spake_confirm";
    public const string Kicked = "kicked";

    // Process & Window Management
    public const string LaunchApp = "launch_app";
    public const string GetWindowList = "get_window_list";
    public const string FocusWindow = "focus_window";

    // System
    public const string PowerLock = "power_lock";
    public const string PowerSleep = "power_sleep";
    public const string PowerShutdown = "power_shutdown";
    public const string GetScreenPreview = "get_screen_preview";
    public const string SchedulePower = "schedule_power";
    public const string CancelScheduledPower = "cancel_scheduled_power";

    // Audio
    public const string SetVolume = "set_volume";
    public const string GetVolume = "get_volume";
    public const string ToggleMute = "toggle_mute";
    public const string GetAudioDevices = "get_audio_devices";
    public const string SetAudioDevice = "set_audio_device";

    // Telemetry
    public const string SystemStats = "system_stats";

    // Media
    public const string MediaPlayPause = "media_play_pause";
    public const string MediaNext = "media_next";
    public const string MediaPrev = "media_prev";
    public const string MediaStop = "media_stop";
    public const string MediaSeekForward = "media_seek_forward";
    public const string MediaSeekBackward = "media_seek_backward";
    public const string MediaSeekTo = "media_seek_to";
    public const string MediaRepeat = "media_repeat";
    public const string MediaShuffle = "media_shuffle";

    // Input
    public const string MouseMove = "mouse_move";
    public const string MouseClick = "mouse_click";
    public const string MouseDown = "mouse_down";
    public const string MouseUp = "mouse_up";
    public const string MouseScroll = "mouse_scroll";
    public const string KeyboardType = "keyboard_type";
    public const string KeyboardKey = "keyboard_key";

    // Clipboard
    public const string SetClipboard = "set_clipboard";
    public const string GetClipboard = "get_clipboard";
    public const string SetClipboardImage = "set_clipboard_image";
    public const string GetScreenshot = "get_screenshot";

    // Session
    public const string ArmAutoLock = "arm_autolock";
    public const string Heartbeat = "heartbeat";
}

public sealed class Envelope
{
    [JsonPropertyName("id")]
    public string Id { get; set; } = string.Empty;

    [JsonPropertyName("type")]
    public string Type { get; set; } = string.Empty;

    [JsonPropertyName("topic")]
    public string Topic { get; set; } = string.Empty;

    [JsonPropertyName("action")]
    public string Action { get; set; } = string.Empty;

    [JsonPropertyName("payload")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public JsonElement? Payload { get; set; }

    [JsonPropertyName("timestamp")]
    public long Timestamp { get; set; }

    [JsonPropertyName("seq")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public long? Seq { get; set; }
}

public sealed class OutgoingEnvelope
{
    [JsonPropertyName("id")]
    public string Id { get; set; } = string.Empty;

    [JsonPropertyName("type")]
    public string Type { get; set; } = string.Empty;

    [JsonPropertyName("topic")]
    public string Topic { get; set; } = string.Empty;

    [JsonPropertyName("action")]
    public string Action { get; set; } = string.Empty;

    [JsonPropertyName("payload")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public object? Payload { get; set; }

    [JsonPropertyName("timestamp")]
    public long Timestamp { get; set; }
}

public sealed class MediaInfo
{
    [JsonPropertyName("title")]
    public string Title { get; set; } = string.Empty;

    [JsonPropertyName("artist")]
    public string Artist { get; set; } = string.Empty;

    [JsonPropertyName("album")]
    public string Album { get; set; } = string.Empty;

    [JsonPropertyName("source_app")]
    public string SourceApp { get; set; } = string.Empty;

    [JsonPropertyName("playback_status")]
    public string PlaybackStatus { get; set; } = "Playing";

    [JsonPropertyName("position")]
    public double Position { get; set; }

    [JsonPropertyName("duration")]
    public double Duration { get; set; }

    [JsonPropertyName("thumbnail_base64")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? ThumbnailBase64 { get; set; }

    [JsonPropertyName("repeat_mode")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? RepeatMode { get; set; }

    [JsonPropertyName("is_shuffle")]
    public bool IsShuffle { get; set; }
}

public sealed class ScheduledPowerState
{
    [JsonPropertyName("is_active")]
    public bool IsActive { get; set; }

    [JsonPropertyName("mode")]
    public string Mode { get; set; } = string.Empty;

    [JsonPropertyName("remaining_seconds")]
    public int RemainingSeconds { get; set; }

    [JsonPropertyName("total_seconds")]
    public int TotalSeconds { get; set; }

    [JsonPropertyName("target_time")]
    public long TargetTime { get; set; }
}

public sealed class SystemStats
{
    [JsonPropertyName("host_name")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? HostName { get; set; }

    [JsonPropertyName("cpu")]
    public int Cpu { get; set; }

    [JsonPropertyName("ram")]
    public int Ram { get; set; }

    [JsonPropertyName("active_app")]
    public string ActiveApp { get; set; } = "Desktop";

    [JsonPropertyName("volume")]
    public int Volume { get; set; }

    [JsonPropertyName("is_muted")]
    public bool IsMuted { get; set; }

    [JsonPropertyName("current_audio_device")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? CurrentAudioDevice { get; set; }

    [JsonPropertyName("media_info")]
    public MediaInfo? MediaInfo { get; set; }

    [JsonPropertyName("scheduled_power")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public ScheduledPowerState? ScheduledPower { get; set; }
}

public sealed class AudioDevice
{
    [JsonPropertyName("id")]
    public string Id { get; set; } = string.Empty;

    [JsonPropertyName("name")]
    public string Name { get; set; } = string.Empty;

    [JsonPropertyName("is_default")]
    public bool IsDefault { get; set; }
}

public sealed class WindowItem
{
    [JsonPropertyName("id")]
    public long Id { get; set; }

    [JsonPropertyName("title")]
    public string Title { get; set; } = string.Empty;

    [JsonPropertyName("process")]
    public string Process { get; set; } = string.Empty;
}

public sealed class ScreenPreviewResult
{
    public string Base64Image { get; set; } = string.Empty;
    public int Width { get; set; } = 480;
    public int Height { get; set; } = 270;
}

public sealed class PairedDevice
{
    [JsonPropertyName("token")]
    public string Token { get; set; } = string.Empty;

    [JsonPropertyName("deviceName")]
    public string DeviceName { get; set; } = "Mobile Device";

    [JsonPropertyName("ip")]
    public string Ip { get; set; } = "unknown";

    [JsonPropertyName("deviceId")]
    public string? DeviceId { get; set; }

    [JsonPropertyName("pairedAt")]
    public long PairedAt { get; set; }

    [JsonPropertyName("lastConnectedAt")]
    public long LastConnectedAt { get; set; }
}

public sealed class ConnectedClientInfo
{
    public string Id { get; set; } = string.Empty;
    public string Ip { get; set; } = string.Empty;
    public string ClientName { get; set; } = "Mobile Phone";
    public string Os { get; set; } = "Mobile";
    public bool Authenticated { get; set; }
    public long ConnectedAt { get; set; }
    public long LastActiveAt { get; set; }
    public string? Token { get; set; }
}

public sealed class PairingApprovalRequest
{
    public string Id { get; set; } = string.Empty;
    public string ClientName { get; set; } = "Mobile Device";
    public string Ip { get; set; } = "unknown";
    public string Pin { get; set; } = "****";
    public long Timestamp { get; set; }
}

public sealed class ActivityLogItem
{
    public DateTimeOffset Timestamp { get; set; } = DateTimeOffset.Now;
    public string DeviceName { get; set; } = "Mobile";
    public string ActionSummary { get; set; } = string.Empty;
    public string Category { get; set; } = "Command";

    [JsonIgnore]
    public string TimeFormatted => Timestamp.ToString("HH:mm:ss");
}

public sealed class NetworkAdapterInfo
{
    public string Name { get; set; } = string.Empty;
    public string Ip { get; set; } = string.Empty;
    public string Mac { get; set; } = string.Empty;
    public bool IsVirtual { get; set; }
}

public sealed class AppSettings
{
    public bool OpenAtLogin { get; set; } = false;
    public bool MinimizeToTrayOnClose { get; set; } = true;
    public bool RequirePairingApproval { get; set; } = true;
    public bool TrustPairedDevices { get; set; } = true;
    public string AutoPinRotation { get; set; } = "24h"; // 5m, 1h, 24h, 7d, never
    public bool AllowSystemKeys { get; set; } = true;
    public bool AllowClipboardSync { get; set; } = true;
    public bool PrivacyMode { get; set; } = false;
    public string AppTheme { get; set; } = "System"; // System, Dark, Light
    public bool RemoteControlPaused { get; set; } = false;
}
