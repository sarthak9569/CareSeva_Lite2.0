import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';

/// Highlighted in-app banner shown when the patient immediately before
/// the user's turn is actively consulting.
class NextInLineBanner extends StatelessWidget {
  const NextInLineBanner({
    required this.currentQueueNumber,
    required this.myQueueNumber,
    super.key,
  });

  final int currentQueueNumber;
  final int myQueueNumber;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CareSevaColors.warningSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: CareSevaColors.warning.withAlpha(90),
          width: 1.2,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.notifications_active_rounded,
            color: CareSevaColors.warning,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Get ready — You’re next!',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: CareSevaColors.warning,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Token ${CareSevaFormatters.tokenNumber(currentQueueNumber)} is currently consulting. '
                  'Your token (${CareSevaFormatters.tokenNumber(myQueueNumber)}) is up next.',
                  style: const TextStyle(
                    fontSize: 12.8,
                    fontWeight: FontWeight.w600,
                    color: CareSevaColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
