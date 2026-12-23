using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Text;
using PcController.WinUI.Models;
using Windows.Media.Control;

namespace PcController.Agent.Drivers;

/// <summary>
/// 100% Native Windows Driver using Win32 P/Invoke, CoreAudio COM Interop, WinRT SMTC, and GDI+ screen capture.
/// Zero PowerShell process spawning and zero idle WinRT polling when no clients/UI are active.
/// </summary>
public sealed class WindowsDriver : IDisposable
{
    #region Win32 P/Invoke Declarations

    private const uint KEYEVENTF_EXTENDEDKEY = 0x0001;
    private const uint KEYEVENTF_KEYUP = 0x0002;
    private const uint KEYEVENTF_UNICODE = 0x0004;

    private const uint MOUSEEVENTF_MOVE = 0x0001;
    private const uint MOUSEEVENTF_LEFTDOWN = 0x0002;
    private const uint MOUSEEVENTF_LEFTUP = 0x0004;
    private const uint MOUSEEVENTF_RIGHTDOWN = 0x0008;
    private const uint MOUSEEVENTF_RIGHTUP = 0x0010;
    private const uint MOUSEEVENTF_MIDDLEDOWN = 0x0020;
    private const uint MOUSEEVENTF_MIDDLEUP = 0x0040;
    private const uint MOUSEEVENTF_WHEEL = 0x0800;

    private const byte VK_SHIFT = 0x10;
    private const byte VK_CONTROL = 0x11;
    private const byte VK_MENU = 0x12; // Alt
    private const byte VK_LWIN = 0x5B;
    private const byte VK_LEFT = 0x25;
    private const byte VK_RIGHT = 0x27;
    private const byte VK_MEDIA_NEXT_TRACK = 0xB0;
    private const byte VK_MEDIA_PREV_TRACK = 0xB1;
    private const byte VK_MEDIA_STOP = 0xB2;
    private const byte VK_MEDIA_PLAY_PAUSE = 0xB3;

    private const uint CF_DIB = 8;
    private const uint CF_UNICODETEXT = 13;
    private const uint GMEM_MOVEABLE = 0x0002;
    private const int SW_RESTORE = 9;
    private const int SM_CXSCREEN = 0;
    private const int SM_CYSCREEN = 1;
    private const uint ES_CONTINUOUS = 0x80000000;
    private const uint WM_SYSCOMMAND = 0x0112;
    private const uint SC_MONITORPOWER = 0xF170;

    private delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern bool LockWorkStation();

    [DllImport("user32.dll")]
    private static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowTextW(IntPtr hWnd, StringBuilder lpString, int nMaxCount);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowTextLengthW(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern bool IsWindowVisible(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

    [DllImport("user32.dll")]
    private static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);

    [DllImport("user32.dll")]
    private static extern bool SetForegroundWindow(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern bool BringWindowToTop(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

    [DllImport("user32.dll")]
    private static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);

    [DllImport("user32.dll")]
    private static extern void mouse_event(uint dwFlags, int dx, int dy, int dwData, UIntPtr dwExtraInfo);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern short VkKeyScanW(char ch);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool SendNotifyMessageW(IntPtr hWnd, uint msg, UIntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern int GetSystemMetrics(int nIndex);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool OpenClipboard(IntPtr hWndNewOwner);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool CloseClipboard();

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool EmptyClipboard();

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr GetClipboardData(uint uFormat);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr SetClipboardData(uint uFormat, IntPtr hMem);

    [DllImport("user32.dll")]
    private static extern bool IsClipboardFormatAvailable(uint format);

    [DllImport("kernel32.dll")]
    private static extern uint GetCurrentThreadId();

    [DllImport("kernel32.dll")]
    private static extern uint SetThreadExecutionState(uint esFlags);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr GlobalAlloc(uint uFlags, UIntPtr dwBytes);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr GlobalLock(IntPtr hMem);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GlobalUnlock(IntPtr hMem);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GetSystemTimes(out FILETIME idleTime, out FILETIME kernelTime, out FILETIME userTime);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GlobalMemoryStatusEx(ref MEMORYSTATUSEX lpBuffer);

    [DllImport("powrprof.dll", SetLastError = true)]
    private static extern bool SetSuspendState(bool bHibernate, bool bForce, bool bWakeupEventsDisabled);

    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool InitiateSystemShutdownExW(
        string? lpMachineName,
        string? lpMessage,
        uint dwTimeout,
        bool bForceAppsClosed,
        bool bRebootAfterShutdown,
        uint dwReason);

    [DllImport("advapi32.dll", SetLastError = true)]
    private static extern bool OpenProcessToken(IntPtr processHandle, uint desiredAccess, out IntPtr tokenHandle);

    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool LookupPrivilegeValueW(string? lpSystemName, string lpName, out LUID lpLuid);

    [DllImport("advapi32.dll", SetLastError = true)]
    private static extern bool AdjustTokenPrivileges(
        IntPtr tokenHandle,
        bool disableAllPrivileges,
        ref TOKEN_PRIVILEGES newState,
        uint bufferLength,
        IntPtr previousState,
        IntPtr returnLength);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool CloseHandle(IntPtr hObject);

    [DllImport("ole32.dll")]
    private static extern int PropVariantClear(ref PropVariant pvar);

    [StructLayout(LayoutKind.Sequential)]
    private struct FILETIME
    {
        public uint dwLowDateTime;
        public uint dwHighDateTime;
        public ulong ToUInt64() => ((ulong)dwHighDateTime << 32) | dwLowDateTime;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct MEMORYSTATUSEX
    {
        public uint dwLength;
        public uint dwMemoryLoad;
        public ulong ullTotalPhys;
        public ulong ullAvailPhys;
        public ulong ullTotalPageFile;
        public ulong ullAvailPageFile;
        public ulong ullTotalVirtual;
        public ulong ullAvailVirtual;
        public ulong ullAvailExtendedVirtual;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct LUID
    {
        public uint LowPart;
        public int HighPart;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct TOKEN_PRIVILEGES
    {
        public uint PrivilegeCount;
        public LUID Luid;
        public uint Attributes;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct INPUT
    {
        public uint type;
        public InputUnion u;
    }

    [StructLayout(LayoutKind.Explicit)]
    private struct InputUnion
    {
        [FieldOffset(0)] public MOUSEINPUT mi;
        [FieldOffset(0)] public KEYBDINPUT ki;
        [FieldOffset(0)] public HARDWAREINPUT hi;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct MOUSEINPUT
    {
        public int dx;
        public int dy;
        public uint mouseData;
        public uint dwFlags;
        public uint time;
        public UIntPtr dwExtraInfo;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct KEYBDINPUT
    {
        public ushort wVk;
        public ushort wScan;
        public uint dwFlags;
        public uint time;
        public UIntPtr dwExtraInfo;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct HARDWAREINPUT
    {
        public uint uMsg;
        public ushort wParamL;
        public ushort wParamH;
    }

    #endregion

    #region CoreAudio COM Interop

    [ComImport, Guid("870AF99C-171D-4F9E-AF0D-E63DF40C2BC9")]
    private class CPolicyConfigClient { }

    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    private class MMDeviceEnumeratorComObject { }

    [Guid("F8679F50-850A-41CF-9C72-430F290290C8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IPolicyConfig
    {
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
    private interface IMMDevice
    {
        [PreserveSig] int Activate(ref Guid id, int clsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface);
        [PreserveSig] int OpenPropertyStore(int stgmAccess, out IPropertyStore ppProperties);
        [PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string ppstrId);
        [PreserveSig] int GetState(out int pdwState);
    }

    [Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IPropertyStore
    {
        [PreserveSig] int GetCount(out int cProps);
        [PreserveSig] int GetAt(int iProp, out PropertyKey pkey);
        [PreserveSig] int GetValue(ref PropertyKey key, out PropVariant pv);
        [PreserveSig] int SetValue(ref PropertyKey key, ref PropVariant propvar);
        [PreserveSig] int Commit();
    }

    [StructLayout(LayoutKind.Sequential, Pack = 4)]
    private struct PropertyKey
    {
        public Guid fmtid;
        public int pid;
    }

    [StructLayout(LayoutKind.Explicit)]
    private struct PropVariant
    {
        [FieldOffset(0)] public short vt;
        [FieldOffset(8)] public IntPtr pwszVal;
        [FieldOffset(16)] public IntPtr pad;
    }

    [Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDeviceCollection
    {
        [PreserveSig] int GetCount(out int pcDevices);
        [PreserveSig] int Item(int nDevice, out IMMDevice ppDevice);
    }

    [Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDeviceEnumerator
    {
        [PreserveSig] int EnumAudioEndpoints(int dataFlow, int dwStateMask, out IMMDeviceCollection ppDevices);
        [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppDevice);
        [PreserveSig] int GetDevice([MarshalAs(UnmanagedType.LPWStr)] string pwstrId, out IMMDevice ppDevice);
        [PreserveSig] int RegisterEndpointNotificationCallback(IntPtr pClient);
        [PreserveSig] int UnregisterEndpointNotificationCallback(IntPtr pClient);
    }

    [Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IAudioEndpointVolume
    {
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

    private static readonly PropertyKey PkeyDeviceFriendlyName = new()
    {
        fmtid = new Guid("a45c254e-df1c-4efd-8020-67d146a850e0"),
        pid = 14
    };

    #endregion

    private static readonly Dictionary<string, (byte Vk, bool Extended)> SpecialKeys = new(StringComparer.OrdinalIgnoreCase)
    {
        ["enter"] = (0x0D, false),
        ["return"] = (0x0D, false),
        ["backspace"] = (0x08, false),
        ["tab"] = (0x09, false),
        ["escape"] = (0x1B, false),
        ["esc"] = (0x1B, false),
        ["space"] = (0x20, false),
        ["win"] = (VK_LWIN, true),
        ["meta"] = (VK_LWIN, true),
        ["up"] = (0x26, true),
        ["down"] = (0x28, true),
        ["left"] = (0x25, true),
        ["right"] = (0x27, true),
        ["delete"] = (0x2E, true),
        ["del"] = (0x2E, true),
        ["insert"] = (0x2D, true),
        ["home"] = (0x24, true),
        ["end"] = (0x23, true),
        ["pageup"] = (0x21, true),
        ["pagedown"] = (0x22, true),
        ["printscreen"] = (0x2C, true),
        ["prtsc"] = (0x2C, true),
        ["f1"] = (0x70, false),
        ["f2"] = (0x71, false),
        ["f3"] = (0x72, false),
        ["f4"] = (0x73, false),
        ["f5"] = (0x74, false),
        ["f6"] = (0x75, false),
        ["f7"] = (0x76, false),
        ["f8"] = (0x77, false),
        ["f9"] = (0x78, false),
        ["f10"] = (0x79, false),
        ["f11"] = (0x7A, false),
        ["f12"] = (0x7B, false),
        ["playpause"] = (VK_MEDIA_PLAY_PAUSE, false),
        ["next"] = (VK_MEDIA_NEXT_TRACK, false),
        ["prev"] = (VK_MEDIA_PREV_TRACK, false),
        ["stop"] = (VK_MEDIA_STOP, false),
        ["mute"] = (0xAD, false),
        ["volup"] = (0xAF, false),
        ["voldown"] = (0xAE, false)
    };

    private static readonly Dictionary<string, string> AllowedApps = new(StringComparer.OrdinalIgnoreCase)
    {
        ["chrome"] = "chrome.exe",
        ["spotify"] = "spotify:",
        ["steam"] = "steam:",
        ["terminal"] = "wt.exe",
        ["taskmgr"] = "taskmgr.exe",
        ["vscode"] = "code",
        ["calc"] = "calc.exe",
        ["explorer"] = "explorer.exe",
        ["notepad"] = "notepad.exe"
    };

    private readonly object _audioLock = new();
    private readonly object _captureLock = new();
    private readonly object _cpuLock = new();
    private readonly CancellationTokenSource _cts = new();

    private ulong _prevIdleTime;
    private ulong _prevKernelTime;
    private ulong _prevUserTime;
    private bool _hasCpuSample;

    private long _lastMediaActionMs;
    private long _lastCaptureMs;
    private ScreenPreviewResult _cachedPreview = new();
    private volatile MediaInfo? _cachedSmtcMedia;
    private GlobalSystemMediaTransportControlsSessionManager? _smtcManager;
    private bool _smtcInitFailed;

    /// <summary>
    /// When set and returns false, WinRT SMTC polling sleeps completely with zero allocations.
    /// </summary>
    public Func<bool>? ShouldPollSmtc { get; set; }

    public WindowsDriver()
    {
        _ = GetCpuUsage();
        _ = Task.Run(() => SmtcLoopAsync(_cts.Token));
    }

    public void Dispose()
    {
        _cts.Cancel();
        _cts.Dispose();
    }

    #region System Telemetry (CPU / RAM / Active Window)

    public int GetCpuUsage()
    {
        lock (_cpuLock)
        {
            if (!GetSystemTimes(out var idleFt, out var kernelFt, out var userFt))
                return 0;

            ulong idle = idleFt.ToUInt64();
            ulong kernel = kernelFt.ToUInt64();
            ulong user = userFt.ToUInt64();

            if (!_hasCpuSample)
            {
                _prevIdleTime = idle;
                _prevKernelTime = kernel;
                _prevUserTime = user;
                _hasCpuSample = true;
                return 0;
            }

            ulong idleDiff = idle - _prevIdleTime;
            ulong kernelDiff = kernel - _prevKernelTime;
            ulong userDiff = user - _prevUserTime;

            _prevIdleTime = idle;
            _prevKernelTime = kernel;
            _prevUserTime = user;

            ulong total = kernelDiff + userDiff;
            if (total == 0) return 0;

            double busy = total > idleDiff ? (double)(total - idleDiff) / total : 0.0;
            return Math.Clamp((int)Math.Round(busy * 100.0), 0, 100);
        }
    }

    public int GetRamUsage()
    {
        var mem = new MEMORYSTATUSEX { dwLength = (uint)Marshal.SizeOf<MEMORYSTATUSEX>() };
        if (GlobalMemoryStatusEx(ref mem) && mem.ullTotalPhys > 0)
        {
            return Math.Clamp((int)mem.dwMemoryLoad, 0, 100);
        }
        return 0;
    }

    public string GetActiveWindow()
    {
        try
        {
            var hWnd = GetForegroundWindow();
            if (hWnd == IntPtr.Zero) return string.Empty;

            var sb = new StringBuilder(512);
            int len = GetWindowTextW(hWnd, sb, sb.Capacity);
            return len > 0 ? sb.ToString() : string.Empty;
        }
        catch
        {
            return string.Empty;
        }
    }

    #endregion

    #region Power Management

    public bool LockWorkStationNative()
    {
        try
        {
            return LockWorkStation();
        }
        catch
        {
            return false;
        }
    }

    public bool Sleep()
    {
        try
        {
            try { SetThreadExecutionState(ES_CONTINUOUS); } catch { }
            try { LockWorkStation(); } catch { }
            try { SendNotifyMessageW(new IntPtr(0xFFFF), WM_SYSCOMMAND, new UIntPtr(SC_MONITORPOWER), new IntPtr(2)); } catch { }
            try { SetSuspendState(false, true, false); } catch { }
            return true;
        }
        catch
        {
            return false;
        }
    }

    public bool Shutdown(int delaySeconds = 0, bool force = true)
    {
        try
        {
            EnableShutdownPrivilege();
            var ok = InitiateSystemShutdownExW(null, null, (uint)Math.Max(0, delaySeconds), force, false, 0);
            if (!ok)
            {
                var args = $"/s /t {Math.Max(0, delaySeconds)}" + (force ? " /f" : string.Empty);
                Process.Start(new ProcessStartInfo("shutdown.exe", args)
                {
                    CreateNoWindow = true,
                    UseShellExecute = false
                });
                return true;
            }
            return true;
        }
        catch
        {
            return false;
        }
    }

    private static void EnableShutdownPrivilege()
    {
        const uint TOKEN_ADJUST_PRIVILEGES = 0x0020;
        const uint TOKEN_QUERY = 0x0008;
        const uint SE_PRIVILEGE_ENABLED = 0x00000002;

        if (!OpenProcessToken(Process.GetCurrentProcess().Handle, TOKEN_ADJUST_PRIVILEGES | TOKEN_QUERY, out var token))
            return;

        try
        {
            if (LookupPrivilegeValueW(null, "SeShutdownPrivilege", out var luid))
            {
                var tp = new TOKEN_PRIVILEGES
                {
                    PrivilegeCount = 1,
                    Luid = luid,
                    Attributes = SE_PRIVILEGE_ENABLED
                };
                AdjustTokenPrivileges(token, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero);
            }
        }
        finally
        {
            CloseHandle(token);
        }
    }

    #endregion

    #region CoreAudio Native COM Control

    private static IAudioEndpointVolume? AcquireDefaultEndpointVolume()
    {
        try
        {
            var enumerator = (IMMDeviceEnumerator)new MMDeviceEnumeratorComObject();
            int hr = enumerator.GetDefaultAudioEndpoint(0, 1, out var dev);
            if (hr != 0 || dev == null)
            {
                hr = enumerator.GetDefaultAudioEndpoint(0, 0, out dev);
            }
            if (hr != 0 || dev == null) return null;

            var iid = typeof(IAudioEndpointVolume).GUID;
            hr = dev.Activate(ref iid, 23, IntPtr.Zero, out var obj);
            Marshal.ReleaseComObject(dev);
            Marshal.ReleaseComObject(enumerator);
            return hr == 0 ? obj as IAudioEndpointVolume : null;
        }
        catch
        {
            return null;
        }
    }

    public (int Volume, bool IsMuted) GetVolume()
    {
        lock (_audioLock)
        {
            IAudioEndpointVolume? epv = null;
            try
            {
                epv = AcquireDefaultEndpointVolume();
                if (epv != null)
                {
                    epv.GetMasterVolumeLevelScalar(out float level);
                    epv.GetMute(out bool muted);
                    return (Math.Clamp((int)Math.Round(level * 100f), 0, 100), muted);
                }
            }
            catch { }
            finally
            {
                if (epv != null) Marshal.ReleaseComObject(epv);
            }
            return (50, false);
        }
    }

    public void SetVolume(int level)
    {
        int clamped = Math.Clamp(level, 0, 100);
        lock (_audioLock)
        {
            IAudioEndpointVolume? epv = null;
            try
            {
                epv = AcquireDefaultEndpointVolume();
                if (epv != null)
                {
                    epv.SetMasterVolumeLevelScalar(clamped / 100f, Guid.Empty);
                    epv.SetMute(false, Guid.Empty);
                }
            }
            catch { }
            finally
            {
                if (epv != null) Marshal.ReleaseComObject(epv);
            }
        }
    }

    public void SetMute(bool muted)
    {
        lock (_audioLock)
        {
            IAudioEndpointVolume? epv = null;
            try
            {
                epv = AcquireDefaultEndpointVolume();
                epv?.SetMute(muted, Guid.Empty);
            }
            catch { }
            finally
            {
                if (epv != null) Marshal.ReleaseComObject(epv);
            }
        }
    }

    public void ToggleMute()
    {
        var (_, muted) = GetVolume();
        SetMute(!muted);
    }

    public List<AudioDevice> GetAudioDevices()
    {
        lock (_audioLock)
        {
            var result = new List<AudioDevice>();
            IMMDeviceEnumerator? enumerator = null;
            IMMDeviceCollection? collection = null;
            IMMDevice? defaultDev = null;
            try
            {
                enumerator = (IMMDeviceEnumerator)new MMDeviceEnumeratorComObject();
                int hr = enumerator.EnumAudioEndpoints(0, 1, out collection);
                if (hr != 0 || collection == null) return result;

                string defaultId = string.Empty;
                if (enumerator.GetDefaultAudioEndpoint(0, 0, out defaultDev) == 0 && defaultDev != null)
                {
                    defaultDev.GetId(out defaultId);
                }

                collection.GetCount(out int count);
                var key = PkeyDeviceFriendlyName;

                for (int i = 0; i < count; i++)
                {
                    IMMDevice? dev = null;
                    IPropertyStore? store = null;
                    try
                    {
                        if (collection.Item(i, out dev) != 0 || dev == null) continue;
                        dev.GetId(out var id);
                        string name = $"Audio Device {i + 1}";

                        if (dev.OpenPropertyStore(0, out store) == 0 && store != null)
                        {
                            if (store.GetValue(ref key, out var pv) == 0)
                            {
                                try
                                {
                                    if (pv.pwszVal != IntPtr.Zero)
                                    {
                                        name = Marshal.PtrToStringUni(pv.pwszVal) ?? name;
                                    }
                                }
                                finally
                                {
                                    PropVariantClear(ref pv);
                                }
                            }
                        }

                        result.Add(new AudioDevice
                        {
                            Id = id ?? $"dev_{i}",
                            Name = name,
                            IsDefault = string.Equals(id, defaultId, StringComparison.OrdinalIgnoreCase)
                        });
                    }
                    finally
                    {
                        if (store != null) Marshal.ReleaseComObject(store);
                        if (dev != null) Marshal.ReleaseComObject(dev);
                    }
                }
            }
            catch { }
            finally
            {
                if (defaultDev != null) Marshal.ReleaseComObject(defaultDev);
                if (collection != null) Marshal.ReleaseComObject(collection);
                if (enumerator != null) Marshal.ReleaseComObject(enumerator);
            }

            if (result.Count == 0)
            {
                result.Add(new AudioDevice { Id = "default", Name = "Default Audio Device", IsDefault = true });
            }

            return result;
        }
    }

    public bool SetAudioDevice(string? deviceId)
    {
        if (string.IsNullOrWhiteSpace(deviceId)) return false;
        lock (_audioLock)
        {
            IPolicyConfig? policy = null;
            try
            {
                policy = (IPolicyConfig)new CPolicyConfigClient();
                policy.SetDefaultEndpoint(deviceId, 0);
                policy.SetDefaultEndpoint(deviceId, 1);
                policy.SetDefaultEndpoint(deviceId, 2);
                return true;
            }
            catch
            {
                return false;
            }
            finally
            {
                if (policy != null) Marshal.ReleaseComObject(policy);
            }
        }
    }

    #endregion

    #region WinRT SMTC & Media Controls

    private async Task SmtcLoopAsync(CancellationToken ct)
    {
        while (!ct.IsCancellationRequested)
        {
            if (ShouldPollSmtc != null && !ShouldPollSmtc())
            {
                try { await Task.Delay(1500, ct); }
                catch (OperationCanceledException) { break; }
                continue;
            }

            if (_smtcManager == null && !_smtcInitFailed)
            {
                try
                {
                    _smtcManager = await GlobalSystemMediaTransportControlsSessionManager.RequestAsync();
                }
                catch
                {
                    _smtcInitFailed = true;
                    return;
                }
            }

            try
            {
                var session = _smtcManager?.GetCurrentSession();
                if (session != null)
                {
                    var props = await session.TryGetMediaPropertiesAsync();
                    var playback = session.GetPlaybackInfo();
                    var timeline = session.GetTimelineProperties();

                    string title = props?.Title ?? string.Empty;
                    if (!string.IsNullOrWhiteSpace(title))
                    {
                        string artist = props?.Artist ?? string.Empty;
                        string rawSource = string.IsNullOrWhiteSpace(session.SourceAppUserModelId)
                            ? "System"
                            : session.SourceAppUserModelId;
                        string sourceApp = NormalizeMediaSourceApp(rawSource, title);
                        string thumbKey = $"{title}|{artist}|{sourceApp}";
                        string? thumbB64 = _cachedThumbKey == thumbKey ? _cachedThumbBase64 : null;

                        if (_cachedThumbKey != thumbKey || _cachedThumbBase64 == null)
                        {
                            thumbB64 = await ExtractThumbnailBase64Async(props?.Thumbnail);
                            _cachedThumbKey = thumbKey;
                            _cachedThumbBase64 = thumbB64;
                        }

                        string statusStr = playback?.PlaybackStatus.ToString() ?? "Playing";
                        double durationSec = timeline?.EndTime.TotalSeconds ?? 0;
                        double posSec = timeline?.Position.TotalSeconds ?? 0;
                        if (string.Equals(statusStr, "Playing", StringComparison.OrdinalIgnoreCase) &&
                            timeline != null &&
                            timeline.LastUpdatedTime > DateTimeOffset.MinValue)
                        {
                            double rate = playback?.PlaybackRate ?? 1.0;
                            if (rate <= 0) rate = 1.0;
                            double elapsed = (DateTimeOffset.UtcNow - timeline.LastUpdatedTime).TotalSeconds;
                            if (elapsed > 0 && elapsed < 86400)
                            {
                                posSec += elapsed * rate;
                            }
                        }
                        if (posSec < 0) posSec = 0;
                        if (durationSec > 0 && posSec > durationSec) posSec = durationSec;

                        _cachedSmtcMedia = new MediaInfo
                        {
                            Title = title,
                            Artist = artist,
                            Album = props?.AlbumTitle ?? string.Empty,
                            SourceApp = sourceApp,
                            PlaybackStatus = statusStr,
                            Position = posSec,
                            Duration = durationSec,
                            ThumbnailBase64 = thumbB64,
                            RepeatMode = playback?.AutoRepeatMode?.ToString()?.ToLowerInvariant() ?? "none",
                            IsShuffle = playback?.IsShuffleActive ?? false
                        };
                    }
                    else
                    {
                        _cachedSmtcMedia = null;
                    }
                }
                else
                {
                    _cachedSmtcMedia = null;
                }
            }
            catch
            {
                _cachedSmtcMedia = null;
            }

            try
            {
                await Task.Delay(1200, ct);
            }
            catch (OperationCanceledException)
            {
                break;
            }
        }
    }

    private string? _cachedThumbKey;
    private string? _cachedThumbBase64;

    private static string NormalizeMediaSourceApp(string rawSource, string title)
    {
        var lower = rawSource.ToLowerInvariant();
        if (lower.Contains("spotify")) return "Spotify";
        if (lower.Contains("chrome")) return title.Contains("YouTube", StringComparison.OrdinalIgnoreCase) ? "YouTube" : "Chrome";
        if (lower.Contains("msedge") || lower.Contains("edge")) return title.Contains("YouTube", StringComparison.OrdinalIgnoreCase) ? "YouTube" : "Edge";
        if (lower.Contains("firefox")) return "Firefox";
        if (lower.Contains("brave")) return "Brave";
        if (lower.Contains("vlc")) return "VLC";
        if (lower.Contains("music")) return "Music";
        int bang = rawSource.IndexOf('!');
        string clean = bang > 0 ? rawSource[..bang] : rawSource;
        if (clean.EndsWith(".exe", StringComparison.OrdinalIgnoreCase))
            clean = clean[..^4];
        return string.IsNullOrWhiteSpace(clean) ? "PC Media" : clean;
    }

    private static bool HasTransparentCorners(Bitmap bmp)
    {
        int w = bmp.Width - 1;
        int h = bmp.Height - 1;
        return bmp.GetPixel(0, 0).A < 250 ||
               bmp.GetPixel(w, 0).A < 250 ||
               bmp.GetPixel(0, h).A < 250 ||
               bmp.GetPixel(w, h).A < 250;
    }

    private static async Task<string?> ExtractThumbnailBase64Async(Windows.Storage.Streams.IRandomAccessStreamReference? thumbRef)
    {
        if (thumbRef == null) return null;
        try
        {
            using var winrtStream = await thumbRef.OpenReadAsync();
            using var netStream = winrtStream.AsStreamForRead();
            using var original = new Bitmap(netStream);

            // Reject small favicons and transparent browser/app icons (Chrome, Edge, YouTube logo)
            if (original.Width < 120 || original.Height < 90)
                return null;
            if (Image.IsAlphaPixelFormat(original.PixelFormat) && HasTransparentCorners(original))
                return null;

            const int targetSize = 96;
            using var resized = new Bitmap(targetSize, targetSize);
            using (var g = Graphics.FromImage(resized))
            {
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                g.CompositingQuality = CompositingQuality.HighQuality;
                g.SmoothingMode = SmoothingMode.HighQuality;
                // Center-crop square
                int side = Math.Min(original.Width, original.Height);
                int sx = (original.Width - side) / 2;
                int sy = (original.Height - side) / 2;
                g.DrawImage(original, new Rectangle(0, 0, targetSize, targetSize), new Rectangle(sx, sy, side, side), GraphicsUnit.Pixel);
            }
            using var ms = new MemoryStream();
            var jpegEncoder = ImageCodecInfo.GetImageEncoders().FirstOrDefault(c => c.FormatID == ImageFormat.Jpeg.Guid);
            if (jpegEncoder != null)
            {
                using var ep = new EncoderParameters(1);
                ep.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 75L);
                resized.Save(ms, jpegEncoder, ep);
            }
            else
            {
                resized.Save(ms, ImageFormat.Jpeg);
            }
            return Convert.ToBase64String(ms.ToArray());
        }
        catch
        {
            return null;
        }
    }

    public static bool IsIncognitoWindowTitle(string? title)
    {
        if (string.IsNullOrWhiteSpace(title)) return false;
        return title.Contains("Incognito", StringComparison.OrdinalIgnoreCase) ||
               title.Contains("InPrivate", StringComparison.OrdinalIgnoreCase) ||
               title.Contains("Private Browsing", StringComparison.OrdinalIgnoreCase) ||
               title.Contains("Ẩn danh", StringComparison.OrdinalIgnoreCase) ||
               title.Contains("Duyệt web riêng tư", StringComparison.OrdinalIgnoreCase) ||
               title.Contains("Cửa sổ riêng tư", StringComparison.OrdinalIgnoreCase);
    }

    private static bool IsBrowserMediaSource(string? sourceApp)
    {
        if (string.IsNullOrWhiteSpace(sourceApp)) return false;
        return sourceApp.Equals("Chrome", StringComparison.OrdinalIgnoreCase) ||
               sourceApp.Equals("Edge", StringComparison.OrdinalIgnoreCase) ||
               sourceApp.Equals("YouTube", StringComparison.OrdinalIgnoreCase) ||
               sourceApp.Equals("Firefox", StringComparison.OrdinalIgnoreCase) ||
               sourceApp.Equals("Brave", StringComparison.OrdinalIgnoreCase) ||
               sourceApp.Contains("chrome", StringComparison.OrdinalIgnoreCase) ||
               sourceApp.Contains("edge", StringComparison.OrdinalIgnoreCase) ||
               sourceApp.Contains("firefox", StringComparison.OrdinalIgnoreCase) ||
               sourceApp.Contains("brave", StringComparison.OrdinalIgnoreCase);
    }

    public bool HasIncognitoBrowserWindow()
    {
        try
        {
            if (IsIncognitoWindowTitle(GetActiveWindow())) return true;
            return GetWindowList().Any(w => IsIncognitoWindowTitle(w.Title));
        }
        catch
        {
            return false;
        }
    }

    public MediaInfo? GetActiveMediaInfo(bool privacyMode = false)
    {
        if (privacyMode) return null;

        var activeApp = GetActiveWindow();
        if (IsIncognitoWindowTitle(activeApp)) return null;

        var smtc = _cachedSmtcMedia;
        if (smtc != null && !string.IsNullOrWhiteSpace(smtc.Title))
        {
            if (IsIncognitoWindowTitle(smtc.Title)) return null;
            if (IsBrowserMediaSource(smtc.SourceApp) && HasIncognitoBrowserWindow())
            {
                return null;
            }
            return smtc;
        }

        if (string.IsNullOrWhiteSpace(activeApp)) return null;

        string sourceApp = "System";
        string title = activeApp;

        if (activeApp.Contains("YouTube", StringComparison.OrdinalIgnoreCase) ||
            activeApp.Contains("Chrome", StringComparison.OrdinalIgnoreCase) ||
            activeApp.Contains("Edge", StringComparison.OrdinalIgnoreCase))
        {
            sourceApp = "YouTube";
            int idx = activeApp.IndexOf(" - YouTube", StringComparison.OrdinalIgnoreCase);
            if (idx > 0) title = activeApp[..idx].Trim();
        }
        else if (activeApp.Contains("Spotify", StringComparison.OrdinalIgnoreCase))
        {
            sourceApp = "Spotify";
            int idx = activeApp.IndexOf(" - Spotify", StringComparison.OrdinalIgnoreCase);
            if (idx > 0) title = activeApp[..idx].Trim();
        }

        return new MediaInfo
        {
            Title = title,
            Artist = "Playing on PC",
            Album = string.Empty,
            SourceApp = sourceApp,
            PlaybackStatus = "Playing",
            Position = 0,
            Duration = 0
        };
    }

    private bool DebounceMedia(int ms)
    {
        var now = Environment.TickCount64;
        if (now - _lastMediaActionMs < ms) return false;
        _lastMediaActionMs = now;
        return true;
    }

    private bool IsBrowserActive()
    {
        var active = GetActiveWindow();
        return active.Contains("youtube", StringComparison.OrdinalIgnoreCase) ||
               active.Contains("chrome", StringComparison.OrdinalIgnoreCase) ||
               active.Contains("edge", StringComparison.OrdinalIgnoreCase) ||
               active.Contains("brave", StringComparison.OrdinalIgnoreCase) ||
               active.Contains("firefox", StringComparison.OrdinalIgnoreCase);
    }

    public void MediaPlayPause()
    {
        if (!DebounceMedia(300)) return;
        if (IsBrowserActive())
            InjectForegroundKey(0x4B, withShift: false);
        else
            PulseKey(VK_MEDIA_PLAY_PAUSE);
    }

    public void MediaNext()
    {
        if (!DebounceMedia(250)) return;
        if (IsBrowserActive())
            InjectForegroundKey(0x4E, withShift: true);
        else
            PulseKey(VK_MEDIA_NEXT_TRACK);
    }

    public void MediaPrev()
    {
        if (!DebounceMedia(250)) return;
        if (IsBrowserActive())
            InjectForegroundKey(0x50, withShift: true);
        else
            PulseKey(VK_MEDIA_PREV_TRACK);
    }

    public void MediaStop()
    {
        if (!DebounceMedia(250)) return;
        PulseKey(VK_MEDIA_STOP);
    }

    public void MediaSeek(int seconds)
    {
        if (!DebounceMedia(200)) return;
        byte vk = seconds >= 0 ? VK_RIGHT : VK_LEFT;
        if (IsBrowserActive())
            InjectForegroundKey(vk, withShift: false, extended: true);
        else
            PulseKey(vk, extended: true);
    }

    public async Task<bool> MediaSeekToPositionAsync(double positionSeconds)
    {
        try
        {
            if (positionSeconds < 0) positionSeconds = 0;
            var session = _smtcManager?.GetCurrentSession();
            if (session == null) return false;

            long targetTicks = TimeSpan.FromSeconds(positionSeconds).Ticks;
            bool ok = await session.TryChangePlaybackPositionAsync(targetTicks);
            if (ok && _cachedSmtcMedia != null)
            {
                _cachedSmtcMedia.Position = positionSeconds;
            }
            return ok;
        }
        catch
        {
            return false;
        }
    }

    public async Task<string> MediaCycleRepeatAsync()
    {
        try
        {
            var session = _smtcManager?.GetCurrentSession();
            if (session == null) return "none";

            var current = session.GetPlaybackInfo()?.AutoRepeatMode ?? Windows.Media.MediaPlaybackAutoRepeatMode.None;
            var next = current switch
            {
                Windows.Media.MediaPlaybackAutoRepeatMode.None => Windows.Media.MediaPlaybackAutoRepeatMode.List,
                Windows.Media.MediaPlaybackAutoRepeatMode.List => Windows.Media.MediaPlaybackAutoRepeatMode.Track,
                _ => Windows.Media.MediaPlaybackAutoRepeatMode.None
            };

            await session.TryChangeAutoRepeatModeAsync(next);
            string modeStr = next.ToString().ToLowerInvariant();
            if (_cachedSmtcMedia != null) _cachedSmtcMedia.RepeatMode = modeStr;
            return modeStr;
        }
        catch
        {
            return "none";
        }
    }

    public async Task<bool> MediaToggleShuffleAsync()
    {
        try
        {
            var session = _smtcManager?.GetCurrentSession();
            if (session == null) return false;

            bool next = !(session.GetPlaybackInfo()?.IsShuffleActive ?? false);
            await session.TryChangeShuffleActiveAsync(next);
            if (_cachedSmtcMedia != null) _cachedSmtcMedia.IsShuffle = next;
            return next;
        }
        catch
        {
            return false;
        }
    }

    private static void InjectForegroundKey(byte vk, bool withShift, bool extended = false)
    {
        try
        {
            var hWnd = GetForegroundWindow();
            if (hWnd == IntPtr.Zero) return;

            uint targetThread = GetWindowThreadProcessId(hWnd, out _);
            uint currentThread = GetCurrentThreadId();
            bool attached = targetThread != currentThread && AttachThreadInput(currentThread, targetThread, true);
            try
            {
                SetForegroundWindow(hWnd);
                if (withShift) keybd_event(VK_SHIFT, 0, 0, UIntPtr.Zero);
                uint ext = extended ? KEYEVENTF_EXTENDEDKEY : 0;
                keybd_event(vk, 0, ext, UIntPtr.Zero);
                keybd_event(vk, 0, ext | KEYEVENTF_KEYUP, UIntPtr.Zero);
                if (withShift) keybd_event(VK_SHIFT, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
            }
            finally
            {
                if (attached) AttachThreadInput(currentThread, targetThread, false);
            }
        }
        catch { }
    }

    public static void PulseKey(byte vk, bool extended = false)
    {
        uint ext = extended ? KEYEVENTF_EXTENDEDKEY : 0;
        keybd_event(vk, 0, ext, UIntPtr.Zero);
        keybd_event(vk, 0, ext | KEYEVENTF_KEYUP, UIntPtr.Zero);
    }

    #endregion

    #region Mouse & Keyboard Input

    public void MouseMove(double dx, double dy)
    {
        mouse_event(MOUSEEVENTF_MOVE, (int)Math.Round(dx), (int)Math.Round(dy), 0, UIntPtr.Zero);
    }

    public void MouseClick(string button = "left", bool isDouble = false)
    {
        var (down, up) = GetMouseFlags(button);
        mouse_event(down, 0, 0, 0, UIntPtr.Zero);
        mouse_event(up, 0, 0, 0, UIntPtr.Zero);

        if (isDouble)
        {
            Task.Run(async () =>
            {
                await Task.Delay(50);
                mouse_event(down, 0, 0, 0, UIntPtr.Zero);
                mouse_event(up, 0, 0, 0, UIntPtr.Zero);
            });
        }
    }

    public void MouseDown(string button = "left")
    {
        var (down, _) = GetMouseFlags(button);
        mouse_event(down, 0, 0, 0, UIntPtr.Zero);
    }

    public void MouseUp(string button = "left")
    {
        var (_, up) = GetMouseFlags(button);
        mouse_event(up, 0, 0, 0, UIntPtr.Zero);
    }

    public void MouseScroll(double dy)
    {
        int wheelDelta = (int)Math.Round(dy * 120.0);
        mouse_event(MOUSEEVENTF_WHEEL, 0, 0, wheelDelta, UIntPtr.Zero);
    }

    private static (uint Down, uint Up) GetMouseFlags(string? button) =>
        button?.ToLowerInvariant() switch
        {
            "right" => (MOUSEEVENTF_RIGHTDOWN, MOUSEEVENTF_RIGHTUP),
            "middle" => (MOUSEEVENTF_MIDDLEDOWN, MOUSEEVENTF_MIDDLEUP),
            _ => (MOUSEEVENTF_LEFTDOWN, MOUSEEVENTF_LEFTUP)
        };

    public void InjectText(string text)
    {
        if (string.IsNullOrEmpty(text)) return;

        var inputs = new INPUT[text.Length * 2];
        int idx = 0;
        foreach (char c in text)
        {
            inputs[idx++] = new INPUT
            {
                type = 1,
                u = new InputUnion
                {
                    ki = new KEYBDINPUT
                    {
                        wVk = 0,
                        wScan = c,
                        dwFlags = KEYEVENTF_UNICODE
                    }
                }
            };
            inputs[idx++] = new INPUT
            {
                type = 1,
                u = new InputUnion
                {
                    ki = new KEYBDINPUT
                    {
                        wVk = 0,
                        wScan = c,
                        dwFlags = KEYEVENTF_UNICODE | KEYEVENTF_KEYUP
                    }
                }
            };
        }

        SendInput((uint)inputs.Length, inputs, Marshal.SizeOf<INPUT>());
    }

    public void InjectKey(string key, IReadOnlyList<string>? modifiers = null)
    {
        if (string.IsNullOrWhiteSpace(key)) return;

        byte vk;
        bool extended = false;

        if (SpecialKeys.TryGetValue(key.Trim(), out var mapped))
        {
            vk = mapped.Vk;
            extended = mapped.Extended;
        }
        else if (key.Length == 1)
        {
            char upper = char.ToUpperInvariant(key[0]);
            if (upper is >= 'A' and <= 'Z' or >= '0' and <= '9')
            {
                vk = (byte)upper;
            }
            else
            {
                short vkScan = VkKeyScanW(key[0]);
                vk = vkScan != -1 ? (byte)(vkScan & 0xFF) : (byte)upper;
            }
        }
        else
        {
            vk = (byte)char.ToUpperInvariant(key[0]);
        }

        bool hasCtrl = false, hasShift = false, hasAlt = false, hasWin = false;
        if (modifiers != null)
        {
            foreach (var m in modifiers)
            {
                switch (m.ToLowerInvariant())
                {
                    case "ctrl":
                    case "control":
                        hasCtrl = true;
                        break;
                    case "shift":
                        hasShift = true;
                        break;
                    case "alt":
                        hasAlt = true;
                        break;
                    case "win":
                    case "meta":
                        hasWin = true;
                        break;
                }
            }
        }

        if (hasCtrl) keybd_event(VK_CONTROL, 0, 0, UIntPtr.Zero);
        if (hasShift) keybd_event(VK_SHIFT, 0, 0, UIntPtr.Zero);
        if (hasAlt) keybd_event(VK_MENU, 0, 0, UIntPtr.Zero);
        if (hasWin) keybd_event(VK_LWIN, 0, KEYEVENTF_EXTENDEDKEY, UIntPtr.Zero);

        uint extFlag = extended ? KEYEVENTF_EXTENDEDKEY : 0;
        keybd_event(vk, 0, extFlag, UIntPtr.Zero);
        keybd_event(vk, 0, extFlag | KEYEVENTF_KEYUP, UIntPtr.Zero);

        if (hasWin) keybd_event(VK_LWIN, 0, KEYEVENTF_EXTENDEDKEY | KEYEVENTF_KEYUP, UIntPtr.Zero);
        if (hasAlt) keybd_event(VK_MENU, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
        if (hasShift) keybd_event(VK_SHIFT, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
        if (hasCtrl) keybd_event(VK_CONTROL, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
    }

    #endregion

    #region Win32 Clipboard

    public void SetClipboard(string text)
    {
        text ??= string.Empty;
        for (int attempt = 0; attempt < 5; attempt++)
        {
            if (OpenClipboard(IntPtr.Zero))
            {
                try
                {
                    EmptyClipboard();
                    var bytes = Encoding.Unicode.GetBytes(text + "\0");
                    var hGlobal = GlobalAlloc(GMEM_MOVEABLE, (UIntPtr)bytes.Length);
                    if (hGlobal != IntPtr.Zero)
                    {
                        var target = GlobalLock(hGlobal);
                        if (target != IntPtr.Zero)
                        {
                            try
                            {
                                Marshal.Copy(bytes, 0, target, bytes.Length);
                            }
                            finally
                            {
                                GlobalUnlock(hGlobal);
                            }
                            SetClipboardData(CF_UNICODETEXT, hGlobal);
                        }
                    }
                    return;
                }
                finally
                {
                    CloseClipboard();
                }
            }
            Thread.Sleep(15);
        }
    }

    public string GetClipboard()
    {
        if (!IsClipboardFormatAvailable(CF_UNICODETEXT)) return string.Empty;

        for (int attempt = 0; attempt < 5; attempt++)
        {
            if (OpenClipboard(IntPtr.Zero))
            {
                try
                {
                    var hGlobal = GetClipboardData(CF_UNICODETEXT);
                    if (hGlobal == IntPtr.Zero) return string.Empty;

                    var ptr = GlobalLock(hGlobal);
                    if (ptr == IntPtr.Zero) return string.Empty;
                    try
                    {
                        return Marshal.PtrToStringUni(ptr) ?? string.Empty;
                    }
                    finally
                    {
                        GlobalUnlock(hGlobal);
                    }
                }
                finally
                {
                    CloseClipboard();
                }
            }
            Thread.Sleep(15);
        }
        return string.Empty;
    }

    private static Bitmap? DecodeImageAnyFormat(byte[] imageBytes)
    {
        try
        {
            using var inMs = new MemoryStream(imageBytes);
            using var tmp = new Bitmap(inMs);
            return new Bitmap(tmp);
        }
        catch
        {
            // Fallback to WinRT BitmapDecoder (supports WebP, HEIC, AVIF, PNG, JPEG on Windows 10/11)
            try
            {
                using var ras = new Windows.Storage.Streams.InMemoryRandomAccessStream();
                using (var outStream = ras.GetOutputStreamAt(0).AsStreamForWrite())
                {
                    outStream.Write(imageBytes, 0, imageBytes.Length);
                    outStream.Flush();
                }
                ras.Seek(0);
                var decoder = Windows.Graphics.Imaging.BitmapDecoder.CreateAsync(ras).AsTask().GetAwaiter().GetResult();
                var pixelData = decoder.GetPixelDataAsync(
                    Windows.Graphics.Imaging.BitmapPixelFormat.Bgra8,
                    Windows.Graphics.Imaging.BitmapAlphaMode.Premultiplied,
                    new Windows.Graphics.Imaging.BitmapTransform(),
                    Windows.Graphics.Imaging.ExifOrientationMode.RespectExifOrientation,
                    Windows.Graphics.Imaging.ColorManagementMode.DoNotColorManage).AsTask().GetAwaiter().GetResult();
                var pixels = pixelData.DetachPixelData();
                int w = (int)decoder.OrientedPixelWidth;
                int h = (int)decoder.OrientedPixelHeight;
                var bmp = new Bitmap(w, h, PixelFormat.Format32bppPArgb);
                var rect = new Rectangle(0, 0, w, h);
                var bmpData = bmp.LockBits(rect, ImageLockMode.WriteOnly, PixelFormat.Format32bppPArgb);
                try
                {
                    int rowBytes = w * 4;
                    for (int y = 0; y < h; y++)
                    {
                        Marshal.Copy(pixels, y * rowBytes, bmpData.Scan0 + y * bmpData.Stride, rowBytes);
                    }
                }
                finally
                {
                    bmp.UnlockBits(bmpData);
                }
                return bmp;
            }
            catch
            {
                return null;
            }
        }
    }

    public string? SetClipboardImage(byte[] imageBytes)
    {
        if (imageBytes == null || imageBytes.Length == 0) return null;

        try
        {
            using var srcBmp = DecodeImageAnyFormat(imageBytes);
            if (srcBmp == null) return null;

            // Save a copy to Pictures\PCController for convenience
            string? savedPath = null;
            try
            {
                var dir = Path.Combine(
                    Environment.GetFolderPath(Environment.SpecialFolder.MyPictures),
                    "PCController");
                Directory.CreateDirectory(dir);
                savedPath = Path.Combine(dir, $"phone_{DateTime.Now:yyyyMMdd_HHmmss}.jpg");
                var jpegEncoder = ImageCodecInfo.GetImageEncoders()
                    .FirstOrDefault(c => c.FormatID == ImageFormat.Jpeg.Guid);
                if (jpegEncoder != null)
                {
                    using var ep = new EncoderParameters(1);
                    ep.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 90L);
                    srcBmp.Save(savedPath, jpegEncoder, ep);
                }
                else
                {
                    srcBmp.Save(savedPath, ImageFormat.Jpeg);
                }
            }
            catch { }

            // Convert to 24bpp BMP and strip 14-byte BITMAPFILEHEADER -> standard Win32 CF_DIB
            using var dibBmp = new Bitmap(srcBmp.Width, srcBmp.Height, PixelFormat.Format24bppRgb);
            using (var g = Graphics.FromImage(dibBmp))
            {
                g.Clear(Color.White);
                g.DrawImage(srcBmp, 0, 0, srcBmp.Width, srcBmp.Height);
            }
            using var bmpMs = new MemoryStream();
            dibBmp.Save(bmpMs, ImageFormat.Bmp);
            var bmpBytes = bmpMs.ToArray();
            if (bmpBytes.Length <= 14) return savedPath;
            int dibLen = bmpBytes.Length - 14;

            for (int attempt = 0; attempt < 10; attempt++)
            {
                if (OpenClipboard(IntPtr.Zero))
                {
                    try
                    {
                        EmptyClipboard();
                        var hGlobal = GlobalAlloc(GMEM_MOVEABLE, (UIntPtr)dibLen);
                        if (hGlobal != IntPtr.Zero)
                        {
                            var target = GlobalLock(hGlobal);
                            if (target != IntPtr.Zero)
                            {
                                try
                                {
                                    Marshal.Copy(bmpBytes, 14, target, dibLen);
                                }
                                finally
                                {
                                    GlobalUnlock(hGlobal);
                                }
                                if (SetClipboardData(CF_DIB, hGlobal) != IntPtr.Zero)
                                {
                                    return savedPath ?? "clipboard";
                                }
                            }
                        }
                    }
                    finally
                    {
                        CloseClipboard();
                    }
                }
                Thread.Sleep(25);
            }
            return savedPath;
        }
        catch
        {
            return null;
        }
    }

    #endregion

    #region Screen Capture Preview (480x270 JPEG, cached 350ms)

    public ScreenPreviewResult CaptureScreenPreview()
    {
        lock (_captureLock)
        {
            var now = Environment.TickCount64;
            if (now - _lastCaptureMs < 350 && !string.IsNullOrEmpty(_cachedPreview.Base64Image))
            {
                return _cachedPreview;
            }

            try
            {
                int screenW = GetSystemMetrics(SM_CXSCREEN);
                int screenH = GetSystemMetrics(SM_CYSCREEN);
                if (screenW <= 0 || screenH <= 0)
                {
                    return _cachedPreview;
                }

                const int targetW = 480;
                const int targetH = 270;

                using var fullBmp = new Bitmap(screenW, screenH, PixelFormat.Format24bppRgb);
                using (var gFull = Graphics.FromImage(fullBmp))
                {
                    gFull.CopyFromScreen(0, 0, 0, 0, new Size(screenW, screenH), CopyPixelOperation.SourceCopy);
                }

                using var thumbBmp = new Bitmap(targetW, targetH, PixelFormat.Format24bppRgb);
                using (var gThumb = Graphics.FromImage(thumbBmp))
                {
                    gThumb.InterpolationMode = InterpolationMode.Bilinear;
                    gThumb.CompositingQuality = CompositingQuality.HighSpeed;
                    gThumb.DrawImage(fullBmp, 0, 0, targetW, targetH);
                }

                using var ms = new MemoryStream();
                var jpegEncoder = ImageCodecInfo.GetImageEncoders()
                    .FirstOrDefault(c => c.FormatID == ImageFormat.Jpeg.Guid);

                if (jpegEncoder != null)
                {
                    using var encParams = new EncoderParameters(1);
                    encParams.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 60L);
                    thumbBmp.Save(ms, jpegEncoder, encParams);
                }
                else
                {
                    thumbBmp.Save(ms, ImageFormat.Jpeg);
                }

                _lastCaptureMs = now;
                _cachedPreview = new ScreenPreviewResult
                {
                    Base64Image = Convert.ToBase64String(ms.ToArray()),
                    Width = targetW,
                    Height = targetH
                };
            }
            catch
            {
                // Return last valid preview on locked desktop / UAC screen
            }

            return _cachedPreview;
        }
    }

    public ScreenPreviewResult CaptureFullScreenshot()
    {
        lock (_captureLock)
        {
            try
            {
                int screenW = GetSystemMetrics(SM_CXSCREEN);
                int screenH = GetSystemMetrics(SM_CYSCREEN);
                if (screenW <= 0 || screenH <= 0)
                {
                    return new ScreenPreviewResult();
                }

                using var fullBmp = new Bitmap(screenW, screenH, PixelFormat.Format24bppRgb);
                using (var gFull = Graphics.FromImage(fullBmp))
                {
                    gFull.CopyFromScreen(0, 0, 0, 0, new Size(screenW, screenH), CopyPixelOperation.SourceCopy);
                }

                int outW = screenW;
                int outH = screenH;
                Bitmap outputBmp = fullBmp;
                Bitmap? scaledBmp = null;

                if (screenW > 1920)
                {
                    outW = 1920;
                    outH = (int)Math.Round(screenH * (1920.0 / screenW));
                    scaledBmp = new Bitmap(outW, outH, PixelFormat.Format24bppRgb);
                    using var gScaled = Graphics.FromImage(scaledBmp);
                    gScaled.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    gScaled.DrawImage(fullBmp, 0, 0, outW, outH);
                    outputBmp = scaledBmp;
                }

                try
                {
                    using var ms = new MemoryStream();
                    var jpegEncoder = ImageCodecInfo.GetImageEncoders()
                        .FirstOrDefault(c => c.FormatID == ImageFormat.Jpeg.Guid);
                    if (jpegEncoder != null)
                    {
                        using var encParams = new EncoderParameters(1);
                        encParams.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 88L);
                        outputBmp.Save(ms, jpegEncoder, encParams);
                    }
                    else
                    {
                        outputBmp.Save(ms, ImageFormat.Jpeg);
                    }

                    return new ScreenPreviewResult
                    {
                        Base64Image = Convert.ToBase64String(ms.ToArray()),
                        Width = outW,
                        Height = outH
                    };
                }
                finally
                {
                    scaledBmp?.Dispose();
                }
            }
            catch
            {
                return new ScreenPreviewResult();
            }
        }
    }

    #endregion

    #region Window Management & App Launcher

    public List<WindowItem> GetWindowList()
    {
        var windows = new List<WindowItem>();
        EnumWindows((hWnd, _) =>
        {
            if (!IsWindowVisible(hWnd)) return true;

            int len = GetWindowTextLengthW(hWnd);
            if (len <= 0) return true;

            var sb = new StringBuilder(len + 1);
            GetWindowTextW(hWnd, sb, sb.Capacity);
            var title = sb.ToString().Trim();
            if (string.IsNullOrEmpty(title) || title == "Program Manager") return true;

            GetWindowThreadProcessId(hWnd, out uint pid);
            string procName = string.Empty;
            try
            {
                using var proc = Process.GetProcessById((int)pid);
                procName = proc.ProcessName;
            }
            catch { }

            windows.Add(new WindowItem
            {
                Id = hWnd.ToInt64(),
                Title = title,
                Process = procName
            });
            return true;
        }, IntPtr.Zero);

        return windows;
    }

    public bool FocusWindow(long hWndValue)
    {
        if (hWndValue == 0) return false;
        try
        {
            var hWnd = new IntPtr(hWndValue);
            ShowWindow(hWnd, SW_RESTORE);
            uint targetThread = GetWindowThreadProcessId(hWnd, out _);
            uint currentThread = GetCurrentThreadId();
            bool attached = targetThread != currentThread && AttachThreadInput(currentThread, targetThread, true);
            try
            {
                BringWindowToTop(hWnd);
                return SetForegroundWindow(hWnd);
            }
            finally
            {
                if (attached) AttachThreadInput(currentThread, targetThread, false);
            }
        }
        catch
        {
            return false;
        }
    }

    public bool LaunchApp(string appId)
    {
        if (string.IsNullOrWhiteSpace(appId)) return false;
        if (!AllowedApps.TryGetValue(appId.Trim(), out var target)) return false;

        try
        {
            Process.Start(new ProcessStartInfo
            {
                FileName = target,
                UseShellExecute = true
            });
            return true;
        }
        catch
        {
            return false;
        }
    }

    #endregion
}
