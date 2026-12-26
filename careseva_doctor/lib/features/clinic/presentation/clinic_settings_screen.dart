import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/doctor_providers.dart';
import 'clinic_form_fields.dart';

class ClinicSettingsScreen extends ConsumerStatefulWidget {
  const ClinicSettingsScreen({super.key});

  @override
  ConsumerState<ClinicSettingsScreen> createState() =>
      _ClinicSettingsScreenState();
}

class _ClinicSettingsScreenState extends ConsumerState<ClinicSettingsScreen> {
  bool _isSaving = false;

  Future<void> _save(ClinicInfo clinic, ClinicFormData data) async {
    setState(() => _isSaving = true);
    try {
      await ref.read(doctorClinicRepositoryProvider).updateClinicSettings(
            clinicId: clinic.id,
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

      ref.invalidate(doctorAccountProvider);
      ref.invalidate(doctorDashboardProvider(clinic.id));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Clinic settings updated.'),
          backgroundColor: CareSevaColors.success,
        ),
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(CareSevaErrorMapper.friendlyMessage(e)),
          backgroundColor: CareSevaColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final clinic = ref.watch(activeClinicProvider);
    if (clinic == null) {
      return const Scaffold(
        body: EmptyStateView(
          icon: Icons.local_hospital_outlined,
          title: 'No clinic found',
          message: 'Please create a clinic first.',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Clinic Settings')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ClinicFormWidget(
            initialClinic: clinic,
            submitLabel: 'Save Clinic Settings',
            isSubmitting: _isSaving,
            onSubmit: (data) => _save(clinic, data),
          ),
        ),
      ),
    );
  }
}
