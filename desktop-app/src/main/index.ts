import { app, BrowserWindow, ipcMain, shell, screen, powerMonitor } from 'electron';
import path from 'node:path';
import fs from 'node:fs';
import os from 'node:os';
import { fileURLToPath } from 'node:url';
import { z } from 'zod';

import { WindowsDriver } from './drivers/windows';
import { SessionService } from './services/session';
import { PowerSchedulerService } from './services/scheduler';
import { WatchdogService } from './services/watchdog';
import { CertificateService } from './services/certificate';
import { UpdateService } from './services/updater';
import { WsServer } from './server/ws_server';
import { UdpServer } from './server/udp_server';
import { MdnsAdvertiser } from './server/mdns';
import { TrayManager } from './tray';

const __dirname = path.dirname(fileURLToPath(import.meta.url));

const PORT = 8080;
const UDP_PORT = 8081;
const VERSION = app.getVersion() || '1.0.0';

// Desktop Application Settings State
const desktopSettings = {
  openAtLogin: false,
  minimizeToTrayOnClose: true,
  requirePairingApproval: true,
  trustPairedDevices: true,
  autoPinRotation: '24h',
  allowSystemKeys: false,
  allowClipboardSync: true,
  privacyMode: false,
};

// Initialize Core Services
const certService = new CertificateService();
const tlsCreds = certService.getCredentials();
const driver = new WindowsDriver();
const session = new SessionService(5); // 5 minutes PIN validity
const scheduler = new PowerSchedulerService(driver);
const watchdog = new WatchdogService(driver, session, 1000);
const updateService = new UpdateService(VERSION, 'janhae4/PC-Controller');
const wsServer = new WsServer(PORT, VERSION, driver, session, scheduler, tlsCreds);
const udpServer = new UdpServer({ port: UDP_PORT, driver, session });
const mdns = new MdnsAdvertiser(PORT, VERSION, os.hostname(), certService.getFingerprint());

// Configure initial server security permissions
wsServer.setSecurityPermissions({
  allowSystemKeys: desktopSettings.allowSystemKeys,
  allowClipboardSync: desktopSettings.allowClipboardSync,
});

let win: BrowserWindow | null = null;
let trayManager: TrayManager | null = null;
(app as any).isQuitting = false;

/**
 * Positions the BrowserWindow at the bottom-right corner of the current work area (above taskbar).
 */
export function positionWindowBottomRight(targetWin?: BrowserWindow | null, margin: number = 16): void {
  const w = targetWin || win;
  if (!w || w.isDestroyed()) return;

  try {
    const cursorPoint = screen.getCursorScreenPoint();
    const display = screen.getDisplayNearestPoint(cursorPoint) || screen.getPrimaryDisplay();
    const { workArea } = display;
    const [winWidth, winHeight] = w.getSize();

    const x = Math.round(workArea.x + workArea.width - winWidth - margin);
    const y = Math.round(workArea.y + workArea.height - winHeight - margin);

    w.setPosition(x, y, false);
  } catch (err) {
    console.error('[Window] Failed to position window bottom-right:', err);
  }
}

// Single Instance Lock
const gotTheLock = app.requestSingleInstanceLock();
if (!gotTheLock) {
  app.quit();
} else {
  app.on('second-instance', () => {
    if (win) {
      if (win.isMinimized()) win.restore();
      positionWindowBottomRight(win);
      win.show();
      win.focus();
    }
  });
}

async function createWindow() {
  const preloadPath = path.join(__dirname, 'preload.cjs');
  const iconPath = path.join(__dirname, '../dist/icon.png');
  const fallbackIcon = path.join(__dirname, '../public/icon.png');
  const icon = fs.existsSync(iconPath) ? iconPath : (fs.existsSync(fallbackIcon) ? fallbackIcon : undefined);

  win = new BrowserWindow({
    width: 380,
    height: 590,
    resizable: false,
    maximizable: false,
    frame: false,             // Frameless window without OS borders/menu
    titleBarStyle: 'hidden',  // Hide titlebar
    autoHideMenuBar: true,
    backgroundColor: '#09090b',
    icon,
    show: false,
    webPreferences: {
      preload: preloadPath,
      sandbox: true,
      nodeIntegration: false,
      contextIsolation: true,
    },
  });

  win.removeMenu();

  win.once('ready-to-show', () => {
    positionWindowBottomRight(win);
    // Auto-show in dev mode so live changes and HMR are immediately visible
    if (process.env.VITE_DEV_SERVER_URL) {
      win?.show();
    }
  });

  win.on('show', () => {
    positionWindowBottomRight(win);
  });

  win.on('restore', () => {
    positionWindowBottomRight(win);
  });

  // Minimize to Tray on Close
  win.on('close', (event) => {
    if (!(app as any).isQuitting) {
      if (desktopSettings.minimizeToTrayOnClose) {
        event.preventDefault();
        win?.hide();
      }
    }
  });

  // Open external links in default browser
  win.webContents.setWindowOpenHandler(({ url }) => {
    if (url.startsWith('https:') || url.startsWith('http:')) {
      shell.openExternal(url);
    }
    return { action: 'deny' };
  });

  // Setup System Tray
  trayManager = new TrayManager(win, session, mdns, PORT, updateService);
  trayManager.init();

  if (process.env.VITE_DEV_SERVER_URL) {
    await win.loadURL(process.env.VITE_DEV_SERVER_URL);
  } else {
    const distHtml = path.join(__dirname, '../dist/index.html');
    const rendererHtml = path.join(__dirname, '../renderer/index.html');
    const sameDirHtml = path.join(__dirname, 'index.html');

    if (fs.existsSync(distHtml)) {
      await win.loadFile(distHtml);
    } else if (fs.existsSync(rendererHtml)) {
      await win.loadFile(rendererHtml);
    } else if (fs.existsSync(sameDirHtml)) {
      await win.loadFile(sameDirHtml);
    } else {
      await win.loadFile(path.join(app.getAppPath(), 'dist', 'index.html'));
    }
  }
}

const pendingApprovals: Map<string, (accepted: boolean) => void> = new Map();

// App Lifecycle
app.whenReady().then(async () => {
  // 1. Initialize Paired Devices & TLS Self-Signed Certificate with safeStorage (DPAPI)
  session.loadPairedDevices();
  await certService.init();
  wsServer.setTlsCredentials(certService.getCredentials());
  mdns.setFingerprint(certService.getFingerprint());

  // 2. Start Server & Background Services
  await wsServer.start();
  await udpServer.start();
  mdns.start();
  watchdog.start();

  // 3. Register Pairing Approval Bridge with Renderer UI
  wsServer.setPairingRequestCallback((req) => {
    if (!desktopSettings.requirePairingApproval) {
      // Auto-approve if user turned off approval prompt
      return Promise.resolve(true);
    }

    return new Promise<boolean>((resolve) => {
      pendingApprovals.set(req.id, resolve);

      // Bring Desktop Window to front to alert user
      if (win) {
        if (win.isMinimized()) win.restore();
        win.show();
        win.focus();
        win.flashFrame(true);

        // Send event to React renderer
        win.webContents.send('incoming-pairing-request', req);
      }

      // Auto-timeout after 30 seconds
      setTimeout(() => {
        if (pendingApprovals.has(req.id)) {
          const r = pendingApprovals.get(req.id);
          pendingApprovals.delete(req.id);
          r?.(false);
        }
      }, 30000);
    });
  });

  // 4. Background Auto-Update Check (runs after 3 seconds)
  setTimeout(async () => {
    try {
      const info = await updateService.checkForUpdates();
      if (info.hasUpdate && win) {
        win.webContents.send('updater:available', info);
      }
    } catch {
      // Ignore background check failure
    }
  }, 3000);

  // Setup IPC Handlers
  setupIpcHandlers();

  // Create Main Window
  await createWindow();

  // 5. Keep Window Anchored to Bottom-Right when resolution or work area changes
  screen.on('display-metrics-changed', () => {
    if (win && !win.isDestroyed() && win.isVisible()) {
      positionWindowBottomRight(win);
    }
  });

  screen.on('display-added', () => {
    if (win && !win.isDestroyed() && win.isVisible()) {
      positionWindowBottomRight(win);
    }
  });

  // 6. Monitor Workstation Sleep / Resume Events
  powerMonitor.on('suspend', () => {
    console.log('[System Power 💤] Host workstation entering sleep / suspend mode.');
  });

  powerMonitor.on('resume', () => {
    console.log('[System Power ⚡] Host workstation resumed from sleep. Re-announcing mDNS service.');
    try {
      mdns.stop();
      setTimeout(() => {
        mdns.start();
      }, 1500);
    } catch (err) {
      console.warn('[System Power] Failed to re-announce mDNS on resume:', err);
    }
  });

  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) {
      createWindow();
    }
  });
});

app.on('before-quit', () => {
  (app as any).isQuitting = true;
});

app.on('window-all-closed', () => {
  // Remain running in system tray on Windows
});

// Strict Zod Schemas for IPC Channel Payloads
const RespondPairingRequestSchema = z.object({
  id: z.string().min(1).max(128),
  accepted: z.boolean(),
});

const SetStartupSettingSchema = z.boolean();

const SetDesktopConfigSchema = z.object({
  minimizeToTrayOnClose: z.boolean().optional(),
  requirePairingApproval: z.boolean().optional(),
  trustPairedDevices: z.boolean().optional(),
  autoPinRotation: z.enum(['1h', '6h', '24h', '7d', 'never']).optional(),
  allowSystemKeys: z.boolean().optional(),
  allowClipboardSync: z.boolean().optional(),
  privacyMode: z.boolean().optional(),
}).strict();

const DisconnectClientSchema = z.object({
  id: z.string().min(1).max(128),
});

const RevokePairedDeviceSchema = z.object({
  token: z.string().min(1).max(128),
});

function setupIpcHandlers() {
  ipcMain.handle('get-connected-devices', () => {
    const liveClients = wsServer.getConnectedClients();
    const pairedList = session.getPairedDevices();
    const activeTokens = new Set(liveClients.map((c) => c.token).filter(Boolean));
    const activeIps = new Set(liveClients.map((c) => c.ip));

    const pairedDevices = pairedList.map((dev) => ({
      token: dev.token,
      deviceName: dev.deviceName,
      ip: dev.ip,
      pairedAt: dev.pairedAt,
      lastConnectedAt: dev.lastConnectedAt,
      isOnline: activeTokens.has(dev.token) || activeIps.has(dev.ip),
    }));

    return {
      liveClients,
      pairedDevices,
    };
  });

  ipcMain.handle('disconnect-client', (_, payload: unknown) => {
    const parsed = DisconnectClientSchema.safeParse(payload);
    if (!parsed.success) {
      return { success: false, error: 'Invalid client ID' };
    }
    const success = wsServer.disconnectClient(parsed.data.id, 'You have been disconnected from PC.');
    return { success, pairedDeviceCount: session.getPairedDeviceCount() };
  });

  ipcMain.handle('revoke-paired-device', (_, payload: unknown) => {
    const parsed = RevokePairedDeviceSchema.safeParse(payload);
    if (!parsed.success) {
      return { success: false, error: 'Invalid token' };
    }
    const token = parsed.data.token;
    wsServer.disconnectClient(token, 'Your device authorization has been revoked by PC.');
    const success = session.revokePairedDevice(token);
    return { success, pairedDeviceCount: session.getPairedDeviceCount() };
  });

  ipcMain.handle('respond-pairing-request', (_, payload: unknown) => {
    const parsed = RespondPairingRequestSchema.safeParse(payload);
    if (!parsed.success) {
      console.warn('[IPC Security 🛡️] Invalid payload on "respond-pairing-request":', parsed.error.issues);
      return { success: false, error: 'Invalid IPC arguments' };
    }
    const { id, accepted } = parsed.data;
    if (pendingApprovals.has(id)) {
      const resolve = pendingApprovals.get(id);
      pendingApprovals.delete(id);
      resolve?.(accepted);
      return { success: true };
    }
    return { success: false, error: 'Request expired or already resolved' };
  });

  ipcMain.handle('get-server-info', () => {
    const allIps = mdns.getAllLocalIPs();
    const primaryIp = allIps.length > 0 ? allIps[0].ip : mdns.getLocalIP();
    const altIps = allIps.filter((i) => i.ip !== primaryIp && !i.isVirtual).map((i) => i.ip);

    return {
      ip: primaryIp,
      altIps,
      port: PORT,
      version: VERSION,
      hostname: os.hostname(),
      os: `${os.type()} ${os.release()}`,
      pin: session.getPIN(),
      pinExpiresAt: session.getPinExpiresAt(),
      connectedClients: wsServer.getConnectedClientCount(),
      tls: true,
      fingerprint: certService.getFingerprint(),
      mac: mdns.getLocalMac(),
    };
  });

  ipcMain.handle('get-latest-telemetry', async () => {
    return await wsServer.getSystemTelemetry();
  });

  ipcMain.handle('get-pin', () => {
    return session.getPIN();
  });

  ipcMain.handle('regenerate-pin', () => {
    const newPin = session.regeneratePIN(5);
    trayManager?.updateContextMenu();
    return newPin;
  });

  ipcMain.handle('window-minimize', () => {
    win?.minimize();
  });

  ipcMain.handle('minimize-to-tray', () => {
    win?.hide();
  });

  ipcMain.handle('quit-app', () => {
    (app as any).isQuitting = true;
    app.quit();
  });

  const STARTUP_ARGS = ['--hidden'];

  function getStartupLoginItemSettings(): boolean {
    try {
      const loginItem = app.getLoginItemSettings({
        path: process.execPath,
        args: STARTUP_ARGS,
      });
      if (!app.isPackaged) {
        return desktopSettings.openAtLogin;
      }
      return loginItem.openAtLogin;
    } catch (err) {
      console.warn('Failed to getLoginItemSettings:', err);
      return desktopSettings.openAtLogin;
    }
  }

  // Windows Startup & Desktop Settings IPC
  ipcMain.handle('get-desktop-settings', () => {
    return {
      openAtLogin: getStartupLoginItemSettings(),
      minimizeToTrayOnClose: desktopSettings.minimizeToTrayOnClose,
      requirePairingApproval: desktopSettings.requirePairingApproval,
      trustPairedDevices: desktopSettings.trustPairedDevices,
      autoPinRotation: desktopSettings.autoPinRotation,
      allowSystemKeys: desktopSettings.allowSystemKeys,
      allowClipboardSync: desktopSettings.allowClipboardSync,
      privacyMode: desktopSettings.privacyMode,
      pairedDeviceCount: session.getPairedDeviceCount(),
    };
  });

  ipcMain.handle('set-startup-setting', (_, payload: unknown) => {
    const parsed = SetStartupSettingSchema.safeParse(payload);
    if (!parsed.success) {
      console.warn('[IPC Security 🛡️] Invalid payload on "set-startup-setting":', parsed.error.issues);
      return getStartupLoginItemSettings();
    }
    const enable = parsed.data;
    desktopSettings.openAtLogin = enable;
    try {
      app.setLoginItemSettings({
        openAtLogin: enable,
        openAsHidden: true,
        path: process.execPath,
        args: STARTUP_ARGS,
      });
    } catch (err) {
      console.warn('Failed to setLoginItemSettings:', err);
    }
    return getStartupLoginItemSettings();
  });

  ipcMain.handle('set-desktop-config', (_, payload: unknown) => {
    const parsed = SetDesktopConfigSchema.safeParse(payload);
    if (!parsed.success) {
      console.warn('[IPC Security 🛡️] Invalid payload on "set-desktop-config":', parsed.error.issues);
      return {
        ...desktopSettings,
        pairedDeviceCount: session.getPairedDeviceCount(),
        error: 'Invalid configuration parameters',
      };
    }
    const config = parsed.data;
    Object.assign(desktopSettings, config);
    if (typeof config.trustPairedDevices === 'boolean') {
      session.setTrustPairedDevices(config.trustPairedDevices);
    }

    wsServer.setSecurityPermissions({
      allowSystemKeys: desktopSettings.allowSystemKeys,
      allowClipboardSync: desktopSettings.allowClipboardSync,
    });
    return {
      ...desktopSettings,
      pairedDeviceCount: session.getPairedDeviceCount(),
    };
  });

  ipcMain.handle('revoke-all-paired-devices', () => {
    session.revokeAllPairedDevices();
    wsServer.disconnectAllClients('All paired devices have been revoked by PC host.');
    return { success: true, pairedDeviceCount: 0 };
  });

  // Auto-Updater IPC Handlers
  ipcMain.handle('updater:check', async () => {
    return await updateService.checkForUpdates();
  });

  ipcMain.handle('updater:download', async (_, payload: unknown) => {
    const DownloadSchema = z.object({
      downloadUrl: z.string().url(),
    });
    const parsed = DownloadSchema.safeParse(payload);
    if (!parsed.success) {
      return { success: false, error: 'Invalid download URL' };
    }

    try {
      const destPath = await updateService.downloadUpdate(parsed.data.downloadUrl, (progress) => {
        win?.webContents.send('updater:progress', progress);
      });
      return { success: true, path: destPath };
    } catch (err: any) {
      return { success: false, error: err.message || 'Download failed' };
    }
  });

  ipcMain.handle('updater:install', () => {
    updateService.installAndRestart();
  });
}
