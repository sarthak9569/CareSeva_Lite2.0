import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/patient_providers.dart';

class PatientLoginScreen extends ConsumerStatefulWidget {
  const PatientLoginScreen({super.key});

  @override
  ConsumerState<PatientLoginScreen> createState() => _PatientLoginScreenState();
}

class _PatientLoginScreenState extends ConsumerState<PatientLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneCtrl = TextEditingController();
  bool _isSending = false;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isSending = true);
    try {
      final phone = CareSevaFormatters.normalizeIndianMobile(_phoneCtrl.text);
      await ref.read(patientAuthRepositoryProvider).sendOtp(phone);
      if (!mounted) return;
      context.push('/otp', extra: phone);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(CareSevaErrorMapper.friendlyMessage(e)),
          backgroundColor: CareSevaColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileError = ref.watch(patientProfileProvider).error;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 22),
                const CareSevaBrandMark(size: 56),
                const SizedBox(height: 22),
                Text(
                  'Skip the crowded waiting room.',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Connect to your doctor’s Clinical Sanctuary, book your token, and watch your turn live.',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: CareSevaColors.textSecondary,
                      ),
                ),
                if (profileError != null) ...[
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: CareSevaColors.errorSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          CareSevaErrorMapper.friendlyMessage(profileError),
                          style: const TextStyle(color: CareSevaColors.error),
                        ),
                        TextButton(
                          onPressed: () async {
                            await ref
                                .read(patientAuthRepositoryProvider)
                                .signOut();
                            ref.invalidate(patientProfileProvider);
                          },
                          child: const Text('Use another mobile number'),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 30),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: CareSevaTheme.elevatedCard(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Enter your mobile number',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Quick 1-step login with a 6-digit OTP.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 18),
                      TextFormField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        validator: CareSevaValidators.indianMobile,
                        onFieldSubmitted: (_) => _sendOtp(),
                        decoration: const InputDecoration(
                          labelText: 'Mobile Number',
                          hintText: '98765 43210',
                          prefixText: '+91 ',
                          prefixIcon: Icon(Icons.phone_android_rounded),
                        ),
                      ),
                      const SizedBox(height: 18),
                      PrimaryActionButton(
                        label: 'Get OTP',
                        icon: Icons.arrow_forward_rounded,
                        isLoading: _isSending,
                        onPressed: _sendOtp,
                      ),
                    ],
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
