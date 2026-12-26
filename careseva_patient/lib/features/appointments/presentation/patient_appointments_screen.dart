import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/patient_providers.dart';

class PatientAppointmentsScreen extends ConsumerWidget {
  const PatientAppointmentsScreen({super.key});

  static const _filters = [
    ('all', 'All'),
    ('active', 'Active'),
    ('completed', 'Completed'),
    ('cancelled', 'Cancelled'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeFilter = ref.watch(patientAppointmentsFilterProvider);
    final listAsync = ref.watch(patientAppointmentsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('My Appointments')),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: _filters.map((pair) {
                final (key, label) = pair;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(label),
                    selected: activeFilter == key,
                    selectedColor: CareSevaColors.primarySoft,
                    onSelected: (_) {
                      ref
                          .read(patientAppointmentsFilterProvider.notifier)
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
                ref.invalidate(patientAppointmentsProvider);
                await ref.read(patientAppointmentsProvider.future);
              },
              child: listAsync.when(
                loading: () => const SingleChildScrollView(
                  physics: AlwaysScrollableScrollPhysics(),
                  child: DashboardSkeleton(),
                ),
                error: (error, _) => ListView(
                  children: [
                    ErrorStateView(
                      message: CareSevaErrorMapper.friendlyMessage(error),
                      onRetry: () =>
                          ref.invalidate(patientAppointmentsProvider),
                    ),
                  ],
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return ListView(
                      children: [
                        EmptyStateView(
                          icon: Icons.confirmation_number_outlined,
                          title: 'No appointments yet',
                          message:
                              'Connect to a clinic using its ID or QR code to book your turn.',
                          actionLabel: 'Find a Clinic',
                          onAction: () => context.go('/home'),
                        ),
                      ],
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final appt = items[index];
                      return InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => appt.status.isActive
                            ? context.push('/sanctuary/${appt.clinicId}/track')
                            : context.push('/sanctuary/${appt.clinicId}'),
                        child: Container(
                          padding: const EdgeInsets.all(15),
                          decoration: CareSevaTheme.elevatedCard(radius: 16),
                          child: Row(
                            children: [
                              Container(
                                width: 52,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: appt.status.isActive
                                      ? CareSevaColors.primary
                                      : CareSevaColors.surfaceMuted,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  CareSevaFormatters.tokenNumber(
                                    appt.queueNumber,
                                  ),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: appt.status.isActive
                                        ? Colors.white
                                        : CareSevaColors.textPrimary,
                                    fontFeatures: const [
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
                                      appt.clinicName,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    Text(
                                      '${appt.doctorDisplayName} • ${CareSevaFormatters.dateReadable(appt.appointmentDate)}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium,
                                    ),
                                    if (appt.status ==
                                        AppointmentStatus.waiting)
                                      Text(
                                        'Now ${CareSevaFormatters.tokenNumber(appt.currentQueueNumber)} • ${appt.patientsAhead} ahead • ${CareSevaFormatters.estimatedWait(appt.estimatedWaitMinutes)}*',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: CareSevaColors.primary,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              StatusBadge.appointment(appt.status),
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
