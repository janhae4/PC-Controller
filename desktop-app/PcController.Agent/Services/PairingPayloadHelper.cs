using System.Text;

namespace PcController.Agent.Services;

/// <summary>
/// Builds the wire-compatible pcremote:// QR pairing URI without needing image-rendering dependencies in Agent.
/// </summary>
public static class PairingPayloadHelper
{
    public static string BuildPairingPayload(
        string ip,
        int port,
        string pin,
        string hostname,
        string? fingerprint,
        string? mac,
        IReadOnlyList<string>? altIps)
    {
        var sb = new StringBuilder();
        sb.Append($"pcremote://{ip}:{port}?pin={Uri.EscapeDataString(pin)}&name={Uri.EscapeDataString(hostname)}");

        if (!string.IsNullOrWhiteSpace(fingerprint))
        {
            sb.Append($"&fp={Uri.EscapeDataString(fingerprint)}&tls=true");
        }

        if (!string.IsNullOrWhiteSpace(mac))
        {
            sb.Append($"&mac={Uri.EscapeDataString(mac)}");
        }

        if (altIps is { Count: > 0 })
        {
            sb.Append($"&alt={Uri.EscapeDataString(string.Join(',', altIps))}");
        }

        return sb.ToString();
    }
}
