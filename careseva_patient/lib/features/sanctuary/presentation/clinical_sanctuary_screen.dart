import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/providers/patient_providers.dart';
import '../../../core/widgets/next_in_line_banner.dart';

class ClinicalSanctuaryScreen extends ConsumerStatefulWidget {
  const ClinicalSanctuaryScreen({required this.clinicId, super.key});

  final String clinicId;

  @override
  ConsumerState<ClinicalSanctuaryScreen> createState() =>
      _ClinicalSanctuaryScreenState();
}

class _ClinicalSanctuaryScreenState
    extends ConsumerState<ClinicalSanctuaryScreen> {
  bool _isBooking = false;
  String _bookingIdempotencyKey = IdempotencyKeyGenerator.generate();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(activeSanctuaryClinicIdProvider.notifier).state =
          widget.clinicId;
    });
  }

  Future<void> _openBookingSheet(SanctuaryState state) async {
    final notes = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: CareSevaColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _BookingConfirmationSheet(state: state),
    );

    if (notes == null || !mounted) return;

    setState(() => _isBooking = true);
    try {
      final confirmation =
          await ref.read(patientClinicRepositoryProvider).bookAppointment(
                clinicId: widget.clinicId,
                notes: notes.isEmpty ? null : notes,
                idempotencyKey: _bookingIdempotencyKey,
              );
      // Generate a fresh key only after confirmed server success.
      _bookingIdempotencyKey = IdempotencyKeyGenerator.generate();
      ref.invalidate(sanctuaryStateProvider(widget.clinicId));
      ref.invalidate(patientAppointmentsProvider);
      if (!mounted) return;
      context.push('/booking/confirmed', extra: confirmation);
    } catch (e, st) {
      AppLogger.reportError('book_appointment', e, st);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(CareSevaErrorMapper.friendlyMessage(e)),
          backgroundColor: CareSevaColors.error,
        ),
      );
      if (CareSevaErrorMapper.isAuthExpired(e)) {
        await ref.read(patientAuthRepositoryProvider).signOut();
      }
    } finally {
      if (mounted) setState(() => _isBooking = false);
    }
  }

  Future<void> _cancelOwnAppointment(PatientActiveAppointment appt) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel your booking?'),
        content: Text(
          'Your queue token ${CareSevaFormatters.tokenNumber(appt.queueNumber)} will be released.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep Turn'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: CareSevaColors.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel'),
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Appointment cancelled.')),
      );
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
        title: const Text('Clinical Sanctuary'),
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
            final clinic = state.clinic;
            final queue = state.queue;
            final myAppt = state.myAppointment;

            String bookDisabledReason() {
              if (!queue.isOpen) return 'Clinic is currently closed';
              if (!queue.isAcceptingBookings) {
                return 'Bookings temporarily paused by doctor';
              }
              if (queue.capacityReached) {
                return 'Daily patient capacity reached';
              }
              return '';
            }

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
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
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: LastSyncedIndicator(
                    lastSyncedAt: ref.watch(patientLastSyncedAtProvider),
                    isStale: liveState == LiveSyncState.offline ||
                        liveState == LiveSyncState.reconnecting,
                  ),
                ),
                // Clinic Header Card
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: CareSevaTheme.elevatedCard(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 26,
                            backgroundColor: CareSevaColors.primarySoft,
                            backgroundImage:
                                (clinic.doctorProfileImage != null &&
                                        clinic.doctorProfileImage!.isNotEmpty)
                                    ? NetworkImage(clinic.doctorProfileImage!)
                                    : null,
                            child: (clinic.doctorProfileImage == null ||
                                    clinic.doctorProfileImage!.isEmpty)
                                ? const Icon(
                                    Icons.medical_services_rounded,
                                    color: CareSevaColors.primary,
                                  )
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  clinic.clinicName,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  clinic.doctorDisplayName,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${clinic.specialization}'
                                  '${clinic.qualification != null && clinic.qualification!.isNotEmpty ? ' • ${clinic.qualification}' : ''}',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                          StatusBadge.clinicState(
                            isOpen: queue.isOpen,
                            isPaused: queue.isPaused,
                            compact: true,
                          ),
                        ],
                      ),
                      const Divider(height: 22),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 16,
                            color: CareSevaColors.secondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              clinic.fullAddress,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 16,
                            color: CareSevaColors.secondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${CareSevaFormatters.sqlTimeToReadable(clinic.consultationStartTime)} – '
                              '${CareSevaFormatters.sqlTimeToReadable(clinic.consultationEndTime)} • '
                              '${CareSevaFormatters.workingDaysSummary(clinic.workingDays)}',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Call clinic',
                            icon: const Icon(
                              Icons.call_outlined,
                              size: 19,
                              color: CareSevaColors.primary,
                            ),
                            onPressed: () {
                              final uri = Uri(
                                scheme: 'tel',
                                path: clinic.contactNumber,
                              );
                              launchUrl(uri);
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // MOST IMPORTANT SECTION: LIVE QUEUE
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        CareSevaColors.primary,
                        CareSevaColors.secondary,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'CURRENTLY CONSULTING',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        CareSevaFormatters.tokenNumber(
                          queue.currentQueueNumber,
                        ),
                        style: const TextStyle(
                          fontSize: 56,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.05,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (queue.isPaused) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: CareSevaColors.warningSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'Queue temporarily paused by doctor',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: CareSevaColors.warning,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withAlpha(32),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _HeroStat(
                                value: '${queue.waitingCount}',
                                label: 'Waiting',
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 30,
                              color: Colors.white30,
                            ),
                            Expanded(
                              child: _HeroStat(
                                value:
                                    '${myAppt != null ? myAppt.patientsAhead : queue.patientsAheadIfBookingNow}',
                                label: 'Ahead',
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 30,
                              color: Colors.white30,
                            ),
                            Expanded(
                              child: _HeroStat(
                                value: CareSevaFormatters.estimatedWait(
                                  myAppt != null
                                      ? myAppt.estimatedWaitMinutes
                                      : queue.estimatedWaitMinutes,
                                ),
                                label: 'Est. Wait*',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (myAppt != null &&
                    myAppt.status == AppointmentStatus.waiting &&
                    myAppt.patientsAhead == 1 &&
                    queue.isSomeoneConsulting)
                  NextInLineBanner(
                    currentQueueNumber: queue.currentQueueNumber,
                    myQueueNumber: myAppt.queueNumber,
                  ),
                // Patient's Own Token Card OR Book Appointment Button
                if (myAppt != null) ...[
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: CareSevaTheme.elevatedCard(
                      borderColor: CareSevaColors.primary.withAlpha(110),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'YOUR QUEUE NUMBER',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0,
                                color: CareSevaColors.textTertiary,
                              ),
                            ),
                            const Spacer(),
                            StatusBadge.appointment(myAppt.status),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text(
                              CareSevaFormatters.tokenNumber(
                                myAppt.queueNumber,
                              ),
                              style: const TextStyle(
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                                color: CareSevaColors.primary,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Text(
                                myAppt.status == AppointmentStatus.consulting
                                    ? 'Please proceed inside — the doctor is calling you!'
                                    : myAppt.status == AppointmentStatus.skipped
                                        ? 'Your turn was skipped. Please check with reception to be recalled.'
                                        : '${myAppt.patientsAhead} patient${myAppt.patientsAhead == 1 ? '' : 's'} ahead • ${CareSevaFormatters.estimatedWait(myAppt.estimatedWaitMinutes)}*',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: CareSevaColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () => context.push(
                                  '/sanctuary/${widget.clinicId}/track',
                                ),
                                icon: const Icon(Icons.radar_rounded, size: 19),
                                label: const Text('Track Live Queue'),
                              ),
                            ),
                            if (myAppt.status !=
                                AppointmentStatus.consulting) ...[
                              const SizedBox(width: 10),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(88, 52),
                                  foregroundColor: CareSevaColors.error,
                                ),
                                onPressed: () => _cancelOwnAppointment(myAppt),
                                child: const Text('Cancel'),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  PrimaryActionButton(
                    label: 'BOOK APPOINTMENT',
                    icon: Icons.confirmation_number_outlined,
                    height: 58,
                    isLoading: _isBooking,
                    onPressed:
                        queue.canBookNow ? () => _openBookingSheet(state) : null,
                  ),
                  if (!queue.canBookNow)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        bookDisabledReason(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: CareSevaColors.error,
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 14),
                const Text(
                  '*Estimated waiting time is approximate (patients ahead × avg. consultation duration) and may change.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: CareSevaColors.textTertiary,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BookingConfirmationSheet extends StatefulWidget {
  const _BookingConfirmationSheet({required this.state});

  final SanctuaryState state;

  @override
  State<_BookingConfirmationSheet> createState() =>
      _BookingConfirmationSheetState();
}

class _BookingConfirmationSheetState extends State<_BookingConfirmationSheet> {
  final _notesCtrl = TextEditingController();

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Confirm Appointment',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 6),
          Text(
            '${state.clinic.clinicName} • ${state.clinic.doctorDisplayName}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: CareSevaColors.primarySoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Patients currently ahead',
                        style: TextStyle(
                          fontSize: 12,
                          color: CareSevaColors.textSecondary,
                        ),
                      ),
                      Text(
                        '${state.queue.patientsAheadIfBookingNow}',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: CareSevaColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'Approx. wait*',
                      style: TextStyle(
                        fontSize: 12,
                        color: CareSevaColors.textSecondary,
                      ),
                    ),
                    Text(
                      CareSevaFormatters.estimatedWait(
                        state.queue.estimatedWaitMinutes,
                      ),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: CareSevaColors.secondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _notesCtrl,
            maxLines: 2,
            maxLength: 140,
            decoration: const InputDecoration(
              labelText: 'Reason for visit (optional)',
              hintText: 'Fever, follow-up, general checkup…',
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '*Estimated wait time is approximate and may change based on consultation duration.',
            style: TextStyle(
              fontSize: 11.5,
              color: CareSevaColors.textTertiary,
            ),
          ),
          const SizedBox(height: 16),
          PrimaryActionButton(
            label: 'Confirm & Get Queue Number',
            icon: Icons.check_circle_outline_rounded,
            onPressed: () => Navigator.pop(context, _notesCtrl.text.trim()),
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            color: Colors.white70,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
