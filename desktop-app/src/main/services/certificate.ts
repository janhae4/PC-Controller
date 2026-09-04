import { app, safeStorage } from 'electron';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import selfsigned from 'selfsigned';

export interface TlsCredentials {
  key: string;
  cert: string;
  fingerprint: string;
}

export class CertificateService {
  private key: string = '';
  private cert: string = '';
  private fingerprint: string = '';

  private getTlsDir(): string {
    try {
      const userData = app.getPath('userData');
      const dir = path.join(userData, 'tls');
      if (!fs.existsSync(dir)) {
        fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
      }
      return dir;
    } catch {
      const dir = path.join(process.cwd(), '.tls');
      if (!fs.existsSync(dir)) {
        fs.mkdirSync(dir, { recursive: true });
      }
      return dir;
    }
  }

  public async init(): Promise<void> {
    const tlsDir = this.getTlsDir();
    const certPath = path.join(tlsDir, 'tls_cert.pem');
    const keyPath = path.join(tlsDir, 'tls_key.pem');

    // 1. Try loading existing certificate from disk
    if (fs.existsSync(certPath) && fs.existsSync(keyPath)) {
      try {
        const cert = fs.readFileSync(certPath, 'utf-8');
        const rawKey = fs.readFileSync(keyPath);
        let key: string;
        try {
          if (safeStorage.isEncryptionAvailable()) {
            key = safeStorage.decryptString(rawKey);
          } else {
            key = rawKey.toString('utf-8');
          }
        } catch {
          key = rawKey.toString('utf-8'); // Fallback if unencrypted
        }

        const certObj = new crypto.X509Certificate(cert);

        // Check if certificate has not expired
        const validTo = new Date(certObj.validTo).getTime();
        if (Date.now() < validTo) {
          this.cert = cert;
          this.key = key;
          this.fingerprint = certObj.fingerprint256.replace(/:/g, '').toLowerCase();
          console.log(`[CertificateService] 🔒 Loaded active TLS Certificate. SHA-256 Fingerprint: ${this.fingerprint}`);
          return;
        }
      } catch (err) {
        console.warn('[CertificateService] Failed reading existing TLS certificate, generating new one:', err);
      }
    }

    // 2. Generate fresh 2048-bit RSA Self-Signed Certificate
    try {
      const pems: any = await (selfsigned as any).generate(
        [
          { name: 'commonName', value: 'Local PC Controller' },
          { name: 'organizationName', value: 'Local PC Control Ecosystem' },
        ],
        {
          days: 365,
          keySize: 2048,
          algorithm: 'sha256',
          extensions: [
            {
              name: 'subjectAltName',
              altNames: [
                { type: 2, value: 'localhost' },
                { type: 7, ip: '127.0.0.1' },
              ],
            },
          ],
        }
      );

      this.cert = pems.cert;
      this.key = pems.private;

      const certObj = new crypto.X509Certificate(this.cert);
      this.fingerprint = certObj.fingerprint256.replace(/:/g, '').toLowerCase();

      // Save certificate to disk
      fs.writeFileSync(certPath, this.cert, { encoding: 'utf-8', mode: 0o644 });

      // Save TLS private key encrypted at rest via Electron safeStorage (DPAPI)
      if (safeStorage.isEncryptionAvailable()) {
        const encryptedKey = safeStorage.encryptString(this.key);
        fs.writeFileSync(keyPath, encryptedKey);
      } else {
        fs.writeFileSync(keyPath, this.key, { encoding: 'utf-8', mode: 0o600 });
      }

      console.log(`[CertificateService] 🔒 Generated new self-signed TLS Certificate. SHA-256 Fingerprint: ${this.fingerprint}`);
    } catch (err) {
      console.error('[CertificateService] Error generating self-signed certificate:', err);
    }
  }

  public getCredentials(): TlsCredentials {
    return {
      key: this.key,
      cert: this.cert,
      fingerprint: this.fingerprint,
    };
  }

  public getFingerprint(): string {
    return this.fingerprint;
  }
}
