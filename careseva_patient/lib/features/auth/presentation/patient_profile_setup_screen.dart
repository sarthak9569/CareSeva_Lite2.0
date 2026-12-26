import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/patient_providers.dart';

class PatientProfileSetupScreen extends ConsumerStatefulWidget {
  const PatientProfileSetupScreen({this.isEditing = false, super.key});

  final bool isEditing;

  @override
  ConsumerState<PatientProfileSetupScreen> createState() =>
      _PatientProfileSetupScreenState();
}

class _PatientProfileSetupScreenState
    extends ConsumerState<PatientProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  String? _gender;
  DateTime? _dob;
  bool _isSaving = false;
  bool _prefilled = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _prefill() {
    if (_prefilled) return;
    _prefilled = true;
    final profile = ref.read(patientProfileProvider).valueOrNull;
    if (profile != null) {
      _nameCtrl.text = profile.fullName;
      _gender = profile.gender;
      _dob = profile.dateOfBirth;
    }
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 28),
      firstDate: DateTime(1920),
      lastDate: now,
    );
    if (picked != null) {
      setState(() => _dob = picked);
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isSaving = true);
    try {
      final repo = ref.read(patientAuthRepositoryProvider);
      final phone = repo.currentUser?.phone ??
          ref.read(patientProfileProvider).valueOrNull?.mobileNumber ??
          '';

      await repo.upsertPatientProfile(
        fullName: _nameCtrl.text,
        mobileNumber: phone,
        gender: _gender,
        dateOfBirth: _dob,
      );

      ref.invalidate(patientProfileProvider);
      if (!mounted) return;
      if (widget.isEditing) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile updated.')),
        );
        context.pop();
      }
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
    _prefill();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit Profile' : 'Quick Setup'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!widget.isEditing) ...[
                  Text(
                    'What should the doctor call you?',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Just your name is required. Everything else is optional.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 22),
                ],
                TextFormField(
                  controller: _nameCtrl,
                  validator: CareSevaValidators.fullName,
                  decoration: const InputDecoration(
                    labelText: 'Full Name *',
                    hintText: 'Rajesh Kumar',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _gender,
                  decoration: const InputDecoration(
                    labelText: 'Gender (optional)',
                    prefixIcon: Icon(Icons.wc_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'male', child: Text('Male')),
                    DropdownMenuItem(value: 'female', child: Text('Female')),
                    DropdownMenuItem(value: 'other', child: Text('Other')),
                    DropdownMenuItem(
                      value: 'prefer_not_to_say',
                      child: Text('Prefer not to say'),
                    ),
                  ],
                  onChanged: (val) => setState(() => _gender = val),
                ),
                const SizedBox(height: 14),
                InkWell(
                  borderRadius: BorderRadius.circular(CareSevaTheme.radiusMd),
                  onTap: _pickDob,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Date of Birth (optional)',
                      prefixIcon: Icon(Icons.cake_outlined),
                    ),
                    child: Text(
                      _dob != null
                          ? '${_dob!.day.toString().padLeft(2, '0')}/${_dob!.month.toString().padLeft(2, '0')}/${_dob!.year}'
                          : 'Select date',
                      style: TextStyle(
                        color: _dob != null
                            ? CareSevaColors.textPrimary
                            : CareSevaColors.textTertiary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                PrimaryActionButton(
                  label: widget.isEditing ? 'Save Changes' : 'Continue',
                  isLoading: _isSaving,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
