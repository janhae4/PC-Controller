import mdns from 'multicast-dns';
import os from 'node:os';

export class MdnsAdvertiser {
  private mdnsServer: any = null;
  private port: number;
  private version: string;
  private instanceName: string;
  private fingerprint: string;

  constructor(
    port: number,
    version: string,
    instanceName: string = 'Local PC Controller',
    fingerprint: string = ''
  ) {
    this.port = port;
    this.version = version;
    this.instanceName = instanceName;
    this.fingerprint = fingerprint;
  }

  public setFingerprint(fingerprint: string): void {
    this.fingerprint = fingerprint;
  }

  public start(): void {
    try {
      this.mdnsServer = mdns();
      const hostname = os.hostname();
      const localIP = this.getLocalIP();

      this.mdnsServer.on('query', (query: any) => {
        const isTarget = query.questions.some((q: any) =>
          q.name === '_pcremote._tcp.local' || q.name.includes('_pcremote')
        );

        if (isTarget) {
          this.mdnsServer.respond({
            answers: [
              {
                name: '_pcremote._tcp.local',
                type: 'PTR',
                data: `${this.instanceName}._pcremote._tcp.local`,
              },
              {
                name: `${this.instanceName}._pcremote._tcp.local`,
                type: 'SRV',
                data: {
                  port: this.port,
                  weight: 0,
                  priority: 0,
                  target: `${hostname}.local`,
                },
              },
              {
                name: `${this.instanceName}._pcremote._tcp.local`,
                type: 'TXT',
                data: [
                  `hostname=${hostname}`,
                  `port=${this.port}`,
                  `os=${os.platform()}`,
                  `version=${this.version}`,
                  `tls=true`,
                  `fp=${this.fingerprint}`,
                ],
              },
              {
                name: `${hostname}.local`,
                type: 'A',
                data: localIP,
              },
            ],
          });
        }
      });

      console.log(`[mDNS 📡] Advertising _pcremote._tcp.local on ${localIP}:${this.port}`);
    } catch (err) {
      console.warn('[mDNS Warning] Failed to start mDNS advertiser:', err);
    }
  }

  public stop(): void {
    if (this.mdnsServer) {
      this.mdnsServer.destroy();
      this.mdnsServer = null;
    }
  }

  public getLocalIP(): string {
    const interfaces = os.networkInterfaces();
    for (const name of Object.keys(interfaces)) {
      for (const iface of interfaces[name] || []) {
        if (iface.family === 'IPv4' && !iface.internal) {
          return iface.address;
        }
      }
    }
    return '127.0.0.1';
  }
}
