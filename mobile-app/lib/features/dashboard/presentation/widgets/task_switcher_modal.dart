import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../controllers/dashboard_controller.dart';

/// Modal dialog allowing the user to view all running desktop windows and bring one to the front.
class TaskSwitcherModal extends StatefulWidget {
  final DashboardController controller;

  const TaskSwitcherModal({super.key, required this.controller});

  static Future<void> show(BuildContext context, DashboardController controller) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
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
    if (lower.contains('chrome') || lower.contains('msedge') || lower.contains('firefox') || lower.contains('brave')) {
      return Icons.public_rounded;
    }
    if (lower.contains('code') || lower.contains('devenv') || lower.contains('idea') || lower.contains('studio')) {
      return Icons.terminal_rounded;
    }
    if (lower.contains('spotify') || lower.contains('vlc') || lower.contains('music')) {
      return Icons.music_note_rounded;
    }
    if (lower.contains('discord') || lower.contains('slack') || lower.contains('telegram') || lower.contains('teams')) {
      return Icons.chat_bubble_rounded;
    }
    if (lower.contains('steam') || lower.contains('game')) {
      return Icons.sports_esports_rounded;
    }
    if (lower.contains('explorer')) {
      return Icons.folder_open_rounded;
    }
    if (lower.contains('taskmgr')) {
      return Icons.speed_rounded;
    }
    return Icons.desktop_windows_rounded;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      decoration: const BoxDecoration(
        color: AppColors.zinc900,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: AppColors.zinc800, width: 1.5),
          left: BorderSide(color: AppColors.zinc800, width: 1.5),
          right: BorderSide(color: AppColors.zinc800, width: 1.5),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.zinc700,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.layers_rounded, color: AppColors.neonPurple, size: 22),
                    SizedBox(width: 10),
                    Text(
                      'Task Switcher',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded, color: AppColors.zinc400, size: 20),
                  onPressed: _loadWindows,
                  tooltip: 'Refresh window list',
                ),
              ],
            ),
          ),

          const Divider(color: AppColors.zinc800, height: 1),

          // Body
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(AppColors.neonPurple),
                    ),
                  )
                : _windows.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.window_rounded, color: AppColors.zinc600, size: 48),
                            const SizedBox(height: 12),
                            const Text(
                              'No visible application windows found',
                              style: TextStyle(color: AppColors.zinc400, fontSize: 14),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _loadWindows,
                              icon: const Icon(Icons.refresh_rounded, size: 16),
                              label: const Text('Retry Scan'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.neonPurple,
                                side: const BorderSide(color: AppColors.neonPurple),
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        itemCount: _windows.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = _windows[index];
                          final id = (item['id'] as num?)?.toInt() ?? 0;
                          final title = item['title'] as String? ?? 'Untitled';
                          final process = item['process'] as String? ?? '';
                          final icon = _getProcessIcon(process);

                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () async {
                              HapticEngine.selection();
                              await widget.controller.focusWindow(id);
                              if (context.mounted) {
                                Navigator.of(context).pop();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Switched to: $title'),
                                    backgroundColor: AppColors.neonPurple,
                                    duration: const Duration(seconds: 1),
                                  ),
                                );
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: AppColors.zinc900,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppColors.zinc800),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: AppColors.neonPurple.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(icon, color: AppColors.neonPurple, size: 20),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          style: const TextStyle(
                                            color: AppColors.textPrimary,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          process,
                                          style: const TextStyle(
                                            color: AppColors.zinc500,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.arrow_forward_ios_rounded,
                                    color: AppColors.zinc600,
                                    size: 14,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
