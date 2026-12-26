import 'package:flutter/material.dart';

import '../theme/careseva_colors.dart';
import '../theme/careseva_theme.dart';

class MetricCard extends StatelessWidget {
  const MetricCard({
    required this.label,
    required this.value,
    this.valueColor = CareSevaColors.textPrimary,
    this.icon,
    this.tintColor,
    super.key,
  });

  final String label;
  final String value;
  final Color valueColor;
  final IconData? icon;
  final Color? tintColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: CareSevaTheme.elevatedCard(radius: CareSevaTheme.radiusMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: (tintColor ?? valueColor).withAlpha(22),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 15, color: tintColor ?? valueColor),
            ),
            const SizedBox(height: 8),
          ],
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: valueColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: CareSevaColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class CareSevaBrandMark extends StatelessWidget {
  const CareSevaBrandMark({
    this.size = 44,
    this.invert = false,
    super.key,
  });

  final double size;
  final bool invert;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: invert
            ? null
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [CareSevaColors.primary, CareSevaColors.secondary],
              ),
        color: invert ? Colors.white.withAlpha(38) : null,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Icon(
        Icons.local_hospital_rounded,
        color: Colors.white,
        size: size * 0.56,
      ),
    );
  }
}
