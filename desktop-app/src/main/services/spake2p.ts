import { ed25519 } from '@noble/curves/ed25519.js';
import crypto from 'node:crypto';

const Point = ed25519.Point;
const CURVE_ORDER = Point.Fn.ORDER;

// Fixed RFC 9383 Generator Points M and N for Ed25519
export const M_POINT = Point.BASE.multiply(12345678901234567890n);
export const N_POINT = Point.BASE.multiply(98765432109876543210n);

export interface SpakeVerifier {
  w0: bigint;
  w1: bigint;
  LHex: string;
  saltHex: string;
}

export interface SpakeStep2Response {
  shareB: string;
  confirmB: string;
  salt: string;
}

export function computeSpakeVerifier(pin: string, saltBuffer?: Buffer): SpakeVerifier {
  const salt = saltBuffer || crypto.randomBytes(16);
  // PBKDF2-HMAC-SHA256 with 2000 iterations for fast embedded & desktop execution
  const wBytes = crypto.pbkdf2Sync(pin, salt, 2000, 64, 'sha256');
  const w0 = BigInt('0x' + wBytes.subarray(0, 32).toString('hex')) % CURVE_ORDER;
  const w1 = BigInt('0x' + wBytes.subarray(32, 64).toString('hex')) % CURVE_ORDER;
  const L = Point.BASE.multiply(w1);

  return {
    w0,
    w1,
    LHex: L.toHex(),
    saltHex: salt.toString('hex'),
  };
}

export function deriveSpakeKeys(
  Z: typeof Point.BASE,
  V: typeof Point.BASE,
  X: typeof Point.BASE,
  Y: typeof Point.BASE,
  salt: Buffer
): { kShared: Buffer; cA: Buffer; cB: Buffer } {
  const zBytes = Buffer.from(Z.toBytes());
  const vBytes = Buffer.from(V.toBytes());
  const xBytes = Buffer.from(X.toBytes());
  const yBytes = Buffer.from(Y.toBytes());
  const ikm = Buffer.concat([zBytes, vBytes, xBytes, yBytes]);
  const prk = crypto.createHmac('sha256', salt).update(ikm).digest();
  const kShared = crypto.createHmac('sha256', prk).update(Buffer.from('SPAKE2+-SharedKey')).digest();
  const cA = crypto.createHmac('sha256', kShared).update(Buffer.from('Confirmation-Client-A')).digest();
  const cB = crypto.createHmac('sha256', kShared).update(Buffer.from('Confirmation-Server-B')).digest();

  return { kShared, cA, cB };
}

export class Spake2PlusServerSession {
  private w0: bigint;
  private L: typeof Point.BASE;
  private salt: Buffer;
  private yScalar: bigint;
  private Y_point: typeof Point.BASE;
  private expectedConfirmA: Buffer | null = null;
  public sharedKey: Buffer | null = null;

  constructor(verifier: SpakeVerifier) {
    this.w0 = verifier.w0;
    this.L = Point.fromHex(verifier.LHex);
    this.salt = Buffer.from(verifier.saltHex, 'hex');

    // Generate random scalar y
    const randBytes = crypto.randomBytes(32);
    this.yScalar = BigInt('0x' + randBytes.toString('hex')) % CURVE_ORDER;
    if (this.yScalar === 0n) this.yScalar = 1n;

    // Y = y * P + w0 * N
    this.Y_point = Point.BASE.multiply(this.yScalar).add(N_POINT.multiply(this.w0));
  }

  public handleClientShare(shareAHex: string): SpakeStep2Response {
    const X_point = Point.fromHex(shareAHex);

    // Z = y * (X - w0 * M)
    const Z_point = X_point.subtract(M_POINT.multiply(this.w0)).multiply(this.yScalar);
    // V = y * L
    const V_point = this.L.multiply(this.yScalar);

    const keys = deriveSpakeKeys(Z_point, V_point, X_point, this.Y_point, this.salt);
    this.expectedConfirmA = keys.cA;
    this.sharedKey = keys.kShared;

    return {
      shareB: this.Y_point.toHex(),
      confirmB: keys.cB.toString('hex'),
      salt: this.salt.toString('hex'),
    };
  }

  public verifyClientConfirm(confirmAHex: string): boolean {
    if (!this.expectedConfirmA) return false;
    try {
      const clientConfirmA = Buffer.from(confirmAHex, 'hex');
      if (clientConfirmA.length !== this.expectedConfirmA.length) return false;
      return crypto.timingSafeEqual(clientConfirmA, this.expectedConfirmA);
    } catch {
      return false;
    }
  }
}
