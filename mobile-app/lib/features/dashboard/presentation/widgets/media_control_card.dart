import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import '../../../../core/network/protocol_envelope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Origin Atomic 2x2 Media + Audio Output Switcher Klotski Tile.
/// Compact, control-first card that fits alongside the 1x2 Fluid Volume Pill.
class OriginMediaTile extends StatelessWidget {
  final String activeApp;
  final MediaInfo? mediaInfo;
  final String? audioOutputName;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onPrev;
  final VoidCallback onSwitchOutput;

  const OriginMediaTile({
    super.key,
    required this.activeApp,
    this.mediaInfo,
    this.audioOutputName,
    required this.onPlayPause,
    required this.onNext,
    required this.onPrev,
    required this.onSwitchOutput,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasMediaTitle = mediaInfo != null && mediaInfo!.title.isNotEmpty;
    final trackTitle = hasMediaTitle
        ? mediaInfo!.title
        : (activeApp.isNotEmpty ? activeApp : 'Chưa phát nhạc');
    final trackArtist = (mediaInfo != null && mediaInfo!.artist.isNotEmpty)
        ? mediaInfo!.artist
        : 'PC Media';
    final sourceApp = (mediaInfo != null && mediaInfo!.sourceApp.isNotEmpty)
        ? mediaInfo!.sourceApp
        : activeApp;

    final isYouTube = trackTitle.toLowerCase().contains('youtube') ||
        trackArtist.toLowerCase().contains('youtube') ||
        sourceApp.toLowerCase().contains('chrome') ||
        sourceApp.toLowerCase().contains('edge');
    final isSpotify = sourceApp.toLowerCase().contains('spotify') ||
        trackTitle.toLowerCase().contains('spotify');
    final isPlaying = mediaInfo?.playbackStatus.toLowerCase() == 'playing';

    final Color sourceColor =
        isSpotify ? p.success : (isYouTube ? p.dangerSolid : p.accent);
    final IconData sourceIcon = isSpotify
        ? Icons.graphic_eq_rounded
        : (isYouTube ? Icons.smart_display_rounded : Icons.music_note_rounded);

    return AppSurfaceCard(
      radius: p.radiusCard,
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Top row: Source badge + Audio Output pill
          Row(
            children: [
              AppIconBadge(
                icon: sourceIcon,
                color: sourceColor,
                size: 32,
                iconSize: 17,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Material(
                    color: p.surfaceRecessed,
                    shape: StadiumBorder(
                      side: BorderSide(color: p.border, width: 1),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        HapticEngine.tileTap();
                        onSwitchOutput();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.headphones_rounded,
                              size: 13,
                              color: p.accent,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                (audioOutputName != null &&
                                        audioOutputName!.trim().isNotEmpty)
                                    ? audioOutputName!
                                    : 'Audio Out',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

          // Track metadata
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  trackTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  trackArtist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),

          // Transport controls (Prev / Play-Pause / Next) — responsive to narrow screens
          Row(
            children: [
              Expanded(
                flex: 3,
                child: _CompactTransportBtn(
                  icon: Icons.skip_previous_rounded,
                  tooltip: 'Bài trước',
                  onTap: () {
                    HapticEngine.tileTap();
                    onPrev();
                  },
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 4,
                child: Tooltip(
                  message: isPlaying ? 'Tạm dừng' : 'Phát',
                  child: Material(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(p.radiusControl),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        HapticEngine.medium();
                        onPlayPause();
                      },
                      child: SizedBox(
                        height: 40,
                        child: Center(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 160),
                            transitionBuilder: (child, anim) =>
                                ScaleTransition(scale: anim, child: child),
                            child: Icon(
                              isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              key: ValueKey<bool>(isPlaying),
                              color: p.onAccent,
                              size: 23,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 3,
                child: _CompactTransportBtn(
                  icon: Icons.skip_next_rounded,
                  tooltip: 'Bài tiếp',
                  onTap: () {
                    HapticEngine.tileTap();
                    onNext();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompactTransportBtn extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _CompactTransportBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: p.surfaceRecessed,
        borderRadius: BorderRadius.circular(p.radiusControl - 2),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(
              icon,
              size: 21,
              color: p.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Clean cross-platform Now Playing card with Material Rounded transport controls
/// and adaptive Live Screen Preview toggle.
class MediaControlCard extends StatelessWidget {
  final String activeApp;
  final MediaInfo? mediaInfo;
  final String? screenPreviewBase64;
  final bool isLivePreviewEnabled;
  final ValueChanged<bool> onToggleLivePreview;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onPrev;
  final ValueChanged<int> onSeek;

  const MediaControlCard({
    super.key,
    required this.activeApp,
    this.mediaInfo,
    this.screenPreviewBase64,
    required this.isLivePreviewEnabled,
    required this.onToggleLivePreview,
    required this.onPlayPause,
    required this.onNext,
    required this.onPrev,
    required this.onSeek,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasMediaTitle = mediaInfo != null && mediaInfo!.title.isNotEmpty;
    final trackTitle = hasMediaTitle
        ? mediaInfo!.title
        : (activeApp.isNotEmpty ? activeApp : 'Not Playing');
    final trackArtist = (mediaInfo != null && mediaInfo!.artist.isNotEmpty)
        ? mediaInfo!.artist
        : 'PC Media Control';
    final sourceApp = (mediaInfo != null && mediaInfo!.sourceApp.isNotEmpty)
        ? mediaInfo!.sourceApp
        : activeApp;

    final isYouTube = trackTitle.toLowerCase().contains('youtube') ||
        trackArtist.toLowerCase().contains('youtube') ||
        sourceApp.toLowerCase().contains('chrome') ||
        sourceApp.toLowerCase().contains('edge') ||
        sourceApp.toLowerCase().contains('brave') ||
        sourceApp.toLowerCase().contains('firefox');

    final isSpotify = sourceApp.toLowerCase().contains('spotify') ||
        trackTitle.toLowerCase().contains('spotify');

    final isPlaying = mediaInfo?.playbackStatus.toLowerCase() == 'playing';

    final Color sourceColor =
        isSpotify ? p.success : (isYouTube ? p.danger : p.indigo);

    final IconData sourceIcon = isSpotify
        ? Icons.graphic_eq_rounded
        : (isYouTube ? Icons.smart_display_rounded : Icons.music_note_rounded);

    return AppSurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Row: Source Badge + Track Info + Live Preview Pill Toggle
          Row(
            children: [
              AppIconBadge(
                icon: sourceIcon,
                color: sourceColor,
                size: 46,
                iconSize: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trackTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      trackArtist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Live Screen Preview Pill Toggle
              Tooltip(
                message: isLivePreviewEnabled
                    ? 'Hide Live Screen Preview'
                    : 'Show Live Screen Preview',
                child: Material(
                  color: isLivePreviewEnabled
                      ? p.success.withValues(alpha: p.isDark ? 0.18 : 0.12)
                      : p.surfaceElevated,
                  shape: StadiumBorder(
                    side: BorderSide(
                      color: isLivePreviewEnabled
                          ? p.success.withValues(alpha: 0.45)
                          : p.border,
                      width: 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      HapticEngine.selection();
                      onToggleLivePreview(!isLivePreviewEnabled);
                    },
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isLivePreviewEnabled
                                ? Icons.visibility_rounded
                                : Icons.visibility_outlined,
                            size: 15,
                            color: isLivePreviewEnabled
                                ? p.success
                                : p.textSecondary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            isLivePreviewEnabled ? 'Live' : 'Preview',
                            style: TextStyle(
                              color: isLivePreviewEnabled
                                  ? p.success
                                  : p.textSecondary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

          // Live PC Screen Preview Stream
          if (isLivePreviewEnabled) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: double.infinity,
                height: 184,
                decoration: BoxDecoration(
                  color: screenPreviewBase64 != null &&
                          screenPreviewBase64!.isNotEmpty
                      ? const Color(0xFF0F172A)
                      : p.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.border, width: 1),
                ),
                child: screenPreviewBase64 != null &&
                        screenPreviewBase64!.isNotEmpty
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.memory(
                            base64Decode(screenPreviewBase64!),
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                          ),
                          Positioned(
                            top: 10,
                            right: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xB80F172A),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.16),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircleAvatar(
                                    radius: 3.5,
                                    backgroundColor: p.success,
                                  ),
                                  const SizedBox(width: 5),
                                  const Text(
                                    'LIVE',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: p.accent,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Connecting live screen preview...',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ],

          const SizedBox(height: 16),

          // Transport Bar: Prev, -10s, Play/Pause, +10s, Next
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _TransportButton(
                icon: Icons.skip_previous_rounded,
                tooltip: 'Previous',
                size: 24,
                onTap: () {
                  HapticEngine.light();
                  onPrev();
                },
              ),
              _TransportButton(
                icon: Icons.replay_10_rounded,
                tooltip: 'Rewind 10 seconds',
                size: 23,
                onTap: () {
                  HapticEngine.light();
                  onSeek(-10);
                },
              ),
              // Primary Play/Pause Button (high contrast in both Light & Dark)
              Tooltip(
                message: isPlaying ? 'Pause' : 'Play',
                child: Material(
                  color: p.accent,
                  shape: const CircleBorder(),
                  elevation: p.isDark ? 0 : 2,
                  shadowColor: p.accent.withValues(alpha: 0.35),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      HapticEngine.medium();
                      onPlayPause();
                    },
                    customBorder: const CircleBorder(),
                    child: SizedBox(
                      width: 56,
                      height: 56,
                      child: Center(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          transitionBuilder: (child, anim) =>
                              ScaleTransition(scale: anim, child: child),
                          child: Icon(
                            isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            key: ValueKey<bool>(isPlaying),
                            color: p.onAccent,
                            size: 28,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _TransportButton(
                icon: Icons.forward_10_rounded,
                tooltip: 'Forward 10 seconds',
                size: 23,
                onTap: () {
                  HapticEngine.light();
                  onSeek(10);
                },
              ),
              _TransportButton(
                icon: Icons.skip_next_rounded,
                tooltip: 'Next',
                size: 24,
                onTap: () {
                  HapticEngine.light();
                  onNext();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TransportButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final double size;
  final VoidCallback onTap;

  const _TransportButton({
    required this.icon,
    required this.tooltip,
    required this.size,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: p.surfaceElevated,
        shape: CircleBorder(
          side: BorderSide(color: p.border, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(
              icon,
              color: p.textPrimary,
              size: size,
            ),
          ),
        ),
      ),
    );
  }
}

/// Interactive Media + Audio Output Console matching `.m-console` in `theme-preview.html`,
/// upgraded with left artwork thumbnail, Spotify/YouTube-style dark ambient glow backdrop,
/// and live playback progress bar.
class StreamMediaConsole extends StatefulWidget {
  final String activeApp;
  final MediaInfo? mediaInfo;
  final int volume;
  final bool isMuted;
  final String? audioOutputName;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onPrev;
  final ValueChanged<int> onVolumeChanged;
  final VoidCallback onToggleMute;
  final VoidCallback onSwitchOutput;
  final ValueChanged<double>? onSeekTo;
  final VoidCallback? onSeekBackward;
  final VoidCallback? onSeekForward;
  final VoidCallback? onToggleRepeat;
  final VoidCallback? onToggleShuffle;

  const StreamMediaConsole({
    super.key,
    required this.activeApp,
    this.mediaInfo,
    required this.volume,
    required this.isMuted,
    this.audioOutputName,
    required this.onPlayPause,
    required this.onNext,
    required this.onPrev,
    required this.onVolumeChanged,
    required this.onToggleMute,
    required this.onSwitchOutput,
    this.onSeekTo,
    this.onSeekBackward,
    this.onSeekForward,
    this.onToggleRepeat,
    this.onToggleShuffle,
  });

  @override
  State<StreamMediaConsole> createState() => _StreamMediaConsoleState();
}

class _StreamMediaConsoleState extends State<StreamMediaConsole> {
  String? _cachedThumbB64;
  Uint8List? _cachedThumbBytes;
  bool _isDraggingSeek = false;
  bool _isDraggingVolume = false;
  double _dragSeekSeconds = 0.0;
  double _localPosition = 0.0;
  String _lastTrackKey = '';
  Timer? _seekTicker;

  static String _fmtTime(double seconds) {
    final total = seconds.isFinite && seconds > 0 ? seconds.round() : 0;
    final mins = total ~/ 60;
    final secs = total % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  void _syncPlaybackTicker() {
    final media = widget.mediaInfo;
    final duration =
        (media != null && media.duration > 0) ? media.duration : 0.0;
    final isPlaying = media?.playbackStatus.toLowerCase() == 'playing';
    final trackKey =
        '${media?.title ?? ''}|${media?.artist ?? ''}|${media?.sourceApp ?? ''}';
    final incomingPos =
        (media?.position ?? 0.0).clamp(0.0, duration > 0 ? duration : 0.0);

    if (trackKey != _lastTrackKey) {
      _lastTrackKey = trackKey;
      _localPosition = incomingPos;
    } else if (!_isDraggingSeek) {
      if (!isPlaying || (incomingPos - _localPosition).abs() > 2.2) {
        _localPosition = incomingPos;
      }
    }

    if (isPlaying && duration > 0) {
      _seekTicker ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _isDraggingSeek) return;
        final m = widget.mediaInfo;
        final dur = (m != null && m.duration > 0) ? m.duration : 0.0;
        if (dur <= 0 || m?.playbackStatus.toLowerCase() != 'playing') return;
        setState(() {
          _localPosition = (_localPosition + 1.0).clamp(0.0, dur);
        });
      });
    } else {
      _seekTicker?.cancel();
      _seekTicker = null;
    }
  }

  void _syncThumbBytes() {
    final b64 = widget.mediaInfo?.thumbnailBase64;
    if (b64 == _cachedThumbB64) return;
    _cachedThumbB64 = b64;
    if (b64 == null || b64.isEmpty) {
      _cachedThumbBytes = null;
      return;
    }
    try {
      _cachedThumbBytes = base64Decode(b64);
    } catch (_) {
      _cachedThumbBytes = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _syncThumbBytes();
    _syncPlaybackTicker();
  }

  @override
  void didUpdateWidget(covariant StreamMediaConsole oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncThumbBytes();
    _syncPlaybackTicker();
  }

  @override
  void dispose() {
    _seekTicker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final media = widget.mediaInfo;
    final hasTitle = media != null && media.title.isNotEmpty;
    final isPrivacyWindow =
        !hasTitle && widget.activeApp.toLowerCase() == 'private window';

    final trackTitle = hasTitle
        ? media.title
        : (isPrivacyWindow
            ? 'Privacy Mode'
            : (widget.activeApp.isNotEmpty
                ? widget.activeApp
                : 'Chưa phát nhạc'));

    final sourceApp = (media != null && media.sourceApp.isNotEmpty)
        ? media.sourceApp
        : (widget.activeApp.isNotEmpty ? widget.activeApp : 'PC Media');
    final isPlaying = media?.playbackStatus.toLowerCase() == 'playing';

    final String statusText;
    if (hasTitle) {
      final artistPart =
          media.artist.isNotEmpty && media.artist != 'Playing on PC'
              ? '${media.artist} · '
              : '';
      statusText =
          '$artistPart$sourceApp · ${isPlaying ? 'Playing' : 'Paused'}';
    } else if (isPrivacyWindow) {
      statusText = 'Tắt Privacy Mode trên Desktop để hiện bài hát';
    } else {
      statusText = sourceApp;
    }

    final lowerSource = '$sourceApp $trackTitle'.toLowerCase();
    final isSpotify = lowerSource.contains('spotify');
    final isYouTube = lowerSource.contains('youtube') ||
        lowerSource.contains('chrome') ||
        lowerSource.contains('edge');

    final Color brandTint = isSpotify
        ? const Color(0xFF1DB954)
        : (isYouTube ? const Color(0xFFEF4444) : p.accent);
    final IconData brandIcon = isSpotify
        ? Icons.graphic_eq_rounded
        : (isYouTube ? Icons.smart_display_rounded : Icons.music_note_rounded);

    final bool hasThumb = _cachedThumbBytes != null;
    final Color primaryFg = hasThumb ? const Color(0xFFF8F9FA) : p.textPrimary;
    final Color secondaryFg =
        hasThumb ? const Color(0xFFD0D5DF) : p.textSecondary;
    final double duration =
        (media != null && media.duration > 0) ? media.duration : 0.0;
    final double currentPos = _isDraggingSeek
        ? _dragSeekSeconds.clamp(0.0, duration > 0 ? duration : 1.0)
        : _localPosition.clamp(0.0, duration > 0 ? duration : 1.0);
    final double remainingPos =
        duration > currentPos ? (duration - currentPos) : 0.0;
    final String repeatMode = (media?.repeatMode ?? 'none').toLowerCase();
    final bool isShuffle = media?.isShuffle ?? false;
    final bool repeatActive = repeatMode == 'list' || repeatMode == 'track';

    final bool darkGlass = hasThumb || p.isDark;
    final Color fgPrimary =
        darkGlass ? const Color(0xFFFDFCFB) : p.textPrimary;
    final Color fgSecondary = darkGlass
        ? Colors.white.withValues(alpha: 0.64)
        : p.textSecondary;
    final Color fgTertiary = darkGlass
        ? Colors.white.withValues(alpha: 0.42)
        : p.textMuted;
    final Color trackActive =
        darkGlass ? Colors.white.withValues(alpha: 0.92) : p.textPrimary;
    final Color trackInactive = darkGlass
        ? Colors.white.withValues(alpha: 0.18)
        : p.textPrimary.withValues(alpha: 0.12);
    final Color pillActiveBg = darkGlass
        ? Colors.white.withValues(alpha: 0.18)
        : p.textPrimary.withValues(alpha: 0.10);

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(p.radiusCard + 3),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.28 : 0.06),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Apple Music Diffused Artwork Mesh Backdrop (GPU-cached via RepaintBoundary)
          if (hasThumb) ...[
            Positioned.fill(
              child: RepaintBoundary(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                  child: Transform.scale(
                    scale: 1.35,
                    child: Image.memory(
                      _cachedThumbBytes!,
                      cacheWidth: 48,
                      filterQuality: FilterQuality.medium,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.black.withValues(alpha: 0.34),
                      Colors.black.withValues(alpha: 0.58),
                    ],
                  ),
                ),
              ),
            ),
          ] else ...[
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.topLeft,
                    radius: 0.65,
                    colors: [
                      brandTint.withValues(alpha: p.isDark ? 0.20 : 0.12),
                      p.surface.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ],

          // Subtle 1px inner specular glass rim
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(p.radiusCard + 3),
                  border: Border.all(
                    color: darkGlass
                        ? Colors.white.withValues(alpha: 0.11)
                        : p.border,
                    width: 0.9,
                  ),
                ),
              ),
            ),
          ),

          // Foreground Apple Music Minimalist Content
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 9),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. Floating Artwork Sleeve + Typography + AirPlay/Output Icon
                Row(
                  children: [
                    AnimatedScale(
                      scale: isPlaying ? 1.0 : 0.92,
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      child: hasThumb
                          ? Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        Colors.black.withValues(alpha: 0.32),
                                    blurRadius: 12,
                                    offset: const Offset(0, 5),
                                  ),
                                ],
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Image.memory(
                                _cachedThumbBytes!,
                                width: 44,
                                height: 44,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                              ),
                            )
                          : SizedBox(
                              width: 44,
                              height: 44,
                              child: FittedBox(
                                fit: BoxFit.cover,
                                child: Icon(
                                  brandIcon,
                                  color: brandTint,
                                  size: 44,
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            trackTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: fgPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            statusText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: fgSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              letterSpacing: -0.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tooltip(
                      message: (widget.audioOutputName != null &&
                              widget.audioOutputName!.trim().isNotEmpty)
                          ? widget.audioOutputName!.trim()
                          : 'Đầu ra âm thanh',
                      child: InkWell(
                        onTap: () {
                          HapticEngine.tileTap();
                          widget.onSwitchOutput();
                        },
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: darkGlass
                                ? Colors.white.withValues(alpha: 0.10)
                                : p.surfaceRecessed,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.airplay_rounded,
                            size: 15,
                            color: fgSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 8),

                // 2. Apple Music Thumb-less Fluid Timeline + Tabular Elapsed / -Remaining
                Row(
                  children: [
                    Text(
                      _fmtTime(currentPos),
                      style: AppTheme.monoStyle(
                        color: fgTertiary,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 16,
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: _isDraggingSeek ? 5.5 : 3.2,
                            trackShape: const RoundedRectSliderTrackShape(),
                            thumbShape: RoundSliderThumbShape(
                              enabledThumbRadius: _isDraggingSeek ? 5.5 : 0.0,
                              disabledThumbRadius: 0.0,
                              elevation: 0,
                              pressedElevation: 0,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 9,
                            ),
                            activeTrackColor: trackActive,
                            inactiveTrackColor: trackInactive,
                            thumbColor: fgPrimary,
                            overlayColor: Colors.white.withValues(alpha: 0.10),
                          ),
                          child: Slider(
                            value: duration > 0 ? currentPos : 0.0,
                            min: 0.0,
                            max: duration > 0 ? duration : 1.0,
                            onChangeStart: duration > 0
                                ? (val) => setState(() {
                                      _isDraggingSeek = true;
                                      _dragSeekSeconds = val;
                                    })
                                : null,
                            onChanged: duration > 0
                                ? (val) =>
                                    setState(() => _dragSeekSeconds = val)
                                : null,
                            onChangeEnd: duration > 0
                                ? (val) {
                                    setState(() {
                                      _isDraggingSeek = false;
                                      _localPosition = val;
                                    });
                                    widget.onSeekTo?.call(val);
                                  }
                                : null,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      duration > 0 ? '-${_fmtTime(remainingPos)}' : '--:--',
                      style: AppTheme.monoStyle(
                        color: fgTertiary,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 3),

                // 3. Pure Sculpted Apple Music Transport Row (No heavy circle button)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _AppleMusicModeButton(
                      icon: Icons.shuffle_rounded,
                      tooltip: isShuffle ? 'Tắt trộn bài' : 'Trộn bài',
                      isActive: isShuffle,
                      activeBg: pillActiveBg,
                      activeFg: fgPrimary,
                      inactiveFg: fgTertiary,
                      onTap: () {
                        HapticEngine.tileTap();
                        widget.onToggleShuffle?.call();
                      },
                    ),
                    _AppleMusicTransportGlyph(
                      icon: Icons.fast_rewind_rounded,
                      tooltip: 'Bài trước',
                      size: 27,
                      color: fgPrimary,
                      onTap: () {
                        HapticEngine.tileTap();
                        widget.onPrev();
                      },
                    ),
                    _AppleMusicTransportGlyph(
                      icon: isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      tooltip: isPlaying ? 'Tạm dừng' : 'Phát',
                      size: 36,
                      color: fgPrimary,
                      onTap: () {
                        HapticEngine.tileTap();
                        widget.onPlayPause();
                      },
                    ),
                    _AppleMusicTransportGlyph(
                      icon: Icons.fast_forward_rounded,
                      tooltip: 'Bài kế',
                      size: 27,
                      color: fgPrimary,
                      onTap: () {
                        HapticEngine.tileTap();
                        widget.onNext();
                      },
                    ),
                    _AppleMusicModeButton(
                      icon: repeatMode == 'track'
                          ? Icons.repeat_one_rounded
                          : Icons.repeat_rounded,
                      tooltip: repeatMode == 'track'
                          ? 'Lặp 1 bài'
                          : (repeatMode == 'list'
                              ? 'Lặp danh sách'
                              : 'Bật vòng lặp'),
                      isActive: repeatActive,
                      activeBg: pillActiveBg,
                      activeFg: fgPrimary,
                      inactiveFg: fgTertiary,
                      onTap: () {
                        HapticEngine.tileTap();
                        widget.onToggleRepeat?.call();
                      },
                    ),
                  ],
                ),

                const SizedBox(height: 6),

                // 4. Apple Music Fluid Volume Strip (Quiet Speaker · Pill Bar · Full Speaker)
                Row(
                  children: [
                    Tooltip(
                      message: widget.isMuted ? 'Bật tiếng' : 'Tắt tiếng',
                      child: InkWell(
                        onTap: () {
                          HapticEngine.tileTap();
                          widget.onToggleMute();
                        },
                        borderRadius: BorderRadius.circular(999),
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: Icon(
                            widget.isMuted
                                ? Icons.volume_off_rounded
                                : Icons.volume_down_rounded,
                            size: 16,
                            color: widget.isMuted ? p.danger : fgTertiary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: SizedBox(
                        height: 18,
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: _isDraggingVolume ? 5.5 : 3.2,
                            trackShape: const RoundedRectSliderTrackShape(),
                            thumbShape: RoundSliderThumbShape(
                              enabledThumbRadius: _isDraggingVolume ? 5.5 : 0.0,
                              disabledThumbRadius: 0.0,
                              elevation: 0,
                              pressedElevation: 0,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 9,
                            ),
                            activeTrackColor:
                                widget.isMuted ? fgTertiary : trackActive,
                            inactiveTrackColor: trackInactive,
                            thumbColor: fgPrimary,
                            overlayColor: Colors.white.withValues(alpha: 0.10),
                          ),
                          child: Slider(
                            value: widget.isMuted
                                ? 0.0
                                : widget.volume.clamp(0, 100).toDouble(),
                            min: 0,
                            max: 100,
                            onChangeStart: (_) =>
                                setState(() => _isDraggingVolume = true),
                            onChanged: (val) =>
                                widget.onVolumeChanged(val.round()),
                            onChangeEnd: (_) =>
                                setState(() => _isDraggingVolume = false),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.volume_up_rounded,
                      size: 16,
                      color: fgTertiary,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AppleMusicTransportGlyph extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final double size;
  final Color color;
  final VoidCallback onTap;

  const _AppleMusicTransportGlyph({
    required this.icon,
    required this.tooltip,
    required this.size,
    required this.color,
    required this.onTap,
  });

  @override
  State<_AppleMusicTransportGlyph> createState() =>
      _AppleMusicTransportGlyphState();
}

class _AppleMusicTransportGlyphState extends State<_AppleMusicTransportGlyph> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.86 : 1.0,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: Icon(
              widget.icon,
              size: widget.size,
              color: _pressed
                  ? widget.color.withValues(alpha: 0.72)
                  : widget.color,
            ),
          ),
        ),
      ),
    );
  }
}

class _AppleMusicModeButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool isActive;
  final Color activeBg;
  final Color activeFg;
  final Color inactiveFg;
  final VoidCallback onTap;

  const _AppleMusicModeButton({
    required this.icon,
    required this.tooltip,
    required this.isActive,
    required this.activeBg,
    required this.activeFg,
    required this.inactiveFg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          width: 30,
          height: 28,
          decoration: BoxDecoration(
            color: isActive ? activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: 17,
            color: isActive ? activeFg : inactiveFg,
          ),
        ),
      ),
    );
  }
}

class _SquareConsoleButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool isPrimary;
  final bool onDarkScrim;
  final double size;
  final double iconSize;
  final Color? iconColor;

  const _SquareConsoleButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.isPrimary = false,
    this.onDarkScrim = false,
    this.size = 34,
    this.iconSize = 18,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final Color bg = isPrimary
        ? p.accent
        : (onDarkScrim
            ? Colors.white.withValues(alpha: 0.14)
            : p.surfaceElevated);
    final Color borderCol =
        onDarkScrim ? Colors.white.withValues(alpha: 0.18) : p.border;
    final Color fg = iconColor ??
        (isPrimary ? p.onAccent : (onDarkScrim ? Colors.white : p.textPrimary));

    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(p.radiusControl),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(p.radiusControl),
              border: isPrimary ? null : Border.all(color: borderCol, width: 1),
            ),
            child: Icon(
              icon,
              size: iconSize,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

class _SeekStepButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  const _SeekStepButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(icon, size: 17, color: color),
        ),
      ),
    );
  }
}
