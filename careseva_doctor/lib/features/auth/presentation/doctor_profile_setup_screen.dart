import 'dart:typed_data';

import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/providers/doctor_providers.dart';

class DoctorProfileSetupScreen extends ConsumerStatefulWidget {
  const DoctorProfileSetupScreen({this.isEditing = false, super.key});

  final bool isEditing;

  @override
  ConsumerState<DoctorProfileSetupScreen> createState() =>
      _DoctorProfileSetupScreenState();
}

class _DoctorProfileSetupScreenState
    extends ConsumerState<DoctorProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _specCtrl = TextEditingController();
  final _qualCtrl = TextEditingController();
  final _regCtrl = TextEditingController();

  Uint8List? _avatarBytes;
  String _avatarExt = 'jpg';
  String? _existingAvatarUrl;
  bool _isSaving = false;
  bool _initialized = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _specCtrl.dispose();
    _qualCtrl.dispose();
    _regCtrl.dispose();
    super.dispose();
  }

  void _prefill() {
    if (_initialized) return;
    _initialized = true;
    final account = ref.read(doctorAccountProvider).valueOrNull;
    if (account?.profile != null) {
      _nameCtrl.text = account!.profile!.fullName;
      _emailCtrl.text = account.profile!.email ?? '';
    }
    if (account?.doctor != null) {
      _specCtrl.text = account!.doctor!.specialization;
      _qualCtrl.text = account.doctor!.qualification ?? '';
      _regCtrl.text = account.doctor!.registrationNumber ?? '';
      _existingAvatarUrl = account.doctor!.profileImage;
    }
  }

  Future<void> _pickAvatar() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 720,
      imageQuality: 82,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
    setState(() {
      _avatarBytes = bytes;
      _avatarExt = ext;
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isSaving = true);
    try {
      final repo = ref.read(doctorAuthRepositoryProvider);
      final phone = repo.currentUser?.phone ??
          ref.read(doctorAccountProvider).valueOrNull?.profile?.mobileNumber ??
          '';
      String? imageUrl = _existingAvatarUrl;

      if (_avatarBytes != null) {
        imageUrl = await repo.uploadAvatar(
          bytes: _avatarBytes!,
          extension: _avatarExt,
        );
      }

      await repo.upsertDoctorProfile(
        fullName: _nameCtrl.text,
        mobileNumber: phone,
        specialization: _specCtrl.text,
        qualification: _qualCtrl.text,
        email: _emailCtrl.text,
        registrationNumber: _regCtrl.text,
        profileImageUrl: imageUrl,
      );

      ref.invalidate(doctorAccountProvider);
      if (!mounted) return;
      if (widget.isEditing) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Doctor profile updated.')),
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
    final phone =
        ref.read(doctorAuthRepositoryProvider).currentUser?.phone ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isEditing ? 'Edit Doctor Profile' : 'Doctor Profile',
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!widget.isEditing) ...[
                  Text(
                    'Tell patients who you are',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'This profile appears inside your clinic’s Clinical Sanctuary.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 20),
                ],
                Center(
                  child: GestureDetector(
                    onTap: _pickAvatar,
                    child: Stack(
                      children: [
                        CircleAvatar(
                          radius: 44,
                          backgroundColor: CareSevaColors.primarySoft,
                          backgroundImage: _avatarBytes != null
                              ? MemoryImage(_avatarBytes!)
                              : (_existingAvatarUrl != null &&
                                      _existingAvatarUrl!.isNotEmpty
                                  ? NetworkImage(_existingAvatarUrl!)
                                      as ImageProvider
                                  : null),
                          child: (_avatarBytes == null &&
                                  (_existingAvatarUrl == null ||
                                      _existingAvatarUrl!.isEmpty))
                              ? const Icon(
                                  Icons.person_rounded,
                                  size: 42,
                                  color: CareSevaColors.primary,
                                )
                              : null,
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: const BoxDecoration(
                              color: CareSevaColors.primary,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.camera_alt_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _nameCtrl,
                  validator: CareSevaValidators.fullName,
                  decoration: const InputDecoration(
                    labelText: 'Full Name *',
                    hintText: 'Dr. Anjali Sharma',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  initialValue: phone,
                  enabled: false,
                  decoration: const InputDecoration(
                    labelText: 'Verified Mobile Number',
                    prefixIcon: Icon(Icons.verified_user_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _specCtrl,
                  validator: (v) => CareSevaValidators.requiredText(
                    v,
                    label: 'Medical specialization',
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Medical Specialization *',
                    hintText: 'General Physician, Pediatrician, Dentist…',
                    prefixIcon: Icon(Icons.medical_services_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _qualCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Qualification (optional)',
                    hintText: 'MBBS, MD',
                    prefixIcon: Icon(Icons.school_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  validator: CareSevaValidators.optionalEmail,
                  decoration: const InputDecoration(
                    labelText: 'Email (optional)',
                    hintText: 'doctor@clinic.in',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _regCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Medical Registration No. (optional)',
                    prefixIcon: Icon(Icons.assignment_ind_outlined),
                  ),
                ),
                const SizedBox(height: 26),
                PrimaryActionButton(
                  label: widget.isEditing
                      ? 'Save Changes'
                      : 'Continue to Clinic Setup',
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
