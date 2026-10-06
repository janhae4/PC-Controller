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
                  `mac=${this.getLocalMac()}`,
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

      console.log(`[mDNS 📡] Advertising _pcremote._tcp.local on ${localIP}:${this.port} (MAC: ${this.getLocalMac()})`);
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

  public getAllLocalIPs(): Array<{ name: string; ip: string; mac: string; isVirtual: boolean }> {
    const interfaces = os.networkInterfaces();
    const results: Array<{ name: string; ip: string; mac: string; isVirtual: boolean }> = [];
    const virtualRegex = /vethernet|virtual|vmnet|vmware|vbox|virtualbox|wsl|docker|tailscale|zerotier|loopback|pseudo/i;

    for (const [name, addrs] of Object.entries(interfaces)) {
      for (const iface of addrs || []) {
        if (iface.family === 'IPv4' && !iface.internal) {
          const ip = iface.address;
          if (ip.startsWith('169.254.') || ip.startsWith('127.')) continue;
          const isVirtual = virtualRegex.test(name) || ip.startsWith('172.17.') || ip.startsWith('172.18.');
          const mac = iface.mac && iface.mac !== '00:00:00:00:00:00' ? iface.mac : '';
          results.push({ name, ip, mac, isVirtual });
        }
      }
    }

    // Sort so physical / primary LAN interfaces come first:
    // 1. Non-virtual before virtual
    // 2. Wi-Fi / Ethernet before other names
    // 3. 192.168.x.x / 10.x.x.x before 172.x.x.x
    results.sort((a, b) => {
      if (a.isVirtual !== b.isVirtual) return a.isVirtual ? 1 : -1;
      const aPhysical = /wi-?fi|wlan|ethernet|eth/i.test(a.name);
      const bPhysical = /wi-?fi|wlan|ethernet|eth/i.test(b.name);
      if (aPhysical !== bPhysical) return aPhysical ? -1 : 1;
      const aLan = a.ip.startsWith('192.168.') || a.ip.startsWith('10.');
      const bLan = b.ip.startsWith('192.168.') || b.ip.startsWith('10.');
      if (aLan !== bLan) return aLan ? -1 : 1;
      return 0;
    });

    return results;
  }

  public getLocalIP(): string {
    const ips = this.getAllLocalIPs();
    if (ips.length > 0) {
      return ips[0].ip;
    }
    return '127.0.0.1';
  }

  public getLocalMac(): string {
    const ips = this.getAllLocalIPs();
    for (const iface of ips) {
      if (iface.mac && iface.mac !== '00:00:00:00:00:00') {
        return iface.mac.toUpperCase();
      }
    }
    return '';
  }
}
