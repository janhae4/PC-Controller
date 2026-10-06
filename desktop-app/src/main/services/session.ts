import { app, safeStorage } from 'electron';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { v4 as uuidv4 } from 'uuid';

import { computeSpakeVerifier, SpakeVerifier, Spake2PlusServerSession } from './spake2p';

export interface PairedDevice {
  token: string;
  deviceName: string;
  ip: string;
  deviceId?: string;
  pairedAt: number;
  lastConnectedAt: number;
  expiresAt?: number;
}

interface FailedAttemptRecord {
  count: number;
  lockedUntil: number;
  lastAttemptAt: number;
}

const TOKEN_MAX_LIFETIME_MS = 30 * 24 * 60 * 60 * 1000; // 30 days absolute validity
const TOKEN_IDLE_TIMEOUT_MS = 14 * 24 * 60 * 60 * 1000;  // 14 days idle timeout

function getStoragePath(): string {
  try {
    const userData = app.getPath('userData');
    return path.join(userData, 'paired_devices.json');
  } catch {
    return path.join(process.cwd(), 'paired_devices.json');
  }
}

export class SessionService {
  private pin: string = '1234';
  private pinExpiresAt: number = 0;
  private spakeVerifier: SpakeVerifier | null = null;
  private lastHeartbeat: number = Date.now();
  private isArmed: boolean = false;
  private armTimeoutSec: number = 10;
  private trustPairedDevices: boolean = true;
  private pairedDevices: Map<string, PairedDevice> = new Map();
  private failedAttempts: Map<string, FailedAttemptRecord> = new Map();

  constructor(pinExpiryMinutes: number = 5) {
    this.regeneratePIN(pinExpiryMinutes);
    if (app && app.isReady()) {
      this.loadPairedDevices();
    }
  }

  public loadPairedDevices(): void {
    try {
      const file = getStoragePath();
      if (fs.existsSync(file)) {
        const raw = fs.readFileSync(file);
        let jsonStr: string = '';
        if (safeStorage && safeStorage.isEncryptionAvailable()) {
          try {
            jsonStr = safeStorage.decryptString(raw);
          } catch {
            jsonStr = raw.toString('utf-8');
          }
        } else {
          // If safeStorage is not yet available, check if the file is raw plaintext
          const str = raw.toString('utf-8');
          if (str.startsWith('v10') || !str.trim().startsWith('[')) {
            // Wait until app.whenReady() initializes DPAPI
            return;
          }
          jsonStr = str;
        }
        const data = JSON.parse(jsonStr);
        if (Array.isArray(data)) {
          const now = Date.now();
          const initialCount = data.length;
          this.pairedDevices.clear();
          // Deduplicate entries by deviceId, deviceName, or IP so repeated pairs do not accumulate
          for (const item of data) {
            if (item && item.token) {
              const isLifetimeExpired = item.pairedAt && now > item.pairedAt + TOKEN_MAX_LIFETIME_MS;
              const isIdleExpired = item.lastConnectedAt && now > item.lastConnectedAt + TOKEN_IDLE_TIMEOUT_MS;
              if (!isLifetimeExpired && !isIdleExpired) {
                // If an entry with the same deviceId, same IP, or same deviceName already exists, keep the newer one
                const cleanItemIp = item.ip ? item.ip.replace(/^.*:/, '') : '';
                for (const [existingToken, existing] of this.pairedDevices.entries()) {
                  const cleanExistingIp = existing.ip ? existing.ip.replace(/^.*:/, '') : '';
                  const matchDeviceId = Boolean(item.deviceId && existing.deviceId && item.deviceId === existing.deviceId);
                  const matchIp = Boolean(cleanItemIp && cleanItemIp !== 'unknown' && cleanItemIp === cleanExistingIp);
                  const matchDeviceName = Boolean(item.deviceName && existing.deviceName && item.deviceName === existing.deviceName);
                  if (matchDeviceId || matchIp || matchDeviceName) {
                    this.pairedDevices.delete(existingToken);
                  }
                }
                this.pairedDevices.set(item.token, item);
              }
            }
          }
          if (this.pairedDevices.size !== initialCount) {
            this.savePairedDevices();
          }
        }
        console.log(`[SessionService] Loaded ${this.pairedDevices.size} active remembered paired device(s)`);
      }
    } catch (err) {
      console.error('[SessionService] Failed to load paired devices:', err);
    }
  }

  private savePairedDevices(): void {
    try {
      const file = getStoragePath();
      const list = Array.from(this.pairedDevices.values());
      const jsonStr = JSON.stringify(list, null, 2);
      if (safeStorage.isEncryptionAvailable()) {
        const encryptedBuffer = safeStorage.encryptString(jsonStr);
        fs.writeFileSync(file, encryptedBuffer);
      } else {
        fs.writeFileSync(file, jsonStr, { encoding: 'utf-8', mode: 0o600 });
      }
    } catch (err) {
      console.error('[SessionService] Failed to save paired devices:', err);
    }
  }

  public getTrustPairedDevices(): boolean {
    return this.trustPairedDevices;
  }

  public setTrustPairedDevices(trust: boolean): void {
    this.trustPairedDevices = trust;
  }

  public getPairedDevices(): PairedDevice[] {
    return Array.from(this.pairedDevices.values());
  }

  public getPairedDeviceCount(): number {
    return this.pairedDevices.size;
  }

  public revokeAllPairedDevices(): void {
    this.pairedDevices.clear();
    this.savePairedDevices();
    console.log('[SessionService] 🗑️ Revoked all remembered paired devices.');
  }

  public getPIN(): string {
    // If PIN expired, automatically rotate to a fresh PIN
    if (Date.now() > this.pinExpiresAt) {
      this.regeneratePIN(5);
    }
    return this.pin;
  }

  public getPinExpiresAt(): number {
    return this.pinExpiresAt;
  }

  public setPIN(pin: string, expiryMinutes: number = 5): void {
    this.pin = pin;
    this.pinExpiresAt = Date.now() + expiryMinutes * 60 * 1000;
    this.spakeVerifier = computeSpakeVerifier(this.pin);
  }

  /**
   * Cryptographically secure 4-digit PIN generation (1000 - 9999) using CSPRNG
   */
  public regeneratePIN(expiryMinutes: number = 5): string {
    const randomNum = crypto.randomInt(1000, 10000);
    this.pin = randomNum.toString();
    this.pinExpiresAt = Date.now() + expiryMinutes * 60 * 1000;
    this.spakeVerifier = computeSpakeVerifier(this.pin);
    return this.pin;
  }

  public getSpakeSalt(): string {
    if (!this.spakeVerifier) {
      this.spakeVerifier = computeSpakeVerifier(this.pin);
    }
    return this.spakeVerifier.saltHex;
  }

  public createSpakeSession(): Spake2PlusServerSession | null {
    if (Date.now() > this.pinExpiresAt || !this.spakeVerifier) {
      return null;
    }
    return new Spake2PlusServerSession(this.spakeVerifier);
  }

  public registerPairedDevice(deviceName: string, ip: string, deviceId?: string): string {
    const cleanIp = ip.replace(/^.*:/, '') || 'unknown';

    // Remove any existing registered device with the same deviceId, same IP, or same deviceName
    for (const [existingToken, existing] of this.pairedDevices.entries()) {
      const cleanExistingIp = existing.ip ? existing.ip.replace(/^.*:/, '') : '';
      const matchDeviceId = Boolean(deviceId && existing.deviceId && deviceId === existing.deviceId);
      const matchIp = Boolean(cleanIp !== 'unknown' && cleanIp === cleanExistingIp);
      const matchName = Boolean(deviceName && existing.deviceName && deviceName.toLowerCase() === existing.deviceName.toLowerCase());

      if (matchDeviceId || matchIp || matchName) {
        console.log(`[SessionService] 🔄 Replacing existing paired device entry for '${existing.deviceName}' (${existing.ip})`);
        this.pairedDevices.delete(existingToken);
      }
    }

    const token = uuidv4();
    const device: PairedDevice = {
      token,
      deviceName: deviceName || 'Mobile Device',
      ip: ip || 'unknown',
      deviceId,
      pairedAt: Date.now(),
      lastConnectedAt: Date.now(),
    };
    this.pairedDevices.set(token, device);
    this.savePairedDevices();
    this.lastHeartbeat = Date.now();
    return token;
  }

  /**
   * Verifies PIN with timingSafeEqual and IP-based rate limiting / brute-force lockout
   */
  public async verifyPIN(
    pin?: string,
    deviceName: string = 'Mobile Device',
    ip: string = 'unknown',
    deviceId?: string
  ): Promise<{ success: boolean; token?: string; error?: string }> {
    const cleanIp = ip.replace(/^.*:/, '') || 'unknown';

    // 1. Check IP lockout
    const rec = this.failedAttempts.get(cleanIp);
    if (rec && Date.now() < rec.lockedUntil) {
      const waitSec = Math.ceil((rec.lockedUntil - Date.now()) / 1000);
      return {
        success: false,
        error: `ERR_AUTH_RATE_LIMITED: Too many failed PIN attempts. Locked out for ${waitSec} seconds.`,
      };
    }

    // 2. Check Expiration
    if (Date.now() > this.pinExpiresAt) {
      return { success: false, error: 'ERR_AUTH_TOKEN_EXPIRED: PIN has expired. Please regenerate PIN.' };
    }

    // 3. Constant-time comparison
    let isMatch = false;
    if (pin && typeof pin === 'string' && pin.length === this.pin.length) {
      const a = Buffer.from(pin, 'utf-8');
      const b = Buffer.from(this.pin, 'utf-8');
      isMatch = crypto.timingSafeEqual(a, b);
    }

    if (!isMatch) {
      const current = this.failedAttempts.get(cleanIp) || { count: 0, lockedUntil: 0, lastAttemptAt: Date.now() };
      current.count += 1;
      current.lastAttemptAt = Date.now();

      if (current.count >= 5) {
        current.lockedUntil = Date.now() + 10 * 60 * 1000; // 10 minutes lockout
        console.warn(`[SessionService] ⚠️ IP ${cleanIp} locked out for 10 minutes due to 5 failed PIN attempts.`);
      }
      this.failedAttempts.set(cleanIp, current);

      // Throttling delay against high-speed automated attacks
      await new Promise((resolve) => setTimeout(resolve, 500));
      return { success: false, error: 'ERR_AUTH_INVALID_PIN: Invalid PIN provided.' };
    }

    // Success: Reset failed attempts for this IP
    this.failedAttempts.delete(cleanIp);
    const token = this.registerPairedDevice(deviceName, ip, deviceId);

    // Auto-rotate PIN after successful pairing for defense-in-depth
    this.regeneratePIN(5);
    return { success: true, token };
  }

  public validateToken(token: string): boolean {
    if (!token) return false;

    // Check if token exists in persistent remembered paired devices
    if (this.pairedDevices.has(token)) {
      if (!this.trustPairedDevices) {
        // If user disabled trusting remembered devices, require re-authentication via PIN
        return false;
      }

      const dev = this.pairedDevices.get(token)!;
      const now = Date.now();
      const isLifetimeExpired = dev.pairedAt && now > dev.pairedAt + TOKEN_MAX_LIFETIME_MS;
      const isIdleExpired = dev.lastConnectedAt && now > dev.lastConnectedAt + TOKEN_IDLE_TIMEOUT_MS;

      if (isLifetimeExpired || isIdleExpired) {
        console.log(`[SessionService] ⏱️ Token for device '${dev.deviceName}' has expired. Evicting.`);
        this.pairedDevices.delete(token);
        this.savePairedDevices();
        return false;
      }

      dev.lastConnectedAt = Date.now();
      this.savePairedDevices();
      return true;
    }

    return false;
  }

  public invalidateToken(token: string): void {
    if (this.pairedDevices.has(token)) {
      this.pairedDevices.delete(token);
      this.savePairedDevices();
    }
  }

  public updateHeartbeat(): void {
    this.lastHeartbeat = Date.now();
  }

  public getLastHeartbeat(): number {
    return this.lastHeartbeat;
  }

  public getIsArmed(): boolean {
    return this.isArmed;
  }

  public setArmed(armed: boolean, timeoutSec: number = 10): void {
    this.isArmed = armed;
    if (timeoutSec > 0) {
      this.armTimeoutSec = timeoutSec;
    }
  }

  public getArmTimeoutSec(): number {
    return this.armTimeoutSec || 10;
  }

  public resetArmed(): void {
    this.isArmed = false;
  }

  public getPairedDeviceByToken(token: string): PairedDevice | undefined {
    return this.pairedDevices.get(token);
  }

  public revokePairedDevice(token: string): boolean {
    const deleted = this.pairedDevices.delete(token);
    if (deleted) {
      this.savePairedDevices();
    }
    return deleted;
  }
}
