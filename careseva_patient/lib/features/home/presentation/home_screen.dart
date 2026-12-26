import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/patient_providers.dart';

class PatientHomeScreen extends ConsumerWidget {
  const PatientHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(patientProfileProvider).valueOrNull;
    final joinedAsync = ref.watch(joinedClinicsProvider);
    final appointmentsAsync = ref.watch(patientAppointmentsProvider);

    final activeAppointments = appointmentsAsync.valueOrNull
            ?.where((a) => a.status.isActive)
            .toList() ??
        [];

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(joinedClinicsProvider);
            ref.invalidate(patientAppointmentsProvider);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hello, ${profile?.fullName.split(' ').first ?? 'there'}',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'No more standing in clinic lines.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  const CareSevaBrandMark(size: 42),
                ],
              ),
              const SizedBox(height: 22),
              // Primary Connect Option 1: Scan Clinic QR Code
              _ConnectActionCard(
                icon: Icons.qr_code_scanner_rounded,
                title: 'Scan Clinic QR Code',
                subtitle: 'Point your camera at the clinic’s CareSeva QR',
                isPrimary: true,
                onTap: () => context.push('/join/qr'),
              ),
              const SizedBox(height: 12),
              // Primary Connect Option 2: Enter Clinic ID
              _ConnectActionCard(
                icon: Icons.pin_outlined,
                title: 'Enter Clinic ID',
                subtitle: 'Type the unique code (e.g. CS-7K4M92)',
                isPrimary: false,
                onTap: () => context.push('/join/id'),
              ),
              if (activeAppointments.isNotEmpty) ...[
                const SizedBox(height: 26),
                Text(
                  'Your Active Turn',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                for (final appt in activeAppointments.take(2))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ActiveTurnCard(
                      appointment: appt,
                      onTap: () =>
                          context.push('/sanctuary/${appt.clinicId}/track'),
                    ),
                  ),
              ],
              const SizedBox(height: 24),
              Row(
                children: [
                  Text(
                    'Recent Sanctuaries',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              joinedAsync.when(
                loading: () => const Column(
                  children: [
                    SkeletonBox(height: 76, radius: 14),
                    SizedBox(height: 10),
                    SkeletonBox(height: 76, radius: 14),
                  ],
                ),
                error: (e, _) => ErrorStateView(
                  message: CareSevaErrorMapper.friendlyMessage(e),
                  onRetry: () => ref.invalidate(joinedClinicsProvider),
                ),
                data: (clinics) {
                  if (clinics.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(20),
                      decoration: CareSevaTheme.elevatedCard(),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.local_hospital_outlined,
                            size: 32,
                            color: CareSevaColors.textTertiary,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No clinics connected yet',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Scan your doctor’s QR code or enter their Clinic ID to enter their Clinical Sanctuary.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    );
                  }
                  return Column(
                    children: clinics.map((clinic) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => context.push('/sanctuary/${clinic.id}'),
                          child: Container(
                            padding: const EdgeInsets.all(15),
                            decoration: CareSevaTheme.elevatedCard(radius: 16),
                            child: Row(
                              children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    color: CareSevaColors.primarySoft,
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                  child: const Icon(
                                    Icons.medical_services_outlined,
                                    color: CareSevaColors.primary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        clinic.clinicName,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      Text(
                                        '${clinic.doctorDisplayName} • ${clinic.waitingCount} waiting',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium,
                                      ),
                                    ],
                                  ),
                                ),
                                StatusBadge.clinicState(
                                  isOpen: clinic.isOpen,
                                  isPaused: clinic.isQueuePaused,
                                  compact: true,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConnectActionCard extends StatelessWidget {
  const _ConnectActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isPrimary,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool isPrimary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: isPrimary
            ? BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [CareSevaColors.primary, CareSevaColors.secondary],
                ),
                borderRadius: BorderRadius.circular(18),
              )
            : CareSevaTheme.elevatedCard(radius: 18),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: isPrimary
                    ? Colors.white.withAlpha(42)
                    : CareSevaColors.primarySoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                icon,
                color: isPrimary ? Colors.white : CareSevaColors.primary,
                size: 26,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: isPrimary
                          ? Colors.white
                          : CareSevaColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12.8,
                      color: isPrimary
                          ? Colors.white.withAlpha(220)
                          : CareSevaColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: 16,
              color: isPrimary ? Colors.white70 : CareSevaColors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveTurnCard extends StatelessWidget {
  const _ActiveTurnCard({required this.appointment, required this.onTap});

  final PatientAppointmentRecord appointment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: CareSevaTheme.elevatedCard(
          borderColor: CareSevaColors.primary.withAlpha(90),
          radius: 16,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: CareSevaColors.primary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                CareSevaFormatters.tokenNumber(appointment.queueNumber),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    appointment.clinicName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    appointment.status == AppointmentStatus.consulting
                        ? 'It is your turn now!'
                        : 'Now ${CareSevaFormatters.tokenNumber(appointment.currentQueueNumber)} • ${appointment.patientsAhead} ahead • ${CareSevaFormatters.estimatedWait(appointment.estimatedWaitMinutes)}',
                    style: TextStyle(
                      fontSize: 12.8,
                      fontWeight: FontWeight.w600,
                      color: appointment.status == AppointmentStatus.consulting
                          ? CareSevaColors.success
                          : CareSevaColors.primary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: CareSevaColors.primary,
            ),
          ],
        ),
      ),
    );
  }
}
