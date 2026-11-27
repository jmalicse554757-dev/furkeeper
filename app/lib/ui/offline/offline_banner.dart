import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/repositories/sync/connection_status.dart';
import 'package:furkeeper/data/repositories/sync/pending_writes.dart';

/// M11 (BR-38): a strip above every screen when the phone is offline, while
/// changes wait to sync, or when the server refused one. It pushes the
/// screen down (never covers it) and takes no space when all is well.
class OfflineFrame extends StatelessWidget {
  const OfflineFrame({super.key, required this.child});

  final Widget child;

  static const String closeLabel = 'Close sync error';

  static const String offlineText =
      'No internet connection · changes are saved on this phone';

  static String waitingText(int n) =>
      'Waiting to sync ($n ${n == 1 ? 'change' : 'changes'})';

  @override
  Widget build(BuildContext context) {
    final bool online = context.watch<ConnectionStatus>().online;
    final PendingWrites pending = context.watch<PendingWrites>();
    final int waiting = pending.waitingCount;
    final List<PendingWrite> failed = pending.failed;
    if (online && waiting == 0 && failed.isEmpty) return child;
    return Column(
      children: [
        Material(
          color: failed.isNotEmpty ? AppColors.lightCoral : AppColors.cardGray,
          child: SafeArea(
            bottom: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!online || waiting > 0)
                  _Line(
                    icon: online
                        ? Icons.cloud_upload_outlined
                        : Icons.wifi_off_rounded,
                    text: [
                      if (!online) offlineText,
                      if (waiting > 0) waitingText(waiting),
                    ].join('\n'),
                  ),
                for (final PendingWrite f in failed)
                  _Line(
                    icon: Icons.error_outline_rounded,
                    color: AppColors.red,
                    text: "Couldn't sync: ${f.label}. ${f.reason}",
                    onClose: () => pending.dismiss(f.id),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: child,
          ),
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.text,
    this.color = AppColors.ink,
    this.onClose,
  });

  final IconData icon;
  final String text;
  final Color color;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 8, onClose == null ? 16 : 0, 8),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: AppTextStyles.bodySmall.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            // No tooltip: this strip sits above the Navigator (no Overlay).
            if (onClose != null)
              Semantics(
                button: true,
                label: OfflineFrame.closeLabel,
                excludeSemantics: true,
                child: IconButton(
                  onPressed: onClose,
                  icon: Icon(Icons.close_rounded, size: 20, color: color),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
