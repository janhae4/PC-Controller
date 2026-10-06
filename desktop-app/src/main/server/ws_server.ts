import crypto from 'node:crypto';
import http from 'node:http';
import https from 'node:https';
import os from 'node:os';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { WebSocketServer, WebSocket } from 'ws';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
import { WindowsDriver } from '../drivers/windows';
import { SessionService } from '../services/session';
import { PowerSchedulerService } from '../services/scheduler';
import { TlsCredentials } from '../services/certificate';
import { Spake2PlusServerSession } from '../services/spake2p';
import { Action, Envelope, MessageType, SystemStats, Topic } from '../types/protocol';

export interface ConnectedClientInfo {
  id: string;
  ip: string;
  clientName: string;
  os: string;
  authenticated: boolean;
  connectedAt: number;
  lastActiveAt: number;
  token?: string;
}

interface AuthenticatedClient {
  id: string;
  ws: WebSocket;
  ip: string;
  clientName: string;
  os: string;
  authenticated: boolean;
  connectedAt: number;
  lastActiveAt: number;
  lastReceivedSeq: number;
  token?: string;
}

export interface PairingApprovalRequest {
  id: string;
  clientName: string;
  ip: string;
  pin: string;
  timestamp: number;
}

export class WsServer {
  private port: number;
  private version: string;
  private server: http.Server | https.Server | null = null;
  private wss: WebSocketServer | null = null;
  private driver: WindowsDriver;
  private session: SessionService;
  private scheduler: PowerSchedulerService;
  private tlsCredentials?: TlsCredentials;
  private clients: Map<WebSocket, AuthenticatedClient> = new Map();
  private spakeSessions: Map<WebSocket, Spake2PlusServerSession> = new Map();
  private onPairingRequestCallback: ((req: PairingApprovalRequest) => Promise<boolean>) | null = null;
  private allowSystemKeys: boolean = false;
  private allowClipboardSync: boolean = true;
  private telemetryTimer: NodeJS.Timeout | null = null;
  private previousCpuInfo = { idle: 0, total: 0 };

  constructor(
    port: number,
    version: string,
    driver: WindowsDriver,
    session: SessionService,
    scheduler: PowerSchedulerService,
    tlsCredentials?: TlsCredentials
  ) {
    this.port = port;
    this.version = version;
    this.driver = driver;
    this.session = session;
    this.scheduler = scheduler;
    this.tlsCredentials = tlsCredentials;
  }

  public setTlsCredentials(tls: TlsCredentials): void {
    this.tlsCredentials = tls;
  }

  public setSecurityPermissions(options: { allowSystemKeys?: boolean; allowClipboardSync?: boolean }): void {
    if (typeof options.allowSystemKeys === 'boolean') {
      this.allowSystemKeys = options.allowSystemKeys;
    }
    if (typeof options.allowClipboardSync === 'boolean') {
      this.allowClipboardSync = options.allowClipboardSync;
    }
  }

  public setPairingRequestCallback(callback: (req: PairingApprovalRequest) => Promise<boolean>): void {
    this.onPairingRequestCallback = callback;
  }

  public getConnectedClientCount(): number {
    let count = 0;
    for (const c of this.clients.values()) {
      if (c.authenticated) count++;
    }
    return count;
  }

  public getConnectedClients(): ConnectedClientInfo[] {
    const list: ConnectedClientInfo[] = [];
    for (const c of this.clients.values()) {
      list.push({
        id: c.id,
        ip: c.ip,
        clientName: c.clientName,
        os: c.os,
        authenticated: c.authenticated,
        connectedAt: c.connectedAt,
        lastActiveAt: c.lastActiveAt,
        token: c.token,
      });
    }
    return list;
  }

  public disconnectClient(clientId: string, reason: string = 'You have been disconnected from PC.'): boolean {
    for (const [ws, c] of this.clients.entries()) {
      if (c.id === clientId || c.ip === clientId || c.token === clientId) {
        // 1. Revoke the token so the phone cannot auto-reconnect or bypass pairing
        if (c.token) {
          this.session.revokePairedDevice(c.token);
        } else if (c.ip) {
          const cleanClientIp = c.ip.replace(/^.*:/, '');
          for (const dev of this.session.getPairedDevices()) {
            if (dev.ip === c.ip || dev.ip === cleanClientIp) {
              this.session.revokePairedDevice(dev.token);
            }
          }
        }

        // 2. Send explicit KICK message envelope so the mobile app immediately knows it was kicked
        const kickEnv: Envelope = {
          id: crypto.randomUUID(),
          type: MessageType.ERROR,
          topic: Topic.Auth,
          action: Action.Kicked,
          payload: {
            code: 'ERR_KICKED',
            message: reason,
          },
          timestamp: Math.floor(Date.now() / 1000),
        };

        try {
          if (ws.readyState === WebSocket.OPEN) {
            ws.send(JSON.stringify(kickEnv));
          }
        } catch (err) {
          console.warn('[WsServer] Failed to send kick envelope:', err);
        }

        // 3. Gracefully close WebSocket with custom code 4003 (Kicked by PC host)
        setTimeout(() => {
          try {
            ws.close(4003, 'Kicked by PC host');
          } catch {}
          this.clients.delete(ws);
        }, 50);

        return true;
      }
    }
    return false;
  }

  public disconnectAllClients(reason: string = 'All paired devices have been revoked by PC host.'): void {
    const clientIds = Array.from(this.clients.values()).map((c) => c.id);
    for (const id of clientIds) {
      this.disconnectClient(id, reason);
    }
  }

  public start(): Promise<void> {
    return new Promise((resolve, reject) => {
      if (this.tlsCredentials?.key && this.tlsCredentials?.cert) {
        this.server = https.createServer(
          {
            key: this.tlsCredentials.key,
            cert: this.tlsCredentials.cert,
          },
          (req, res) => {
            this.handleHttp(req, res);
          }
        );
        console.log(`[WsServer 🔒] Initialized TLS (HTTPS / WSS) mode with SHA-256 Fingerprint: ${this.tlsCredentials.fingerprint}`);
      } else {
        this.server = http.createServer((req, res) => {
          this.handleHttp(req, res);
        });
      }

      // Gracefully handle plain HTTP requests hitting HTTPS server or connection resets
      this.server.on('clientError', (err: any, socket: any) => {
        if (err.code === 'ECONNRESET' || !socket.writable) {
          return;
        }
        if (err.code === 'ERR_SSL_HTTP_REQUEST' || err.message?.includes('http request')) {
          socket.end('HTTP/1.0 400 Bad Request\r\nContent-Type: text/plain\r\nConnection: close\r\n\r\nHTTPS is required on this port.\r\n');
          return;
        }
        socket.destroy(err);
      });

      this.wss = new WebSocketServer({ noServer: true });

      this.server.on('upgrade', (request, socket, head) => {
        const origin = request.headers.origin;

        // CSWSH Defense: Reject any browser-originated cross-site connection
        if (
          origin &&
          origin !== 'null' &&
          !origin.startsWith('vscode-') &&
          !origin.startsWith('http://localhost') &&
          !origin.startsWith('https://localhost') &&
          !origin.startsWith('http://127.0.0.1') &&
          !origin.startsWith('https://127.0.0.1')
        ) {
          console.warn(`[WsServer] 🚫 Rejected untrusted cross-site WebSocket upgrade from Origin: ${origin}`);
          socket.write('HTTP/1.1 403 Forbidden\r\n\r\n');
          socket.destroy();
          return;
        }

        const protocol = this.tlsCredentials ? 'https' : 'http';
        const url = new URL(request.url || '', `${protocol}://${request.headers.host}`);
        if (url.pathname === '/ws') {
          this.wss?.handleUpgrade(request, socket, head, (ws) => {
            this.wss?.emit('connection', ws, request);
          });
        } else {
          socket.destroy();
        }
      });

      this.wss.on('connection', (ws: WebSocket, req: http.IncomingMessage) => {
        this.handleWsConnection(ws, req);
      });
     
      this.server.listen(this.port, '0.0.0.0', () => {
        console.log(`[WsServer 🚀] Pure WebSocket server listening on port :${this.port}`);
        this.startTelemetryLoop();
        resolve();
      });

      this.server.on('error', (err) => {
        reject(err);
      });
    });
  }

  public stop(): Promise<void> {
    this.stopTelemetryLoop();
    return new Promise((resolve) => {
      if (this.wss) {
        this.wss.close();
      }
      if (this.server) {
        this.server.close(() => resolve());
      } else {
        resolve();
      }
    });
  }

  private getLocalMac(): string {
    const interfaces = os.networkInterfaces();
    for (const addrs of Object.values(interfaces)) {
      for (const iface of addrs || []) {
        if (iface.family === 'IPv4' && !iface.internal && iface.mac && iface.mac !== '00:00:00:00:00:00') {
          return iface.mac.toUpperCase();
        }
      }
    }
    return '';
  }

  private findMobileApkPath(): string | null {
    const possiblePaths = [
      path.join(process.cwd(), '../mobile-app/build/app/outputs/flutter-apk/app-release.apk'),
      path.join(__dirname, '../../../mobile-app/build/app/outputs/flutter-apk/app-release.apk'),
      path.join(process.resourcesPath || '', 'app-release.apk'),
      path.join(process.cwd(), 'app-release.apk'),
    ];

    for (const p of possiblePaths) {
      if (fs.existsSync(p)) return p;
    }
    return null;
  }

  private handleHttp(req: http.IncomingMessage, res: http.ServerResponse): void {
    try {
      const host = req.headers.host || '127.0.0.1:8080';
      const url = new URL(req.url || '', `http://${host}`);

      // Enable CORS for LAN inspection
      res.setHeader('Access-Control-Allow-Origin', '*');
      res.setHeader('Access-Control-Allow-Methods', 'GET, OPTIONS');
      res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');

      if (req.method === 'OPTIONS') {
        res.writeHead(204);
        res.end();
        return;
      }

      if (url.pathname === '/health') {
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ status: 'healthy', timestamp: Math.floor(Date.now() / 1000) }));
        return;
      }

    if (url.pathname === '/api/version' || url.pathname === '/api/v1/version') {
      const apkPath = this.findMobileApkPath();
      let apkSize = 0;
      let apkAvailable = false;
      if (apkPath) {
        try {
          const stat = fs.statSync(apkPath);
          apkSize = stat.size;
          apkAvailable = true;
        } catch {
          // ignore
        }
      }

      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(
        JSON.stringify({
          desktop: {
            name: 'PC Controller Desktop',
            version: this.version,
            os: os.platform(),
            arch: os.arch(),
          },
          mobile: {
            name: 'PC Controller Mobile',
            version: this.version,
            apkAvailable,
            sizeBytes: apkSize,
            downloadUrl: '/download/mobile-app',
            releaseNotes: 'Security updates, responsive UI, biometric lock & SPAKE2+ protocol',
          },
          timestamp: Math.floor(Date.now() / 1000),
        })
      );
      return;
    }

    if (url.pathname === '/download/mobile-app' || url.pathname === '/download/app-release.apk') {
      const apkPath = this.findMobileApkPath();
      if (!apkPath) {
        res.writeHead(404, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ error: 'Mobile APK not found on PC host.' }));
        return;
      }

      try {
        const stat = fs.statSync(apkPath);
        res.writeHead(200, {
          'Content-Type': 'application/vnd.android.package-archive',
          'Content-Length': stat.size,
          'Content-Disposition': 'attachment; filename="PC_Controller_Mobile.apk"',
        });

        const readStream = fs.createReadStream(apkPath);
        readStream.pipe(res);
        return;
      } catch (err) {
        res.writeHead(500, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ error: 'Failed to stream APK' }));
        return;
      }
    }

      if (url.pathname === '/api/v1/info') {
        // Diagnostic information without leaking pairing PIN
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(
          JSON.stringify({
            name: os.hostname(),
            hostname: os.hostname(),
            version: this.version,
            os: os.platform(),
            arch: os.arch(),
            is_armed: this.session.getIsArmed(),
            trust_paired_devices: this.session.getTrustPairedDevices(),
            paired_devices_count: this.session.getPairedDeviceCount(),
            timestamp: Math.floor(Date.now() / 1000),
          })
        );
        return;
      }

    res.writeHead(404);
    res.end('Not Found');
  } catch (err) {
    console.error('[WsServer] HTTP request handler error:', err);
    try {
      res.writeHead(500, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ error: 'Internal Server Error' }));
    } catch {}
  }
}

  private handleWsConnection(ws: WebSocket, req: http.IncomingMessage): void {
    const url = new URL(req.url || '', `http://${req.headers.host}`);
    const tokenParam = url.searchParams.get('token');
    const ip = req.socket.remoteAddress || 'unknown';

    let isAuthenticated = false;
    let clientName = 'Mobile Phone';
    let os = 'Mobile';

    if (tokenParam && this.session.validateToken(tokenParam)) {
      isAuthenticated = true;
      const dev = this.session.getPairedDeviceByToken(tokenParam);
      if (dev) {
        clientName = dev.deviceName;
      }
      this.session.updateHeartbeat();
      console.log(`[WsServer] Remembered paired phone connected directly without PIN (${clientName} @ ${ip})`);
    }

    const clientId = Date.now().toString(36) + Math.random().toString(36).substring(2, 7);

    const clientInfo: AuthenticatedClient = {
      id: clientId,
      ws,
      ip,
      clientName,
      os,
      authenticated: isAuthenticated,
      connectedAt: Date.now(),
      lastActiveAt: Date.now(),
      lastReceivedSeq: 0,
      token: tokenParam || undefined,
    };

    this.clients.set(ws, clientInfo);

    ws.on('message', async (data) => {
      try {
        const text = data.toString();
        const env: Envelope = JSON.parse(text);
        await this.handleEnvelope(ws, clientInfo, env);
      } catch (err) {
        console.error('[WsServer] JSON parse error:', err);
      }
    });

    ws.on('close', () => {
      this.clients.delete(ws);
      console.log(`[WsServer] Client disconnected (${ip})`);
    });

    ws.on('error', (err) => {
      console.error(`[WsServer] Client error (${ip}):`, err);
    });
  }

  private async handleEnvelope(ws: WebSocket, client: AuthenticatedClient, env: Envelope): Promise<void> {
    client.lastActiveAt = Date.now();

    // 0. Anti-Replay Guardrail: Validate monotonically incrementing sequence counter
    if (typeof env.seq === 'number') {
      if (env.seq <= client.lastReceivedSeq) {
        console.warn(
          `[WsServer 🛡️] Anti-Replay Triggered: Dropped duplicate or replay envelope (seq: ${env.seq} <= last: ${client.lastReceivedSeq}) from client ${client.ip}`
        );
        return; // Drop message immediately
      }
      client.lastReceivedSeq = env.seq;
    }

    // 1. Auth Topic (Can be handled unauthenticated)
    if (env.topic === Topic.Auth) {
      if (env.action === Action.SpakeInit) {
        const shareA = env.payload?.shareA;
        if (!shareA || typeof shareA !== 'string') {
          const salt = this.session.getSpakeSalt();
          this.sendAck(ws, env, { success: true, salt });
          return;
        }

        const spakeSession = this.session.createSpakeSession();
        if (!spakeSession) {
          this.sendError(ws, env, 'ERR_AUTH_TOKEN_EXPIRED', 'PIN expired or not initialized');
          return;
        }

        this.spakeSessions.set(ws, spakeSession);
        try {
          const res = spakeSession.handleClientShare(shareA);
          this.sendAck(ws, env, {
            success: true,
            shareB: res.shareB,
            confirmB: res.confirmB,
            salt: res.salt,
          });
        } catch (err) {
          console.error('[WsServer] SPAKE2+ share calculation error:', err);
          this.sendError(ws, env, 'ERR_AUTH_INVALID_PIN', 'Invalid SPAKE2+ public share');
        }
        return;
      }

      if (env.action === Action.SpakeConfirm) {
        const confirmA = env.payload?.confirmA;
        const clientName = env.payload?.client_name || env.payload?.device_name || (env.payload?.os ? `${env.payload.os.toUpperCase()} Phone` : 'Mobile Device');
        const os = env.payload?.os || 'Mobile';
        const clientDeviceId = env.payload?.client_device_id || env.payload?.device_id;
        const spakeSession = this.spakeSessions.get(ws);

        if (!spakeSession) {
          this.sendError(ws, env, 'ERR_AUTH_REQUIRED', 'No active SPAKE2+ handshake found');
          return;
        }

        const isValid = spakeSession.verifyClientConfirm(confirmA);
        this.spakeSessions.delete(ws);

        if (!isValid) {
          console.warn(`[WsServer] 🚫 SPAKE2+ confirmation failed from ${client.ip} (PIN mismatch)`);
          this.sendError(ws, env, 'ERR_AUTH_INVALID_PIN', 'SPAKE2+ confirmation failed. Invalid PIN.');
          return;
        }

        // Check if pairing approval prompt is needed
        if (this.onPairingRequestCallback) {
          try {
            const accepted = await this.onPairingRequestCallback({
              id: env.id,
              clientName,
              ip: client.ip,
              pin: '****',
              timestamp: Date.now(),
            });

            if (!accepted) {
              this.sendError(ws, env, 'ERR_AUTH_REJECTED', 'Connection request was declined on PC.');
              return;
            }
          } catch (err) {
            this.sendError(ws, env, 'ERR_AUTH_REJECTED', 'Pairing request timed out.');
            return;
          }
        }

        // Register paired device & issue token
        const token = this.session.registerPairedDevice(clientName, client.ip, clientDeviceId);
        client.authenticated = true;
        client.clientName = clientName;
        client.os = os;
        client.token = token;
        this.session.regeneratePIN(5); // Auto-rotate PIN after success

        this.sendAck(ws, env, {
          success: true,
          token,
          expires_in: 2592000,
          message: 'SPAKE2+ Zero-Knowledge Mutual Authentication Successful!',
        });
        console.log(`[WsServer] 🔒 SPAKE2+ Zero-Knowledge Authenticated for ${clientName} (${client.ip})!`);
        this.sendInitialTelemetry(ws);
        return;
      }

      if (env.action === Action.Pair) {
        const clientName = env.payload?.client_name || env.payload?.device_name || (env.payload?.os ? `${env.payload.os.toUpperCase()} Phone` : 'Mobile Device');
        const os = env.payload?.os || 'Mobile';
        const clientDeviceId = env.payload?.client_device_id || env.payload?.device_id;
        const pin = env.payload?.pin;
        const res = await this.session.verifyPIN(pin, clientName, client.ip, clientDeviceId);
        if (!res.success) {
          this.sendError(ws, env, 'ERR_AUTH_INVALID_PIN', res.error || 'Invalid PIN provided');
          return;
        }

        // If approval callback is registered, prompt desktop user via Modal
        if (this.onPairingRequestCallback) {
          console.log(`[WsServer] 🔔 Incoming pairing request from ${clientName} (${client.ip}). Waiting for PC user approval...`);
          try {
            const accepted = await this.onPairingRequestCallback({
              id: env.id,
              clientName,
              ip: client.ip,
              pin,
              timestamp: Date.now(),
            });

            if (!accepted) {
              console.log(`[WsServer] ❌ Pairing request DECLINED by PC user for ${clientName}`);
              if (res.token) this.session.revokePairedDevice(res.token);
              this.sendError(ws, env, 'ERR_AUTH_REJECTED', 'Connection request was declined on PC.');
              return;
            }
          } catch (err) {
            console.error('[WsServer] Pairing approval error / timeout:', err);
            if (res.token) this.session.revokePairedDevice(res.token);
            this.sendError(ws, env, 'ERR_AUTH_REJECTED', 'Pairing request timed out.');
            return;
          }
        }

        // Approved! Issue session token and mark authenticated
        client.authenticated = true;
        client.clientName = clientName;
        client.os = os;
        client.token = res.token;
        this.sendAck(ws, env, {
          success: true,
          token: res.token,
          mac: this.getLocalMac(),
          expires_in: 2592000,
          message: 'Pairing approved and successful',
        });
        console.log(`[WsServer] ✅ Client ${clientName} (${client.ip}) paired and authorized!`);
        this.sendInitialTelemetry(ws);
        return;
      }

      if (env.action === Action.Authenticate) {
        const token = env.payload?.token;
        if (this.session.validateToken(token)) {
          client.authenticated = true;
          const dev = this.session.getPairedDeviceByToken(token);
          if (dev) {
            client.clientName = dev.deviceName;
          }
          client.token = token;
          this.session.updateHeartbeat();
          this.sendAck(ws, env, { success: true, message: 'Authenticated' });
          this.sendInitialTelemetry(ws);
        } else {
          this.sendError(ws, env, 'ERR_AUTH_TOKEN_EXPIRED', 'Invalid or expired session token');
        }
        return;
      }
    }

    // 2. Require Authentication for all other commands
    if (!client.authenticated) {
      this.sendError(ws, env, 'ERR_AUTH_REQUIRED', 'Authentication required. Please pair with PIN.');
      return;
    }

    // Update heartbeat on every authenticated message
    this.session.updateHeartbeat();

    // 3. Dispatch Authenticated Actions
    switch (env.topic) {
      case Topic.System:
        await this.handleSystemCommand(ws, env);
        break;

      case Topic.Audio:
        await this.handleAudioCommand(ws, env);
        break;

      case Topic.Media:
        await this.handleMediaCommand(ws, env);
        break;

      case Topic.Session:
        this.handleSessionCommand(ws, env);
        break;

      case Topic.Input:
        this.handleInputCommand(ws, env);
        break;

      case Topic.Clipboard:
        this.handleClipboardCommand(ws, env);
        break;

      case Topic.Process:
        await this.handleProcessCommand(ws, env);
        break;

      default:
        this.sendError(ws, env, 'ERR_CMD_NOT_SUPPORTED', `Unsupported topic: ${env.topic}`);
    }
  }

  private async handleProcessCommand(ws: WebSocket, env: Envelope): Promise<void> {
    switch (env.action) {
      case Action.LaunchApp: {
        const appId = env.payload?.app_id || env.payload?.app || '';
        const ok = this.driver.launchApp(appId);
        if (ok) {
          this.sendAck(ws, env, { success: true, app: appId });
        } else {
          this.sendError(ws, env, 'ERR_CMD_NOT_SUPPORTED', `Application '${appId}' is not allowlisted.`);
        }
        break;
      }

      case Action.GetWindowList: {
        const windows = await this.driver.getWindowList();
        this.sendAck(ws, env, { windows });
        break;
      }

      case Action.FocusWindow: {
        const hWnd = Number(env.payload?.id || env.payload?.hwnd || 0);
        const success = this.driver.focusWindow(hWnd);
        this.sendAck(ws, env, { success });
        break;
      }

      default:
        this.sendError(ws, env, 'ERR_CMD_NOT_SUPPORTED', `Unsupported process action: ${env.action}`);
    }
  }

  private async handleSystemCommand(ws: WebSocket, env: Envelope): Promise<void> {
    switch (env.action) {
      case Action.PowerLock:
        this.driver.lockWorkStation();
        this.sendAck(ws, env, { success: true });
        break;

      case Action.PowerSleep:
        this.sendAck(ws, env, { success: true });
        setTimeout(() => this.driver.sleep(), 200);
        break;

      case Action.PowerShutdown:
        this.driver.shutdown(env.payload?.delay_seconds || 0, env.payload?.force || false);
        this.sendAck(ws, env, { success: true });
        break;

      case Action.GetScreenPreview:
        const preview = await this.driver.captureScreenPreview();
        this.sendAck(ws, env, {
          image_base64: preview.base64Image,
          width: preview.width,
          height: preview.height,
        });
        break;

      case Action.SchedulePower:
        const scheduled = this.scheduler.schedulePower(env.payload?.mode || 'sleep', env.payload?.duration_seconds || 1800);
        this.sendAck(ws, env, scheduled);
        break;

      case Action.CancelScheduledPower:
        this.scheduler.cancelScheduledPower();
        this.sendAck(ws, env, { success: true });
        break;

      default:
        this.sendError(ws, env, 'ERR_CMD_NOT_SUPPORTED', `Unsupported system action: ${env.action}`);
    }
  }

  private async handleAudioCommand(ws: WebSocket, env: Envelope): Promise<void> {
    switch (env.action) {
      case Action.SetVolume:
        await this.driver.setVolume(env.payload?.level ?? 50);
        this.sendAck(ws, env, { success: true, level: env.payload?.level });
        this.getSystemTelemetry().then((s) => this.broadcastTelemetry(s)).catch(() => {});
        break;

      case Action.GetVolume:
        const vol = await this.driver.getVolume();
        this.sendAck(ws, env, { volume: vol.volume, is_muted: vol.isMuted });
        break;

      case Action.ToggleMute:
        await this.driver.toggleMute();
        this.sendAck(ws, env, { success: true });
        this.getSystemTelemetry().then((s) => this.broadcastTelemetry(s)).catch(() => {});
        break;

      case Action.GetAudioDevices:
        const devices = await this.driver.getAudioDevices();
        this.sendAck(ws, env, { devices });
        break;

      case Action.SetAudioDevice:
        await this.driver.setAudioDevice(env.payload?.device_id);
        this.sendAck(ws, env, { success: true });
        break;

      default:
        this.sendError(ws, env, 'ERR_CMD_NOT_SUPPORTED', `Unsupported audio action: ${env.action}`);
    }
  }

  private async handleMediaCommand(ws: WebSocket, env: Envelope): Promise<void> {
    switch (env.action) {
      case Action.MediaPlayPause:
        this.driver.mediaPlayPause();
        this.sendAck(ws, env, { success: true });
        break;

      case Action.MediaNext:
        this.driver.mediaNext();
        this.sendAck(ws, env, { success: true });
        break;

      case Action.MediaPrev:
        this.driver.mediaPrev();
        this.sendAck(ws, env, { success: true });
        break;

      case Action.MediaSeekForward:
        this.driver.mediaSeek(env.payload?.seconds || 5);
        this.sendAck(ws, env, { success: true });
        break;

      case Action.MediaSeekBackward:
        this.driver.mediaSeek(-(env.payload?.seconds || 5));
        this.sendAck(ws, env, { success: true });
        break;

      case Action.GetScreenPreview:
        const preview = await this.driver.captureScreenPreview();
        this.sendAck(ws, env, {
          image_base64: preview.base64Image,
          width: preview.width,
          height: preview.height,
        });
        break;

      default:
        this.sendError(ws, env, 'ERR_CMD_NOT_SUPPORTED', `Unsupported media action: ${env.action}`);
    }
  }

  private handleSessionCommand(ws: WebSocket, env: Envelope): void {
    switch (env.action) {
      case Action.ArmAutoLock:
        const enabled = env.payload?.enabled ?? true;
        const timeout = env.payload?.timeout_sec ?? 10;
        this.session.setArmed(enabled, timeout);
        this.sendAck(ws, env, { armed: enabled, timeout_sec: timeout });
        console.log(`[WsServer] Auto-Lock armed: ${enabled} (${timeout}s)`);
        break;

      case Action.Heartbeat:
        this.session.updateHeartbeat();
        this.sendAck(ws, env, { timestamp: Math.floor(Date.now() / 1000) });
        break;

      default:
        this.sendError(ws, env, 'ERR_CMD_NOT_SUPPORTED', `Unsupported session action: ${env.action}`);
    }
  }

  private handleInputCommand(ws: WebSocket, env: Envelope): void {
    switch (env.action) {
      case Action.MouseMove:
        this.driver.mouseMove(env.payload?.dx ?? 0, env.payload?.dy ?? 0);
        break;

      case Action.MouseClick:
        this.driver.mouseClick(env.payload?.button || 'left', env.payload?.double || false);
        this.sendAck(ws, env, { success: true });
        break;

      case Action.MouseDown:
        this.driver.mouseDown(env.payload?.button || 'left');
        this.sendAck(ws, env, { success: true });
        break;

      case Action.MouseUp:
        this.driver.mouseUp(env.payload?.button || 'left');
        this.sendAck(ws, env, { success: true });
        break;

      case Action.MouseScroll:
        this.driver.mouseScroll(env.payload?.dy ?? 0);
        break;

      case Action.KeyboardType:
        if (typeof env.payload?.text === 'string') {
          this.driver.injectText(env.payload.text);
        }
        this.sendAck(ws, env, { success: true });
        break;

      case Action.KeyboardKey:
        if (typeof env.payload?.key === 'string') {
          const rawModifiers: string[] = env.payload?.modifiers || [];
          const modifiers = rawModifiers.map((m) => m.toLowerCase());
          const key = env.payload.key.toLowerCase();
          const hasWin = modifiers.includes('win') || modifiers.includes('meta') || key === 'win' || key === 'meta';

          if (hasWin && !this.allowSystemKeys) {
            console.warn(`[WsServer] 🚫 Blocked remote System / Win key shortcut from client: ${key} [${modifiers.join('+')}]`);
            this.sendError(ws, env, 'ERR_PERMISSION_DENIED', 'Remote System / Win key execution is disabled in PC Settings.');
            return;
          }

          this.driver.injectKey(env.payload.key, env.payload?.modifiers || []);
        }
        this.sendAck(ws, env, { success: true });
        break;

      default:
        this.sendError(ws, env, 'ERR_CMD_NOT_SUPPORTED', `Unsupported input action: ${env.action}`);
    }
  }

  private handleClipboardCommand(ws: WebSocket, env: Envelope): void {
    if (!this.allowClipboardSync) {
      this.sendError(ws, env, 'ERR_PERMISSION_DENIED', 'Remote Clipboard Sync is disabled in PC Settings.');
      return;
    }

    switch (env.action) {
      case Action.SetClipboard:
        if (typeof env.payload?.text === 'string') {
          this.driver.setClipboard(env.payload.text);
        }
        this.sendAck(ws, env, { success: true, length: env.payload?.text?.length ?? 0 });
        break;

      case Action.GetClipboard:
        const text = this.driver.getClipboard();
        this.sendAck(ws, env, { text });
        break;

      default:
        this.sendError(ws, env, 'ERR_CMD_NOT_SUPPORTED', `Unsupported clipboard action: ${env.action}`);
    }
  }

  private sendAck(ws: WebSocket, originalEnv: Envelope, data: any): void {
    const ackEnv: Envelope = {
      id: originalEnv.id,
      type: MessageType.ACK,
      topic: originalEnv.topic,
      action: originalEnv.action,
      payload: data,
      timestamp: Math.floor(Date.now() / 1000),
    };
    if (ws.readyState === WebSocket.OPEN) {
      ws.send(JSON.stringify(ackEnv));
    }
  }

  private sendError(ws: WebSocket, originalEnv: Envelope, code: string, message: string): void {
    const errEnv: Envelope = {
      id: originalEnv.id,
      type: MessageType.ERROR,
      topic: originalEnv.topic,
      action: originalEnv.action,
      payload: { code, message },
      timestamp: Math.floor(Date.now() / 1000),
    };
    if (ws.readyState === WebSocket.OPEN) {
      ws.send(JSON.stringify(errEnv));
    }
  }

  private broadcastAuthenticated(env: Envelope): void {
    const jsonStr = JSON.stringify(env);
    for (const [ws, client] of this.clients.entries()) {
      if (client.authenticated && ws.readyState === WebSocket.OPEN) {
        ws.send(jsonStr);
      }
    }
  }

  private getCpuUsage(): number {
    const cpus = os.cpus();
    if (!cpus || cpus.length === 0) return 0;
    let idle = 0;
    let total = 0;
    for (const cpu of cpus) {
      for (const type in cpu.times) {
        total += (cpu.times as any)[type];
      }
      idle += cpu.times.idle;
    }
    const diffIdle = idle - this.previousCpuInfo.idle;
    const diffTotal = total - this.previousCpuInfo.total;
    this.previousCpuInfo = { idle, total };
    if (diffTotal <= 0) return 0;
    const usage = Math.round((1 - diffIdle / diffTotal) * 100);
    return Math.max(0, Math.min(100, usage));
  }

  public async getSystemTelemetry(): Promise<SystemStats> {
    const volState = await this.driver.getVolume();
    const totalMem = os.totalmem();
    const freeMem = os.freemem();
    const ramUsage = Math.max(0, Math.min(100, Math.round(((totalMem - freeMem) / totalMem) * 100)));
    const activeWindow = this.driver.getActiveWindow() || 'Desktop';
    const mediaInfo = this.driver.getActiveMediaInfo();
    const scheduled = this.scheduler.getScheduledState();
    const cpuUsage = this.getCpuUsage();

    return {
      cpu: cpuUsage,
      ram: ramUsage,
      active_app: activeWindow,
      volume: volState.volume,
      is_muted: volState.isMuted,
      media_info: mediaInfo,
      scheduled_power: scheduled.is_active ? scheduled : undefined,
    };
  }

  public sendTelemetry(ws: WebSocket, stats: SystemStats): void {
    if (ws.readyState !== WebSocket.OPEN) return;
    const env: Envelope = {
      id: crypto.randomUUID(),
      type: MessageType.TELEMETRY,
      topic: Topic.Telemetry,
      action: Action.SystemStats,
      payload: stats as any,
      timestamp: Math.floor(Date.now() / 1000),
    };
    ws.send(JSON.stringify(env));
  }

  public broadcastTelemetry(stats: SystemStats): void {
    const env: Envelope = {
      id: crypto.randomUUID(),
      type: MessageType.TELEMETRY,
      topic: Topic.Telemetry,
      action: Action.SystemStats,
      payload: stats as any,
      timestamp: Math.floor(Date.now() / 1000),
    };
    this.broadcastAuthenticated(env);
  }

  public async sendInitialTelemetry(ws: WebSocket): Promise<void> {
    try {
      const stats = await this.getSystemTelemetry();
      this.sendTelemetry(ws, stats);
    } catch (err) {
      console.warn('[WsServer] Failed to send initial telemetry:', err);
    }
  }

  private startTelemetryLoop(): void {
    this.stopTelemetryLoop();
    this.telemetryTimer = setInterval(async () => {
      if (this.getConnectedClientCount() > 0) {
        try {
          const stats = await this.getSystemTelemetry();
          this.broadcastTelemetry(stats);
        } catch {
          // ignore
        }
      }
    }, 1500);
  }

  private stopTelemetryLoop(): void {
    if (this.telemetryTimer) {
      clearInterval(this.telemetryTimer);
      this.telemetryTimer = null;
    }
  }
}
