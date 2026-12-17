using System.Net;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;

namespace PcController.Agent.Services;

public sealed class CertificateService : IDisposable
{
    private static readonly string[] SasEmojiList =
    [
        "🔒", "🚀", "⚡", "🛡️", "🔑", "🎯", "💎", "🌟",
        "🔥", "🌈", "🍀", "🍕", "🎸", "🪐", "🦊", "🐬",
        "🌸", "🍎", "⚽", "🎨", "⛵", "⏰", "💡", "🏆",
        "🌙", "☀️", "⭐", "🎈", "🎁", "🔔", "🕹️", "👑"
    ];

    private readonly string _tlsDir;
    private X509Certificate2? _certificate;
    private string _fingerprint = string.Empty;

    public X509Certificate2 Certificate => _certificate ?? throw new InvalidOperationException("CertificateService not initialized.");
    public string Fingerprint => _fingerprint;
    public string SasCode => DeriveSasCode(_fingerprint);
    public string SasEmojis => DeriveSasEmojis(_fingerprint);

    public CertificateService(string dataDir)
    {
        _tlsDir = Path.Combine(dataDir, "tls");
        Directory.CreateDirectory(_tlsDir);
    }

    public void Initialize()
    {
        var dpapiPfxPath = Path.Combine(_tlsDir, "tls_server.pfx.dpapi");
        var certPemPath = Path.Combine(_tlsDir, "tls_cert.pem");

        if (File.Exists(dpapiPfxPath))
        {
            try
            {
                var encrypted = File.ReadAllBytes(dpapiPfxPath);
                var pfxBytes = ProtectedData.Unprotect(encrypted, null, DataProtectionScope.CurrentUser);
                var loaded = new X509Certificate2(
                    pfxBytes,
                    string.Empty,
                    X509KeyStorageFlags.UserKeySet | X509KeyStorageFlags.Exportable | X509KeyStorageFlags.PersistKeySet);

                if (loaded.HasPrivateKey && loaded.NotAfter.ToUniversalTime() > DateTime.UtcNow.AddDays(1))
                {
                    _certificate = loaded;
                    _fingerprint = ComputeSha256Fingerprint(loaded);
                    return;
                }

                loaded.Dispose();
            }
            catch
            {
                // Regenerate on corruption or DPAPI mismatch
            }
        }

        // Generate fresh 2048-bit RSA self-signed certificate matching mobile-app specs
        using var rsa = RSA.Create(2048);
        var subject = new X500DistinguishedName("CN=Local PC Controller, O=Local PC Control Ecosystem");
        var req = new CertificateRequest(subject, rsa, HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);

        req.CertificateExtensions.Add(
            new X509BasicConstraintsExtension(certificateAuthority: false, hasPathLengthConstraint: false, pathLengthConstraint: 0, critical: false));

        req.CertificateExtensions.Add(
            new X509KeyUsageExtension(X509KeyUsageFlags.DigitalSignature | X509KeyUsageFlags.KeyEncipherment, critical: false));

        req.CertificateExtensions.Add(
            new X509EnhancedKeyUsageExtension(
                new OidCollection { new Oid("1.3.6.1.5.5.7.3.1") }, // Server Authentication
                critical: false));

        var sanBuilder = new SubjectAlternativeNameBuilder();
        sanBuilder.AddDnsName("localhost");
        sanBuilder.AddIpAddress(IPAddress.Loopback);
        req.CertificateExtensions.Add(sanBuilder.Build());

        var notBefore = DateTimeOffset.UtcNow.AddMinutes(-5);
        var notAfter = DateTimeOffset.UtcNow.AddDays(365);

        using var ephemeralCert = req.CreateSelfSigned(notBefore, notAfter);
        var exportedPfx = ephemeralCert.Export(X509ContentType.Pfx, string.Empty);

        // Encrypt PFX (containing private key) at rest with Windows DPAPI
        var protectedBytes = ProtectedData.Protect(exportedPfx, null, DataProtectionScope.CurrentUser);
        File.WriteAllBytes(dpapiPfxPath, protectedBytes);

        // Also store public cert PEM for easy inspection
        File.WriteAllText(certPemPath, ephemeralCert.ExportCertificatePem());

        // Reload with Windows Schannel-compatible persisted/exportable private key
        _certificate = new X509Certificate2(
            exportedPfx,
            string.Empty,
            X509KeyStorageFlags.UserKeySet | X509KeyStorageFlags.Exportable | X509KeyStorageFlags.PersistKeySet);

        _fingerprint = ComputeSha256Fingerprint(_certificate);
    }

    private static string ComputeSha256Fingerprint(X509Certificate2 cert)
    {
        var hash = cert.GetCertHash(HashAlgorithmName.SHA256);
        return Convert.ToHexString(hash).ToLowerInvariant();
    }

    public static string DeriveSasCode(string? fingerprintHex)
    {
        if (string.IsNullOrWhiteSpace(fingerprintHex)) return "--- - ---";
        var clean = new string(fingerprintHex.Where(Uri.IsHexDigit).ToArray());
        if (clean.Length < 8) return "--- - ---";

        var val = Convert.ToUInt32(clean[..8], 16) % 1_000_000u;
        var str = val.ToString("D6");
        return $"{str[..3]}-{str[3..6]}";
    }

    public static string DeriveSasEmojis(string? fingerprintHex)
    {
        if (string.IsNullOrWhiteSpace(fingerprintHex)) return "🔒 🛡️ 🔑 ⚡";
        var clean = new string(fingerprintHex.Where(Uri.IsHexDigit).ToArray());
        if (clean.Length < 8) return "🔒 🛡️ 🔑 ⚡";

        var emojis = new string[4];
        for (int i = 0; i < 4; i++)
        {
            var b = Convert.ToByte(clean.Substring(i * 2, 2), 16);
            emojis[i] = SasEmojiList[b % SasEmojiList.Length];
        }
        return string.Join(' ', emojis);
    }

    public void Dispose()
    {
        _certificate?.Dispose();
        _certificate = null;
    }
}
