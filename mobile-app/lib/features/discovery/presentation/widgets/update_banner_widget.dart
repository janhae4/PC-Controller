import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/update_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';

/// Adaptive floating update pill with clean changelog modal bottom sheet.
class UpdateBannerWidget extends ConsumerStatefulWidget {
  final MobileUpdateInfo updateInfo;

  const UpdateBannerWidget({
    super.key,
    required this.updateInfo,
  });

  @override
  ConsumerState<UpdateBannerWidget> createState() => _UpdateBannerWidgetState();
}

class _UpdateBannerWidgetState extends ConsumerState<UpdateBannerWidget> {
  bool _isDownloading = false;
  double _progress = 0.0;

  void _showChangelogModal(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.palette;
        return AppSheetContainer(
          padding: EdgeInsets.fromLTRB(
            22,
            10,
            22,
            MediaQuery.of(ctx).padding.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AppIconBadge(
                    icon: Icons.auto_awesome_rounded,
                    color: p.accent,
                    size: 38,
                    iconSize: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "What's New",
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.35,
                          ),
                        ),
                        Text(
                          'Version ${widget.updateInfo.latestVersion}',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: SingleChildScrollView(
                  child: Text(
                    widget.updateInfo.releaseNotes.isNotEmpty
                        ? widget.updateInfo.releaseNotes
                        : 'Performance improvements and stability fixes.',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Continue'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _handleDownloadAndInstall() async {
    if (_isDownloading) return;

    setState(() {
      _isDownloading = true;
      _progress = 0.0;
    });
    HapticEngine.selection();

    final success = await MobileUpdateService.downloadAndInstallApk(
      widget.updateInfo.downloadUrl,
      onProgress: (p) {
        if (mounted) {
          setState(() {
            _progress = p;
          });
        }
      },
    );

    if (!mounted) return;

    setState(() {
      _isDownloading = false;
    });

    if (success) {
      _showChangelogModal(context);
    } else {
      final p = context.palette;
      showAppToast(
        context,
        'Update failed or cancelled',
        accentColor: p.danger,
        icon: Icons.error_outline_rounded,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.updateInfo.hasUpdate) {
      return const SizedBox.shrink();
    }

    final p = context.palette;
    final info = widget.updateInfo;

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: _isDownloading ? p.accent : p.border,
          width: 1,
        ),
        boxShadow: !p.isDark
            ? [
                BoxShadow(
                  color: p.shadow,
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _isDownloading ? null : _handleDownloadAndInstall,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: _isDownloading
                      ? CircularProgressIndicator(
                          value: _progress > 0 ? _progress : null,
                          strokeWidth: 2,
                          color: p.accent,
                          backgroundColor: p.border,
                        )
                      : Icon(
                          Icons.system_update_rounded,
                          color: p.accent,
                          size: 17,
                        ),
                ),
                const SizedBox(width: 7),
                Text(
                  _isDownloading
                      ? '${(_progress * 100).toInt()}%'
                      : 'Update v${info.latestVersion}',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
                if (info.isLocalPcDownload && !_isDownloading) ...[
                  const SizedBox(width: 6),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: p.success,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
