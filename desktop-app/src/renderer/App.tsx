import React, { useState, useEffect, useCallback, useRef } from 'react';
import QRCode from 'qrcode';
import {
  Wifi,
  Copy,
  Check,
  RefreshCw,
  Minus,
  X,
  Smartphone,
  Radio,
  ShieldAlert,
  ShieldCheck,
  ShieldX,
  Clock,
  Settings,
  Power,
  Shield,
  Layers,
  Lock,
  QrCode,
  Trash2,
  LogOut,
  CheckCircle2,
  AlertCircle,
  Laptop,
  Download,
  ArrowUpCircle,
  Sparkles,
} from 'lucide-react';

export interface LiveClientData {
  id: string;
  ip: string;
  clientName: string;
  os: string;
  authenticated: boolean;
  connectedAt: number;
  lastActiveAt: number;
  token?: string;
}

export interface PairedDeviceData {
  token: string;
  deviceName: string;
  ip: string;
  pairedAt: number;
  lastConnectedAt: number;
  isOnline: boolean;
}

export interface ConnectedDevicesData {
  liveClients: LiveClientData[];
  pairedDevices: PairedDeviceData[];
}

interface ServerInfo {
  ip: string;
  port: number;
  version: string;
  hostname: string;
  os: string;
  pin: string;
  pinExpiresAt?: number;
  connectedClients: number;
  tls?: boolean;
  fingerprint?: string;
  altIps?: string[];
  mac?: string;
}

interface TelemetryStats {
  cpu: number;
  ram: number;
  active_app: string;
  volume: number;
  is_muted: boolean;
  media_info?: {
    title: string;
    artist: string;
    source_app?: string;
    status?: string;
    position?: number;
    duration?: number;
  };
  scheduled_power?: {
    is_scheduled: boolean;
    type: string;
    remaining_seconds: number;
    total_seconds: number;
    target_timestamp: number;
  };
}

interface PairingRequestData {
  id: string;
  clientName: string;
  ip: string;
  pin: string;
  timestamp: number;
}

interface DesktopSettingsData {
  openAtLogin: boolean;
  minimizeToTrayOnClose: boolean;
  requirePairingApproval: boolean;
  trustPairedDevices: boolean;
  autoPinRotation: string;
  allowSystemKeys?: boolean;
  allowClipboardSync?: boolean;
  privacyMode?: boolean;
  pairedDeviceCount?: number;
}

function deriveSasCode(fingerprintHex?: string): string {
  if (!fingerprintHex) return '--- - ---';
  const clean = fingerprintHex.replace(/[^0-9a-fA-F]/g, '');
  if (clean.length < 8) return '--- - ---';
  const num = parseInt(clean.substring(0, 8), 16) % 1000000;
  const str = num.toString().padStart(6, '0');
  return `${str.substring(0, 3)}-${str.substring(3, 6)}`;
}

const SAS_EMOJI_LIST = [
  '🔒', '🚀', '⚡', '🛡️', '🔑', '🎯', '💎', '🌟',
  '🔥', '🌈', '🍀', '🍕', '🎸', '🪐', '🦊', '🐬',
  '🌸', '🍎', '⚽', '🎨', '⛵', '⏰', '💡', '🏆',
  '🌙', '☀️', '⭐', '🎈', '🎁', '🔔', '🕹️', '👑'
];

function deriveSasEmojis(fingerprintHex?: string): string {
  if (!fingerprintHex) return '🔒 🛡️ 🔑 ⚡';
  const clean = fingerprintHex.replace(/[^0-9a-fA-F]/g, '');
  if (clean.length < 8) return '🔒 🛡️ 🔑 ⚡';
  const emojis: string[] = [];
  for (let i = 0; i < 4; i++) {
    const byte = parseInt(clean.substring(i * 2, i * 2 + 2), 16);
    emojis.push(SAS_EMOJI_LIST[byte % SAS_EMOJI_LIST.length]);
  }
  return emojis.join(' ');
}

function formatTimeAgo(timestamp: number): string {
  if (!timestamp) return 'Never';
  const diffSec = Math.floor((Date.now() - timestamp) / 1000);
  if (diffSec < 10) return 'Just now';
  if (diffSec < 60) return `${diffSec}s ago`;
  const diffMin = Math.floor(diffSec / 60);
  if (diffMin < 60) return `${diffMin}m ago`;
  const diffHours = Math.floor(diffMin / 60);
  if (diffHours < 24) return `${diffHours}h ago`;
  const diffDays = Math.floor(diffHours / 24);
  return `${diffDays}d ago`;
}

type TabType = 'pairing' | 'devices' | 'settings';

export default function App() {
  const [serverInfo, setServerInfo] = useState<ServerInfo | null>(null);
  const [pin, setPin] = useState<string>('----');
  const [qrDataUrl, setQrDataUrl] = useState<string>('');
  const [copied, setCopied] = useState<boolean>(false);
  const [qrCopied, setQrCopied] = useState<boolean>(false);
  const [activeTab, setActiveTab] = useState<TabType>('pairing');
  const [pairingRequest, setPairingRequest] = useState<PairingRequestData | null>(null);
  const [countdown, setCountdown] = useState<number>(30);
  const [pinRemainingSec, setPinRemainingSec] = useState<number | null>(null);
  const countdownTimerRef = useRef<NodeJS.Timeout | null>(null);

  const [devicesData, setDevicesData] = useState<ConnectedDevicesData>({
    liveClients: [],
    pairedDevices: [],
  });

  const [desktopSettings, setDesktopSettings] = useState<DesktopSettingsData>({
    openAtLogin: false,
    minimizeToTrayOnClose: true,
    requirePairingApproval: true,
    trustPairedDevices: true,
    autoPinRotation: '24h',
    allowSystemKeys: false,
    allowClipboardSync: true,
    privacyMode: false,
    pairedDeviceCount: 0,
  });

  const [stats, setStats] = useState<TelemetryStats>({
    cpu: 0,
    ram: 0,
    active_app: 'Desktop',
    volume: 50,
    is_muted: false,
  });

  // Auto-Updater State
  const [updateInfo, setUpdateInfo] = useState<any>(null);
  const [downloadProgress, setDownloadProgress] = useState<{ percent: number; transferredBytes: number; totalBytes: number } | null>(null);
  const [isCheckingUpdate, setIsCheckingUpdate] = useState<boolean>(false);
  const [isDownloadingUpdate, setIsDownloadingUpdate] = useState<boolean>(false);
  const [updateDownloadedPath, setUpdateDownloadedPath] = useState<string | null>(null);
  const [updateMessage, setUpdateMessage] = useState<string | null>(null);

  const electron = (window as any).electron;

  useEffect(() => {
    if (electron?.onUpdateAvailable) {
      const unsub = electron.onUpdateAvailable((info: any) => {
        setUpdateInfo(info);
      });
      return () => unsub();
    }
  }, [electron]);

  useEffect(() => {
    if (electron?.onDownloadProgress) {
      const unsub = electron.onDownloadProgress((prog: any) => {
        setDownloadProgress(prog);
      });
      return () => unsub();
    }
  }, [electron]);

  const handleCheckForUpdates = async () => {
    if (!electron?.checkForUpdates) return;
    setIsCheckingUpdate(true);
    setUpdateMessage(null);
    try {
      const info = await electron.checkForUpdates();
      setUpdateInfo(info);
      if (!info.hasUpdate) {
        setUpdateMessage(`You are running the latest version (v${info.currentVersion})`);
        setTimeout(() => setUpdateMessage(null), 4000);
      }
    } catch (e: any) {
      setUpdateMessage('Failed to check for updates');
      setTimeout(() => setUpdateMessage(null), 4000);
    } finally {
      setIsCheckingUpdate(false);
    }
  };

  const handleDownloadUpdate = async () => {
    if (!electron?.downloadUpdate || !updateInfo?.downloadUrl) return;
    setIsDownloadingUpdate(true);
    setUpdateMessage(null);
    try {
      const res = await electron.downloadUpdate(updateInfo.downloadUrl);
      if (res.success && res.path) {
        setUpdateDownloadedPath(res.path);
      } else {
        setUpdateMessage(res.error || 'Failed to download update');
      }
    } catch (e: any) {
      setUpdateMessage(e.message || 'Download error');
    } finally {
      setIsDownloadingUpdate(false);
    }
  };

  const handleInstallUpdate = () => {
    if (electron?.installUpdate) {
      electron.installUpdate();
    }
  };

  const generateQR = useCallback(async (ip: string, port: number, pinCode: string, hostname: string, fingerprint?: string, altIps?: string[], mac?: string) => {
    try {
      let payload = `pcremote://${ip}:${port}?pin=${pinCode}&name=${encodeURIComponent(hostname)}`;
      if (fingerprint) {
        payload += `&fp=${encodeURIComponent(fingerprint)}&tls=true`;
      }
      if (mac) {
        payload += `&mac=${encodeURIComponent(mac)}`;
      }
      if (altIps && altIps.length > 0) {
        payload += `&alt=${encodeURIComponent(altIps.join(','))}`;
      }
      const url = await QRCode.toDataURL(payload, {
        width: 260,
        margin: 1,
        color: {
          dark: '#000000',
          light: '#ffffff',
        },
      });
      setQrDataUrl(url);
    } catch (err) {
      console.error('Failed to generate QR:', err);
    }
  }, []);

  const fetchServerState = useCallback(async () => {
    // 1. Try Electron IPC
    if (electron && typeof electron.getServerInfo === 'function') {
      try {
        const info = await electron.getServerInfo();
        if (info && info.pin) {
          setServerInfo(info);
          setPin(info.pin);
          generateQR(info.ip, info.port, info.pin, info.hostname, info.fingerprint, info.altIps, info.mac);
        }

        if (typeof electron.getDesktopSettings === 'function') {
          const s = await electron.getDesktopSettings();
          if (s) setDesktopSettings(s);
        }

        if (typeof electron.getConnectedDevices === 'function') {
          const devs = await electron.getConnectedDevices();
          if (devs) setDevicesData(devs);
        }
        return;
      } catch (err) {
        console.warn('IPC getServerInfo failed, falling back to HTTP:', err);
      }
    }

    // 2. Fallback: Fetch via local HTTP server
    try {
      const res = await fetch('http://127.0.0.1:8080/api/v1/info');
      if (res.ok) {
        const data = await res.json();
        const info: ServerInfo = {
          ip: window.location.hostname === 'localhost' ? '127.0.0.1' : window.location.hostname,
          port: 8080,
          version: data.version || '1.0.0',
          hostname: data.name || 'Local PC',
          os: data.os || 'Windows',
          pin: data.pin || '1234',
          connectedClients: 0,
        };
        setServerInfo(info);
        setPin(info.pin);
        generateQR(info.ip, info.port, info.pin, info.hostname);
      }
    } catch (err) {
      console.warn('Failed to fetch server state via HTTP:', err);
    }
  }, [electron, generateQR]);

  useEffect(() => {
    fetchServerState();

    // Listen for incoming pairing request modal events
    let unsubscribePairing: (() => void) | undefined;
    if (electron && typeof electron.onPairingRequest === 'function') {
      unsubscribePairing = electron.onPairingRequest((request: PairingRequestData) => {
        console.log('Incoming pairing request received in UI:', request);
        setPairingRequest(request);
        setCountdown(30);

        if (countdownTimerRef.current) clearInterval(countdownTimerRef.current);
        countdownTimerRef.current = setInterval(() => {
          setCountdown((prev) => {
            if (prev <= 1) {
              if (countdownTimerRef.current) clearInterval(countdownTimerRef.current);
              setPairingRequest(null);
              return 0;
            }
            return prev - 1;
          });
        }, 1000);
      });
    }

    const timer = setInterval(async () => {
      if (electron && typeof electron.getLatestTelemetry === 'function') {
        try {
          const latestStats = await electron.getLatestTelemetry();
          if (latestStats) setStats(latestStats);

          const latestInfo = await electron.getServerInfo();
          if (latestInfo) {
            setServerInfo(latestInfo);
            if (latestInfo.pin !== pin) {
              setPin(latestInfo.pin);
              generateQR(latestInfo.ip, latestInfo.port, latestInfo.pin, latestInfo.hostname, latestInfo.fingerprint, latestInfo.altIps);
            }
            if (latestInfo.pinExpiresAt) {
              const rem = Math.max(0, Math.floor((latestInfo.pinExpiresAt - Date.now()) / 1000));
              setPinRemainingSec(rem);
              if (rem <= 0) {
                // Expired: proactively request a fresh PIN from main process
                electron.regeneratePin().then((newPin: string) => {
                  setPin(newPin);
                  generateQR(latestInfo.ip, latestInfo.port, newPin, latestInfo.hostname, latestInfo.fingerprint, latestInfo.altIps);
                }).catch(() => {});
              }
            }
          }

          if (typeof electron.getConnectedDevices === 'function') {
            const devs = await electron.getConnectedDevices();
            if (devs) setDevicesData(devs);
          }
        } catch (err) {}
      } else {
        fetchServerState();
      }
    }, 1500);

    return () => {
      clearInterval(timer);
      if (unsubscribePairing) unsubscribePairing();
      if (countdownTimerRef.current) clearInterval(countdownTimerRef.current);
    };
  }, [fetchServerState, electron, pin, generateQR]);

  const handlePairingResponse = async (accepted: boolean) => {
    if (countdownTimerRef.current) clearInterval(countdownTimerRef.current);
    if (pairingRequest && electron && typeof electron.respondPairingRequest === 'function') {
      try {
        await electron.respondPairingRequest(pairingRequest.id, accepted);
      } catch (err) {
        console.error('Error responding to pairing request:', err);
      }
    }
    setPairingRequest(null);
  };

  const handleDisconnectClient = async (id: string) => {
    if (electron && typeof electron.disconnectClient === 'function') {
      try {
        await electron.disconnectClient(id);
        const updated = await electron.getConnectedDevices();
        if (updated) {
          setDevicesData(updated);
          setDesktopSettings((prev) => ({ ...prev, pairedDeviceCount: updated.pairedDevices.length }));
        }
      } catch (err) {
        console.error('Failed to disconnect client:', err);
      }
    }
  };

  const handleRevokeDevice = async (token: string) => {
    if (electron && typeof electron.revokePairedDevice === 'function') {
      try {
        await electron.revokePairedDevice(token);
        const updated = await electron.getConnectedDevices();
        if (updated) {
          setDevicesData(updated);
          setDesktopSettings((prev) => ({ ...prev, pairedDeviceCount: updated.pairedDevices.length }));
        }
      } catch (err) {
        console.error('Failed to revoke device:', err);
      }
    }
  };

  const handleCopyPin = () => {
    if (pin && pin !== '----') {
      navigator.clipboard.writeText(pin);
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    }
  };

  const handleCopyQr = () => {
    if (serverInfo && pin && pin !== '----') {
      let payload = `pcremote://${serverInfo.ip}:${serverInfo.port}?pin=${pin}&name=${encodeURIComponent(serverInfo.hostname)}`;
      if (serverInfo.fingerprint) {
        payload += `&fp=${encodeURIComponent(serverInfo.fingerprint)}&tls=true`;
      }
      if (serverInfo.altIps && serverInfo.altIps.length > 0) {
        payload += `&alt=${encodeURIComponent(serverInfo.altIps.join(','))}`;
      }
      navigator.clipboard.writeText(payload);
      setQrCopied(true);
      setTimeout(() => setQrCopied(false), 2000);
    }
  };

  const handleRegeneratePin = async () => {
    if (electron && typeof electron.regeneratePin === 'function') {
      try {
        const newPin = await electron.regeneratePin();
        setPin(newPin);
        if (serverInfo) {
          generateQR(serverInfo.ip, serverInfo.port, newPin, serverInfo.hostname, serverInfo.fingerprint, serverInfo.altIps);
        }
        return;
      } catch (err) {}
    }
    fetchServerState();
  };

  const handleToggleStartup = async (enable: boolean) => {
    setDesktopSettings((prev) => ({ ...prev, openAtLogin: enable }));
    if (electron && typeof electron.setStartupSetting === 'function') {
      try {
        const updated = await electron.setStartupSetting(enable);
        setDesktopSettings((prev) => ({ ...prev, openAtLogin: updated }));
      } catch (err) {
        console.error('Failed to set startup setting:', err);
      }
    }
  };

  const handleToggleSetting = async (key: keyof DesktopSettingsData, value: any) => {
    const updated = { ...desktopSettings, [key]: value };
    setDesktopSettings(updated);
    if (electron && typeof electron.setDesktopConfig === 'function') {
      const res = await electron.setDesktopConfig({ [key]: value });
      if (res) setDesktopSettings(res);
    }
  };

  const handleRevokeAllDevices = async () => {
    if (electron && typeof electron.revokeAllPairedDevices === 'function') {
      const res = await electron.revokeAllPairedDevices();
      if (res && res.success) {
        setDesktopSettings((prev) => ({ ...prev, pairedDeviceCount: 0 }));
      }
    }
  };

  const handleMinimize = () => {
    if (electron && typeof electron.windowMinimize === 'function') {
      electron.windowMinimize();
    }
  };

  const handleCloseToTray = () => {
    if (electron && typeof electron.minimizeToTray === 'function') {
      electron.minimizeToTray();
    }
  };

  return (
    <div className="relative flex flex-col h-screen w-screen bg-[#09090b] text-zinc-100 select-none overflow-hidden font-sans border border-zinc-800 rounded-xl shadow-2xl">
      {/* Frameless Draggable Titlebar */}
      <header
        style={{ WebkitAppRegion: 'drag' } as React.CSSProperties}
        className="flex items-center justify-between px-3.5 py-2.5 bg-[#121215] border-b border-zinc-800/80 cursor-move app-drag"
      >
        <div className="flex items-center gap-2 app-no-drag">
          <div className="relative flex items-center justify-center w-5 h-5 rounded-md bg-cyan-500/10 border border-cyan-500/30 text-cyan-400">
            <Radio className="w-3 h-3 animate-pulse" />
          </div>
          <h1 className="text-xs font-bold tracking-wide text-zinc-100 flex items-center gap-1.5">
            PC CONTROLLER
            <span className="text-[10px] px-1 py-0.2 rounded bg-zinc-800 text-zinc-400 font-mono">
              v1.0.0
            </span>
          </h1>
        </div>

        {/* Window Controls (No-Drag) */}
        <div
          style={{ WebkitAppRegion: 'no-drag' } as React.CSSProperties}
          className="flex items-center gap-1 app-no-drag"
        >
          <button
            onClick={handleMinimize}
            title="Minimize Window"
            className="p-1 rounded-md hover:bg-zinc-800 text-zinc-400 hover:text-zinc-200 transition-colors"
          >
            <Minus className="w-3.5 h-3.5" />
          </button>
          <button
            onClick={handleCloseToTray}
            title="Hide to System Tray"
            className="p-1 rounded-md hover:bg-rose-950/50 text-zinc-400 hover:text-rose-300 transition-colors"
          >
            <X className="w-3.5 h-3.5" />
          </button>
        </div>
      </header>

      {/* Online Status Bar */}
      <div className="flex items-center justify-between px-3.5 py-1.5 bg-emerald-950/20 border-b border-emerald-900/30 text-[11px]">
        <div className="flex items-center gap-1.5 text-emerald-400 font-medium">
          <span className="relative flex h-2 w-2">
            <span className="animate-ping absolute inline-flex h-full w-full rounded-full bg-emerald-400 opacity-75"></span>
            <span className="relative inline-flex rounded-full h-2 w-2 bg-emerald-500"></span>
          </span>
          <span className="font-mono">ws://{serverInfo?.ip || '127.0.0.1'}:8080</span>
        </div>

        <div className="flex items-center gap-1 text-zinc-400 bg-zinc-900/80 px-2 py-0.5 rounded-full border border-zinc-800 text-[10px]">
          <Smartphone className="w-3 h-3 text-cyan-400" />
          <span>{serverInfo?.connectedClients || 0} Connected</span>
        </div>
      </div>

      {/* Navigation Tabs */}
      <div
        style={{ WebkitAppRegion: 'no-drag' } as React.CSSProperties}
        className="flex px-3.5 pt-2.5 pb-2.5 gap-1.5 border-b border-zinc-800/60 bg-[#0c0c0e] app-no-drag"
      >
        <button
          onClick={() => setActiveTab('pairing')}
          className={`flex items-center gap-1.5 px-2.5 py-1 rounded-lg text-xs font-semibold transition-all ${
            activeTab === 'pairing'
              ? 'bg-cyan-500/15 text-cyan-400 border border-cyan-500/30 shadow-sm'
              : 'text-zinc-400 hover:text-zinc-200 hover:bg-zinc-800/50'
          }`}
        >
          <QrCode className="w-3 h-3" />
          Pairing & QR
        </button>

        <button
          onClick={() => setActiveTab('devices')}
          className={`flex items-center gap-1.5 px-2.5 py-1 rounded-lg text-xs font-semibold transition-all ${
            activeTab === 'devices'
              ? 'bg-cyan-500/15 text-cyan-400 border border-cyan-500/30 shadow-sm'
              : 'text-zinc-400 hover:text-zinc-200 hover:bg-zinc-800/50'
          }`}
        >
          <Smartphone className="w-3 h-3" />
          <span>Connected Phones</span>
          {devicesData.liveClients.length > 0 && (
            <span className="ml-0.5 px-1.5 py-0.2 text-[9px] bg-emerald-500/25 text-emerald-400 border border-emerald-500/40 rounded-full font-mono font-bold">
              {devicesData.liveClients.length}
            </span>
          )}
        </button>

        <button
          onClick={() => setActiveTab('settings')}
          className={`flex items-center gap-1.5 px-2.5 py-1 rounded-lg text-xs font-semibold transition-all ${
            activeTab === 'settings'
              ? 'bg-cyan-500/15 text-cyan-400 border border-cyan-500/30 shadow-sm'
              : 'text-zinc-400 hover:text-zinc-200 hover:bg-zinc-800/50'
          }`}
        >
          <Settings className="w-3 h-3" />
          Settings
        </button>
      </div>

      {/* Main Content Body */}
      <main
        style={{ WebkitAppRegion: 'no-drag' } as React.CSSProperties}
        className="flex-1 overflow-y-auto p-3.5 flex flex-col app-no-drag"
      >
        {activeTab === 'pairing' && (
          <div className="flex flex-col items-center w-full max-w-[280px] mx-auto my-auto">
            {/* QR Code Container */}
            <div className="relative p-2 bg-white rounded-xl shadow-lg shadow-cyan-950/20 border border-zinc-700/40 mb-2.5 transition-transform hover:scale-[1.01]">
              {qrDataUrl ? (
                <img
                  src={qrDataUrl}
                  alt="Pairing QR Code"
                  className="w-40 h-40 block rounded-lg pointer-events-none"
                />
              ) : (
                <div className="w-40 h-40 flex flex-col items-center justify-center text-zinc-500 text-xs gap-2">
                  <RefreshCw className="w-5 h-5 animate-spin text-cyan-500" />
                  <span>Loading QR Code...</span>
                </div>
              )}
            </div>

            {/* 4-Digit PIN Code Box */}
            <div className="w-full bg-[#151518] border border-zinc-800 rounded-xl p-2 mb-2 text-center shadow-inner">
              <div className="flex items-center justify-between px-1 mb-1">
                <span className="text-[10px] uppercase font-bold tracking-wider text-zinc-400">
                  4-Digit Pairing PIN
                </span>
                {pinRemainingSec !== null && pinRemainingSec > 0 && (
                  <span className="text-[9.5px] font-mono text-cyan-400/80 bg-cyan-950/60 px-1.5 py-0.2 rounded border border-cyan-900/50">
                    Auto-refresh: {Math.floor(pinRemainingSec / 60)}:{(pinRemainingSec % 60).toString().padStart(2, '0')}
                  </span>
                )}
              </div>

              <div className="flex items-center justify-center gap-1.5 mb-0.5">
                {(pin || '----').split('').map((char, i) => (
                  <div
                    key={i}
                    className="w-9 h-9 bg-zinc-900 border border-cyan-500/40 rounded-lg flex items-center justify-center text-lg font-mono font-extrabold text-cyan-400 shadow-[0_0_10px_rgba(56,189,248,0.15)]"
                  >
                    {char}
                  </div>
                ))}
              </div>
            </div>

            {/* Short Authentication String (SAS) Safety Code */}
            {serverInfo?.fingerprint && (
              <div className="w-full bg-[#101514] border border-emerald-900/50 rounded-xl p-2 mb-2 text-center shadow-inner">
                <div className="text-[10px] uppercase font-bold tracking-wider text-emerald-400 flex items-center justify-center gap-1 mb-0.5">
                  <ShieldCheck className="w-3 h-3 text-emerald-400" />
                  TLS Safety Code (SAS)
                </div>
                <div className="flex items-center justify-center gap-2">
                  <span className="font-mono text-sm font-extrabold text-emerald-300 tracking-widest">
                    {deriveSasCode(serverInfo.fingerprint)}
                  </span>
                  <span className="text-xs">
                    {deriveSasEmojis(serverInfo.fingerprint)}
                  </span>
                </div>
                <div className="text-[9px] text-zinc-400 mt-0.5">
                  Verify this code on phone when connecting manually
                </div>
              </div>
            )}

            {/* Action Buttons */}
            <div className="grid grid-cols-2 gap-2 w-full">
              <button
                onClick={handleCopyPin}
                className="flex items-center justify-center gap-1 py-1.5 px-3 rounded-lg bg-cyan-600 hover:bg-cyan-500 text-white font-semibold text-xs transition-colors shadow-md shadow-cyan-950/40 active:scale-95"
              >
                {copied ? <Check className="w-3.5 h-3.5 text-emerald-300" /> : <Copy className="w-3.5 h-3.5" />}
                <span>{copied ? 'Copied!' : 'Copy PIN'}</span>
              </button>

              <button
                onClick={handleRegeneratePin}
                className="flex items-center justify-center gap-1 py-1.5 px-3 rounded-lg bg-zinc-800 hover:bg-zinc-700 text-zinc-200 font-semibold text-xs border border-zinc-700 transition-colors active:scale-95"
              >
                <RefreshCw className="w-3.5 h-3.5 text-zinc-400" />
                <span>New PIN</span>
              </button>
            </div>
          </div>
        )}

        {activeTab === 'devices' && (
          <div className="w-full flex flex-col gap-2.5 text-xs">
            {/* Header Summary Bar */}
            <div className="flex items-center justify-between px-1">
              <div className="flex items-center gap-1.5 font-bold text-zinc-200 text-xs">
                <Smartphone className="w-3.5 h-3.5 text-cyan-400" />
                <span>Linked Mobile Devices</span>
              </div>
              <span className="text-[10px] px-2 py-0.5 rounded-full bg-cyan-950/60 border border-cyan-800/60 text-cyan-300 font-mono">
                {devicesData.liveClients.length} Live / {devicesData.pairedDevices.length} Saved
              </span>
            </div>

            {/* Section 1: Live Active WebSocket Connections */}
            <div className="bg-[#151518] border border-zinc-800 rounded-xl p-3 flex flex-col gap-2">
              <div className="flex items-center justify-between">
                <div className="text-[10px] uppercase font-bold text-zinc-400 flex items-center gap-1.5">
                  <Radio className="w-3 h-3 text-emerald-400 animate-pulse" />
                  <span>Real-time Active Connections ({devicesData.liveClients.length})</span>
                </div>
                {devicesData.liveClients.length > 0 && (
                  <span className="text-[9px] text-emerald-400 bg-emerald-950/50 border border-emerald-900 px-1.5 py-0.5 rounded font-mono font-bold">
                    WSS CONNECTED
                  </span>
                )}
              </div>

              {devicesData.liveClients.length === 0 ? (
                <div className="py-3.5 px-2 rounded-lg bg-zinc-900/40 border border-zinc-800/60 text-center text-zinc-500 text-[11px] flex flex-col items-center gap-1.5">
                  <Smartphone className="w-5 h-5 text-zinc-600 mb-0.5" />
                  <span>No mobile device is actively connected right now.</span>
                </div>
              ) : (
                <div className="flex flex-col gap-2">
                  {devicesData.liveClients.map((client) => (
                    <div
                      key={client.id}
                      className="flex items-center justify-between p-2.5 rounded-lg bg-zinc-900/80 border border-emerald-500/30 shadow-sm"
                    >
                      <div className="flex items-center gap-2.5 min-w-0">
                        <div className="relative flex items-center justify-center w-8 h-8 rounded-lg bg-emerald-950/60 border border-emerald-500/50 text-emerald-400 shrink-0">
                          <Smartphone className="w-4 h-4" />
                          <span className="absolute -bottom-0.5 -right-0.5 w-2.5 h-2.5 bg-emerald-500 rounded-full border-2 border-[#151518]"></span>
                        </div>
                        <div className="min-w-0">
                          <div className="font-bold text-zinc-100 flex items-center gap-1.5 truncate">
                            <span>{client.clientName || 'Mobile Phone'}</span>
                            <span className="text-[9px] px-1 py-0.2 rounded bg-emerald-500/20 text-emerald-300 font-mono">
                              {client.os || 'Phone'}
                            </span>
                          </div>
                          <div className="text-[10px] font-mono text-zinc-400 flex items-center gap-2 mt-0.5">
                            <span className="text-cyan-400">{client.ip}</span>
                            <span>•</span>
                            <span className="text-zinc-500">{formatTimeAgo(client.connectedAt)}</span>
                          </div>
                        </div>
                      </div>

                      <button
                        onClick={() => handleDisconnectClient(client.id)}
                        title="Disconnect this phone"
                        className="flex items-center gap-1 px-2 py-1 bg-rose-950/50 hover:bg-rose-900/80 border border-rose-800/80 text-rose-300 rounded text-[10.5px] font-medium transition-colors shrink-0 active:scale-95"
                      >
                        <LogOut className="w-3 h-3" />
                        <span>Kick</span>
                      </button>
                    </div>
                  ))}
                </div>
              )}
            </div>

            {/* Section 2: Remembered / Saved Devices */}
            <div className="bg-[#151518] border border-zinc-800 rounded-xl p-3 flex flex-col gap-2">
              <div className="flex items-center justify-between">
                <div className="text-[10px] uppercase font-bold text-zinc-400 flex items-center gap-1.5">
                  <ShieldCheck className="w-3 h-3 text-cyan-400" />
                  <span>Remembered Paired Devices ({devicesData.pairedDevices.length})</span>
                </div>
                {devicesData.pairedDevices.length > 0 && (
                  <button
                    onClick={handleRevokeAllDevices}
                    className="text-[9.5px] text-rose-400 hover:text-rose-300 hover:underline font-semibold"
                  >
                    Revoke All
                  </button>
                )}
              </div>

              {devicesData.pairedDevices.length === 0 ? (
                <div className="py-3 px-2 rounded-lg bg-zinc-900/40 border border-zinc-800/60 text-center text-zinc-500 text-[11px] flex flex-col items-center gap-1">
                  <ShieldAlert className="w-4 h-4 text-zinc-600 mb-0.5" />
                  <span>No saved devices. New phones pair via PIN in Pairing tab.</span>
                </div>
              ) : (
                <div className="flex flex-col gap-1.5 max-h-[160px] overflow-y-auto pr-0.5">
                  {devicesData.pairedDevices.map((dev) => (
                    <div
                      key={dev.token}
                      className="flex items-center justify-between p-2 rounded-lg bg-zinc-900/60 border border-zinc-800 text-[11px]"
                    >
                      <div className="flex items-center gap-2 min-w-0">
                        <div className="w-6 h-6 rounded-md bg-zinc-800 flex items-center justify-center text-zinc-400 shrink-0">
                          <Smartphone className="w-3.5 h-3.5" />
                        </div>
                        <div className="min-w-0">
                          <div className="font-semibold text-zinc-200 truncate flex items-center gap-1.5">
                            <span>{dev.deviceName}</span>
                            {dev.isOnline && (
                              <span className="text-[8.5px] px-1 py-0.1 rounded bg-emerald-500/20 text-emerald-400 border border-emerald-500/30 font-medium">
                                online
                              </span>
                            )}
                          </div>
                          <div className="text-[9.5px] font-mono text-zinc-500 flex items-center gap-1.5">
                            <span>{dev.ip}</span>
                            <span>•</span>
                            <span>Seen {formatTimeAgo(dev.lastConnectedAt)}</span>
                          </div>
                        </div>
                      </div>

                      <button
                        onClick={() => handleRevokeDevice(dev.token)}
                        title="Revoke pairing authorization"
                        className="p-1 rounded text-zinc-500 hover:text-rose-400 hover:bg-rose-950/30 transition-colors shrink-0"
                      >
                        <Trash2 className="w-3.5 h-3.5" />
                      </button>
                    </div>
                  ))}
                </div>
              )}
            </div>

            {/* Quick Action / Pairing Promotion Card */}
            <div className="bg-gradient-to-r from-cyan-950/20 via-zinc-900/60 to-cyan-950/20 border border-cyan-900/40 rounded-xl p-2.5 flex items-center justify-between text-[11px]">
              <div className="flex items-center gap-2">
                <QrCode className="w-4 h-4 text-cyan-400 shrink-0" />
                <span className="text-zinc-300">Want to link a new phone?</span>
              </div>
              <button
                onClick={() => setActiveTab('pairing')}
                className="px-2.5 py-1 bg-cyan-600 hover:bg-cyan-500 text-white font-semibold rounded-lg text-[10.5px] transition-colors shadow-sm active:scale-95"
              >
                Scan QR Code
              </button>
            </div>
          </div>
        )}

        {/* ⚙️ SETTINGS TAB */}
        {activeTab === 'settings' && (
          <div className="w-full flex flex-col gap-2.5 text-xs">
            {/* Group 1: Startup & Behavior */}
            <div className="bg-[#151518] border border-zinc-800 rounded-xl p-3 flex flex-col gap-2.5">
              <div className="text-[10px] uppercase font-bold text-zinc-400 flex items-center gap-1">
                <Power className="w-3 h-3 text-cyan-400" /> System & Startup
              </div>

              {/* Start with Windows Toggle */}
              <label className="flex items-center justify-between cursor-pointer group select-none">
                <div>
                  <div className="font-semibold text-zinc-200 group-hover:text-white transition-colors">Start with Windows</div>
                  <div className="text-[10.5px] text-zinc-400">Launch minimized on PC boot</div>
                </div>
                <input
                  type="checkbox"
                  checked={desktopSettings.openAtLogin}
                  onChange={(e) => handleToggleStartup(e.target.checked)}
                  className="w-4 h-4 accent-cyan-500 cursor-pointer"
                />
              </label>

              {/* Minimize to Tray Toggle */}
              <label className="flex items-center justify-between pt-2 border-t border-zinc-800/80 cursor-pointer group select-none">
                <div>
                  <div className="font-semibold text-zinc-200 group-hover:text-white transition-colors">Minimize on Close [X]</div>
                  <div className="text-[10.5px] text-zinc-400">Keep running in system tray</div>
                </div>
                <input
                  type="checkbox"
                  checked={desktopSettings.minimizeToTrayOnClose}
                  onChange={(e) => handleToggleSetting('minimizeToTrayOnClose', e.target.checked)}
                  className="w-4 h-4 accent-cyan-500 cursor-pointer"
                />
              </label>
            </div>

            {/* Group 2: Security & Pairing */}
            <div className="bg-[#151518] border border-zinc-800 rounded-xl p-3 flex flex-col gap-2.5">
              <div className="text-[10px] uppercase font-bold text-zinc-400 flex items-center gap-1">
                <Shield className="w-3 h-3 text-emerald-400" /> Security & Pairing
              </div>

              {/* Trust Paired Devices Toggle */}
              <label className="flex items-center justify-between cursor-pointer group select-none">
                <div>
                  <div className="font-semibold text-zinc-200 group-hover:text-white transition-colors">Remember Paired Devices</div>
                  <div className="text-[10.5px] text-zinc-400">
                    {desktopSettings.trustPairedDevices
                      ? 'Connected phones reconnect without PIN (New phones need PIN)'
                      : 'Always require PIN on every connection'}
                  </div>
                </div>
                <input
                  type="checkbox"
                  checked={desktopSettings.trustPairedDevices}
                  onChange={(e) => handleToggleSetting('trustPairedDevices', e.target.checked)}
                  className="w-4 h-4 accent-cyan-500 cursor-pointer"
                />
              </label>

              {/* Remembered Devices Count & Revoke */}
              <div className="flex items-center justify-between pt-2 border-t border-zinc-800/80">
                <div>
                  <div className="font-semibold text-zinc-200">Paired Devices List</div>
                  <div className="text-[10.5px] text-zinc-400">
                    {desktopSettings.pairedDeviceCount ?? 0} phone(s) currently remembered
                  </div>
                </div>
                <button
                  onClick={handleRevokeAllDevices}
                  className="px-2.5 py-1 bg-red-950/60 border border-red-800/80 text-red-300 hover:bg-red-900/80 rounded text-[11px] font-semibold transition-colors active:scale-95"
                >
                  Revoke All
                </button>
              </div>

              {/* Require Approval Modal */}
              <label className="flex items-center justify-between pt-2 border-t border-zinc-800/80 cursor-pointer group select-none">
                <div>
                  <div className="font-semibold text-zinc-200 group-hover:text-white transition-colors">Require Pairing Approval</div>
                  <div className="text-[10.5px] text-zinc-400">Show modal popup on PC when new phone pairs</div>
                </div>
                <input
                  type="checkbox"
                  checked={desktopSettings.requirePairingApproval}
                  onChange={(e) => handleToggleSetting('requirePairingApproval', e.target.checked)}
                  className="w-4 h-4 accent-emerald-500 cursor-pointer"
                />
              </label>

              {/* Auto PIN Rotation */}
              <div className="flex items-center justify-between pt-2 border-t border-zinc-800/80">
                <div>
                  <div className="font-semibold text-zinc-200">PIN Rotation</div>
                  <div className="text-[10.5px] text-zinc-400">Regenerate pairing PIN code</div>
                </div>
                <select
                  value={desktopSettings.autoPinRotation}
                  onChange={(e) => handleToggleSetting('autoPinRotation', e.target.value)}
                  className="bg-zinc-900 border border-zinc-700 rounded px-2 py-1 text-cyan-400 font-semibold text-[11px]"
                >
                  <option value="24h">Every 24 Hours</option>
                  <option value="7d">Every 7 Days</option>
                  <option value="never">Never (Static)</option>
                </select>
              </div>
            </div>

            {/* Group 3: Permissions & Privacy Guardrails */}
            <div className="bg-[#151518] border border-zinc-800 rounded-xl p-3 flex flex-col gap-2.5">
              <div className="text-[10px] uppercase font-bold text-zinc-400 flex items-center gap-1">
                <Lock className="w-3 h-3 text-cyan-400" /> Permissions & Privacy Guardrails
              </div>

              {/* Privacy Mode */}
              <label className="flex items-center justify-between cursor-pointer group select-none">
                <div>
                  <div className="font-semibold text-zinc-200 group-hover:text-white transition-colors">Privacy Mode</div>
                  <div className="text-[10.5px] text-zinc-400">Mask window titles in telemetry stream</div>
                </div>
                <input
                  type="checkbox"
                  checked={desktopSettings.privacyMode ?? false}
                  onChange={(e) => handleToggleSetting('privacyMode', e.target.checked)}
                  className="w-4 h-4 accent-cyan-500 cursor-pointer"
                />
              </label>

              {/* Allow System / Win Keys */}
              <label className="flex items-center justify-between pt-2 border-t border-zinc-800/80 cursor-pointer group select-none">
                <div>
                  <div className="font-semibold text-zinc-200 group-hover:text-white transition-colors">Allow System / Win Keys</div>
                  <div className="text-[10.5px] text-zinc-400">Allow remote Win key & OS shortcuts</div>
                </div>
                <input
                  type="checkbox"
                  checked={desktopSettings.allowSystemKeys ?? false}
                  onChange={(e) => handleToggleSetting('allowSystemKeys', e.target.checked)}
                  className="w-4 h-4 accent-amber-500 cursor-pointer"
                />
              </label>

              {/* Allow Clipboard Sync */}
              <label className="flex items-center justify-between pt-2 border-t border-zinc-800/80 cursor-pointer group select-none">
                <div>
                  <div className="font-semibold text-zinc-200 group-hover:text-white transition-colors">Remote Clipboard Sync</div>
                  <div className="text-[10.5px] text-zinc-400">Allow reading & writing PC clipboard</div>
                </div>
                <input
                  type="checkbox"
                  checked={desktopSettings.allowClipboardSync ?? true}
                  onChange={(e) => handleToggleSetting('allowClipboardSync', e.target.checked)}
                  className="w-4 h-4 accent-emerald-500 cursor-pointer"
                />
              </label>
            </div>

            {/* Group 4: Server Diagnostic & Auto-Updater */}
            <div className="bg-[#151518] border border-zinc-800 rounded-xl p-3 flex flex-col gap-2.5 text-[11px] text-zinc-400">
              <div className="text-[10px] uppercase font-bold text-zinc-400 flex items-center justify-between">
                <span className="flex items-center gap-1">
                  <Layers className="w-3 h-3 text-cyan-400" /> System & Updates
                </span>
                <span className="font-mono text-zinc-200">v1.0.0</span>
              </div>

              {/* Update Check Action */}
              <div className="flex items-center justify-between pt-1 border-t border-zinc-800/80">
                <div>
                  <div className="font-semibold text-zinc-200">Software Updates</div>
                  <div className="text-[10px] text-zinc-400">
                    {updateMessage || (updateInfo?.hasUpdate ? `Update v${updateInfo.latestVersion} available` : 'Check for new releases')}
                  </div>
                </div>
                <button
                  onClick={handleCheckForUpdates}
                  disabled={isCheckingUpdate}
                  className="px-2.5 py-1 bg-cyan-950/60 border border-cyan-700/60 text-cyan-300 hover:bg-cyan-900/60 rounded text-[11px] font-semibold flex items-center gap-1 transition-colors active:scale-95 disabled:opacity-50"
                >
                  <RefreshCw className={`w-3 h-3 ${isCheckingUpdate ? 'animate-spin' : ''}`} />
                  {isCheckingUpdate ? 'Checking...' : 'Check Now'}
                </button>
              </div>

              {/* Update Available Card */}
              {updateInfo?.hasUpdate && (
                <div className="bg-gradient-to-br from-cyan-950/40 to-blue-950/40 border border-cyan-500/40 rounded-lg p-2.5 flex flex-col gap-2">
                  <div className="flex items-center justify-between">
                    <span className="text-xs font-bold text-cyan-200 flex items-center gap-1">
                      <Sparkles className="w-3.5 h-3.5 text-cyan-400" /> PC Controller v{updateInfo.latestVersion}
                    </span>
                    <span className="text-[9.5px] bg-cyan-500/20 text-cyan-300 px-1.5 py-0.5 rounded font-mono font-bold">
                      NEW RELEASE
                    </span>
                  </div>

                  <p className="text-[10px] text-zinc-300 line-clamp-2">
                    {updateInfo.releaseNotes}
                  </p>

                  {/* Progress Bar */}
                  {downloadProgress && isDownloadingUpdate && (
                    <div className="w-full flex flex-col gap-1">
                      <div className="w-full bg-zinc-800 h-1.5 rounded-full overflow-hidden">
                        <div
                          className="bg-cyan-400 h-full transition-all duration-150"
                          style={{ width: `${downloadProgress.percent}%` }}
                        />
                      </div>
                      <div className="flex justify-between text-[9px] text-zinc-400 font-mono">
                        <span>Downloading...</span>
                        <span>{downloadProgress.percent}%</span>
                      </div>
                    </div>
                  )}

                  {/* Action Buttons */}
                  <div className="flex justify-end gap-2 pt-1">
                    {updateDownloadedPath ? (
                      <button
                        onClick={handleInstallUpdate}
                        className="px-3 py-1 bg-emerald-600 hover:bg-emerald-500 text-black font-bold text-[11px] rounded shadow-lg shadow-emerald-950 transition-colors active:scale-95 flex items-center gap-1"
                      >
                        <ArrowUpCircle className="w-3 h-3" /> Restart & Install
                      </button>
                    ) : (
                      <button
                        onClick={handleDownloadUpdate}
                        disabled={isDownloadingUpdate}
                        className="px-3 py-1 bg-cyan-500 hover:bg-cyan-400 text-black font-bold text-[11px] rounded shadow-lg shadow-cyan-950 transition-colors active:scale-95 flex items-center gap-1 disabled:opacity-50"
                      >
                        <Download className="w-3 h-3" />
                        {isDownloadingUpdate ? 'Downloading...' : 'Download Update'}
                      </button>
                    )}
                  </div>
                </div>
              )}

              <div className="flex justify-between pt-1 border-t border-zinc-800/80">
                <span>WebSocket Port:</span>
                <span className="font-mono text-cyan-400">8080</span>
              </div>
              <div className="flex justify-between">
                <span>mDNS Service:</span>
                <span className="font-mono text-emerald-400">_pcremote._tcp.local</span>
              </div>
            </div>
          </div>
        )}
      </main>

      {/* Footer */}
      <footer
        style={{ WebkitAppRegion: 'no-drag' } as React.CSSProperties}
        className="px-3.5 py-1.5 bg-[#121215] border-t border-zinc-800/80 flex items-center justify-between text-[10px] text-zinc-400 app-no-drag"
      >
        <span>Scan with mobile app to pair</span>
        <button
          onClick={handleCloseToTray}
          className="text-cyan-400 hover:underline font-medium"
        >
          Hide to Tray
        </button>
      </footer>

      {/* 🔔 PAIRING AUTHORIZATION REQUEST MODAL POPUP */}
      {pairingRequest && (
        <div className="absolute inset-0 bg-black/85 backdrop-blur-md z-50 flex items-center justify-center p-4 animate-in fade-in zoom-in-95 duration-200">
          <div className="w-full max-w-[320px] bg-[#151518] border-2 border-cyan-500/50 rounded-2xl p-4 shadow-2xl shadow-cyan-950 flex flex-col items-center text-center">
            {/* Pulsing Shield Icon */}
            <div className="relative mb-3 flex items-center justify-center">
              <div className="w-12 h-12 rounded-full bg-cyan-500/20 border border-cyan-500/50 flex items-center justify-center text-cyan-400">
                <Smartphone className="w-6 h-6 animate-pulse" />
              </div>
              <div className="absolute -top-1 -right-1 bg-amber-500 text-black rounded-full p-1 shadow-md">
                <ShieldAlert className="w-3.5 h-3.5" />
              </div>
            </div>

            <h2 className="text-sm font-bold text-zinc-100 mb-1">
              Pairing Authorization Request
            </h2>

            <p className="text-[11px] text-zinc-400 mb-3 px-2">
              A mobile phone entered the pairing PIN and requests permission to control this PC:
            </p>

            {/* Device Info Card */}
            <div className="w-full bg-[#0c0c0e] border border-zinc-800 rounded-xl p-3 mb-3 text-left">
              <div className="flex items-center justify-between mb-1.5">
                <span className="text-[10px] uppercase font-bold text-zinc-400">Device Name</span>
                <span className="text-xs font-bold text-cyan-400 truncate max-w-[160px]">
                  {pairingRequest.clientName}
                </span>
              </div>

              <div className="flex items-center justify-between mb-1.5">
                <span className="text-[10px] uppercase font-bold text-zinc-400">IP Address</span>
                <span className="text-xs font-mono text-zinc-300">
                  {pairingRequest.ip}
                </span>
              </div>

              {serverInfo?.fingerprint && (
                <div className="flex items-center justify-between mb-1.5 bg-emerald-950/30 px-2 py-1 rounded-md border border-emerald-900/40">
                  <span className="text-[10px] uppercase font-bold text-emerald-400">Safety Code</span>
                  <span className="text-xs font-mono font-bold text-emerald-300">
                    {deriveSasCode(serverInfo.fingerprint)} {deriveSasEmojis(serverInfo.fingerprint)}
                  </span>
                </div>
              )}

              <div className="flex items-center justify-between text-[10px] text-zinc-400 pt-1.5 border-t border-zinc-800/80">
                <span className="flex items-center gap-1">
                  <Clock className="w-3 h-3 text-amber-400" /> Auto-decline in
                </span>
                <span className="font-mono font-bold text-amber-400">{countdown}s</span>
              </div>
            </div>

            {/* Accept / Decline Action Buttons */}
            <div className="grid grid-cols-2 gap-2.5 w-full">
              <button
                onClick={() => handlePairingResponse(false)}
                className="flex items-center justify-center gap-1.5 py-2.5 px-3 rounded-xl bg-zinc-800 hover:bg-rose-950/80 text-rose-300 hover:text-rose-200 border border-zinc-700 hover:border-rose-800 font-semibold text-xs transition-all active:scale-95"
              >
                <ShieldX className="w-4 h-4 text-rose-400" />
                <span>Decline</span>
              </button>

              <button
                onClick={() => handlePairingResponse(true)}
                className="flex items-center justify-center gap-1.5 py-2.5 px-3 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white font-bold text-xs transition-all shadow-lg shadow-emerald-950/50 active:scale-95 border border-emerald-400/40"
              >
                <ShieldCheck className="w-4 h-4 text-emerald-100" />
                <span>Authorize</span>
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
