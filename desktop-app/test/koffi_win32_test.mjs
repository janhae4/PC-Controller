import koffi from 'koffi';

try {
  const user32 = koffi.load('user32.dll');
  const advapi32 = koffi.load('advapi32.dll');
  const powrprof = koffi.load('powrprof.dll');
  const kernel32 = koffi.load('kernel32.dll');

  const LockWorkStation = user32.func('bool __stdcall LockWorkStation()');
  const GetForegroundWindow = user32.func('intptr_t __stdcall GetForegroundWindow()');
  const GetWindowTextW = user32.func('int __stdcall GetWindowTextW(intptr_t hWnd, _Out_ uint16_t *lpString, int nMaxCount)');
  const GetWindowThreadProcessId = user32.func('uint32_t __stdcall GetWindowThreadProcessId(intptr_t hWnd, _Out_ uint32_t *lpdwProcessId)');
  const AttachThreadInput = user32.func('bool __stdcall AttachThreadInput(uint32_t idAttach, uint32_t idAttachTo, bool fAttach)');
  const SetForegroundWindow = user32.func('bool __stdcall SetForegroundWindow(intptr_t hWnd)');
  const keybd_event = user32.func('void __stdcall keybd_event(uint8_t bVk, uint8_t bScan, uint32_t dwFlags, uintptr_t dwExtraInfo)');
  const SendNotifyMessageW = user32.func('bool __stdcall SendNotifyMessageW(intptr_t hWnd, uint32_t Msg, uintptr_t wParam, intptr_t lParam)');
  const GetCurrentThreadId = kernel32.func('uint32_t __stdcall GetCurrentThreadId()');
  const SetSuspendState = powrprof.func('bool __stdcall SetSuspendState(bool bHibernate, bool bForce, bool bWakeupEventsDisabled)');
  const InitiateSystemShutdownExW = advapi32.func('bool __stdcall InitiateSystemShutdownExW(const uint16_t *lpMachineName, const uint16_t *lpMessage, uint32_t dwTimeout, bool bForceAppsClosed, bool bRebootAfterShutdown, uint32_t dwReason)');

  console.log('✅ All Koffi Win32 function signatures parsed successfully!');

  const hwnd = GetForegroundWindow();
  console.log('Current Foreground HWND:', hwnd);

  const buf = new Uint16Array(256);
  const len = GetWindowTextW(hwnd, buf, 256);
  console.log('Window title length:', len);

  const pidBuf = [0];
  const tid = GetWindowThreadProcessId(hwnd, pidBuf);
  console.log('Thread ID:', tid, 'PID:', pidBuf[0]);

} catch (err) {
  console.error('❌ Koffi Win32 parsing error:', err);
  process.exit(1);
}
