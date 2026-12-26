import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/doctor_providers.dart';

class WalkInRegistrationScreen extends ConsumerStatefulWidget {
  const WalkInRegistrationScreen({super.key});

  @override
  ConsumerState<WalkInRegistrationScreen> createState() =>
      _WalkInRegistrationScreenState();
}

class _WalkInRegistrationScreenState
    extends ConsumerState<WalkInRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final String _idempotencyKey = IdempotencyKeyGenerator.generate();
  String? _gender;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _ageCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(ClinicInfo clinic) async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSubmitting = true);
    try {
      final ageText = _ageCtrl.text.trim();
      final ticket = await ref
          .read(doctorClinicRepositoryProvider)
          .registerWalkInPatient(
            clinicId: clinic.id,
            fullName: _nameCtrl.text,
            mobileNumber: _mobileCtrl.text,
            age: ageText.isEmpty ? null : int.parse(ageText),
            gender: _gender,
            notes: _notesCtrl.text,
            idempotencyKey: _idempotencyKey,
          );

      ref.invalidate(doctorDashboardProvider(clinic.id));
      ref.invalidate(doctorQueueListProvider(clinic.id));
      ref.invalidate(doctorAppointmentsProvider(clinic.id));

      if (!mounted) return;
      context.pushReplacement('/queue/walk-in/ticket', extra: ticket);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(CareSevaErrorMapper.friendlyMessage(e)),
          backgroundColor: CareSevaColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final clinic = ref.watch(activeClinicProvider);
    if (clinic == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Add Walk-in Patient')),
        body: const EmptyStateView(
          icon: Icons.directions_walk_rounded,
          title: 'No Clinic Selected',
          message: 'Create your clinic before registering walk-in patients.',
        ),
      );
    }

    final dashboard = ref.watch(doctorDashboardProvider(clinic.id)).valueOrNull;
    final canAccept = dashboard == null ||
        (dashboard.clinic.isOpen &&
            dashboard.session.isAcceptingBookings &&
            !dashboard.capacityReached);

    String warningMessage() {
      if (dashboard == null) return '';
      if (!dashboard.clinic.isOpen) {
        return 'Clinic is currently closed. Open the clinic on the Dashboard to register walk-in patients.';
      }
      if (!dashboard.session.isAcceptingBookings) {
        return 'New bookings are currently paused. Resume bookings before adding a walk-in patient.';
      }
      if (dashboard.capacityReached) {
        return 'Today’s daily patient capacity (${clinic.dailyPatientCapacity}) has been reached.';
      }
      return '';
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Add Walk-in Patient')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: CareSevaColors.secondarySoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.directions_walk_rounded,
                        color: CareSevaColors.secondary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Unified Live Queue',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: CareSevaColors.secondary,
                              ),
                            ),
                            Text(
                              'Assigns the next FIFO queue number shared with online bookings at ${clinic.clinicName}.',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: CareSevaColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (!canAccept) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: CareSevaColors.errorSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          color: CareSevaColors.error,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            warningMessage(),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: CareSevaColors.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                const BookingSourceBadge(source: BookingSource.walkIn),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  validator: CareSevaValidators.fullName,
                  decoration: const InputDecoration(
                    labelText: 'Patient Full Name *',
                    hintText: 'Ramesh Kumar',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _mobileCtrl,
                  keyboardType: TextInputType.phone,
                  validator: CareSevaValidators.optionalIndianMobile,
                  decoration: const InputDecoration(
                    labelText: 'Mobile Number (optional)',
                    hintText: '98765 43210',
                    prefixText: '+91 ',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _ageCtrl,
                        keyboardType: TextInputType.number,
                        validator: CareSevaValidators.optionalAge,
                        decoration: const InputDecoration(
                          labelText: 'Age (optional)',
                          hintText: '35',
                          prefixIcon: Icon(Icons.cake_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _gender,
                        decoration: const InputDecoration(
                          labelText: 'Gender (optional)',
                        ),
                        items: const [
                          DropdownMenuItem(value: 'male', child: Text('Male')),
                          DropdownMenuItem(
                            value: 'female',
                            child: Text('Female'),
                          ),
                          DropdownMenuItem(
                            value: 'other',
                            child: Text('Other'),
                          ),
                          DropdownMenuItem(
                            value: 'prefer_not_to_say',
                            child: Text('Prefer not'),
                          ),
                        ],
                        onChanged: (v) => setState(() => _gender = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  maxLength: 140,
                  decoration: const InputDecoration(
                    labelText: 'Visit Note (optional)',
                    hintText: 'Fever, follow-up, toothache…',
                    prefixIcon: Icon(Icons.notes_rounded),
                  ),
                ),
                const SizedBox(height: 24),
                PrimaryActionButton(
                  label: 'Register & Generate Ticket',
                  icon: Icons.confirmation_number_outlined,
                  backgroundColor: CareSevaColors.secondary,
                  isLoading: _isSubmitting,
                  onPressed: canAccept ? () => _submit(clinic) : null,
                ),
                const SizedBox(height: 10),
                const Text(
                  'No CareSeva Patient account is required or created for walk-in registrations.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: CareSevaColors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
