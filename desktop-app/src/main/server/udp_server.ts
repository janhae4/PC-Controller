import dgram from 'node:dgram';
import { WindowsDriver } from '../drivers/windows';
import { SessionService } from '../services/session';

export interface UdpServerOptions {
  port: number;
  driver: WindowsDriver;
  session: SessionService;
}

/**
 * Ephemeral UDP Server for ultra-low latency mouse deltas and scroll input.
 * Eliminates TCP Head-of-Line blocking over jittery Wi-Fi networks (60-120Hz smooth trackpad).
 */
export class UdpServer {
  private socket: dgram.Socket | null = null;
  private port: number;
  private driver: WindowsDriver;
  private session: SessionService;
  private isRunning: boolean = false;

  constructor(options: UdpServerOptions) {
    this.port = options.port;
    this.driver = options.driver;
    this.session = options.session;
  }

  public start(): Promise<void> {
    return new Promise((resolve, reject) => {
      try {
        this.socket = dgram.createSocket({ type: 'udp4', reuseAddr: true });

        this.socket.on('error', (err) => {
          console.error('[UdpServer] Socket error:', err);
        });

        this.socket.on('message', (msg, _rinfo) => {
          this.handlePacket(msg);
        });

        this.socket.bind(this.port, '0.0.0.0', () => {
          this.isRunning = true;
          console.log(`[UdpServer ⚡] High-frequency UDP Datagram server listening on port :${this.port}`);
          resolve();
        });
      } catch (err) {
        reject(err);
      }
    });
  }

  public stop(): Promise<void> {
    return new Promise((resolve) => {
      if (this.socket && this.isRunning) {
        this.socket.close(() => {
          this.isRunning = false;
          resolve();
        });
      } else {
        resolve();
      }
    });
  }

  /**
   * Packet format:
   * JSON: {"t":"m","x":dx,"y":dy,"k":"token"}  -> Mouse move
   *       {"t":"s","y":dy,"k":"token"}         -> Mouse scroll
   */
  private handlePacket(buf: Buffer): void {
    try {
      const str = buf.toString('utf-8');
      const packet = JSON.parse(str);

      // Validate session token if configured
      if (packet.k && typeof packet.k === 'string') {
        const isValid = this.session.validateToken(packet.k);
        if (!isValid) return;
      }

      if (packet.t === 'm' && typeof packet.x === 'number' && typeof packet.y === 'number') {
        this.driver.mouseMove(packet.x, packet.y);
      } else if (packet.t === 's' && typeof packet.y === 'number') {
        this.driver.mouseScroll(packet.y);
      }
    } catch {
      // Discard malformed or noisy UDP datagrams silently
    }
  }
}
