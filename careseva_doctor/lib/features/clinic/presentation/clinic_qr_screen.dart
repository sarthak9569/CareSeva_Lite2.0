import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/providers/doctor_providers.dart';

class ClinicQrScreen extends ConsumerWidget {
  const ClinicQrScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clinic = ref.watch(activeClinicProvider);
    if (clinic == null) {
      return const Scaffold(
        body: EmptyStateView(
          icon: Icons.qr_code_2_rounded,
          title: 'No Clinic Selected',
          message: 'Create your clinic to generate a QR code.',
        ),
      );
    }

    final shareMessage =
        'Connect to ${clinic.clinicName} (${clinic.doctorDisplayName}) on CareSeva Patient.\n'
        'Clinic ID: ${clinic.clinicCode}\n'
        'Open Sanctuary: ${clinic.shareUrl}';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Clinic QR & Share'),
        actions: [
          TextButton(
            onPressed: () => context.go('/dashboard'),
            child: const Text('Done'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: CareSevaTheme.elevatedCard(radius: 24),
                child: Column(
                  children: [
                    const CareSevaBrandMark(size: 46),
                    const SizedBox(height: 12),
                    Text(
                      clinic.clinicName,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${clinic.doctorDisplayName} • ${clinic.specialization}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 22),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: CareSevaColors.secondary.withAlpha(80),
                          width: 2,
                        ),
                      ),
                      child: QrImageView(
                        data: clinic.shareUrl.isNotEmpty
                            ? clinic.shareUrl
                            : ClinicCodeParser.deepLinkUri(clinic.clinicCode),
                        version: QrVersions.auto,
                        size: 210,
                        eyeStyle: const QrEyeStyle(
                          eyeShape: QrEyeShape.square,
                          color: CareSevaColors.primary,
                        ),
                        dataModuleStyle: const QrDataModuleStyle(
                          dataModuleShape: QrDataModuleShape.square,
                          color: CareSevaColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'UNIQUE CLINIC ID',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: CareSevaColors.textTertiary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SelectableText(
                      clinic.clinicCode,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2,
                        color: CareSevaColors.primary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 10),
                    SelectableText(
                      clinic.shareUrl,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: CareSevaColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              PrimaryActionButton(
                label: 'Share Clinic Link & ID',
                icon: Icons.share_rounded,
                onPressed: () => Share.share(shareMessage),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: clinic.clinicCode),
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Clinic ID copied!')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Copy ID'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: clinic.shareUrl));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Share link copied!')),
                        );
                      },
                      icon: const Icon(Icons.link_rounded, size: 18),
                      label: const Text('Copy Link'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                'Display this QR code at your reception desk so patients can join your Clinical Sanctuary and track their turn from anywhere.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
