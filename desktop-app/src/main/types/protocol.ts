export enum MessageType {
  COMMAND = 'COMMAND',
  ACK = 'ACK',
  TELEMETRY = 'TELEMETRY',
  HEARTBEAT = 'HEARTBEAT',
  ERROR = 'ERROR',
}

export enum Topic {
  Auth = 'auth',
  System = 'system',
  Audio = 'audio',
  Media = 'media',
  Process = 'process',
  Session = 'session',
  Input = 'input',
  Clipboard = 'clipboard',
  Telemetry = 'telemetry',
}

export enum Action {
  // Auth
  Pair = 'pair',
  Authenticate = 'authenticate',
  SpakeInit = 'spake_init',
  SpakeRespond = 'spake_respond',
  SpakeConfirm = 'spake_confirm',
  Kicked = 'kicked',

  // Process & Window Management
  LaunchApp = 'launch_app',
  GetWindowList = 'get_window_list',
  FocusWindow = 'focus_window',

  // System
  PowerLock = 'power_lock',
  PowerSleep = 'power_sleep',
  PowerShutdown = 'power_shutdown',
  GetScreenPreview = 'get_screen_preview',
  SchedulePower = 'schedule_power',
  CancelScheduledPower = 'cancel_scheduled_power',

  // Audio
  SetVolume = 'set_volume',
  GetVolume = 'get_volume',
  ToggleMute = 'toggle_mute',
  GetAudioDevices = 'get_audio_devices',
  SetAudioDevice = 'set_audio_device',

  // Telemetry
  SystemStats = 'system_stats',

  // Media
  MediaPlayPause = 'media_play_pause',
  MediaNext = 'media_next',
  MediaPrev = 'media_prev',
  MediaStop = 'media_stop',
  MediaSeekForward = 'media_seek_forward',
  MediaSeekBackward = 'media_seek_backward',

  // Input (Mouse & Keyboard)
  MouseMove = 'mouse_move',
  MouseClick = 'mouse_click',
  MouseDown = 'mouse_down',
  MouseUp = 'mouse_up',
  MouseScroll = 'mouse_scroll',
  KeyboardType = 'keyboard_type',
  KeyboardKey = 'keyboard_key',

  // Clipboard Sync
  SetClipboard = 'set_clipboard',
  GetClipboard = 'get_clipboard',

  // Session
  ArmAutoLock = 'arm_autolock',
  Heartbeat = 'heartbeat',
}

export interface Envelope<T = any> {
  id: string;
  type: MessageType;
  topic: Topic;
  action: Action;
  payload?: T;
  timestamp: number;
  seq?: number;
}

export interface MediaInfo {
  title: string;
  artist: string;
  album: string;
  source_app: string;
  playback_status: string;
  position: number;
  duration: number;
}

export interface ScheduledPowerState {
  is_active: boolean;
  mode: string;
  remaining_seconds: number;
  total_seconds: number;
  target_time: number;
}

export interface SystemStats {
  cpu: number;
  ram: number;
  active_app: string;
  volume: number;
  is_muted: boolean;
  current_audio_device?: string;
  media_info?: MediaInfo | null;
  scheduled_power?: ScheduledPowerState;
}

export interface AudioDevice {
  id: string;
  name: string;
  is_default: boolean;
}
