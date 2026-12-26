import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/patient_providers.dart';
import '../../../core/widgets/next_in_line_banner.dart';

class LiveQueueTrackingScreen extends ConsumerStatefulWidget {
  const LiveQueueTrackingScreen({required this.clinicId, super.key});

  final String clinicId;

  @override
  ConsumerState<LiveQueueTrackingScreen> createState() =>
      _LiveQueueTrackingScreenState();
}

class _LiveQueueTrackingScreenState
    extends ConsumerState<LiveQueueTrackingScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(activeSanctuaryClinicIdProvider.notifier).state =
          widget.clinicId;
    });
  }

  Future<void> _cancel(PatientActiveAppointment appt) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel appointment?'),
        content: Text(
          'Do you want to cancel your turn ${CareSevaFormatters.tokenNumber(appt.queueNumber)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: CareSevaColors.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel Booking'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref
          .read(patientClinicRepositoryProvider)
          .cancelAppointment(appt.id);
      ref.invalidate(sanctuaryStateProvider(widget.clinicId));
      ref.invalidate(patientAppointmentsProvider);
      if (!mounted) return;
      context.go('/sanctuary/${widget.clinicId}');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(CareSevaErrorMapper.friendlyMessage(e)),
          backgroundColor: CareSevaColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final stateAsync = ref.watch(sanctuaryStateProvider(widget.clinicId));
    final liveState =
        ref.watch(patientSanctuaryRealtimeProvider(widget.clinicId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Live Queue Tracker'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: LiveStatusDot(state: liveState),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(sanctuaryStateProvider(widget.clinicId));
          await ref.read(sanctuaryStateProvider(widget.clinicId).future);
        },
        child: stateAsync.when(
          loading: () => const SingleChildScrollView(
            physics: AlwaysScrollableScrollPhysics(),
            child: DashboardSkeleton(),
          ),
          error: (error, _) => ListView(
            children: [
              ErrorStateView(
                message: CareSevaErrorMapper.friendlyMessage(error),
                onRetry: () =>
                    ref.invalidate(sanctuaryStateProvider(widget.clinicId)),
              ),
            ],
          ),
          data: (state) {
            final queue = state.queue;
            final appt = state.myAppointment;

            if (appt == null) {
              return ListView(
                children: [
                  EmptyStateView(
                    icon: Icons.event_available_rounded,
                    title: 'No active turn at this clinic',
                    message:
                        'Your visit may be completed or cancelled. Return to the Clinical Sanctuary to book again.',
                    actionLabel: 'Back to Sanctuary',
                    onAction: () =>
                        context.go('/sanctuary/${widget.clinicId}'),
                  ),
                ],
              );
            }

            final isYourTurn = appt.status == AppointmentStatus.consulting;
            final isSkipped = appt.status == AppointmentStatus.skipped;

            return ListView(
              padding: const EdgeInsets.all(18),
              children: [
                RealtimeConnectionBanner(
                  state: liveState,
                  onRetry: () => ref
                      .read(
                        patientSanctuaryRealtimeProvider(widget.clinicId)
                            .notifier,
                      )
                      .reconnect(),
                ),
                Text(
                  state.clinic.clinicName,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  state.clinic.doctorDisplayName,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 18),
                // Side-by-side Token Comparison Hero
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isYourTurn
                          ? [CareSevaColors.success, const Color(0xFF0E6B31)]
                          : [CareSevaColors.primary, CareSevaColors.secondary],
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
                                  'MY TOKEN',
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
                                    appt.queueNumber,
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
                                    queue.currentQueueNumber,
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
                if (appt.status == AppointmentStatus.waiting &&
                    appt.patientsAhead == 1 &&
                    queue.isSomeoneConsulting)
                  NextInLineBanner(
                    currentQueueNumber: queue.currentQueueNumber,
                    myQueueNumber: appt.queueNumber,
                  ),
                if (queue.isPaused)
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: CareSevaColors.warningSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.pause_circle_outline_rounded,
                            color: CareSevaColors.warning),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'The doctor has paused the queue temporarily. Updates resume automatically.',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: CareSevaColors.warning,
                            ),
                          ),
                        ),
                      ],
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
                      'Your queue number was skipped. Please speak to clinic reception so the doctor can recall you.',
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
                        value: isYourTurn ? '0' : '${appt.patientsAhead}',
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
                            : CareSevaFormatters.estimatedWait(
                                appt.estimatedWaitMinutes,
                              ),
                        icon: Icons.timer_outlined,
                        valueColor: CareSevaColors.secondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: CareSevaTheme.elevatedCard(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Status',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const Spacer(),
                          StatusBadge.appointment(appt.status),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _StepProgress(status: appt.status),
                      if (queue.updatedAt != null) ...[
                        const SizedBox(height: 14),
                        Text(
                          'Last synced at ${CareSevaFormatters.timeOnly(queue.updatedAt)} • Auto-updates live',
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
                  '*Wait estimate is approximate and may change depending on consultation duration.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: CareSevaColors.textTertiary,
                  ),
                ),
                if (appt.status != AppointmentStatus.consulting) ...[
                  const SizedBox(height: 22),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: CareSevaColors.error,
                    ),
                    onPressed: () => _cancel(appt),
                    icon: const Icon(Icons.cancel_outlined, size: 19),
                    label: const Text('Cancel Appointment'),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StepProgress extends StatelessWidget {
  const _StepProgress({required this.status});

  final AppointmentStatus status;

  @override
  Widget build(BuildContext context) {
    final activeStep = switch (status) {
      AppointmentStatus.waiting => 1,
      AppointmentStatus.consulting => 2,
      AppointmentStatus.completed => 3,
      _ => 0,
    };
    const steps = ['Booked', 'Waiting', 'Your Turn', 'Done'];
    return Row(
      children: List.generate(steps.length * 2 - 1, (idx) {
        if (idx.isOdd) {
          final done = (idx ~/ 2) < activeStep;
          return Expanded(
            child: Container(
              height: 3,
              color: done ? CareSevaColors.primary : CareSevaColors.border,
            ),
          );
        }
        final stepIdx = idx ~/ 2;
        final reached = stepIdx <= activeStep;
        return Column(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: reached
                    ? CareSevaColors.primary
                    : CareSevaColors.surfaceMuted,
                shape: BoxShape.circle,
              ),
              child: Icon(
                reached ? Icons.check_rounded : Icons.circle,
                size: reached ? 14 : 6,
                color: reached ? Colors.white : CareSevaColors.textTertiary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              steps[stepIdx],
              style: TextStyle(
                fontSize: 11,
                fontWeight: reached ? FontWeight.w700 : FontWeight.w500,
                color: reached
                    ? CareSevaColors.textPrimary
                    : CareSevaColors.textTertiary,
              ),
            ),
          ],
        );
      }),
    );
  }
}
