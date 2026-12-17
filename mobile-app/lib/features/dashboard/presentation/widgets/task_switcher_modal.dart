import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/forui_theme.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/dashboard_controller.dart';

/// Adaptive cross-platform bottom sheet for switching active desktop windows.
class TaskSwitcherModal extends StatefulWidget {
  final DashboardController controller;

  const TaskSwitcherModal({super.key, required this.controller});

  static Future<void> show(
    BuildContext context,
    DashboardController controller,
  ) {
    final p = context.palette;
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: p.isDark ? 0.65 : 0.42),
      isScrollControlled: true,
      builder: (ctx) => TaskSwitcherModal(controller: controller),
    );
  }

  @override
  State<TaskSwitcherModal> createState() => _TaskSwitcherModalState();
}

class _TaskSwitcherModalState extends State<TaskSwitcherModal> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _windows = [];

  @override
  void initState() {
    super.initState();
    _loadWindows();
  }

  Future<void> _loadWindows() async {
    setState(() => _isLoading = true);
    final list = await widget.controller.fetchWindowList();
    if (mounted) {
      setState(() {
        _windows = list;
        _isLoading = false;
      });
    }
  }

  IconData _getProcessIcon(String process) {
    final lower = process.toLowerCase();
    if (lower.contains('chrome') ||
        lower.contains('msedge') ||
        lower.contains('firefox') ||
        lower.contains('brave')) {
      return Icons.public_rounded;
    }
    if (lower.contains('code') ||
        lower.contains('devenv') ||
        lower.contains('idea') ||
        lower.contains('studio')) {
      return Icons.code_rounded;
    }
    if (lower.contains('spotify') ||
        lower.contains('vlc') ||
        lower.contains('music')) {
      return Icons.music_note_rounded;
    }
    if (lower.contains('discord') ||
        lower.contains('slack') ||
        lower.contains('telegram') ||
        lower.contains('teams')) {
      return Icons.forum_rounded;
    }
    if (lower.contains('steam') || lower.contains('game')) {
      return Icons.sports_esports_rounded;
    }
    if (lower.contains('explorer')) {
      return Icons.folder_rounded;
    }
    if (lower.contains('taskmgr')) {
      return Icons.speed_rounded;
    }
    return Icons.desktop_windows_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return AppSheetContainer(
      maxHeightFraction: 0.76,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 14, 12),
            child: Row(
              children: [
                AppIconBadge(
                  icon: Icons.layers_rounded,
                  color: p.indigo,
                  size: 36,
                  iconSize: 19,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'App Switcher',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.35,
                        ),
                      ),
                      Text(
                        'Tap a window to bring it to front',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                AppIconButton(
                  icon: Icons.refresh_rounded,
                  tooltip: 'Refresh Windows',
                  fillColor: p.surfaceElevated,
                  iconColor: p.textPrimary,
                  iconSize: 19,
                  onTap: () {
                    HapticEngine.light();
                    _loadWindows();
                  },
                ),
                const SizedBox(width: 6),
                AppIconButton(
                  icon: Icons.close_rounded,
                  tooltip: 'Close',
                  fillColor: p.surfaceElevated,
                  iconColor: p.textSecondary,
                  iconSize: 18,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),

          Divider(height: 1, thickness: 1, color: p.border),

          // Body
          Expanded(
            child: _isLoading
                ? Center(
                    child: SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: p.indigo,
                      ),
                    ),
                  )
                : _windows.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.desktop_windows_rounded,
                                color: p.textMuted,
                                size: 42,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No visible windows found',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 14.5,
                                ),
                              ),
                              const SizedBox(height: 16),
                              OutlinedButton.icon(
                                onPressed: _loadWindows,
                                icon: const Icon(Icons.refresh_rounded, size: 18),
                                label: const Text('Refresh'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          14,
                          16,
                          bottomPadding + 20,
                        ),
                        children: [
                          AppSurfaceCard(
                            color: p.surfaceElevated,
                            radius: 16,
                            child: Column(
                              children: [
                                for (int i = 0; i < _windows.length; i++) ...[
                                  _buildWindowRow(context, _windows[i]),
                                  if (i < _windows.length - 1)
                                    Divider(
                                      height: 1,
                                      thickness: 1,
                                      indent: 62,
                                      color: p.border,
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildWindowRow(BuildContext context, Map<String, dynamic> item) {
    final p = context.palette;
    final id = (item['id'] as num?)?.toInt() ?? 0;
    final title = item['title'] as String? ?? 'Untitled';
    final process = item['process'] as String? ?? '';
    final icon = _getProcessIcon(process);

    return InkWell(
      onTap: () async {
        HapticEngine.selection();
        await widget.controller.focusWindow(id);
        if (context.mounted) {
          Navigator.of(context).pop();
          showAppToast(
            context,
            'Switched to $title',
            accentColor: p.indigo,
            icon: Icons.desktop_windows_rounded,
            duration: const Duration(milliseconds: 1400),
          );
        }
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              AppIconBadge(
                icon: icon,
                color: p.indigo,
                size: 36,
                iconSize: 18,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.15,
                      ),
                    ),
                    if (process.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        process,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: p.textMuted,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
