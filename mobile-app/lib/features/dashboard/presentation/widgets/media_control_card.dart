import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../../core/network/protocol_envelope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Comprehensive Media Controller with Live Track Info, Video Screen Preview, and YouTube/Spotify controls.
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
    final hasMediaTitle = mediaInfo != null && mediaInfo!.title.isNotEmpty;
    final trackTitle = hasMediaTitle
        ? mediaInfo!.title
        : (activeApp.isNotEmpty ? activeApp : 'No Media Active');
    final trackArtist = (mediaInfo != null && mediaInfo!.artist.isNotEmpty)
        ? mediaInfo!.artist
        : 'Local PC Media';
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

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.zinc900,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isSpotify
              ? AppColors.neonEmerald.withOpacity(0.4)
              : (isYouTube
                  ? AppColors.neonCrimson.withOpacity(0.4)
                  : AppColors.zinc800),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.35),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Live Track & Video Info Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: isSpotify
                            ? AppColors.neonEmerald.withOpacity(0.15)
                            : (isYouTube
                                ? AppColors.neonCrimson.withOpacity(0.15)
                                : AppColors.neonBlue.withOpacity(0.15)),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        isSpotify
                            ? Icons.music_note_rounded
                            : (isYouTube
                                ? Icons.smart_display_rounded
                                : Icons.play_circle_fill_rounded),
                        color: isSpotify
                            ? AppColors.neonEmerald
                            : (isYouTube
                                ? AppColors.neonCrimson
                                : AppColors.neonBlue),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            trackTitle,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            trackArtist,
                            style: TextStyle(
                              color: isSpotify
                                  ? AppColors.neonEmerald
                                  : (isYouTube
                                      ? AppColors.neonCrimson
                                      : AppColors.zinc400),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Live Video Preview Toggle Button
              IconButton(
                onPressed: () => onToggleLivePreview(!isLivePreviewEnabled),
                tooltip: isLivePreviewEnabled
                    ? 'Hide Live Video Preview'
                    : 'Show Live Video Preview',
                icon: Icon(
                  isLivePreviewEnabled
                      ? Icons.videocam_rounded
                      : Icons.videocam_outlined,
                  color: isLivePreviewEnabled
                      ? AppColors.neonEmerald
                      : AppColors.zinc500,
                  size: 22,
                ),
                style: IconButton.styleFrom(
                  backgroundColor: isLivePreviewEnabled
                      ? AppColors.neonEmerald.withOpacity(0.15)
                      : AppColors.zinc950,
                  side: BorderSide(
                    color: isLivePreviewEnabled
                        ? AppColors.neonEmerald.withOpacity(0.4)
                        : AppColors.zinc800,
                  ),
                ),
              ),
            ],
          ),

          // 2. Embedded Video / Screen Live Preview Window
          if (isLivePreviewEnabled) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: double.infinity,
                height: 185,
                color: Colors.black,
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
                            top: 8,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.7),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                    color:
                                        AppColors.neonEmerald.withOpacity(0.6)),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircleAvatar(
                                      radius: 3,
                                      backgroundColor: AppColors.neonEmerald),
                                  SizedBox(width: 5),
                                  Text(
                                    'LIVE PC PREVIEW',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: AppColors.neonEmerald),
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Streaming PC Video Preview...',
                              style: TextStyle(
                                  color: AppColors.zinc500, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ],

          const SizedBox(height: 18),

          // 3. Main Playback Control Bar: [⏮️ Prev] [⏪ -5s] [⏯️ Play/Pause] [⏩ +5s] [⏭️ Next]
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // 1. Previous Track / Video
              _MediaButton(
                icon: Icons.skip_previous_rounded,
                tooltip: 'Previous Track / Video (Shift+P)',
                size: 24,
                onTap: onPrev,
              ),

              // 2. Skip Backward 5s
              _MediaButton(
                icon: Icons.replay_5_rounded,
                tooltip: 'Rewind 5 Seconds (Left Arrow / J)',
                color: AppColors.neonBlue,
                size: 26,
                onTap: () {
                  HapticEngine.light();
                  onSeek(-5);
                },
              ),

              // 3. Play / Pause (Glowing Dynamic Neon Button)
              GestureDetector(
                onTap: () {
                  HapticEngine.medium();
                  onPlayPause();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isSpotify
                          ? [AppColors.neonEmerald, const Color(0xFF059669)]
                          : (isYouTube
                              ? [AppColors.neonCrimson, const Color(0xFFDC2626)]
                              : [AppColors.neonBlue, const Color(0xFF2563EB)]),
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (isSpotify
                                ? AppColors.neonEmerald
                                : (isYouTube
                                    ? AppColors.neonCrimson
                                    : AppColors.neonBlue))
                            .withOpacity(0.4),
                        blurRadius: 14,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      transitionBuilder: (child, anim) =>
                          ScaleTransition(scale: anim, child: child),
                      child: Icon(
                        (mediaInfo?.playbackStatus.toLowerCase() == 'playing')
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        key: ValueKey<bool>(
                            mediaInfo?.playbackStatus.toLowerCase() == 'playing'),
                        color: Colors.white,
                        size: 34,
                      ),
                    ),
                  ),
                ),
              ),

              // 4. Skip Forward 5s
              _MediaButton(
                icon: Icons.forward_5_rounded,
                tooltip: 'Forward 5 Seconds (Right Arrow / L)',
                color: AppColors.neonBlue,
                size: 26,
                onTap: () {
                  HapticEngine.light();
                  onSeek(5);
                },
              ),

              // 5. Next Track / Video
              _MediaButton(
                icon: Icons.skip_next_rounded,
                tooltip: 'Next Track / Video (Shift+N)',
                size: 24,
                onTap: onNext,
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

class _MediaButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color color;
  final double size;
  final VoidCallback onTap;

  const _MediaButton({
    required this.icon,
    required this.tooltip,
    this.color = AppColors.textPrimary,
    this.size = 22,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      icon: Icon(icon, color: color, size: size),
      padding: const EdgeInsets.all(8),
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      style: IconButton.styleFrom(
        backgroundColor: AppColors.zinc950,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.zinc800),
        ),
      ),
    );
  }
}

class _SeekChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _SeekChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticEngine.selection();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.zinc950,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.zinc800),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: AppColors.zinc400,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
