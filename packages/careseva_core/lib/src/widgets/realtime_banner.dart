import 'package:flutter/material.dart';

import '../models/app_enums.dart';
import '../theme/careseva_colors.dart';

/// Compact live dot shown in app bars.
class LiveStatusDot extends StatelessWidget {
  const LiveStatusDot({required this.state, super.key});

  final LiveSyncState state;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (state) {
      LiveSyncState.live => (CareSevaColors.success, 'Live'),
      LiveSyncState.connecting => (CareSevaColors.info, 'Syncing'),
      LiveSyncState.reconnecting => (CareSevaColors.warning, 'Reconnecting'),
      LiveSyncState.offline => (CareSevaColors.error, 'Offline'),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Warning banner displayed whenever Realtime connectivity drops or is stale.
class RealtimeConnectionBanner extends StatelessWidget {
  const RealtimeConnectionBanner({
    required this.state,
    this.onRetry,
    super.key,
  });

  final LiveSyncState state;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (state == LiveSyncState.live || state == LiveSyncState.connecting) {
      return const SizedBox.shrink();
    }

    final isOffline = state == LiveSyncState.offline;
    final bg =
        isOffline ? CareSevaColors.errorSoft : CareSevaColors.warningSoft;
    final fg = isOffline ? CareSevaColors.error : CareSevaColors.warning;
    final message = isOffline
        ? 'Live updates paused. Data may be stale.'
        : 'Reconnecting to live queue updates…';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fg.withAlpha(60)),
      ),
      child: Row(
        children: [
          Icon(
            isOffline ? Icons.wifi_off_rounded : Icons.sync_rounded,
            color: fg,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: fg,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: fg,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'Retry',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }
}

/// Subtle row showing when queue data was last synced from the server.
class LastSyncedIndicator extends StatelessWidget {
  const LastSyncedIndicator({
    required this.lastSyncedAt,
    this.isStale = false,
    super.key,
  });

  final DateTime? lastSyncedAt;
  final bool isStale;

  @override
  Widget build(BuildContext context) {
    if (lastSyncedAt == null) return const SizedBox.shrink();
    final hh = lastSyncedAt!.toLocal().hour.toString().padLeft(2, '0');
    final mm = lastSyncedAt!.toLocal().minute.toString().padLeft(2, '0');
    final ss = lastSyncedAt!.toLocal().second.toString().padLeft(2, '0');
    final label = isStale
        ? 'Last synced $hh:$mm:$ss (may be stale)'
        : 'Synced at $hh:$mm:$ss';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isStale ? Icons.history_toggle_off_rounded : Icons.check_circle_outline_rounded,
          size: 13,
          color: isStale ? CareSevaColors.warning : CareSevaColors.textTertiary,
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: isStale ? CareSevaColors.warning : CareSevaColors.textTertiary,
          ),
        ),
      ],
    );
  }
}
