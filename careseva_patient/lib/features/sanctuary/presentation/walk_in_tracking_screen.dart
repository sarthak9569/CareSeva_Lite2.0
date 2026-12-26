import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/patient_providers.dart';
import '../../../core/widgets/next_in_line_banner.dart';

class WalkInTrackingScreen extends ConsumerWidget {
  const WalkInTrackingScreen({required this.trackingToken, super.key});

  final String trackingToken;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trackingAsync = ref.watch(walkInTrackingProvider(trackingToken));

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
            }
          },
        ),
        title: const Text('Queue Ticket Tracker'),
        actions: [
          if (trackingAsync.valueOrNull != null)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: LiveStatusDot(
                state: ref.watch(
                  patientSanctuaryRealtimeProvider(
                    trackingAsync.valueOrNull!.clinicId,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(walkInTrackingProvider(trackingToken));
          await ref.read(walkInTrackingProvider(trackingToken).future);
        },
        child: trackingAsync.when(
          loading: () => const SingleChildScrollView(
            physics: AlwaysScrollableScrollPhysics(),
            child: DashboardSkeleton(),
          ),
          error: (error, _) => ListView(
            children: [
              ErrorStateView(
                message: CareSevaErrorMapper.friendlyMessage(error),
                onRetry: () =>
                    ref.invalidate(walkInTrackingProvider(trackingToken)),
              ),
            ],
          ),
          data: (ticket) {
            final liveState = ref.watch(
              patientSanctuaryRealtimeProvider(ticket.clinicId),
            );
            final isYourTurn = ticket.status == AppointmentStatus.consulting;
            final isCompleted = ticket.status == AppointmentStatus.completed;
            final isCancelled = ticket.status == AppointmentStatus.cancelled;
            final isSkipped = ticket.status == AppointmentStatus.skipped;

            return ListView(
              padding: const EdgeInsets.all(18),
              children: [
                RealtimeConnectionBanner(
                  state: liveState,
                  onRetry: () => ref
                      .read(
                        patientSanctuaryRealtimeProvider(ticket.clinicId)
                            .notifier,
                      )
                      .reconnect(),
                ),
                Text(
                  ticket.clinicName,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 2),
                Text(
                  '${ticket.doctorName} • ${ticket.specialization}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 10),
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BookingSourceBadge(source: ticket.bookingSource),
                      const SizedBox(width: 8),
                      StatusBadge.appointment(ticket.status),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isYourTurn
                          ? [CareSevaColors.success, const Color(0xFF0E6B31)]
                          : (isCancelled
                              ? [CareSevaColors.error, const Color(0xFF8E1B1B)]
                              : [
                                  CareSevaColors.secondary,
                                  CareSevaColors.primary,
                                ]),
                    ),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    children: [
                      if (isYourTurn)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: Text(
                            'IT’S YOUR TURN — PLEASE PROCEED',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                const Text(
                                  'TICKET TOKEN',
                                  style: TextStyle(
                                    fontSize: 11,
                                    letterSpacing: 1,
                                    color: Colors.white70,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  CareSevaFormatters.tokenNumber(
                                    ticket.queueNumber,
                                  ),
                                  style: const TextStyle(
                                    fontSize: 44,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(width: 1, height: 64, color: Colors.white30),
                          Expanded(
                            child: Column(
                              children: [
                                const Text(
                                  'CONSULTING NOW',
                                  style: TextStyle(
                                    fontSize: 11,
                                    letterSpacing: 1,
                                    color: Colors.white70,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  CareSevaFormatters.tokenNumber(
                                    ticket.currentQueueNumber,
                                  ),
                                  style: const TextStyle(
                                    fontSize: 44,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (ticket.status == AppointmentStatus.waiting &&
                    ticket.patientsAhead == 1 &&
                    ticket.isSomeoneConsulting)
                  NextInLineBanner(
                    currentQueueNumber: ticket.currentQueueNumber,
                    myQueueNumber: ticket.queueNumber,
                  ),
                if (ticket.isQueuePaused)
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: CareSevaColors.warningSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Text(
                      'The doctor has temporarily paused the queue. Updates resume automatically.',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: CareSevaColors.warning,
                      ),
                    ),
                  ),
                if (isSkipped)
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: CareSevaColors.warningSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Text(
                      'This ticket was skipped. Please inform the clinic reception to be recalled.',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: CareSevaColors.warning,
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: MetricCard(
                        label: 'Patients Ahead',
                        value: (isYourTurn || isCompleted || isCancelled)
                            ? '0'
                            : '${ticket.patientsAhead}',
                        icon: Icons.groups_outlined,
                        valueColor: CareSevaColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: MetricCard(
                        label: 'Est. Wait Time*',
                        value: isYourTurn
                            ? 'Now'
                            : (isCompleted
                                ? 'Done'
                                : (isCancelled
                                    ? '—'
                                    : CareSevaFormatters.estimatedWait(
                                        ticket.estimatedWaitMinutes,
                                      ))),
                        icon: Icons.timer_outlined,
                        valueColor: CareSevaColors.secondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: CareSevaTheme.elevatedCard(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Date: ${CareSevaFormatters.dateReadable(ticket.appointmentDate)}',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Total waiting in clinic: ${ticket.waitingCount}',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      if (ticket.updatedAt != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Last synced at ${CareSevaFormatters.timeOnly(ticket.updatedAt)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: CareSevaColors.textTertiary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  '*Approximate wait time. For privacy, only aggregate queue progress and this ticket’s status are shown.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: CareSevaColors.textTertiary,
                  ),
                ),
                const SizedBox(height: 18),
                OutlinedButton(
                  onPressed: () =>
                      context.push('/sanctuary/${ticket.clinicId}'),
                  child: const Text('Open Clinical Sanctuary'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
