import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../../core/network/protocol_envelope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';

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
