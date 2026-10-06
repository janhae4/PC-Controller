import { createRequire } from 'node:module';
import { desktopCapturer, clipboard } from 'electron';
import { exec, spawn, ChildProcess } from 'node:child_process';
import util from 'node:util';
import path from 'node:path';
import { AudioDevice, MediaInfo } from '../types/protocol';

const require = createRequire(import.meta.url);

// Safely load koffi native module from node_modules or app.asar.unpacked
let koffi: any;
try {
  koffi = require('koffi');
} catch (e1) {
  try {
    const resourcesPath = (process as any).resourcesPath;
    if (resourcesPath) {
      koffi = require(path.join(resourcesPath, 'app.asar.unpacked', 'node_modules', 'koffi'));
    } else {
      throw e1;
    }
  } catch (e2) {
    console.error('Failed to load koffi native C-FFI module:', e1, e2);
    throw e1;
  }
}

const execAsync = util.promisify(exec);

// Load Win32 Libraries
const user32 = koffi.load('user32.dll');
const advapi32 = koffi.load('advapi32.dll');
const powrprof = koffi.load('powrprof.dll');
const kernel32 = koffi.load('kernel32.dll');

// Define Win32 Functions
const LockWorkStation = user32.func('bool __stdcall LockWorkStation()');
const GetForegroundWindow = user32.func('intptr_t __stdcall GetForegroundWindow()');
const GetWindowTextW = user32.func('int __stdcall GetWindowTextW(intptr_t hWnd, _Out_ uint16_t *lpString, int nMaxCount)');
const GetWindowThreadProcessId = user32.func('uint32_t __stdcall GetWindowThreadProcessId(intptr_t hWnd, _Out_ uint32_t *lpdwProcessId)');
const AttachThreadInput = user32.func('bool __stdcall AttachThreadInput(uint32_t idAttach, uint32_t idAttachTo, bool fAttach)');
const SetForegroundWindow = user32.func('bool __stdcall SetForegroundWindow(intptr_t hWnd)');
const ShowWindow = user32.func('bool __stdcall ShowWindow(intptr_t hWnd, int nCmdShow)');
const keybd_event = user32.func('void __stdcall keybd_event(uint8_t bVk, uint8_t bScan, uint32_t dwFlags, uintptr_t dwExtraInfo)');
const mouse_event = user32.func('void __stdcall mouse_event(uint32_t dwFlags, int32_t dx, int32_t dy, int32_t dwData, uintptr_t dwExtraInfo)');
const SendNotifyMessageW = user32.func('bool __stdcall SendNotifyMessageW(intptr_t hWnd, uint32_t Msg, uintptr_t wParam, intptr_t lParam)');
const GetCurrentThreadId = kernel32.func('uint32_t __stdcall GetCurrentThreadId()');
const SetThreadExecutionState = kernel32.func('uint32_t __stdcall SetThreadExecutionState(uint32_t esFlags)');
const SetSuspendState = powrprof.func('bool __stdcall SetSuspendState(bool bHibernate, bool bForce, bool bWakeupEventsDisabled)');
const InitiateSystemShutdownExW = advapi32.func('bool __stdcall InitiateSystemShutdownExW(const uint16_t *lpMachineName, const uint16_t *lpMessage, uint32_t dwTimeout, bool bForceAppsClosed, bool bRebootAfterShutdown, uint32_t dwReason)');

// Virtual Key Codes & Flags
const VK_MEDIA_NEXT_TRACK = 0xB0;
const VK_MEDIA_PREV_TRACK = 0xB1;
const VK_MEDIA_PLAY_PAUSE = 0xB3;
const VK_VOLUME_MUTE = 0xAD;
const VK_VOLUME_DOWN = 0xAE;
const VK_VOLUME_UP = 0xAF;
const VK_SHIFT = 0x10;
const VK_CONTROL = 0x11;
const VK_MENU = 0x12; // Alt
const VK_LEFT = 0x25;
const VK_RIGHT = 0x27;
const KEYEVENTF_KEYUP = 0x0002;
const KEYEVENTF_UNICODE = 0x0004;

// Mouse Event Flags
const MOUSEEVENTF_MOVE = 0x0001;
const MOUSEEVENTF_LEFTDOWN = 0x0002;
const MOUSEEVENTF_LEFTUP = 0x0004;
const MOUSEEVENTF_RIGHTDOWN = 0x0008;
const MOUSEEVENTF_RIGHTUP = 0x0010;
const MOUSEEVENTF_MIDDLEDOWN = 0x0020;
const MOUSEEVENTF_MIDDLEUP = 0x0040;
const MOUSEEVENTF_WHEEL = 0x0800;

// Special Keys Mapping
const SPECIAL_KEYS: Record<string, number> = {
  enter: 0x0D,
  return: 0x0D,
  backspace: 0x08,
  tab: 0x09,
  escape: 0x1B,
  esc: 0x1B,
  space: 0x20,
  win: 0x5B,
  up: 0x26,
  down: 0x28,
  left: 0x25,
  right: 0x27,
  delete: 0x2E,
  home: 0x24,
  end: 0x23,
  pageup: 0x21,
  pagedown: 0x22,
};

// Persistent CoreAudio Worker Daemon (Instant <1ms response, zero process spawning lag)
class AudioWorker {
  private proc: ChildProcess | null = null;
  public currentVolume: number = 50;
  public isMuted: boolean = false;
  public currentDeviceId: string | null = null;
  public isReady: boolean = false;
  private pollInterval: NodeJS.Timeout | null = null;

  constructor() {
    this.start();
  }

  private start() {
    try {
      const psScript = `
        [Console]::OutputEncoding = [System.Text.Encoding]::UTF8;
        Add-Type -TypeDefinition @'
        using System;
        using System.Runtime.InteropServices;
        using System.Globalization;
        using System.Collections.Generic;

        [ComImport, Guid("870AF99C-171D-4F9E-AF0D-E63DF40C2BC9")]
        public class CPolicyConfigClient {}

        [Guid("F8679F50-850A-41CF-9C72-430F290290C8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        public interface IPolicyConfig {
            [PreserveSig] int GetMixFormat();
            [PreserveSig] int GetDeviceFormat();
            [PreserveSig] int ResetDeviceFormat();
            [PreserveSig] int SetDeviceFormat();
            [PreserveSig] int GetProcessingPeriod();
            [PreserveSig] int SetProcessingPeriod();
            [PreserveSig] int GetShareMode();
            [PreserveSig] int SetShareMode();
            [PreserveSig] int GetPropertyValue();
            [PreserveSig] int SetPropertyValue();
            [PreserveSig] int SetDefaultEndpoint([MarshalAs(UnmanagedType.LPWStr)] string wszDeviceId, int role);
            [PreserveSig] int SetEndpointVisibility();
        }

        [Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        public interface IMMDevice {
            [PreserveSig] int Activate(ref Guid id, int clsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface);
            [PreserveSig] int OpenPropertyStore(int stgmAccess, out IPropertyStore ppProperties);
            [PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string ppstrId);
            [PreserveSig] int GetState(out int pdwState);
        }

        [Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        public interface IPropertyStore {
            [PreserveSig] int GetCount(out int cProps);
            [PreserveSig] int GetAt(int iProp, out PropertyKey pkey);
            [PreserveSig] int GetValue(ref PropertyKey key, out PropVariant pv);
            [PreserveSig] int SetValue(ref PropertyKey key, ref PropVariant propvar);
            [PreserveSig] int Commit();
        }

        [StructLayout(LayoutKind.Sequential, Pack = 4)]
        public struct PropertyKey {
            public Guid fmtid;
            public int pid;
        }

        [StructLayout(LayoutKind.Explicit)]
        public struct PropVariant {
            [FieldOffset(0)] public short vt;
            [FieldOffset(8)] public IntPtr pwszVal;
        }

        [Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        public interface IMMDeviceCollection {
            [PreserveSig] int GetCount(out int pcDevices);
            [PreserveSig] int Item(int nDevice, out IMMDevice ppDevice);
        }

        [Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        public interface IMMDeviceEnumerator {
            [PreserveSig] int EnumAudioEndpoints(int dataFlow, int dwStateMask, out IMMDeviceCollection ppDevices);
            [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppDevice);
            [PreserveSig] int GetDevice([MarshalAs(UnmanagedType.LPWStr)] string pwstrId, out IMMDevice ppDevice);
            [PreserveSig] int RegisterEndpointNotificationCallback(IntPtr pClient);
            [PreserveSig] int UnregisterEndpointNotificationCallback(IntPtr pClient);
        }

        [Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        public interface IAudioEndpointVolume {
            [PreserveSig] int RegisterControlChangeNotify(IntPtr pNotify);
            [PreserveSig] int UnregisterControlChangeNotify(IntPtr pNotify);
            [PreserveSig] int GetChannelCount(out uint pnChannelCount);
            [PreserveSig] int SetMasterVolumeLevel(float fLevelDB, Guid pguidEventContext);
            [PreserveSig] int SetMasterVolumeLevelScalar(float fLevel, Guid pguidEventContext);
            [PreserveSig] int GetMasterVolumeLevel(out float pfLevelDB);
            [PreserveSig] int GetMasterVolumeLevelScalar(out float pfLevel);
            [PreserveSig] int SetChannelVolumeLevel(uint nChannel, float fLevelDB, Guid pguidEventContext);
            [PreserveSig] int SetChannelVolumeLevelScalar(uint nChannel, float fLevel, Guid pguidEventContext);
            [PreserveSig] int GetChannelVolumeLevel(uint nChannel, out float pfLevelDB);
            [PreserveSig] int GetChannelVolumeLevelScalar(uint nChannel, out float pfLevel);
            [PreserveSig] int SetMute([MarshalAs(UnmanagedType.Bool)] bool bMute, Guid pguidEventContext);
            [PreserveSig] int GetMute(out bool pbMute);
            [PreserveSig] int GetVolumeStepInfo(out uint pnStep, out uint pnStepCount);
            [PreserveSig] int VolumeStepUp(Guid pguidEventContext);
            [PreserveSig] int VolumeStepDown(Guid pguidEventContext);
            [PreserveSig] int QueryHardwareSupport(out uint pdwHardwareSupportMask);
            [PreserveSig] int GetVolumeRange(out float pflVolumeMindB, out float pflVolumeMaxdB, out float pflVolumeIncrementdB);
        }

        [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
        public class MMDeviceEnumeratorComObject {}

        public class PerfectAudio {
            private static IAudioEndpointVolume _epv;

            private static IAudioEndpointVolume GetEpv() {
                if (_epv != null) return _epv;
                try {
                    var enumerator = (IMMDeviceEnumerator)(new MMDeviceEnumeratorComObject());
                    IMMDevice dev;
                    int hr = enumerator.GetDefaultAudioEndpoint(0, 1, out dev);
                    if (hr != 0 || dev == null) hr = enumerator.GetDefaultAudioEndpoint(0, 0, out dev);
                    if (dev == null) return null;
                    var IID = typeof(IAudioEndpointVolume).GUID;
                    object o;
                    hr = dev.Activate(ref IID, 23, IntPtr.Zero, out o);
                    if (hr != 0 || o == null) return null;
                    _epv = (IAudioEndpointVolume)o;
                } catch {}
                return _epv;
            }

            public static bool SetDefaultAudioEndpoint(string deviceId) {
                try {
                    var policy = (IPolicyConfig)(new CPolicyConfigClient());
                    policy.SetDefaultEndpoint(deviceId, 0); // eConsole
                    policy.SetDefaultEndpoint(deviceId, 1); // eMultimedia
                    policy.SetDefaultEndpoint(deviceId, 2); // eCommunications
                    _epv = null; // Invalidate cached volume so controls switch to new device!
                    return true;
                } catch {
                    return false;
                }
            }

            public static string GetDevicesList() {
                try {
                    var enumerator = (IMMDeviceEnumerator)(new MMDeviceEnumeratorComObject());
                    IMMDeviceCollection col;
                    enumerator.EnumAudioEndpoints(0, 1, out col);
                    int count = 0;
                    col.GetCount(out count);

                    IMMDevice defDev;
                    enumerator.GetDefaultAudioEndpoint(0, 0, out defDev);
                    string defId = "";
                    if (defDev != null) defDev.GetId(out defId);

                    var key = new PropertyKey {
                        fmtid = new Guid("a45c254e-df1c-4efd-8020-67d146a850e0"),
                        pid = 14
                    };

                    var items = new List<string>();
                    for (int i = 0; i < count; i++) {
                        IMMDevice dev;
                        col.Item(i, out dev);
                        string id;
                        dev.GetId(out id);
                        IPropertyStore store;
                        dev.OpenPropertyStore(0, out store);
                        PropVariant pv;
                        store.GetValue(ref key, out pv);
                        string name = Marshal.PtrToStringUni(pv.pwszVal) ?? ("Audio Device " + (i + 1));
                        bool isDef = (id == defId);
                        items.Add(id + "~" + name + "~" + (isDef ? "1" : "0"));
                    }
                    return string.Join(";;", items);
                } catch (Exception ex) {
                    return "ERROR:" + ex.Message;
                }
            }

            public static string GetState() {
                try {
                    var epv = GetEpv();
                    if (epv != null) {
                        float lvl;
                        bool mute;
                        epv.GetMasterVolumeLevelScalar(out lvl);
                        epv.GetMute(out mute);
                        int vol = (int)Math.Round(lvl * 100);
                        return vol + ":" + (mute ? "1" : "0");
                    }
                } catch {}
                return "50:0";
            }

            public static void SetVolume(string levelStr) {
                try {
                    float lvl = float.Parse(levelStr, CultureInfo.InvariantCulture);
                    var epv = GetEpv();
                    if (epv != null) {
                        epv.SetMasterVolumeLevelScalar(lvl, Guid.Empty);
                        epv.SetMute(false, Guid.Empty);
                    }
                } catch {}
            }

            public static void SetMute(bool mute) {
                try {
                    var epv = GetEpv();
                    if (epv != null) {
                        epv.SetMute(mute, Guid.Empty);
                    }
                } catch {}
            }
        }
'@;

        Add-Type -AssemblyName System.Runtime.WindowsRuntime
        $asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name.StartsWith('IAsyncOperation') })[0]
        function Await-WinRt($op, $type) {
            $task = $asTaskGeneric.MakeGenericMethod($type).Invoke($null, @($op))
            return $task.GetAwaiter().GetResult()
        }
        [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media, ContentType = WindowsRuntime] | Out-Null

        function Get-SmtcMedia() {
            try {
                $op = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()
                $mgr = Await-WinRt $op ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager])
                $session = $mgr.GetCurrentSession()
                if ($session) {
                    $props = Await-WinRt ($session.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
                    $playback = $session.GetPlaybackInfo()
                    $status = if ($playback) { $playback.PlaybackStatus.ToString() } else { "Playing" }
                    $title = if ($props -and $props.Title) { $props.Title } else { "" }
                    $artist = if ($props -and $props.Artist) { $props.Artist } else { "" }
                    $album = if ($props -and $props.AlbumTitle) { $props.AlbumTitle } else { "" }
                    $app = if ($session.SourceAppUserModelId) { $session.SourceAppUserModelId } else { "System" }
                    return "MEDIA:" + $title + "~" + $artist + "~" + $album + "~" + $app + "~" + $status
                }
            } catch {}
            return "MEDIA_NONE"
        }

        [Console]::WriteLine("AUDIO_READY");
        while ($line = [Console]::ReadLine()) {
            if ($line.StartsWith("V:")) {
                [PerfectAudio]::SetVolume($line.Substring(2))
                [Console]::WriteLine("STATE:" + [PerfectAudio]::GetState())
            } elseif ($line.StartsWith("M:")) {
                [PerfectAudio]::SetMute($line.Substring(2) -eq "1")
                [Console]::WriteLine("STATE:" + [PerfectAudio]::GetState())
            } elseif ($line -eq "G:") {
                [Console]::WriteLine("STATE:" + [PerfectAudio]::GetState())
            } elseif ($line -eq "L:") {
                [Console]::WriteLine("DEVICES:" + [PerfectAudio]::GetDevicesList())
            } elseif ($line -eq "S:") {
                [Console]::WriteLine((Get-SmtcMedia))
            } elseif ($line.StartsWith("D:")) {
                $ok = [PerfectAudio]::SetDefaultAudioEndpoint($line.Substring(2))
                $resStr = if ($ok) { "1" } else { "0" }
                [Console]::WriteLine("SWITCHED:" + $resStr)
                [Console]::WriteLine("STATE:" + [PerfectAudio]::GetState())
                [Console]::WriteLine("DEVICES:" + [PerfectAudio]::GetDevicesList())
            }
        }
      `;

      this.proc = spawn('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', '-'], {
        windowsHide: true,
        stdio: ['pipe', 'pipe', 'pipe'],
      });

      this.proc.stderr?.on('data', (errChunk) => {
        console.error('[AudioWorker PS Error]:', errChunk.toString().trim());
      });

      this.proc.stdout?.on('data', (chunk) => {
        const text = chunk.toString();
        const lines = text.split(/\r?\n/);
        for (const line of lines) {
          const trimmed = line.trim();
          if (trimmed.startsWith('STATE:')) {
            const parts = trimmed.substring(6).split(':');
            if (parts.length >= 2) {
              const vol = parseInt(parts[0], 10);
              const mute = parts[1] === '1';
              if (!isNaN(vol)) {
                this.currentVolume = Math.max(0, Math.min(100, vol));
                this.isMuted = mute;
              }
            }
          } else if (trimmed.startsWith('MEDIA:')) {
            const raw = trimmed.substring(6);
            const parts = raw.split('~');
            if (parts.length >= 4 && parts[0].trim().length > 0) {
              this.cachedSmtcMedia = {
                title: parts[0] || '',
                artist: parts[1] || '',
                album: parts[2] || '',
                source_app: parts[3] || 'Media Player',
                playback_status: parts[4] || 'Playing',
                position: 0,
                duration: 0,
              };
            }
          } else if (trimmed === 'MEDIA_NONE') {
            this.cachedSmtcMedia = null;
          } else if (trimmed.startsWith('DEVICES:')) {
            const raw = trimmed.substring(8);
            if (!raw.startsWith('ERROR:') && raw.length > 0) {
              this.cachedDevices = raw.split(';;').map((item: string) => {
                const parts = item.split('~');
                return {
                  id: parts[0] || 'default',
                  name: parts[1] || 'Audio Device',
                  is_default: parts[2] === '1',
                };
              });
            }
          } else if (trimmed === 'AUDIO_READY') {
            this.isReady = true;
            this.proc?.stdin?.write('G:\n');
            this.proc?.stdin?.write('L:\n');
            this.proc?.stdin?.write('S:\n');

            if (!this.pollInterval) {
              this.pollInterval = setInterval(() => {
                if (this.isReady && this.proc?.stdin?.writable) {
                  this.proc.stdin.write('G:\n');
                  this.proc.stdin.write('S:\n');
                }
              }, 1000);
            }
          }
        }
      });

      this.proc.stdin?.write(psScript + '\n');
    } catch (err) {
      console.error('[AudioWorker] Init error:', err);
    }
  }

  public cachedDevices: AudioDevice[] = [];
  public cachedSmtcMedia: MediaInfo | null = null;

  public setVolume(level: number) {
    this.currentVolume = level;
    this.isMuted = false;
    const fraction = (level / 100).toFixed(4);
    if (this.isReady && this.proc?.stdin?.writable) {
      this.proc.stdin.write(`V:${fraction}\n`);
    }
  }

  public setMute(mute: boolean) {
    this.isMuted = mute;
    if (this.isReady && this.proc?.stdin?.writable) {
      this.proc.stdin.write(`M:${mute ? '1' : '0'}\n`);
    }
  }

  public setAudioDevice(deviceId: string) {
    this.currentDeviceId = deviceId;
    console.log(`[AudioWorker] Setting default audio device to: ${deviceId}`);
    if (this.isReady && this.proc?.stdin?.writable) {
      this.proc.stdin.write(`D:${deviceId}\n`);
    }
  }

  public refreshDevices() {
    if (this.isReady && this.proc?.stdin?.writable) {
      this.proc.stdin.write('L:\n');
    }
  }

  public refreshSmtcMedia() {
    if (this.isReady && this.proc?.stdin?.writable) {
      this.proc.stdin.write('S:\n');
    }
  }

  public getSmtcMedia(): MediaInfo | null {
    return this.cachedSmtcMedia;
  }

  public getState(): { volume: number; isMuted: boolean } {
    return { volume: this.currentVolume, isMuted: this.isMuted };
  }
}

export class WindowsDriver {
  private audioWorker: AudioWorker = new AudioWorker();

  constructor() {
    this.refreshVolume().catch(() => { });
  }



  public lockWorkStation(): boolean {
    try {
      return LockWorkStation();
    } catch (err) {
      console.error('[WindowsDriver] LockWorkStation error:', err);
      return false;
    }
  }

  public sleep(): boolean {
    try {
      console.log('[WindowsDriver 🌙] Initiating workstation sleep...');

      // 1. Reset any continuous execution state requests (clears sleep prevention holds)
      try {
        SetThreadExecutionState(0x80000000); // ES_CONTINUOUS
      } catch (_) {}

      // 2. Lock workstation for privacy and security
      try {
        LockWorkStation();
      } catch (_) {}

      // 3. For Modern Standby (S0 Low Power Idle) systems:
      // Turn off displays to immediately transition hardware to S0 idle state
      try {
        const HWND_BROADCAST = 0xffff;
        const WM_SYSCOMMAND = 0x0112;
        const SC_MONITORPOWER = 0xf170;
        SendNotifyMessageW(HWND_BROADCAST, WM_SYSCOMMAND, SC_MONITORPOWER, 2);
      } catch (err) {
        console.warn('[WindowsDriver] SendNotifyMessageW monitor off failed:', err);
      }

      // 4. Also trigger SetSuspendState for traditional ACPI S3/S4 hardware
      try {
        SetSuspendState(false, true, false);
      } catch (err) {
        console.warn('[WindowsDriver] SetSuspendState failed or S3 unsupported:', err);
      }

      return true;
    } catch (err) {
      console.error('[WindowsDriver] Sleep error:', err);
      return false;
    }
  }

  public shutdown(delaySeconds: number = 0, force: boolean = true): boolean {
    try {
      return InitiateSystemShutdownExW(null, null, delaySeconds, force, false, 0);
    } catch (err) {
      console.error('[WindowsDriver] Shutdown error:', err);
      return false;
    }
  }

  public abortShutdown(): boolean {
    try {
      exec('shutdown /a');
      return true;
    } catch (err) {
      console.error('[WindowsDriver] Abort shutdown error:', err);
      return false;
    }
  }


  public getActiveWindow(): string {
    try {
      const hWnd = GetForegroundWindow();
      if (!hWnd) return '';

      const buf = new Uint16Array(256);
      const len = GetWindowTextW(hWnd, buf, 256);
      if (len > 0) {
        return Buffer.from(buf.buffer, 0, len * 2).toString('utf16le');
      }
    } catch (err) {
      console.error('[WindowsDriver] GetActiveWindow error:', err);
    }
    return '';
  }

  private lastMediaActionTime: number = 0;

  // --- Media & Keystroke Injection (YouTube + Spotify + System) ---

  public mediaPlayPause(): void {
    const now = Date.now();
    if (now - this.lastMediaActionTime < 300) {
      return; // Debounce rapid double triggers
    }
    this.lastMediaActionTime = now;

    const active = this.getActiveWindow().toLowerCase();
    const isBrowser = active.includes('youtube') || active.includes('chrome') || active.includes('edge') || active.includes('brave') || active.includes('firefox');

    if (isBrowser) {
      // Single YouTube 'K' keypress
      this.injectYouTubeKey(0x4B, false);
    } else {
      // Single System hardware media toggle
      this.pulseKey(VK_MEDIA_PLAY_PAUSE);
    }
  }

  public mediaNext(): void {
    const now = Date.now();
    if (now - this.lastMediaActionTime < 250) return;
    this.lastMediaActionTime = now;

    const active = this.getActiveWindow().toLowerCase();
    if (active.includes('youtube') || active.includes('chrome') || active.includes('edge') || active.includes('brave') || active.includes('firefox')) {
      this.injectYouTubeKey(0x4E, true); // 'N' with Shift (Next YouTube video)
    } else {
      this.pulseKey(VK_MEDIA_NEXT_TRACK);
    }
  }

  public mediaPrev(): void {
    const now = Date.now();
    if (now - this.lastMediaActionTime < 250) return;
    this.lastMediaActionTime = now;

    const active = this.getActiveWindow().toLowerCase();
    if (active.includes('youtube') || active.includes('chrome') || active.includes('edge') || active.includes('brave') || active.includes('firefox')) {
      this.injectYouTubeKey(0x50, true); // 'P' with Shift (Prev YouTube video)
    } else {
      this.pulseKey(VK_MEDIA_PREV_TRACK);
    }
  }

  public mediaSeek(seconds: number): void {
    const now = Date.now();
    if (now - this.lastMediaActionTime < 200) return;
    this.lastMediaActionTime = now;

    const active = this.getActiveWindow().toLowerCase();
    const isBrowser = active.includes('youtube') || active.includes('chrome') || active.includes('edge') || active.includes('brave') || active.includes('firefox');

    if (seconds > 0) {
      // Seek Forward (+5s -> Right Arrow)
      if (isBrowser) {
        this.injectYouTubeKey(VK_RIGHT, false);
      } else {
        this.pulseKey(VK_RIGHT);
      }
    } else {
      // Seek Backward (-5s -> Left Arrow)
      if (isBrowser) {
        this.injectYouTubeKey(VK_LEFT, false);
      } else {
        this.pulseKey(VK_LEFT);
      }
    }
  }

  private injectYouTubeKey(vkCode: number, withShift: boolean): void {
    try {
      const hWnd = GetForegroundWindow();
      if (hWnd) {
        const targetThread = GetWindowThreadProcessId(hWnd, null);
        const currentThread = GetCurrentThreadId();
        AttachThreadInput(currentThread, targetThread, true);
        SetForegroundWindow(hWnd);

        if (withShift) {
          keybd_event(VK_SHIFT, 0, 0, 0);
        }

        keybd_event(vkCode, 0, 0, 0);
        keybd_event(vkCode, 0, KEYEVENTF_KEYUP, 0);

        if (withShift) {
          keybd_event(VK_SHIFT, 0, KEYEVENTF_KEYUP, 0);
        }

        AttachThreadInput(currentThread, targetThread, false);
      }
    } catch (err) {
      console.error('[WindowsDriver] injectYouTubeKey error:', err);
    }
  }

  public pulseKey(vk: number): void {
    try {
      keybd_event(vk, 0, 0, 0);
      keybd_event(vk, 0, KEYEVENTF_KEYUP, 0);
    } catch (err) {
      console.error('[WindowsDriver] pulseKey error:', err);
    }
  }

  // --- Virtual Mouse & Trackpad Control ---

  public mouseMove(dx: number, dy: number): void {
    try {
      mouse_event(MOUSEEVENTF_MOVE, Math.round(dx), Math.round(dy), 0, 0);
    } catch (err) {
      console.error('[WindowsDriver] mouseMove error:', err);
    }
  }

  public mouseClick(button: 'left' | 'right' | 'middle' = 'left', isDouble: boolean = false): void {
    try {
      let downFlag = MOUSEEVENTF_LEFTDOWN;
      let upFlag = MOUSEEVENTF_LEFTUP;

      if (button === 'right') {
        downFlag = MOUSEEVENTF_RIGHTDOWN;
        upFlag = MOUSEEVENTF_RIGHTUP;
      } else if (button === 'middle') {
        downFlag = MOUSEEVENTF_MIDDLEDOWN;
        upFlag = MOUSEEVENTF_MIDDLEUP;
      }

      mouse_event(downFlag, 0, 0, 0, 0);
      mouse_event(upFlag, 0, 0, 0, 0);

      if (isDouble) {
        setTimeout(() => {
          mouse_event(downFlag, 0, 0, 0, 0);
          mouse_event(upFlag, 0, 0, 0, 0);
        }, 50);
      }
    } catch (err) {
      console.error('[WindowsDriver] mouseClick error:', err);
    }
  }

  public mouseDown(button: 'left' | 'right' | 'middle' = 'left'): void {
    try {
      let downFlag = MOUSEEVENTF_LEFTDOWN;
      if (button === 'right') downFlag = MOUSEEVENTF_RIGHTDOWN;
      else if (button === 'middle') downFlag = MOUSEEVENTF_MIDDLEDOWN;
      mouse_event(downFlag, 0, 0, 0, 0);
    } catch (err) {
      console.error('[WindowsDriver] mouseDown error:', err);
    }
  }

  public mouseUp(button: 'left' | 'right' | 'middle' = 'left'): void {
    try {
      let upFlag = MOUSEEVENTF_LEFTUP;
      if (button === 'right') upFlag = MOUSEEVENTF_RIGHTUP;
      else if (button === 'middle') upFlag = MOUSEEVENTF_MIDDLEUP;
      mouse_event(upFlag, 0, 0, 0, 0);
    } catch (err) {
      console.error('[WindowsDriver] mouseUp error:', err);
    }
  }

  public mouseScroll(dy: number): void {
    try {
      // Standard Windows WHEEL_DELTA is 120
      const wheelDelta = Math.round(dy * 120);
      mouse_event(MOUSEEVENTF_WHEEL, 0, 0, wheelDelta, 0);
    } catch (err) {
      console.error('[WindowsDriver] mouseScroll error:', err);
    }
  }

  // --- Remote Keyboard & Text Injection ---

  public injectText(text: string): void {
    try {
      for (let i = 0; i < text.length; i++) {
        const charCode = text.charCodeAt(i);
        keybd_event(0, charCode, KEYEVENTF_UNICODE, 0);
        keybd_event(0, charCode, KEYEVENTF_UNICODE | KEYEVENTF_KEYUP, 0);
      }
    } catch (err) {
      console.error('[WindowsDriver] injectText error:', err);
    }
  }

  public injectKey(key: string, modifiers: string[] = []): void {
    try {
      const lowerKey = key.toLowerCase();
      const vk = SPECIAL_KEYS[lowerKey] || key.toUpperCase().charCodeAt(0);

      const hasCtrl = modifiers.includes('ctrl') || modifiers.includes('control');
      const hasShift = modifiers.includes('shift');
      const hasAlt = modifiers.includes('alt');
      const hasWin = modifiers.includes('win') || modifiers.includes('meta');

      if (hasCtrl) keybd_event(VK_CONTROL, 0, 0, 0);
      if (hasShift) keybd_event(VK_SHIFT, 0, 0, 0);
      if (hasAlt) keybd_event(VK_MENU, 0, 0, 0);
      if (hasWin) keybd_event(0x5B, 0, 0, 0);

      keybd_event(vk, 0, 0, 0);
      keybd_event(vk, 0, KEYEVENTF_KEYUP, 0);

      if (hasWin) keybd_event(0x5B, 0, KEYEVENTF_KEYUP, 0);
      if (hasAlt) keybd_event(VK_MENU, 0, KEYEVENTF_KEYUP, 0);
      if (hasShift) keybd_event(VK_SHIFT, 0, KEYEVENTF_KEYUP, 0);
      if (hasCtrl) keybd_event(VK_CONTROL, 0, KEYEVENTF_KEYUP, 0);
    } catch (err) {
      console.error('[WindowsDriver] injectKey error:', err);
    }
  }

  // --- Universal LAN Clipboard Synchronization ---

  public setClipboard(text: string): void {
    try {
      clipboard.writeText(text);
    } catch (err) {
      console.error('[WindowsDriver] setClipboard error:', err);
    }
  }

  public getClipboard(): string {
    try {
      return clipboard.readText();
    } catch (err) {
      console.error('[WindowsDriver] getClipboard error:', err);
      return '';
    }
  }

  // --- Audio Volume & Endpoint Control via Persistent CoreAudio Worker ---

  public async setVolume(level: number): Promise<void> {
    const clamped = Math.max(0, Math.min(100, Math.round(level)));
    this.audioWorker.setVolume(clamped);
  }

  public async setMute(mute: boolean): Promise<void> {
    this.audioWorker.setMute(mute);
  }

  public async getAudioDevices(): Promise<AudioDevice[]> {
    this.audioWorker.refreshDevices();
    if (this.audioWorker.cachedDevices.length > 0) {
      return this.audioWorker.cachedDevices;
    }
    // Brief wait if worker is initializing on first launch
    await new Promise((r) => setTimeout(r, 200));
    return this.audioWorker.cachedDevices.length > 0
      ? this.audioWorker.cachedDevices
      : [{ id: 'default', name: 'Default Audio Device', is_default: true }];
  }

  public async setAudioDevice(deviceId: string): Promise<boolean> {
    console.log(`[WindowsDriver] Setting default audio device to: ${deviceId}`);
    this.audioWorker.setAudioDevice(deviceId);
    return true;
  }

  public async toggleMute(): Promise<void> {
    await this.setMute(!this.audioWorker.isMuted);
  }

  public async getVolume(): Promise<{ volume: number; isMuted: boolean }> {
    return this.audioWorker.getState();
  }

  public getActiveMediaInfo(): MediaInfo | null {
    // 1. Prioritize WinRT SMTC (true background media tracking across Spotify, Apple Music, Chrome, Firefox, VLC)
    const smtc = this.audioWorker.getSmtcMedia();
    if (smtc && smtc.title.trim().length > 0) {
      return smtc;
    }

    // 2. Fallback to active window title sniffing only when SMTC has no active session
    const activeApp = this.getActiveWindow();
    if (!activeApp) return null;

    let sourceApp = 'System';
    let title = activeApp;

    if (activeApp.includes('YouTube') || activeApp.includes('Chrome') || activeApp.includes('Edge')) {
      sourceApp = 'YouTube';
      title = activeApp.replace(/ - YouTube.*/i, '').trim();
    } else if (activeApp.includes('Spotify')) {
      sourceApp = 'Spotify';
      title = activeApp.replace(/ - Spotify.*/i, '').trim();
    }

    return {
      title,
      artist: 'Playing on PC',
      album: '',
      source_app: sourceApp,
      playback_status: 'Playing',
      position: 0,
      duration: 0,
    };
  }

  public async refreshVolume(): Promise<{ volume: number; isMuted: boolean }> {
    return this.audioWorker.getState();
  }

  // --- Live Media Extraction via Active Window Hook ---

  public async getNowPlaying(): Promise<MediaInfo> {
    const smtc = this.audioWorker.getSmtcMedia();
    if (smtc && smtc.title.trim().length > 0) {
      return smtc;
    }

    const activeApp = this.getActiveWindow();
    let sourceApp = 'System';
    let title = activeApp;
    let artist = '';

    if (activeApp.includes('YouTube') || activeApp.includes('Chrome') || activeApp.includes('Edge')) {
      sourceApp = 'YouTube';
      title = activeApp.replace(/ - YouTube.*/i, '').trim();
    } else if (activeApp.includes('Spotify')) {
      sourceApp = 'Spotify';
      title = activeApp.replace(/ - Spotify.*/i, '').trim();
    }

    return {
      title,
      artist,
      album: '',
      source_app: sourceApp,
      playback_status: 'Playing',
      position: 0,
      duration: 0,
    };
  }

  // --- Screen Capture Preview via Electron DesktopCapturer ---
  private lastCaptureTime = 0;
  private cachedPreview: { base64Image: string; width: number; height: number } = { base64Image: '', width: 480, height: 270 };

  public async captureScreenPreview(): Promise<{ base64Image: string; width: number; height: number }> {
    const now = Date.now();
    // Cache for 350ms to prevent duplicate concurrent capture calls from choking the GPU/CPU
    if (now - this.lastCaptureTime < 350 && this.cachedPreview.base64Image) {
      return this.cachedPreview;
    }

    try {
      const sources = await desktopCapturer.getSources({
        types: ['screen'],
        thumbnailSize: { width: 480, height: 270 },
      });

      if (sources.length > 0) {
        const thumbnail = sources[0].thumbnail;
        // High compression JPEG (60% quality) is lightweight (~20-30KB) and fast
        const base64 = thumbnail.toJPEG(60).toString('base64');
        this.lastCaptureTime = now;
        this.cachedPreview = {
          base64Image: base64,
          width: 480,
          height: 270,
        };
        return this.cachedPreview;
      }
    } catch (err) {
      console.error('[WindowsDriver] Screen capture error:', err);
    }

    return this.cachedPreview;
  }

  // --- Process & Application Launching ---

  public launchApp(appId: string): boolean {
    const ALLOWED_APPS: Record<string, string> = {
      chrome: 'start chrome',
      spotify: 'start spotify:',
      steam: 'start steam:',
      terminal: 'start wt.exe',
      taskmgr: 'start taskmgr.exe',
      vscode: 'start code',
      calc: 'start calc.exe',
      explorer: 'start explorer.exe',
      notepad: 'start notepad.exe',
    };

    const target = ALLOWED_APPS[appId.toLowerCase()];
    if (target) {
      exec(target, { shell: 'cmd.exe' });
      console.log(`[WindowsDriver] 🚀 Launched application: ${appId}`);
      return true;
    }
    console.warn(`[WindowsDriver] App ID not allowlisted: ${appId}`);
    return false;
  }

  // --- Task Switcher & Window Management ---

  public async getWindowList(): Promise<Array<{ id: number; title: string; process: string }>> {
    try {
      const cmd = `Get-Process | Where-Object { $_.MainWindowTitle -and $_.MainWindowHandle -ne 0 } | Select-Object -Property @{N='id';E={$_.MainWindowHandle.ToInt64()}}, @{N='title';E={$_.MainWindowTitle}}, @{N='process';E={$_.ProcessName}} | ConvertTo-Json -Compress`;
      const { stdout } = await execAsync(`powershell.exe -NoProfile -NonInteractive -Command "${cmd}"`);
      if (!stdout || !stdout.trim()) return [];
      const parsed = JSON.parse(stdout.trim());
      const list = Array.isArray(parsed) ? parsed : [parsed];
      return list
        .map((item: any) => ({
          id: Number(item.id),
          title: String(item.title || ''),
          process: String(item.process || ''),
        }))
        .filter((w: any) => w.title.trim().length > 0);
    } catch (err) {
      console.error('[WindowsDriver] getWindowList error:', err);
      return [];
    }
  }

  public focusWindow(hWnd: number): boolean {
    try {
      if (!hWnd) return false;
      ShowWindow(hWnd, 9); // SW_RESTORE = 9
      const targetThread = GetWindowThreadProcessId(hWnd, null);
      const currentThread = GetCurrentThreadId();
      AttachThreadInput(currentThread, targetThread, true);
      const res = SetForegroundWindow(hWnd);
      AttachThreadInput(currentThread, targetThread, false);
      console.log(`[WindowsDriver] 🔲 Focused window handle: ${hWnd} (success=${res})`);
      return Boolean(res);
    } catch (e) {
      console.error('[WindowsDriver] focusWindow error:', e);
      return false;
    }
  }
}
