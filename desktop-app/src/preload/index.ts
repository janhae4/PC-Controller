import { contextBridge, ipcRenderer } from 'electron';

export interface PairingRequestData {
  id: string;
  clientName: string;
  ip: string;
  pin: string;
  timestamp: number;
}

export interface DesktopSettingsData {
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

export interface UpdateInfoData {
  hasUpdate: boolean;
  currentVersion: string;
  latestVersion: string;
  releaseNotes?: string;
  downloadUrl?: string;
  fileName?: string;
  publishedAt?: string;
}

export interface DownloadProgressData {
  percent: number;
  transferredBytes: number;
  totalBytes: number;
}

export interface ElectronApi {
  getServerInfo: () => Promise<{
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
  }>;
  getPin: () => Promise<string>;
  regeneratePin: () => Promise<string>;
  windowMinimize: () => Promise<void>;
  minimizeToTray: () => Promise<void>;
  quitApp: () => Promise<void>;
  onPairingRequest: (callback: (request: PairingRequestData) => void) => () => void;
  respondPairingRequest: (id: string, accepted: boolean) => Promise<{ success: boolean; error?: string }>;
  getDesktopSettings: () => Promise<DesktopSettingsData>;
  setStartupSetting: (enable: boolean) => Promise<boolean>;
  setDesktopConfig: (config: Partial<DesktopSettingsData>) => Promise<DesktopSettingsData>;
  revokeAllPairedDevices: () => Promise<{ success: boolean; pairedDeviceCount: number }>;
  getConnectedDevices: () => Promise<ConnectedDevicesData>;
  disconnectClient: (id: string) => Promise<{ success: boolean; error?: string }>;
  revokePairedDevice: (token: string) => Promise<{ success: boolean; pairedDeviceCount: number; error?: string }>;
  checkForUpdates: () => Promise<UpdateInfoData>;
  downloadUpdate: (downloadUrl: string) => Promise<{ success: boolean; path?: string; error?: string }>;
  installUpdate: () => Promise<void>;
  getLatestTelemetry: () => Promise<any>;
  onUpdateAvailable: (callback: (info: UpdateInfoData) => void) => () => void;
  onDownloadProgress: (callback: (progress: DownloadProgressData) => void) => () => void;
}

const api: ElectronApi = {
  getLatestTelemetry: () => ipcRenderer.invoke('get-latest-telemetry'),
  getServerInfo: () => ipcRenderer.invoke('get-server-info'),
  getPin: () => ipcRenderer.invoke('get-pin'),
  regeneratePin: () => ipcRenderer.invoke('regenerate-pin'),
  windowMinimize: () => ipcRenderer.invoke('window-minimize'),
  minimizeToTray: () => ipcRenderer.invoke('minimize-to-tray'),
  quitApp: () => ipcRenderer.invoke('quit-app'),
  onPairingRequest: (callback: (request: PairingRequestData) => void) => {
    const handler = (_: any, data: PairingRequestData) => callback(data);
    ipcRenderer.on('incoming-pairing-request', handler);
    return () => {
      ipcRenderer.removeListener('incoming-pairing-request', handler);
    };
  },
  respondPairingRequest: (id: string, accepted: boolean) =>
    ipcRenderer.invoke('respond-pairing-request', { id, accepted }),
  getDesktopSettings: () => ipcRenderer.invoke('get-desktop-settings'),
  setStartupSetting: (enable: boolean) => ipcRenderer.invoke('set-startup-setting', enable),
  setDesktopConfig: (config: Partial<DesktopSettingsData>) => ipcRenderer.invoke('set-desktop-config', config),
  revokeAllPairedDevices: () => ipcRenderer.invoke('revoke-all-paired-devices'),
  getConnectedDevices: () => ipcRenderer.invoke('get-connected-devices'),
  disconnectClient: (id: string) => ipcRenderer.invoke('disconnect-client', { id }),
  revokePairedDevice: (token: string) => ipcRenderer.invoke('revoke-paired-device', { token }),
  checkForUpdates: () => ipcRenderer.invoke('updater:check'),
  downloadUpdate: (downloadUrl: string) => ipcRenderer.invoke('updater:download', { downloadUrl }),
  installUpdate: () => ipcRenderer.invoke('updater:install'),
  onUpdateAvailable: (callback: (info: UpdateInfoData) => void) => {
    const handler = (_: any, data: UpdateInfoData) => callback(data);
    ipcRenderer.on('updater:available', handler);
    return () => {
      ipcRenderer.removeListener('updater:available', handler);
    };
  },
  onDownloadProgress: (callback: (progress: DownloadProgressData) => void) => {
    const handler = (_: any, data: DownloadProgressData) => callback(data);
    ipcRenderer.on('updater:progress', handler);
    return () => {
      ipcRenderer.removeListener('updater:progress', handler);
    };
  },
};

contextBridge.exposeInMainWorld('electron', api);
