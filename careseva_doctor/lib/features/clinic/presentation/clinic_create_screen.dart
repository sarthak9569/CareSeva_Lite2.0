import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/doctor_providers.dart';
import 'clinic_form_fields.dart';

class ClinicCreateScreen extends ConsumerStatefulWidget {
  const ClinicCreateScreen({super.key});

  @override
  ConsumerState<ClinicCreateScreen> createState() => _ClinicCreateScreenState();
}

class _ClinicCreateScreenState extends ConsumerState<ClinicCreateScreen> {
  bool _isSaving = false;
  bool _created = false;

  Future<void> _create(ClinicFormData data) async {
    if (_isSaving || _created) return;
    setState(() => _isSaving = true);
    try {
      final clinic = await ref
          .read(doctorClinicRepositoryProvider)
          .createClinic(
            clinicName: data.clinicName,
            doctorDisplayName: data.doctorDisplayName,
            specialization: data.specialization,
            clinicAddress: data.clinicAddress,
            city: data.city,
            state: data.state,
            pincode: data.pincode,
            contactNumber: data.contactNumber,
            consultationStartTime:
                CareSevaFormatters.timeOfDayToSql(data.startTime),
            consultationEndTime: CareSevaFormatters.timeOfDayToSql(data.endTime),
            workingDays: data.workingDays,
            averageConsultationDuration: data.averageConsultationDuration,
            dailyPatientCapacity: data.dailyPatientCapacity,
          );

      _created = true;
      ref.read(selectedClinicIdOverrideProvider.notifier).state = clinic.id;
      ref.invalidate(doctorAccountProvider);
      await ref.read(doctorAccountProvider.future);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Clinic created! Your Clinic ID is ${clinic.clinicCode}'),
          backgroundColor: CareSevaColors.success,
        ),
      );
      context.go('/clinic/qr');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(CareSevaErrorMapper.friendlyMessage(e)),
          backgroundColor: CareSevaColors.error,
        ),
      );
    } finally {
      if (mounted && !_created) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(doctorAccountProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Create Your Digital Clinic')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: CareSevaColors.primarySoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.qr_code_2_rounded, color: CareSevaColors.primary),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Once created, we automatically generate your unique Clinic ID, QR code, and shareable joining link.',
                        style: TextStyle(
                          fontSize: 13,
                          color: CareSevaColors.primaryDark,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              ClinicFormWidget(
                submitLabel: 'Create Clinic & Generate QR',
                isSubmitting: _isSaving,
                defaultDoctorName: account?.profile?.fullName ?? '',
                defaultSpecialization: account?.doctor?.specialization ?? '',
                defaultPhone: account?.profile?.mobileNumber ?? '',
                onSubmit: _create,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
