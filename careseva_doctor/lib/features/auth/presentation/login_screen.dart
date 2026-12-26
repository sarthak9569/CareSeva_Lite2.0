import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/doctor_providers.dart';

class DoctorLoginScreen extends ConsumerStatefulWidget {
  const DoctorLoginScreen({super.key});

  @override
  ConsumerState<DoctorLoginScreen> createState() => _DoctorLoginScreenState();
}

class _DoctorLoginScreenState extends ConsumerState<DoctorLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  bool _isSending = false;

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isSending = true);
    try {
      final phone =
          CareSevaFormatters.normalizeIndianMobile(_phoneController.text);
      await ref.read(doctorAuthRepositoryProvider).sendOtp(phone);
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
    final accountError = ref.watch(doctorAccountProvider).error;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 18),
                const CareSevaBrandMark(size: 56),
                const SizedBox(height: 22),
                Text(
                  'CareSeva Doctor',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Create your digital clinic, generate a QR code, and run a calm real-time patient queue from your phone.',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: CareSevaColors.textSecondary,
                      ),
                ),
                if (accountError != null) ...[
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: CareSevaColors.errorSoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: CareSevaColors.error.withAlpha(60),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          CareSevaErrorMapper.friendlyMessage(accountError),
                          style: const TextStyle(
                            color: CareSevaColors.error,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: () async {
                            await ref
                                .read(doctorAuthRepositoryProvider)
                                .signOut();
                            ref.invalidate(doctorAccountProvider);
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
                        'Sign in or Register',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'We will send a 6-digit OTP to verify your mobile number.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 18),
                      TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        validator: CareSevaValidators.indianMobile,
                        textInputAction: TextInputAction.done,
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
                        label: 'Send Verification OTP',
                        icon: Icons.sms_outlined,
                        isLoading: _isSending,
                        onPressed: _sendOtp,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const _TrustPoints(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TrustPoints extends StatelessWidget {
  const _TrustPoints();

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.qr_code_2_rounded, 'Instant Clinic ID & scannable QR code'),
      (Icons.sync_rounded, 'Real-time queue synced with every patient'),
      (Icons.verified_user_outlined, 'Private per-clinic patient data protection'),
    ];
    return Column(
      children: [
        for (final (icon, text) in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Icon(icon, size: 19, color: CareSevaColors.secondary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    style: const TextStyle(
                      fontSize: 13,
                      color: CareSevaColors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
