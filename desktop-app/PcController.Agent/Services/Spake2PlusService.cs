using System.Numerics;
using System.Security.Cryptography;
using System.Text;

namespace PcController.Agent.Services;

/// <summary>
/// Pure C# BigInteger twisted-Edwards Ed25519 SPAKE2+ implementation.
/// 100% wire-compatible with mobile-app protocol.
/// </summary>
public static class Spake2PlusService
{
    // Ed25519 field prime p = 2^255 - 19
    private static readonly BigInteger P = (BigInteger.One << 255) - 19;

    // Curve order l = 2^252 + 27742317777372353535851937790883648493
    public static readonly BigInteger CurveOrder =
        (BigInteger.One << 252) + BigInteger.Parse("27742317777372353535851937790883648493");

    // Curve constant d = -121665 / 121666 mod p
    private static readonly BigInteger D = Mod(-121665 * ModInverse(121666, P), P);

    // 2*d mod p for extended coordinate addition
    private static readonly BigInteger TwoD = Mod(2 * D, P);

    // sqrt(-1) mod p = 2^((p-1)/4) mod p
    private static readonly BigInteger SqrtM1 = BigInteger.ModPow(2, (P - 1) / 4, P);

    // Base point B (RFC 8032 §5.1)
    public static readonly EdPoint BasePoint = EdPoint.FromAffine(
        BigInteger.Parse("15112221349535400772501151409588531511454012693041857206046113283949847762202"),
        BigInteger.Parse("46316835694926478169428394003475163141307993866256225615783033603165251855960"));

    // Fixed generator points matching spake2p.ts verbatim:
    public static readonly EdPoint MPoint = BasePoint.Multiply(BigInteger.Parse("12345678901234567890"));
    public static readonly EdPoint NPoint = BasePoint.Multiply(BigInteger.Parse("98765432109876543210"));

    public readonly struct EdPoint
    {
        public BigInteger X { get; }
        public BigInteger Y { get; }
        public BigInteger Z { get; }
        public BigInteger T { get; }

        public static readonly EdPoint Identity = new(0, 1, 1, 0);

        public EdPoint(BigInteger x, BigInteger y, BigInteger z, BigInteger t)
        {
            X = x;
            Y = y;
            Z = z;
            T = t;
        }

        public static EdPoint FromAffine(BigInteger x, BigInteger y)
        {
            x = Mod(x, P);
            y = Mod(y, P);
            return new EdPoint(x, y, BigInteger.One, Mod(x * y, P));
        }

        public (BigInteger x, BigInteger y) ToAffine()
        {
            var zInv = ModInverse(Z, P);
            var x = Mod(X * zInv, P);
            var y = Mod(Y * zInv, P);
            return (x, y);
        }

        public EdPoint Negate() => new(Mod(-X, P), Y, Z, Mod(-T, P));

        public EdPoint Add(EdPoint other)
        {
            var a = Mod((Y - X) * (other.Y - other.X), P);
            var b = Mod((Y + X) * (other.Y + other.X), P);
            var c = Mod(T * TwoD * other.T, P);
            var d = Mod(2 * Z * other.Z, P);
            var e = Mod(b - a, P);
            var f = Mod(d - c, P);
            var g = Mod(d + c, P);
            var h = Mod(b + a, P);

            var x3 = Mod(e * f, P);
            var y3 = Mod(g * h, P);
            var t3 = Mod(e * h, P);
            var z3 = Mod(f * g, P);

            return new EdPoint(x3, y3, z3, t3);
        }

        public EdPoint Double()
        {
            var a = Mod(X * X, P);
            var b = Mod(Y * Y, P);
            var c = Mod(2 * Z * Z, P);
            var h = Mod(a + b, P);
            var xy = Mod(X + Y, P);
            var e = Mod(h - Mod(xy * xy, P), P);
            var g = Mod(a - b, P);
            var f = Mod(c + g, P);

            var x3 = Mod(e * f, P);
            var y3 = Mod(g * h, P);
            var t3 = Mod(e * h, P);
            var z3 = Mod(f * g, P);

            return new EdPoint(x3, y3, z3, t3);
        }

        public EdPoint Subtract(EdPoint other) => Add(other.Negate());

        public EdPoint Multiply(BigInteger scalar)
        {
            var k = Mod(scalar, CurveOrder);
            if (k.IsZero) return Identity;

            var result = Identity;
            var addend = this;

            while (k > 0)
            {
                if (!k.IsEven)
                {
                    result = result.Add(addend);
                }
                addend = addend.Double();
                k >>= 1;
            }
            return result;
        }

        public byte[] ToBytes()
        {
            var (x, y) = ToAffine();
            var bytes = new byte[32];
            var yBytes = y.ToByteArray(isUnsigned: true, isBigEndian: false);
            Array.Copy(yBytes, 0, bytes, 0, Math.Min(yBytes.Length, 32));
            if (!x.IsEven)
            {
                bytes[31] |= 0x80;
            }
            return bytes;
        }

        public string ToHex() => Convert.ToHexString(ToBytes()).ToLowerInvariant();

        public static EdPoint FromBytes(byte[] bytes)
        {
            if (bytes == null || bytes.Length != 32)
                throw new ArgumentException("Ed25519 point must be 32 bytes.");

            var copy = (byte[])bytes.Clone();
            int xSign = (copy[31] >> 7) & 1;
            copy[31] &= 0x7F;

            var y = new BigInteger(copy, isUnsigned: true, isBigEndian: false);
            if (y >= P)
                throw new ArgumentException("Invalid Ed25519 point: y >= p.");

            var y2 = Mod(y * y, P);
            var u = Mod(y2 - 1, P);
            var v = Mod(D * y2 + 1, P);

            var v3 = Mod(v * v * v, P);
            var v7 = Mod(v3 * v3 * v, P);
            var uv7 = Mod(u * v7, P);
            var exp = (P - 5) / 8;
            var x = Mod(u * v3 * BigInteger.ModPow(uv7, exp, P), P);

            var vx2 = Mod(v * x * x, P);
            if (vx2 != u)
            {
                if (vx2 == Mod(-u, P))
                {
                    x = Mod(x * SqrtM1, P);
                }
                else
                {
                    throw new ArgumentException("Invalid Ed25519 point: not on curve.");
                }
            }

            if (x.IsZero && xSign == 1)
                throw new ArgumentException("Invalid Ed25519 point: negative zero.");

            int xParity = x.IsEven ? 0 : 1;
            if (xParity != xSign)
            {
                x = Mod(P - x, P);
            }

            return FromAffine(x, y);
        }

        public static EdPoint FromHex(string hex)
        {
            var bytes = Convert.FromHexString(hex.Trim());
            return FromBytes(bytes);
        }
    }

    public sealed record SpakeVerifier(BigInteger W0, BigInteger W1, string LHex, string SaltHex);

    public sealed record SpakeStep2Response(string ShareB, string ConfirmB, string Salt);

    public sealed record SpakeDerivedKeys(byte[] KShared, byte[] CA, byte[] CB);

    public static SpakeVerifier ComputeSpakeVerifier(string pin, byte[]? saltBuffer = null)
    {
        var salt = saltBuffer ?? RandomNumberGenerator.GetBytes(16);
        var wBytes = Rfc2898DeriveBytes.Pbkdf2(
            Encoding.UTF8.GetBytes(pin),
            salt,
            2000,
            HashAlgorithmName.SHA256,
            64);

        var w0 = Mod(new BigInteger(wBytes.AsSpan(0, 32), isUnsigned: true, isBigEndian: true), CurveOrder);
        var w1 = Mod(new BigInteger(wBytes.AsSpan(32, 32), isUnsigned: true, isBigEndian: true), CurveOrder);
        var lPoint = BasePoint.Multiply(w1);

        return new SpakeVerifier(
            w0,
            w1,
            lPoint.ToHex(),
            Convert.ToHexString(salt).ToLowerInvariant());
    }

    public static SpakeDerivedKeys DeriveSpakeKeys(
        EdPoint z,
        EdPoint v,
        EdPoint x,
        EdPoint y,
        byte[] salt)
    {
        var ikm = new byte[128];
        Buffer.BlockCopy(z.ToBytes(), 0, ikm, 0, 32);
        Buffer.BlockCopy(v.ToBytes(), 0, ikm, 32, 32);
        Buffer.BlockCopy(x.ToBytes(), 0, ikm, 64, 32);
        Buffer.BlockCopy(y.ToBytes(), 0, ikm, 96, 32);

        var prk = HMACSHA256.HashData(salt, ikm);
        var kShared = HMACSHA256.HashData(prk, Encoding.UTF8.GetBytes("SPAKE2+-SharedKey"));
        var cA = HMACSHA256.HashData(kShared, Encoding.UTF8.GetBytes("Confirmation-Client-A"));
        var cB = HMACSHA256.HashData(kShared, Encoding.UTF8.GetBytes("Confirmation-Server-B"));

        return new SpakeDerivedKeys(kShared, cA, cB);
    }

    public sealed class Spake2PlusServerSession
    {
        private readonly BigInteger _w0;
        private readonly EdPoint _lPoint;
        private readonly byte[] _salt;
        private readonly BigInteger _yScalar;
        private readonly EdPoint _yPoint;
        private byte[]? _expectedConfirmA;

        public byte[]? SharedKey { get; private set; }

        public Spake2PlusServerSession(SpakeVerifier verifier)
        {
            _w0 = verifier.W0;
            _lPoint = EdPoint.FromHex(verifier.LHex);
            _salt = Convert.FromHexString(verifier.SaltHex);

            var randBytes = RandomNumberGenerator.GetBytes(32);
            _yScalar = Mod(new BigInteger(randBytes, isUnsigned: true, isBigEndian: true), CurveOrder);
            if (_yScalar.IsZero) _yScalar = BigInteger.One;

            _yPoint = BasePoint.Multiply(_yScalar).Add(NPoint.Multiply(_w0));
        }

        public SpakeStep2Response HandleClientShare(string shareAHex)
        {
            var xPoint = EdPoint.FromHex(shareAHex);

            var zPoint = xPoint.Subtract(MPoint.Multiply(_w0)).Multiply(_yScalar);
            var vPoint = _lPoint.Multiply(_yScalar);

            var keys = DeriveSpakeKeys(zPoint, vPoint, xPoint, _yPoint, _salt);
            _expectedConfirmA = keys.CA;
            SharedKey = keys.KShared;

            return new SpakeStep2Response(
                _yPoint.ToHex(),
                Convert.ToHexString(keys.CB).ToLowerInvariant(),
                Convert.ToHexString(_salt).ToLowerInvariant());
        }

        public bool VerifyClientConfirm(string? confirmAHex)
        {
            if (_expectedConfirmA == null || string.IsNullOrWhiteSpace(confirmAHex))
                return false;

            try
            {
                var clientConfirmA = Convert.FromHexString(confirmAHex.Trim());
                if (clientConfirmA.Length != _expectedConfirmA.Length) return false;
                return CryptographicOperations.FixedTimeEquals(clientConfirmA, _expectedConfirmA);
            }
            catch
            {
                return false;
            }
        }
    }

    private static BigInteger Mod(BigInteger a, BigInteger m)
    {
        var r = a % m;
        return r.Sign < 0 ? r + m : r;
    }

    private static BigInteger ModInverse(BigInteger a, BigInteger m)
    {
        return BigInteger.ModPow(Mod(a, m), m - 2, m);
    }
}
