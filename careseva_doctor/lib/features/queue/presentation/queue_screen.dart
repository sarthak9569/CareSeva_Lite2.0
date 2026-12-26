import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/doctor_providers.dart';
import 'queue_action_helpers.dart';

class DoctorQueueScreen extends ConsumerWidget {
  const DoctorQueueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clinic = ref.watch(activeClinicProvider);
    if (clinic == null) {
      return const Scaffold(
        body: EmptyStateView(
          icon: Icons.queue_rounded,
          title: 'No Clinic Selected',
          message: 'Create your clinic to start managing the live queue.',
        ),
      );
    }

    final queueAsync = ref.watch(doctorQueueListProvider(clinic.id));
    final liveState = ref.watch(doctorQueueRealtimeProvider(clinic.id));
    final isMutating = ref.watch(doctorActionInFlightProvider);
    final lastSynced = ref.watch(doctorLastSyncedAtProvider);
    final repo = ref.read(doctorClinicRepositoryProvider);

    void copyManualFallbackSnapshot(DoctorQueueListData data) {
      final buf = StringBuffer()
        ..writeln('${clinic.clinicName} (${clinic.clinicCode}) — Queue Backup')
        ..writeln('Copied: ${DateTime.now().toLocal()}')
        ..writeln('---');
      for (final e in data.entries) {
        buf.writeln(
          '${CareSevaFormatters.tokenNumber(e.queueNumber)} | ${e.status.label.toUpperCase()} | ${e.bookingSource.label} | ${e.patientName}',
        );
      }
      Clipboard.setData(ClipboardData(text: buf.toString()));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Offline queue list copied for paper/manual fallback.'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Live Queue'),
        actions: [
          if (queueAsync.valueOrNull != null)
            IconButton(
              tooltip: 'Copy queue backup (offline fallback)',
              onPressed: () =>
                  copyManualFallbackSnapshot(queueAsync.valueOrNull!),
              icon: const Icon(Icons.print_outlined),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: LiveStatusDot(state: liveState),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(doctorQueueListProvider(clinic.id));
          await ref.read(doctorQueueListProvider(clinic.id).future);
        },
        child: queueAsync.when(
          loading: () => const SingleChildScrollView(
            physics: AlwaysScrollableScrollPhysics(),
            child: DashboardSkeleton(),
          ),
          error: (error, _) => ListView(
            children: [
              ErrorStateView(
                message: CareSevaErrorMapper.friendlyMessage(error),
                onRetry: () =>
                    ref.invalidate(doctorQueueListProvider(clinic.id)),
              ),
            ],
          ),
          data: (data) {
            final current =
                data.consulting.isNotEmpty ? data.consulting.first : null;
            final waiting = data.waiting;
            final skipped = data.skipped;
            final isPaused = data.session.isPaused;

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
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
                // Queue Controls Row
                Row(
                  children: [
                    StatusBadge.clinicState(
                      isOpen: data.session.isOpen,
                      isPaused: isPaused,
                    ),
                    const Spacer(),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        foregroundColor: isPaused
                            ? CareSevaColors.success
                            : CareSevaColors.warning,
                      ),
                      onPressed: () => DoctorQueueActions.run(
                        context,
                        ref,
                        clinic.id,
                        () => repo.setQueuePaused(clinic.id, !isPaused),
                        successMessage:
                            isPaused ? 'Queue resumed.' : 'Queue paused.',
                      ),
                      icon: Icon(
                        isPaused
                            ? Icons.play_arrow_rounded
                            : Icons.pause_rounded,
                        size: 18,
                      ),
                      label: Text(isPaused ? 'Resume' : 'Pause'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // Currently Consulting Hero Card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        CareSevaColors.primary,
                        CareSevaColors.primaryDark,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'NOW CONSULTING',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (current != null) ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              CareSevaFormatters.tokenNumber(
                                current.queueNumber,
                              ),
                              style: const TextStyle(
                                fontSize: 38,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    current.patientName,
                                    style: const TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  BookingSourceBadge(
                                    source: current.bookingSource,
                                  ),
                                  if (current.mobileNumber.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 3),
                                      child: Text(
                                        current.mobileNumber,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: Colors.white70,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: CareSevaColors.success,
                                  minimumSize: const Size.fromHeight(44),
                                ),
                                onPressed: () => DoctorQueueActions.run(
                                  context,
                                  ref,
                                  clinic.id,
                                  () => repo.completeCurrentPatient(
                                    clinic.id,
                                    appointmentId: current.id,
                                  ),
                                  successMessage: 'Marked completed.',
                                ),
                                icon: const Icon(Icons.check_rounded, size: 18),
                                label: const Text('Complete'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Colors.white54),
                                  minimumSize: const Size.fromHeight(44),
                                ),
                                onPressed: () => DoctorQueueActions.run(
                                  context,
                                  ref,
                                  clinic.id,
                                  () => repo.skipPatient(clinic.id, current.id),
                                  successMessage: 'Patient skipped.',
                                ),
                                child: const Text('Skip'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.outlined(
                              style: IconButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white54),
                              ),
                              tooltip: 'Cancel booking',
                              onPressed: () =>
                                  DoctorQueueActions.confirmAndCancel(
                                context,
                                ref,
                                clinic.id,
                                current,
                              ),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      ] else
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'Chair is free — tap Call Next to invite the next waiting patient.',
                            style: TextStyle(
                              fontSize: 14.5,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                PrimaryActionButton(
                  label: waiting.isNotEmpty
                      ? 'Call Next Patient (${CareSevaFormatters.tokenNumber(waiting.first.queueNumber)})'
                      : 'No Waiting Patients',
                  icon: Icons.campaign_rounded,
                  height: 56,
                  isLoading: isMutating,
                  onPressed: (!data.myRole.canOperateQueue ||
                          isMutating ||
                          isPaused ||
                          waiting.isEmpty)
                      ? null
                      : () => DoctorQueueActions.run(
                            context,
                            ref,
                            clinic.id,
                            () => repo.callNextPatient(
                              clinic.id,
                              expectedVersion: data.session.version,
                            ),
                            successMessage: 'Called next patient.',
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
                if (isPaused)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'Queue is paused. Resume the queue before calling the next patient.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: CareSevaColors.warning,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const SizedBox(height: 22),
                _QueueSectionHeader(
                  title: 'Waiting',
                  count: waiting.length,
                  color: CareSevaColors.info,
                ),
                const SizedBox(height: 8),
                if (waiting.isEmpty)
                  const _EmptyQueueNote(
                    'No patients are waiting right now.',
                  )
                else
                  for (final entry in waiting)
                    _QueueEntryCard(
                      entry: entry,
                      onTap: () => DoctorQueueActions.showEntrySheet(
                        context,
                        ref,
                        clinic.id,
                        entry,
                        isPaused: isPaused,
                      ),
                    ),
                if (skipped.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  _QueueSectionHeader(
                    title: 'Skipped (Can Recall)',
                    count: skipped.length,
                    color: CareSevaColors.warning,
                  ),
                  const SizedBox(height: 8),
                  for (final entry in skipped)
                    _QueueEntryCard(
                      entry: entry,
                      trailing: TextButton(
                        onPressed: () => DoctorQueueActions.run(
                          context,
                          ref,
                          clinic.id,
                          () => repo.recallPatient(clinic.id, entry.id),
                          successMessage:
                              '${CareSevaFormatters.tokenNumber(entry.queueNumber)} recalled to queue.',
                        ),
                        child: const Text('Recall'),
                      ),
                      onTap: () => DoctorQueueActions.showEntrySheet(
                        context,
                        ref,
                        clinic.id,
                        entry,
                        isPaused: isPaused,
                      ),
                    ),
                ],
                if (data.completed.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  _QueueSectionHeader(
                    title: 'Completed Today',
                    count: data.completed.length,
                    color: CareSevaColors.success,
                  ),
                  const SizedBox(height: 8),
                  for (final entry in data.completed.reversed.take(5))
                    _QueueEntryCard(
                      entry: entry,
                      onTap: () => DoctorQueueActions.showEntrySheet(
                        context,
                        ref,
                        clinic.id,
                        entry,
                        isPaused: isPaused,
                      ),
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

class _QueueSectionHeader extends StatelessWidget {
  const _QueueSectionHeader({
    required this.title,
    required this.count,
    required this.color,
  });

  final String title;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: color.withAlpha(24),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$count',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

class _QueueEntryCard extends StatelessWidget {
  const _QueueEntryCard({
    required this.entry,
    required this.onTap,
    this.trailing,
  });

  final DoctorQueueEntry entry;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: CareSevaTheme.elevatedCard(radius: 14),
          child: Row(
            children: [
              Container(
                width: 48,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: CareSevaColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  CareSevaFormatters.tokenNumber(entry.queueNumber),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: CareSevaColors.textPrimary,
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
                      entry.patientName,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        BookingSourceBadge(
                          source: entry.bookingSource,
                          compact: true,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            CareSevaFormatters.timeOnly(entry.bookingTimestamp),
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                    if (entry.mobileNumber.isNotEmpty)
                      Text(
                        entry.mobileNumber,
                        style: const TextStyle(
                          fontSize: 12,
                          color: CareSevaColors.textTertiary,
                        ),
                      ),
                  ],
                ),
              ),
              trailing ?? StatusBadge.appointment(entry.status),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyQueueNote extends StatelessWidget {
  const _EmptyQueueNote(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CareSevaColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(color: CareSevaColors.textSecondary),
      ),
    );
  }
}
