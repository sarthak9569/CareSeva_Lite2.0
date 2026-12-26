import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/providers/doctor_providers.dart';
import '../../queue/presentation/queue_action_helpers.dart';

class DoctorDashboardScreen extends ConsumerWidget {
  const DoctorDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clinic = ref.watch(activeClinicProvider);
    final account = ref.watch(doctorAccountProvider).valueOrNull;

    if (clinic == null) {
      return Scaffold(
        body: EmptyStateView(
          icon: Icons.local_hospital_outlined,
          title: 'Create your clinic',
          message: 'Set up your clinic to view your live dashboard.',
          actionLabel: 'Create Clinic',
          onAction: () => context.go('/clinic/create'),
        ),
      );
    }

    final dashboardAsync = ref.watch(doctorDashboardProvider(clinic.id));
    final liveState = ref.watch(doctorQueueRealtimeProvider(clinic.id));

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Hello, ${account?.profile?.fullName ?? clinic.doctorDisplayName}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(
              clinic.clinicName,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: CareSevaColors.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: LiveStatusDot(state: liveState),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(doctorDashboardProvider(clinic.id));
          await ref.read(doctorDashboardProvider(clinic.id).future);
        },
        child: dashboardAsync.when(
          loading: () => const SingleChildScrollView(
            physics: AlwaysScrollableScrollPhysics(),
            child: DashboardSkeleton(),
          ),
          error: (error, _) => ListView(
            children: [
              ErrorStateView(
                message: CareSevaErrorMapper.friendlyMessage(error),
                onRetry: () =>
                    ref.invalidate(doctorDashboardProvider(clinic.id)),
              ),
            ],
          ),
          data: (data) => _DashboardBody(
            data: data,
            liveState: liveState,
          ),
        ),
      ),
    );
  }
}

class _DashboardBody extends ConsumerWidget {
  const _DashboardBody({
    required this.data,
    required this.liveState,
  });

  final DoctorDashboardData data;
  final LiveSyncState liveState;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clinic = data.clinic;
    final repo = ref.read(doctorClinicRepositoryProvider);
    final isMutating = ref.watch(doctorActionInFlightProvider);
    final lastSynced = ref.watch(doctorLastSyncedAtProvider);
    final canOperateQueue = data.myRole.canOperateQueue;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        RealtimeConnectionBanner(
          state: liveState,
          onRetry: () => ref
              .read(doctorQueueRealtimeProvider(clinic.id).notifier)
              .reconnect(),
        ),
        if (lastSynced != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: LastSyncedIndicator(
              lastSyncedAt: lastSynced,
              isStale: liveState == LiveSyncState.offline ||
                  liveState == LiveSyncState.reconnecting,
            ),
          ),
        // Clinic ID Strip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: CareSevaColors.surfaceMuted,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.tag_rounded,
                size: 16,
                color: CareSevaColors.primary,
              ),
              const SizedBox(width: 6),
              Text(
                'Clinic ID: ',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              Text(
                clinic.clinicCode,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: CareSevaColors.primary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const Spacer(),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Copy Clinic ID',
                icon: const Icon(Icons.copy_rounded, size: 18),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: clinic.clinicCode));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Clinic ID copied!')),
                  );
                },
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'View Clinic QR',
                icon: const Icon(Icons.qr_code_2_rounded, size: 20),
                onPressed: () => context.push('/clinic/qr'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Clinic Status Control Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: CareSevaTheme.elevatedCard(),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StatusBadge.clinicState(
                          isOpen: clinic.isOpen,
                          isPaused: data.session.isPaused,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          clinic.isOpen
                              ? (data.session.isPaused
                                  ? 'Queue paused — patients see a pause notice.'
                                  : 'Accepting patients (${data.activeBookingsToday}/${clinic.dailyPatientCapacity})')
                              : 'Patients cannot book until you open the clinic.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(116, 44),
                      backgroundColor: clinic.isOpen
                          ? CareSevaColors.error
                          : CareSevaColors.success,
                    ),
                    onPressed: (!canOperateQueue || isMutating)
                        ? null
                        : () => DoctorQueueActions.run(
                              context,
                              ref,
                              clinic.id,
                              () => repo.setClinicOpenStatus(
                                clinic.id,
                                !clinic.isOpen,
                              ),
                              successMessage: clinic.isOpen
                                  ? 'Clinic closed. New bookings paused.'
                                  : 'Clinic is now open!',
                            ),
                    child: Text(clinic.isOpen ? 'Close Clinic' : 'Open Clinic'),
                  ),
                ],
              ),
              const Divider(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: data.session.isPaused
                            ? CareSevaColors.success
                            : CareSevaColors.warning,
                      ),
                      onPressed: () => DoctorQueueActions.run(
                        context,
                        ref,
                        clinic.id,
                        () => repo.setQueuePaused(
                          clinic.id,
                          !data.session.isPaused,
                        ),
                        successMessage: data.session.isPaused
                            ? 'Queue resumed.'
                            : 'Queue paused.',
                      ),
                      icon: Icon(
                        data.session.isPaused
                            ? Icons.play_arrow_rounded
                            : Icons.pause_rounded,
                        size: 19,
                      ),
                      label: Text(
                        data.session.isPaused ? 'Resume Queue' : 'Pause Queue',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => DoctorQueueActions.run(
                        context,
                        ref,
                        clinic.id,
                        () => repo.setBookingsAccepting(
                          clinic.id,
                          !data.session.isAcceptingBookings,
                        ),
                        successMessage: data.session.isAcceptingBookings
                            ? 'New bookings paused.'
                            : 'Now accepting bookings.',
                      ),
                      icon: Icon(
                        data.session.isAcceptingBookings
                            ? Icons.block_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 17,
                      ),
                      label: Text(
                        data.session.isAcceptingBookings
                            ? 'Pause Bookings'
                            : 'Open Bookings',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // KPI Row
        Row(
          children: [
            Expanded(
              child: MetricCard(
                label: 'Booked Today',
                value: data.totalBookingsToday.toString(),
                icon: Icons.calendar_today_rounded,
                valueColor: CareSevaColors.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: MetricCard(
                label: 'Completed',
                value: data.completedCount.toString(),
                icon: Icons.check_circle_outline_rounded,
                valueColor: CareSevaColors.success,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: MetricCard(
                label: 'Waiting',
                value: data.waitingCount.toString(),
                icon: Icons.hourglass_top_rounded,
                valueColor: CareSevaColors.secondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        // Currently Consulting & Next Patient Card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: CareSevaTheme.elevatedCard(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'CURRENTLY CONSULTING',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: CareSevaColors.textTertiary,
                ),
              ),
              const SizedBox(height: 8),
              if (data.currentPatient != null) ...[
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: CareSevaColors.primary,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        CareSevaFormatters.tokenNumber(
                          data.currentPatient!.queueNumber,
                        ),
                        style: const TextStyle(
                          fontSize: 22,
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
                            data.currentPatient!.patientName,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 3),
                          BookingSourceBadge(
                            source: data.currentPatient!.bookingSource,
                            compact: true,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Booked ${CareSevaFormatters.timeOnly(data.currentPatient!.bookingTimestamp)}',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => DoctorQueueActions.run(
                        context,
                        ref,
                        clinic.id,
                        () => repo.completeCurrentPatient(
                          clinic.id,
                          appointmentId: data.currentPatient!.id,
                        ),
                        successMessage: 'Consultation marked complete.',
                      ),
                      child: const Text('Complete'),
                    ),
                  ],
                ),
              ] else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No patient is currently inside.',
                    style: TextStyle(color: CareSevaColors.textSecondary),
                  ),
                ),
              const Divider(height: 24),
              const Text(
                'NEXT IN QUEUE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: CareSevaColors.textTertiary,
                ),
              ),
              const SizedBox(height: 8),
              if (data.nextPatient != null)
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: CareSevaColors.secondarySoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        CareSevaFormatters.tokenNumber(
                          data.nextPatient!.queueNumber,
                        ),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: CareSevaColors.secondary,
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
                            data.nextPatient!.patientName,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          BookingSourceBadge(
                            source: data.nextPatient!.bookingSource,
                            compact: true,
                          ),
                          Text(
                            'Waiting since ${CareSevaFormatters.timeOnly(data.nextPatient!.bookingTimestamp)}',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'No waiting patients right now.',
                    style: TextStyle(color: CareSevaColors.textSecondary),
                  ),
                ),
              const SizedBox(height: 16),
              PrimaryActionButton(
                label: data.nextPatient != null
                    ? 'Call Next Patient (${CareSevaFormatters.tokenNumber(data.nextPatient!.queueNumber)})'
                    : 'Call Next Patient',
                icon: Icons.campaign_rounded,
                isLoading: isMutating,
                onPressed: (!canOperateQueue ||
                        isMutating ||
                        data.session.isPaused ||
                        data.nextPatient == null)
                    ? null
                    : () => DoctorQueueActions.run(
                          context,
                          ref,
                          clinic.id,
                          () => repo.callNextPatient(
                            clinic.id,
                            expectedVersion: data.session.version,
                          ),
                          successMessage: 'Next patient called!',
                        ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: CareSevaColors.secondary,
                  side: const BorderSide(color: CareSevaColors.secondary),
                ),
                onPressed: () => context.push('/queue/walk-in'),
                icon: const Icon(Icons.directions_walk_rounded, size: 19),
                label: const Text('Add Walk-in Patient'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text('Quick Actions', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.3,
          children: [
            _QuickActionCard(
              icon: Icons.queue_rounded,
              label: 'Manage Queue',
              color: CareSevaColors.primary,
              onTap: () => context.go('/queue'),
            ),
            _QuickActionCard(
              icon: Icons.event_note_rounded,
              label: 'Appointments',
              color: CareSevaColors.secondary,
              onTap: () => context.go('/appointments'),
            ),
            _QuickActionCard(
              icon: Icons.qr_code_2_rounded,
              label: 'Clinic QR Code',
              color: CareSevaColors.info,
              onTap: () => context.push('/clinic/qr'),
            ),
            _QuickActionCard(
              icon: Icons.share_rounded,
              label: 'Share Clinic',
              color: CareSevaColors.success,
              onTap: () => Share.share(
                'Connect to ${clinic.clinicName} on CareSeva Patient.\n'
                'Clinic ID: ${clinic.clinicCode}\n${clinic.shareUrl}',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: CareSevaTheme.elevatedCard(radius: 14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withAlpha(24),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 19, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: CareSevaColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
