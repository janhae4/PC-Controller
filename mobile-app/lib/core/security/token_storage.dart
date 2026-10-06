import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../utils/device_utils.dart';

/// Secure token and connection configuration storage.
class TokenStorage {
  static const String _keyToken = 'device_auth_token';
  static const String _keyHost = 'paired_host';
  static const String _keyPort = 'paired_port';
  static const String _keyMac = 'paired_mac';
  static const String _keyHostName = 'paired_hostname';
  static const String _keyFingerprint = 'paired_fingerprint';
  static const String _keyAutoLock = 'autolock_enabled';
  static const String _keyMonitoredSsid = 'monitored_wifi_ssid';
  static const String _keyClientDeviceId = 'client_device_id';
  static const String _keyDeviceName = 'client_custom_device_name';

  final FlutterSecureStorage _secureStorage;
  final Map<String, String> _memoryCache = {};

  TokenStorage({FlutterSecureStorage? secureStorage})
      : _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
            );

  /// Saves the authenticated device token into secure hardware-backed storage.
  Future<void> saveToken(String token) async {
    _memoryCache[_keyToken] = token;
    try {
      await _secureStorage.write(key: _keyToken, value: token);
    } catch (_) {}
  }

  /// Retrieves the saved device token.
  Future<String?> getToken() async {
    if (_memoryCache.containsKey(_keyToken)) {
      return _memoryCache[_keyToken];
    }
    try {
      final token = await _secureStorage.read(key: _keyToken);
      if (token != null) {
        _memoryCache[_keyToken] = token;
      }
      return token;
    } catch (_) {
      return null;
    }
  }

  /// Clears stored device token.
  Future<void> clearToken() async {
    _memoryCache.remove(_keyToken);
    try {
      await _secureStorage.delete(key: _keyToken);
    } catch (_) {}
  }

  /// Clears all paired PC credentials and cached configurations.
  Future<void> clearPairedPC() async {
    _memoryCache.remove(_keyToken);
    _memoryCache.remove(_keyHost);
    _memoryCache.remove(_keyPort);
    _memoryCache.remove(_keyMac);
    _memoryCache.remove(_keyHostName);
    _memoryCache.remove(_keyFingerprint);

    try {
      await _secureStorage.delete(key: _keyToken);
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyHost);
    await prefs.remove(_keyPort);
    await prefs.remove(_keyMac);
    await prefs.remove(_keyHostName);
    await prefs.remove(_keyFingerprint);
  }

  /// Persists paired PC connection details.
  Future<void> savePairedPC({
    required String host,
    required int port,
    String? macAddress,
    String? hostName,
    String? fingerprint,
  }) async {
    _memoryCache[_keyHost] = host;
    _memoryCache[_keyPort] = port.toString();
    if (macAddress != null) _memoryCache[_keyMac] = macAddress;
    if (hostName != null) _memoryCache[_keyHostName] = hostName;
    if (fingerprint != null) _memoryCache[_keyFingerprint] = fingerprint;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyHost, host);
    await prefs.setInt(_keyPort, port);
    if (macAddress != null) await prefs.setString(_keyMac, macAddress);
    if (hostName != null) await prefs.setString(_keyHostName, hostName);
    if (fingerprint != null) await prefs.setString(_keyFingerprint, fingerprint);
  }

  Future<String?> getPairedHost() async {
    if (_memoryCache.containsKey(_keyHost)) return _memoryCache[_keyHost];
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyHost);
  }

  Future<int?> getPairedPort() async {
    if (_memoryCache.containsKey(_keyPort)) return int.tryParse(_memoryCache[_keyPort]!);
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyPort);
  }

  Future<String?> getPairedMac() async {
    if (_memoryCache.containsKey(_keyMac)) return _memoryCache[_keyMac];
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyMac);
  }

  Future<String?> getPairedHostName() async {
    if (_memoryCache.containsKey(_keyHostName)) return _memoryCache[_keyHostName];
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyHostName);
  }

  Future<String?> getPairedFingerprint() async {
    if (_memoryCache.containsKey(_keyFingerprint)) return _memoryCache[_keyFingerprint];
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyFingerprint);
  }

  /// Sets auto-lock arming preference.
  Future<void> setAutoLockArmed(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoLock, enabled);
  }

  Future<bool> isAutoLockArmed() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyAutoLock) ?? false;
  }

  /// Saves monitored Wi-Fi SSID for departure triggers.
  Future<void> saveMonitoredWifi(String ssid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyMonitoredSsid, ssid);
  }

  Future<String?> getMonitoredWifi() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyMonitoredSsid);
  }

  /// Retrieves or generates a persistent unique client device identifier.
  Future<String> getOrCreateClientDeviceId() async {
    if (_memoryCache.containsKey(_keyClientDeviceId)) {
      return _memoryCache[_keyClientDeviceId]!;
    }
    final prefs = await SharedPreferences.getInstance();
    String? id = prefs.getString(_keyClientDeviceId);
    if (id == null || id.isEmpty) {
      id = const Uuid().v4();
      await prefs.setString(_keyClientDeviceId, id);
    }
    _memoryCache[_keyClientDeviceId] = id;
    return id;
  }

  /// Sets a personalized device name (e.g. "John's Galaxy S24").
  Future<void> setCustomDeviceName(String name) async {
    _memoryCache[_keyDeviceName] = name;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDeviceName, name);
  }

  /// Retrieves custom device name if configured, or auto-detects hardware device name.
  Future<String> getCustomDeviceName() async {
    if (_memoryCache.containsKey(_keyDeviceName)) {
      return _memoryCache[_keyDeviceName]!;
    }
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_keyDeviceName);
    if (name != null && name.trim().isNotEmpty) {
      _memoryCache[_keyDeviceName] = name.trim();
      return name.trim();
    }
    final hardwareName = await DeviceUtils.getDeviceName();
    _memoryCache[_keyDeviceName] = hardwareName;
    return hardwareName;
  }
}
