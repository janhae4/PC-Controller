using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Text;
using System.Text.RegularExpressions;
using PcController.WinUI.Models;

namespace PcController.Agent.Services;

/// <summary>
/// Native UDP multicast (224.0.0.251:5353) mDNS responder for _pcremote._tcp.local
/// plus physical LAN IP/MAC detection (excluding virtual adapters).
/// </summary>
public sealed partial class MdnsService : IDisposable
{
    private const string ServiceType = "_pcremote._tcp.local";
    private const int MdnsPort = 5353;
    private static readonly IPAddress MulticastAddr = IPAddress.Parse("224.0.0.251");

    private readonly int _port;
    private readonly string _version;
    private readonly string _instanceName;
    private string _fingerprint = string.Empty;

    private UdpClient? _udpClient;
    private CancellationTokenSource? _cts;

    public MdnsService(int port, string version, string instanceName = "Local PC Controller")
    {
        _port = port;
        _version = version;
        _instanceName = instanceName;
    }

    public void SetFingerprint(string fingerprint) => _fingerprint = fingerprint;

    public void Start()
    {
        if (_udpClient != null) return;

        try
        {
            _cts = new CancellationTokenSource();
            var client = new UdpClient();
            client.Client.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.ReuseAddress, true);
            client.ExclusiveAddressUse = false;
            client.Client.Bind(new IPEndPoint(IPAddress.Any, MdnsPort));
            client.JoinMulticastGroup(MulticastAddr);
            _udpClient = client;

            _ = Task.Run(() => ListenLoopAsync(client, _cts.Token));
        }
        catch
        {
            // Port 5353 may be restricted on some systems; app continues operating via QR/manual IP
        }
    }

    public void Stop()
    {
        try { _cts?.Cancel(); } catch { }
        try { _udpClient?.DropMulticastGroup(MulticastAddr); } catch { }
        try { _udpClient?.Close(); } catch { }
        try { _udpClient?.Dispose(); } catch { }
        _udpClient = null;
        _cts?.Dispose();
        _cts = null;
    }

    public void Dispose() => Stop();

    private async Task ListenLoopAsync(UdpClient client, CancellationToken ct)
    {
        var multicastEp = new IPEndPoint(MulticastAddr, MdnsPort);

        while (!ct.IsCancellationRequested)
        {
            try
            {
                var result = await client.ReceiveAsync(ct);
                if (IsPcRemoteQuery(result.Buffer))
                {
                    var response = BuildMdnsResponse();
                    if (response.Length > 0)
                    {
                        await client.SendAsync(response, response.Length, multicastEp);
                    }
                }
            }
            catch (OperationCanceledException)
            {
                break;
            }
            catch
            {
                // Ignore malformed mDNS traffic
            }
        }
    }

    private static bool IsPcRemoteQuery(byte[] packet)
    {
        if (packet.Length < 12) return false;
        ushort flags = (ushort)((packet[2] << 8) | packet[3]);
        bool isResponse = (flags & 0x8000) != 0;
        if (isResponse) return false;

        ushort qdCount = (ushort)((packet[4] << 8) | packet[5]);
        if (qdCount == 0) return false;

        int offset = 12;
        for (int i = 0; i < qdCount && offset < packet.Length; i++)
        {
            var name = ReadDnsName(packet, ref offset);
            offset += 4;
            if (name.Contains("_pcremote", StringComparison.OrdinalIgnoreCase))
            {
                return true;
            }
        }
        return false;
    }

    private static string ReadDnsName(byte[] data, ref int offset)
    {
        var labels = new List<string>();
        int safety = 0;
        int jumpedOffset = -1;

        while (offset < data.Length && safety++ < 64)
        {
            byte len = data[offset];
            if (len == 0)
            {
                offset++;
                break;
            }

            if ((len & 0xC0) == 0xC0)
            {
                if (offset + 1 >= data.Length) break;
                int pointer = ((len & 0x3F) << 8) | data[offset + 1];
                if (jumpedOffset < 0) jumpedOffset = offset + 2;
                offset = pointer;
                continue;
            }

            offset++;
            if (offset + len > data.Length) break;
            labels.Add(Encoding.UTF8.GetString(data, offset, len));
            offset += len;
        }

        if (jumpedOffset >= 0) offset = jumpedOffset;
        return string.Join('.', labels);
    }

    private byte[] BuildMdnsResponse()
    {
        var hostname = Environment.MachineName;
        var hostTarget = $"{hostname}.local";
        var fullInstance = $"{_instanceName}.{ServiceType}";
        var localIp = GetLocalIP();
        var localMac = GetLocalMac();

        if (!IPAddress.TryParse(localIp, out var ipObj))
        {
            ipObj = IPAddress.Loopback;
        }

        using var ms = new MemoryStream();
        using var bw = new BinaryWriter(ms);

        WriteUInt16BE(bw, 0);
        WriteUInt16BE(bw, 0x8400);
        WriteUInt16BE(bw, 0);
        WriteUInt16BE(bw, 4);
        WriteUInt16BE(bw, 0);
        WriteUInt16BE(bw, 0);

        var ptrRdata = EncodeDnsName(fullInstance);
        WriteResourceRecord(bw, ServiceType, type: 12, rrClass: 1, ttl: 120, ptrRdata);

        using (var srvMs = new MemoryStream())
        using (var srvBw = new BinaryWriter(srvMs))
        {
            WriteUInt16BE(srvBw, 0);
            WriteUInt16BE(srvBw, 0);
            WriteUInt16BE(srvBw, (ushort)_port);
            srvBw.Write(EncodeDnsName(hostTarget));
            WriteResourceRecord(bw, fullInstance, type: 33, rrClass: 0x8001, ttl: 120, srvMs.ToArray());
        }

        var txtEntries = new[]
        {
            $"hostname={hostname}",
            $"port={_port}",
            "os=win32",
            $"version={_version}",
            "tls=true",
            $"fp={_fingerprint}",
            $"mac={localMac}"
        };
        using (var txtMs = new MemoryStream())
        {
            foreach (var entry in txtEntries)
            {
                var bytes = Encoding.UTF8.GetBytes(entry);
                if (bytes.Length > 255) continue;
                txtMs.WriteByte((byte)bytes.Length);
                txtMs.Write(bytes, 0, bytes.Length);
            }
            WriteResourceRecord(bw, fullInstance, type: 16, rrClass: 0x8001, ttl: 120, txtMs.ToArray());
        }

        var ipBytes = ipObj.GetAddressBytes();
        if (ipBytes.Length == 4)
        {
            WriteResourceRecord(bw, hostTarget, type: 1, rrClass: 0x8001, ttl: 120, ipBytes);
        }

        return ms.ToArray();
    }

    private static void WriteResourceRecord(BinaryWriter bw, string name, ushort type, ushort rrClass, uint ttl, byte[] rdata)
    {
        bw.Write(EncodeDnsName(name));
        WriteUInt16BE(bw, type);
        WriteUInt16BE(bw, rrClass);
        WriteUInt32BE(bw, ttl);
        WriteUInt16BE(bw, (ushort)rdata.Length);
        bw.Write(rdata);
    }

    private static byte[] EncodeDnsName(string name)
    {
        using var ms = new MemoryStream();
        foreach (var label in name.Split('.', StringSplitOptions.RemoveEmptyEntries))
        {
            var bytes = Encoding.UTF8.GetBytes(label);
            ms.WriteByte((byte)Math.Min(63, bytes.Length));
            ms.Write(bytes, 0, Math.Min(63, bytes.Length));
        }
        ms.WriteByte(0);
        return ms.ToArray();
    }

    private static void WriteUInt16BE(BinaryWriter bw, ushort val)
    {
        bw.Write((byte)(val >> 8));
        bw.Write((byte)(val & 0xFF));
    }

    private static void WriteUInt32BE(BinaryWriter bw, uint val)
    {
        bw.Write((byte)(val >> 24));
        bw.Write((byte)((val >> 16) & 0xFF));
        bw.Write((byte)((val >> 8) & 0xFF));
        bw.Write((byte)(val & 0xFF));
    }

    [GeneratedRegex(@"vethernet|virtual|vmnet|vmware|vbox|virtualbox|wsl|docker|tailscale|zerotier|loopback|pseudo|hyper-v", RegexOptions.IgnoreCase)]
    private static partial Regex VirtualAdapterRegex();

    [GeneratedRegex(@"wi-?fi|wlan|ethernet|eth", RegexOptions.IgnoreCase)]
    private static partial Regex PhysicalAdapterRegex();

    public List<NetworkAdapterInfo> GetAllLocalIPs()
    {
        var results = new List<NetworkAdapterInfo>();
        try
        {
            foreach (var ni in NetworkInterface.GetAllNetworkInterfaces())
            {
                if (ni.OperationalStatus != OperationalStatus.Up) continue;
                if (ni.NetworkInterfaceType == NetworkInterfaceType.Loopback) continue;

                var ipProps = ni.GetIPProperties();
                var macRaw = ni.GetPhysicalAddress().GetAddressBytes();
                string mac = macRaw.Length == 6
                    ? string.Join(':', macRaw.Select(b => b.ToString("X2")))
                    : string.Empty;
                if (mac == "00:00:00:00:00:00") mac = string.Empty;

                bool nameIsVirtual = VirtualAdapterRegex().IsMatch(ni.Name) ||
                                     VirtualAdapterRegex().IsMatch(ni.Description);

                foreach (var ua in ipProps.UnicastAddresses)
                {
                    if (ua.Address.AddressFamily != AddressFamily.InterNetwork) continue;
                    string ip = ua.Address.ToString();
                    if (ip.StartsWith("169.254.") || ip.StartsWith("127.")) continue;

                    bool isVirtual = nameIsVirtual || ip.StartsWith("172.17.") || ip.StartsWith("172.18.");
                    results.Add(new NetworkAdapterInfo
                    {
                        Name = ni.Name,
                        Ip = ip,
                        Mac = mac,
                        IsVirtual = isVirtual
                    });
                }
            }
        }
        catch { }

        results.Sort((a, b) =>
        {
            if (a.IsVirtual != b.IsVirtual) return a.IsVirtual ? 1 : -1;
            bool aPhys = PhysicalAdapterRegex().IsMatch(a.Name);
            bool bPhys = PhysicalAdapterRegex().IsMatch(b.Name);
            if (aPhys != bPhys) return aPhys ? -1 : 1;
            bool aLan = a.Ip.StartsWith("192.168.") || a.Ip.StartsWith("10.");
            bool bLan = b.Ip.StartsWith("192.168.") || b.Ip.StartsWith("10.");
            if (aLan != bLan) return aLan ? -1 : 1;
            return 0;
        });

        return results;
    }

    public string GetLocalIP()
    {
        var ips = GetAllLocalIPs();
        return ips.Count > 0 ? ips[0].Ip : "127.0.0.1";
    }

    public string GetLocalMac()
    {
        foreach (var iface in GetAllLocalIPs())
        {
            if (!string.IsNullOrEmpty(iface.Mac))
            {
                return iface.Mac.ToUpperInvariant();
            }
        }
        return string.Empty;
    }

    public List<string> GetAltIps()
    {
        var all = GetAllLocalIPs();
        if (all.Count <= 1) return [];
        return all.Skip(1).Where(x => !x.IsVirtual).Select(x => x.Ip).Distinct().ToList();
    }
}
