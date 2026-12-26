import 'package:flutter/material.dart';

import '../models/app_enums.dart';
import '../theme/careseva_colors.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    required this.label,
    required this.foreground,
    required this.background,
    this.icon,
    this.showDot = false,
    super.key,
  });

  final String label;
  final Color foreground;
  final Color background;
  final IconData? icon;
  final bool showDot;

  factory StatusBadge.clinicState({
    required bool isOpen,
    required bool isPaused,
    bool compact = false,
  }) {
    if (!isOpen) {
      return StatusBadge(
        label: compact ? 'CLOSED' : 'CLINIC CLOSED',
        foreground: CareSevaColors.error,
        background: CareSevaColors.errorSoft,
        showDot: true,
      );
    }
    if (isPaused) {
      return StatusBadge(
        label: compact ? 'PAUSED' : 'QUEUE PAUSED',
        foreground: CareSevaColors.warning,
        background: CareSevaColors.warningSoft,
        showDot: true,
      );
    }
    return StatusBadge(
      label: compact ? 'OPEN' : 'CLINIC OPEN',
      foreground: CareSevaColors.success,
      background: CareSevaColors.successSoft,
      showDot: true,
    );
  }

  factory StatusBadge.appointment(AppointmentStatus status) {
    return switch (status) {
      AppointmentStatus.consulting => const StatusBadge(
          label: 'Consulting',
          foreground: CareSevaColors.primary,
          background: CareSevaColors.primarySoft,
          showDot: true,
        ),
      AppointmentStatus.waiting => const StatusBadge(
          label: 'Waiting',
          foreground: CareSevaColors.info,
          background: CareSevaColors.infoSoft,
        ),
      AppointmentStatus.completed => const StatusBadge(
          label: 'Completed',
          foreground: CareSevaColors.success,
          background: CareSevaColors.successSoft,
        ),
      AppointmentStatus.skipped => const StatusBadge(
          label: 'Skipped',
          foreground: CareSevaColors.warning,
          background: CareSevaColors.warningSoft,
        ),
      AppointmentStatus.cancelled => const StatusBadge(
          label: 'Cancelled',
          foreground: CareSevaColors.error,
          background: CareSevaColors.errorSoft,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: foreground,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(icon, size: 13, color: foreground),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: foreground,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

/// Visual label distinguishing Online Bookings from Walk-in Registrations.
class BookingSourceBadge extends StatelessWidget {
  const BookingSourceBadge({
    required this.source,
    this.compact = false,
    super.key,
  });

  final BookingSource source;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isWalkIn = source == BookingSource.walkIn;
    final fg = isWalkIn ? CareSevaColors.secondary : CareSevaColors.primary;
    final bg =
        isWalkIn ? CareSevaColors.secondarySoft : CareSevaColors.primarySoft;
    final label = compact
        ? (isWalkIn ? 'Walk-in' : 'Online')
        : source.label;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isWalkIn
                ? Icons.directions_walk_rounded
                : Icons.smartphone_rounded,
            size: 12,
            color: fg,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
