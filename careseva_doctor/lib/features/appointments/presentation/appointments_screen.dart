import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/doctor_providers.dart';
import '../../queue/presentation/queue_action_helpers.dart';

class DoctorAppointmentsScreen extends ConsumerWidget {
  const DoctorAppointmentsScreen({super.key});

  static const _filters = [
    ('today', 'Today'),
    ('upcoming', 'Upcoming'),
    ('completed', 'Completed'),
    ('cancelled', 'Cancelled'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clinic = ref.watch(activeClinicProvider);
    if (clinic == null) {
      return const Scaffold(
        body: EmptyStateView(
          icon: Icons.event_note_outlined,
          title: 'No Clinic Selected',
          message: 'Create your clinic to manage patient appointments.',
        ),
      );
    }

    final activeFilter = ref.watch(doctorAppointmentsFilterProvider);
    final appointmentsAsync = ref.watch(doctorAppointmentsProvider(clinic.id));
    final dashboardAsync = ref.watch(doctorDashboardProvider(clinic.id));
    final dashboard = dashboardAsync.valueOrNull;
    final repo = ref.read(doctorClinicRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Appointments')),
      body: Column(
        children: [
          if (dashboard != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: CareSevaTheme.elevatedCard(radius: 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            dashboard.session.isAcceptingBookings
                                ? 'Accepting New Bookings'
                                : 'New Bookings Paused',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Daily capacity: ${dashboard.activeBookingsToday} / ${clinic.dailyPatientCapacity}'
                            '${dashboard.capacityReached ? ' (Full)' : ''}',
                            style: TextStyle(
                              fontSize: 12,
                              color: dashboard.capacityReached
                                  ? CareSevaColors.error
                                  : CareSevaColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: dashboard.session.isAcceptingBookings,
                      onChanged: (val) => DoctorQueueActions.run(
                        context,
                        ref,
                        clinic.id,
                        () => repo.setBookingsAccepting(clinic.id, val),
                        successMessage: val
                            ? 'Bookings resumed.'
                            : 'New bookings paused.',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: _filters.map((pair) {
                final (key, label) = pair;
                final selected = activeFilter == key;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(label),
                    selected: selected,
                    selectedColor: CareSevaColors.primarySoft,
                    onSelected: (_) {
                      ref
                          .read(doctorAppointmentsFilterProvider.notifier)
                          .state = key;
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(doctorAppointmentsProvider(clinic.id));
                await ref.read(doctorAppointmentsProvider(clinic.id).future);
              },
              child: appointmentsAsync.when(
                loading: () => const SingleChildScrollView(
                  physics: AlwaysScrollableScrollPhysics(),
                  child: DashboardSkeleton(),
                ),
                error: (error, _) => ListView(
                  children: [
                    ErrorStateView(
                      message: CareSevaErrorMapper.friendlyMessage(error),
                      onRetry: () => ref
                          .invalidate(doctorAppointmentsProvider(clinic.id)),
                    ),
                  ],
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return ListView(
                      children: [
                        EmptyStateView(
                          icon: Icons.event_available_outlined,
                          title: 'No $activeFilter appointments',
                          message:
                              'Appointments booked via your Clinic ID or QR code appear here automatically.',
                        ),
                      ],
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final entry = items[index];
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => DoctorQueueActions.showEntrySheet(
                          context,
                          ref,
                          clinic.id,
                          entry,
                          isPaused: dashboard?.session.isPaused ?? false,
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: CareSevaTheme.elevatedCard(radius: 14),
                          child: Row(
                            children: [
                              Container(
                                width: 52,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: CareSevaColors.primarySoft,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  CareSevaFormatters.tokenNumber(
                                    entry.queueNumber,
                                  ),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: CareSevaColors.primary,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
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
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    const SizedBox(height: 3),
                                    BookingSourceBadge(
                                      source: entry.bookingSource,
                                      compact: true,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${entry.appointmentDate != null ? CareSevaFormatters.dateReadable(entry.appointmentDate!) : 'Today'} • ${CareSevaFormatters.timeOnly(entry.bookingTimestamp)}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                              StatusBadge.appointment(entry.status),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
