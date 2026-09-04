import { app, BrowserWindow, Menu, Tray, nativeImage, screen, dialog } from 'electron';
import path from 'node:path';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';
import { SessionService } from './services/session';
import { MdnsAdvertiser } from './server/mdns';
import { UpdateService } from './services/updater';

const __dirname = path.dirname(fileURLToPath(import.meta.url));

export class TrayManager {
  private tray: Tray | null = null;
  private win: BrowserWindow;
  private session: SessionService;
  private mdns: MdnsAdvertiser;
  private port: number;
  private updater?: UpdateService;

  constructor(
    win: BrowserWindow,
    session: SessionService,
    mdns: MdnsAdvertiser,
    port: number,
    updater?: UpdateService
  ) {
    this.win = win;
    this.session = session;
    this.mdns = mdns;
    this.port = port;
    this.updater = updater;
  }

  public init(): void {
    const icon = this.createTrayIcon();
    this.tray = new Tray(icon);
    this.tray.setToolTip(`PC Controller (Port ${this.port})`);

    this.updateContextMenu();

    this.tray.on('click', () => {
      this.toggleWindow();
    });

    this.tray.on('double-click', () => {
      this.positionBottomRight();
      this.win.show();
      this.win.focus();
    });
  }

  public updateContextMenu(): void {
    if (!this.tray) return;

    const pin = this.session.getPIN();
    const localIP = this.mdns.getLocalIP();

    const contextMenu = Menu.buildFromTemplate([
      {
        label: '📱 Open PC Controller Mini-App',
        click: () => {
          this.positionBottomRight();
          this.win.show();
          this.win.focus();
        },
      },
      { type: 'separator' },
      {
        label: `🔑 PIN: [ ${pin} ]`,
        click: () => {
          const { clipboard } = require('electron');
          clipboard.writeText(pin);
        },
      },
      {
        label: `🌐 IP: ${localIP}:${this.port}`,
        enabled: false,
      },
      {
        label: '🔄 Regenerate PIN',
        click: () => {
          this.session.regeneratePIN(5);
          this.updateContextMenu();
        },
      },
      {
        label: '✨ Check for Updates...',
        click: async () => {
          if (this.updater) {
            const info = await this.updater.checkForUpdates();
            if (info.hasUpdate) {
              this.win.webContents.send('updater:available', info);
              this.positionBottomRight();
              this.win.show();
              this.win.focus();
            } else {
              dialog.showMessageBox(this.win, {
                type: 'info',
                title: 'No Updates Available',
                message: `You are running the latest version (v${info.currentVersion}).`,
              });
            }
          }
        },
      },
      { type: 'separator' },
      {
        label: '❌ Disconnect All Clients',
        click: () => {
          this.session.revokeAllPairedDevices();
          this.updateContextMenu();
        },
      },
      {
        label: '🛑 Quit PC Controller',
        click: () => {
          (app as any).isQuitting = true;
          app.quit();
        },
      },
    ]);

    this.tray.setContextMenu(contextMenu);
  }

  private toggleWindow(): void {
    if (this.win.isVisible()) {
      this.win.hide();
    } else {
      this.positionBottomRight();
      this.win.show();
      this.win.focus();
    }
  }

  private positionBottomRight(): void {
    try {
      const cursorPoint = screen.getCursorScreenPoint();
      const display = screen.getDisplayNearestPoint(cursorPoint);
      const margin = 16;

      const { workArea } = display;
      const [winWidth, winHeight] = this.win.getSize();

      const x = Math.round(workArea.x + workArea.width - winWidth - margin);
      const y = Math.round(workArea.y + workArea.height - winHeight - margin);

      this.win.setPosition(x, y, false);
    } catch (err) {
      console.error('[TrayManager] Failed to position bottom-right:', err);
    }
  }

  private createTrayIcon(): Electron.NativeImage {
    const possiblePaths = [
      path.join(__dirname, '../public/tray.png'),
      path.join(__dirname, '../dist/tray.png'),
      path.join(__dirname, '../src/assets/tray.png'),
      path.join(__dirname, 'tray.png'),
      path.join(process.resourcesPath || '', 'tray.png'),
      path.join(app.getAppPath(), 'public', 'tray.png'),
      path.join(app.getAppPath(), 'dist', 'tray.png')
    ];

    for (const p of possiblePaths) {
      if (fs.existsSync(p)) {
        const icon = nativeImage.createFromPath(p);
        if (!icon.isEmpty()) {
          return icon.resize({ width: 16, height: 16 });
        }
      }
    }

    // Fallback: 16x16 cyan circle icon for system tray
    const size = 16;
    const canvas = Buffer.alloc(size * size * 4);
    for (let y = 0; y < size; y++) {
      for (let x = 0; x < size; x++) {
        const dx = x - 7.5;
        const dy = y - 7.5;
        const dist = Math.sqrt(dx * dx + dy * dy);
        const idx = (y * size + x) * 4;
        if (dist <= 6) {
          canvas[idx] = 0x38;     // R
          canvas[idx + 1] = 0xbd; // G
          canvas[idx + 2] = 0xf8; // B (Neon Cyan #38bdf8)
          canvas[idx + 3] = 0xff; // A
        } else {
          canvas[idx + 3] = 0x00; // Transparent
        }
      }
    }
    return nativeImage.createFromBuffer(canvas, { width: size, height: size });
  }

  public destroy(): void {
    if (this.tray) {
      this.tray.destroy();
      this.tray = null;
    }
  }
}
