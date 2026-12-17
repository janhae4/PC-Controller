using Microsoft.UI.Xaml.Media.Imaging;
using QRCoder;
using Windows.Storage.Streams;

namespace PcController.WinUI.Services;

public static class QrCodeHelper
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
        var sb = new System.Text.StringBuilder();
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

    public static byte[] GeneratePngBytes(string payload, int pixelsPerModule = 10)
    {
        using var generator = new QRCodeGenerator();
        using var data = generator.CreateQrCode(payload, QRCodeGenerator.ECCLevel.M);
        using var pngQr = new PngByteQRCode(data);
        return pngQr.GetGraphic(pixelsPerModule, drawQuietZones: true);
    }

    public static async Task<BitmapImage> GenerateBitmapImageAsync(string payload, int pixelsPerModule = 10)
    {
        var pngBytes = GeneratePngBytes(payload, pixelsPerModule);
        var bitmap = new BitmapImage();
        using var stream = new InMemoryRandomAccessStream();
        using (var writer = new DataWriter(stream.GetOutputStreamAt(0)))
        {
            writer.WriteBytes(pngBytes);
            await writer.StoreAsync();
        }
        stream.Seek(0);
        await bitmap.SetSourceAsync(stream);
        return bitmap;
    }
}
