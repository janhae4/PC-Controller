import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../features/discovery/presentation/controllers/discovery_controller.dart';
import '../config/app_config.dart';

class MobileUpdateInfo {
  final bool hasUpdate;
  final String currentVersion;
  final String latestVersion;
  final String downloadUrl;
  final String releaseNotes;
  final bool isLocalPcDownload;
  final int? sizeBytes;

  const MobileUpdateInfo({
    required this.hasUpdate,
    required this.currentVersion,
    required this.latestVersion,
    required this.downloadUrl,
    required this.releaseNotes,
    this.isLocalPcDownload = false,
    this.sizeBytes,
  });
}

final mobileUpdateProvider =
    FutureProvider.autoDispose<MobileUpdateInfo?>((ref) async {
  final discoveryState = ref.watch(discoveryControllerProvider);
  final host = discoveryState.lastPairedHost ??
      (discoveryState.devices.isNotEmpty
          ? discoveryState.devices.first.ip
          : null);
  final port = discoveryState.devices.isNotEmpty
      ? discoveryState.devices.first.port
      : 8080;
  return await MobileUpdateService.checkForUpdates(pcHost: host, pcPort: port);
});

class MobileUpdateService {
  static const String currentVersion = AppConfig.appVersion;
  static const String githubRepo = 'janhae4/PC-Controller';

  static bool isNewerVersion(String remote, String local) {
    final cleanRemote = remote.replaceAll(RegExp(r'^v'), '').trim();
    final cleanLocal = local.replaceAll(RegExp(r'^v'), '').trim();

    final rParts =
        cleanRemote.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final lParts =
        cleanLocal.split('.').map((e) => int.tryParse(e) ?? 0).toList();

    final maxLen =
        rParts.length > lParts.length ? rParts.length : lParts.length;
    for (int i = 0; i < maxLen; i++) {
      final r = i < rParts.length ? rParts[i] : 0;
      final l = i < lParts.length ? lParts[i] : 0;
      if (r > l) return true;
      if (r < l) return false;
    }
    return false;
  }

  /// Checks PC host on local Wi-Fi or GitHub releases for updates
  static Future<MobileUpdateInfo?> checkForUpdates(
      {String? pcHost, int pcPort = 8080}) async {
    // 1. Try PC Host on LAN first (instant Wi-Fi check via HTTPS with self-signed cert, then fallback to HTTP)
    if (pcHost != null && pcHost.isNotEmpty) {
      for (final scheme in ['https', 'http']) {
        HttpClient? client;
        try {
          client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
          client.badCertificateCallback = (cert, host, port) => true;

          final uri = Uri.parse('$scheme://$pcHost:$pcPort/api/version');
          final request = await client.getUrl(uri);
          final response =
              await request.close().timeout(const Duration(seconds: 2));
          if (response.statusCode == 200) {
            final responseBody = await response.transform(utf8.decoder).join();
            final data = jsonDecode(responseBody);
            debugPrint('Response: $data');
            if (data is Map && data['mobile'] is Map) {
              final mobileData = data['mobile'] as Map;
              final remoteVer = (mobileData['version'] ?? '').toString();
              final apkAvailable = mobileData['apkAvailable'] == true;
              final hasUpdate =
                  apkAvailable && isNewerVersion(remoteVer, currentVersion);
              final downloadPath =
                  (mobileData['downloadUrl'] ?? '/download/mobile-app')
                      .toString();
              final fullDownloadUrl = '$scheme://$pcHost:$pcPort$downloadPath';
              final notes = (mobileData['releaseNotes'] ??
                      'Performance improvements and bug fixes.')
                  .toString();
              final size = mobileData['sizeBytes'] as int?;

              return MobileUpdateInfo(
                hasUpdate: hasUpdate,
                currentVersion: currentVersion,
                latestVersion:
                    remoteVer.isNotEmpty ? remoteVer : currentVersion,
                downloadUrl: fullDownloadUrl,
                releaseNotes: notes,
                isLocalPcDownload: true,
                sizeBytes: size,
              );
            }
          }
        } catch (e) {
          debugPrint(
              '[UpdateService] Local PC ($scheme) version check skipped: $e');
        } finally {
          client?.close();
        }
      }
    }

    // 2. Fallback to GitHub Releases
    try {
      final uri =
          Uri.parse('https://api.github.com/repos/$githubRepo/releases/latest');
      final response = await http.get(
        uri,
        headers: {'User-Agent': 'PC-Controller-Mobile-App'},
      ).timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final tag = (data['tag_name'] ?? data['name'] ?? '').toString();
        final hasUpdate = isNewerVersion(tag, currentVersion);
        final notes = (data['body'] ?? 'New release available.').toString();

        String downloadUrl = data['html_url'] ?? '';
        if (data['assets'] is List) {
          for (final asset in data['assets']) {
            final name = (asset['name'] ?? '').toString();
            if (name.endsWith('.apk')) {
              downloadUrl = asset['browser_download_url'] ?? downloadUrl;
              break;
            }
          }
        }

        return MobileUpdateInfo(
          hasUpdate: hasUpdate,
          currentVersion: currentVersion,
          latestVersion: tag.replaceAll(RegExp(r'^v'), ''),
          downloadUrl: downloadUrl,
          releaseNotes: notes,
          isLocalPcDownload: false,
        );
      }
    } catch (e) {
      debugPrint('[UpdateService] GitHub release check skipped: $e');
    }

    return null;
  }

  /// Downloads APK and opens the Android Package Installer
  static Future<bool> downloadAndInstallApk(
    String url, {
    Function(double progress)? onProgress,
  }) async {
    try {
      if (!url.startsWith('http://') && !url.startsWith('https://')) {
        return false;
      }

      // If it's a browser release page and not a direct APK link, launch in browser
      if (!url.endsWith('.apk') && !url.contains('/download/')) {
        final uri = Uri.parse(url);
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }

      final dir = await getTemporaryDirectory();
      final filePath = '${dir.path}/pc_control_update.apk';
      final file = File(filePath);

      if (await file.exists()) {
        await file.delete();
      }

      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 10);
      client.badCertificateCallback = (cert, host, port) => true;

      final uri = Uri.parse(url);
      final request = await client.getUrl(uri);
      final response = await request.close();

      if (response.statusCode != 200) {
        client.close();
        throw Exception(
            'Failed to download update: HTTP ${response.statusCode}');
      }

      final totalBytes = response.contentLength;
      int receivedBytes = 0;
      final sink = file.openWrite();

      await response.listen((chunk) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        if (totalBytes > 0 && onProgress != null) {
          onProgress(receivedBytes / totalBytes);
        }
      }).asFuture();

      await sink.flush();
      await sink.close();
      client.close();

      // Open Android Package Installer
      final result = await OpenFilex.open(
        filePath,
        type: 'application/vnd.android.package-archive',
      );

      return result.type == ResultType.done;
    } catch (e) {
      debugPrint('[UpdateService] Download & Install failed: $e');
      // Fallback to opening link in browser
      try {
        final uri = Uri.parse(url);
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
      return false;
    }
  }
}
