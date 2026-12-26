import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/doctor_providers.dart';

/// Shared helper executing transactional queue RPCs with user feedback.
class DoctorQueueActions {
  const DoctorQueueActions._();

  static Future<void> run(
    BuildContext context,
    WidgetRef ref,
    String clinicId,
    Future<void> Function() operation, {
    String? successMessage,
  }) async {
    if (ref.read(doctorActionInFlightProvider)) return;
    ref.read(doctorActionInFlightProvider.notifier).state = true;
    try {
      await operation();
      ref.invalidate(doctorDashboardProvider(clinicId));
      ref.invalidate(doctorQueueListProvider(clinicId));
      ref.invalidate(doctorAppointmentsProvider(clinicId));
      if (successMessage != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(successMessage),
            backgroundColor: CareSevaColors.success,
          ),
        );
      }
    } catch (e, st) {
      AppLogger.reportError('doctor_queue_action', e, st);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(CareSevaErrorMapper.friendlyMessage(e)),
          backgroundColor: CareSevaColors.error,
        ),
      );
      if (CareSevaErrorMapper.isAuthExpired(e)) {
        await ref.read(doctorAuthRepositoryProvider).signOut();
      }
    } finally {
      ref.read(doctorActionInFlightProvider.notifier).state = false;
    }
  }

  static Future<void> confirmAndCancel(
    BuildContext context,
    WidgetRef ref,
    String clinicId,
    DoctorQueueEntry entry,
  ) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _CancelReasonDialog(entry: entry),
    );
    if (reason == null || !context.mounted) return;

    await run(
      context,
      ref,
      clinicId,
      () => ref.read(doctorClinicRepositoryProvider).cancelAppointment(
            entry.id,
            reason: reason.isEmpty ? null : reason,
          ),
      successMessage:
          '${CareSevaFormatters.tokenNumber(entry.queueNumber)} cancelled.',
    );
  }

  static void showEntrySheet(
    BuildContext context,
    WidgetRef ref,
    String clinicId,
    DoctorQueueEntry entry, {
    required bool isPaused,
  }) {
    final repo = ref.read(doctorClinicRepositoryProvider);

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: CareSevaColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: CareSevaColors.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      CareSevaFormatters.tokenNumber(entry.queueNumber),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: CareSevaColors.primary,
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
                          style: Theme.of(ctx).textTheme.titleLarge,
                        ),
                        if (entry.mobileNumber.isNotEmpty)
                          Text(
                            entry.mobileNumber,
                            style: Theme.of(ctx).textTheme.bodyMedium,
                          ),
                      ],
                    ),
                  ),
                  StatusBadge.appointment(entry.status),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  BookingSourceBadge(source: entry.bookingSource),
                  if (entry.age != null || (entry.gender?.isNotEmpty == true)) ...[
                    const SizedBox(width: 8),
                    Text(
                      [
                        if (entry.age != null) '${entry.age} yrs',
                        if (entry.gender != null && entry.gender!.isNotEmpty)
                          entry.gender!,
                      ].join(' • '),
                      style: Theme.of(ctx).textTheme.bodyMedium,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Booked at ${CareSevaFormatters.timeOnly(entry.bookingTimestamp)}'
                '${entry.appointmentDate != null ? ' • ${CareSevaFormatters.dateReadable(entry.appointmentDate!)}' : ''}',
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
              if (entry.notes != null && entry.notes!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: CareSevaColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Note: ${entry.notes}',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
              if (entry.cancellationReason != null &&
                  entry.cancellationReason!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  'Cancellation reason: ${entry.cancellationReason}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: CareSevaColors.error,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              if (entry.status == AppointmentStatus.consulting) ...[
                PrimaryActionButton(
                  label: 'Mark Completed',
                  icon: Icons.check_circle_outline_rounded,
                  backgroundColor: CareSevaColors.success,
                  onPressed: () {
                    Navigator.pop(ctx);
                    run(
                      context,
                      ref,
                      clinicId,
                      () => repo.completeCurrentPatient(
                        clinicId,
                        appointmentId: entry.id,
                      ),
                      successMessage:
                          '${CareSevaFormatters.tokenNumber(entry.queueNumber)} marked completed.',
                    );
                  },
                ),
                const SizedBox(height: 8),
              ],
              if (entry.status == AppointmentStatus.waiting ||
                  entry.status == AppointmentStatus.consulting)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.skip_next_rounded,
                    color: CareSevaColors.warning,
                  ),
                  title: const Text('Skip Patient'),
                  subtitle: const Text('Move to skipped list; can be recalled'),
                  onTap: () {
                    Navigator.pop(ctx);
                    run(
                      context,
                      ref,
                      clinicId,
                      () => repo.skipPatient(clinicId, entry.id),
                      successMessage:
                          '${CareSevaFormatters.tokenNumber(entry.queueNumber)} skipped.',
                    );
                  },
                ),
              if (entry.status == AppointmentStatus.skipped) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.replay_rounded,
                    color: CareSevaColors.primary,
                  ),
                  title: const Text('Recall to Waiting Queue'),
                  subtitle: const Text('Restores original queue number'),
                  onTap: () {
                    Navigator.pop(ctx);
                    run(
                      context,
                      ref,
                      clinicId,
                      () => repo.recallPatient(clinicId, entry.id),
                      successMessage:
                          '${CareSevaFormatters.tokenNumber(entry.queueNumber)} recalled to queue.',
                    );
                  },
                ),
                if (!isPaused)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.campaign_rounded,
                      color: CareSevaColors.secondary,
                    ),
                    title: const Text('Call Directly to Consultation'),
                    subtitle: const Text('Only works if chair is free'),
                    onTap: () {
                      Navigator.pop(ctx);
                      run(
                        context,
                        ref,
                        clinicId,
                        () => repo.recallPatient(
                          clinicId,
                          entry.id,
                          moveToConsulting: true,
                        ),
                        successMessage:
                            '${CareSevaFormatters.tokenNumber(entry.queueNumber)} is now consulting.',
                      );
                    },
                  ),
              ],
              if (entry.bookingSource.isWalkIn)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.qr_code_2_rounded,
                    color: CareSevaColors.secondary,
                  ),
                  title: const Text('Issue / View Walk-in Ticket QR'),
                  subtitle: Text(
                    entry.hasActiveTrackingToken
                        ? 'Generates a fresh QR (invalidates previous link)'
                        : 'Current QR is revoked or expired — issue a new one',
                  ),
                  onTap: () async {
                    Navigator.pop(ctx);
                    try {
                      final ticket = await repo.rotateWalkInTrackingToken(
                        entry.id,
                      );
                      ref.invalidate(doctorQueueListProvider(clinicId));
                      if (!context.mounted) return;
                      context.push('/queue/walk-in/ticket', extra: ticket);
                    } catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(CareSevaErrorMapper.friendlyMessage(e)),
                          backgroundColor: CareSevaColors.error,
                        ),
                      );
                    }
                  },
                ),
              if (entry.status != AppointmentStatus.completed &&
                  entry.status != AppointmentStatus.cancelled)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.cancel_outlined,
                    color: CareSevaColors.error,
                  ),
                  title: const Text(
                    'Cancel Booking',
                    style: TextStyle(color: CareSevaColors.error),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    confirmAndCancel(context, ref, clinicId, entry);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CancelReasonDialog extends StatefulWidget {
  const _CancelReasonDialog({required this.entry});

  final DoctorQueueEntry entry;

  @override
  State<_CancelReasonDialog> createState() => _CancelReasonDialogState();
}

class _CancelReasonDialogState extends State<_CancelReasonDialog> {
  final _reasonCtrl = TextEditingController();

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    return AlertDialog(
      title: Text(
        'Cancel ${CareSevaFormatters.tokenNumber(entry.queueNumber)}?',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Cancel appointment for ${entry.patientName}?'),
          const SizedBox(height: 12),
          TextField(
            controller: _reasonCtrl,
            decoration: const InputDecoration(
              labelText: 'Reason (optional)',
              hintText: 'Patient did not arrive',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Keep'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: CareSevaColors.error,
          ),
          onPressed: () => Navigator.pop(context, _reasonCtrl.text.trim()),
          child: const Text('Cancel Booking'),
        ),
      ],
    );
  }
}
