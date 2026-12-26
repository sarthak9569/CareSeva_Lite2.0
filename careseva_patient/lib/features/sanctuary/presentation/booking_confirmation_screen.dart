import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class BookingConfirmationScreen extends StatelessWidget {
  const BookingConfirmationScreen({required this.confirmation, super.key});

  final BookingConfirmation confirmation;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Booking Confirmed'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: CareSevaColors.successSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  size: 40,
                  color: CareSevaColors.success,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'You’re in the queue!',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 4),
              Text(
                confirmation.clinicName,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: CareSevaColors.textSecondary,
                    ),
              ),
              const SizedBox(height: 24),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: CareSevaTheme.elevatedCard(radius: 22),
                child: Column(
                  children: [
                    const Text(
                      'YOUR QUEUE NUMBER',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: CareSevaColors.textTertiary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      CareSevaFormatters.tokenNumber(confirmation.queueNumber),
                      style: const TextStyle(
                        fontSize: 54,
                        fontWeight: FontWeight.w800,
                        color: CareSevaColors.primary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const Divider(height: 28),
                    _Row('Doctor', confirmation.doctorName),
                    const SizedBox(height: 10),
                    _Row('Patient', confirmation.patientName),
                    const SizedBox(height: 10),
                    _Row(
                      'Date',
                      CareSevaFormatters.dateReadable(
                        confirmation.appointmentDate,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _Row(
                      'Currently Consulting',
                      CareSevaFormatters.tokenNumber(
                        confirmation.currentQueueNumber,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _Row('Patients Ahead', '${confirmation.patientsAhead}'),
                    const SizedBox(height: 10),
                    _Row(
                      'Estimated Wait*',
                      CareSevaFormatters.estimatedWait(
                        confirmation.estimatedWaitMinutes,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                '*Estimated wait is approximate and updates automatically as the queue moves.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: CareSevaColors.textTertiary,
                ),
              ),
              const SizedBox(height: 24),
              PrimaryActionButton(
                label: 'Track Live Queue',
                icon: Icons.radar_rounded,
                onPressed: () =>
                    context.go('/sanctuary/${confirmation.clinicId}/track'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () =>
                    context.go('/sanctuary/${confirmation.clinicId}'),
                child: const Text('Back to Clinical Sanctuary'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13.5,
            color: CareSevaColors.textSecondary,
          ),
        ),
        const Spacer(),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: CareSevaColors.textPrimary,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
