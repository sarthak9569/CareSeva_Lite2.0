import 'dart:async';

import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/doctor_providers.dart';

class DoctorOtpVerificationScreen extends ConsumerStatefulWidget {
  const DoctorOtpVerificationScreen({
    required this.mobileNumber,
    super.key,
  });

  final String mobileNumber;

  @override
  ConsumerState<DoctorOtpVerificationScreen> createState() =>
      _DoctorOtpVerificationScreenState();
}

class _DoctorOtpVerificationScreenState
    extends ConsumerState<DoctorOtpVerificationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otpController = TextEditingController();
  bool _isVerifying = false;
  int _resendSeconds = 30;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _resendSeconds = 30);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds -= 1);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isVerifying = true);
    try {
      await ref.read(doctorAuthRepositoryProvider).verifyOtp(
            mobileNumber: widget.mobileNumber,
            otp: _otpController.text,
          );
      ref.invalidate(doctorAccountProvider);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(CareSevaErrorMapper.friendlyMessage(e)),
          backgroundColor: CareSevaColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _resend() async {
    try {
      await ref.read(doctorAuthRepositoryProvider).sendOtp(widget.mobileNumber);
      _startTimer();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('A new OTP has been sent.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(CareSevaErrorMapper.friendlyMessage(e)),
          backgroundColor: CareSevaColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
        title: const Text('Verify Mobile'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Enter 6-digit code',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  'Sent to ${widget.mobileNumber}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _otpController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  validator: CareSevaValidators.otpCode,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 10,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                  decoration: const InputDecoration(
                    hintText: '• • • • • •',
                    counterText: '',
                  ),
                  onFieldSubmitted: (_) => _verify(),
                ),
                const SizedBox(height: 20),
                PrimaryActionButton(
                  label: 'Verify & Continue',
                  isLoading: _isVerifying,
                  onPressed: _verify,
                ),
                const SizedBox(height: 16),
                Center(
                  child: _resendSeconds > 0
                      ? Text(
                          'Resend code in ${_resendSeconds}s',
                          style: Theme.of(context).textTheme.bodyMedium,
                        )
                      : TextButton(
                          onPressed: _resend,
                          child: const Text('Resend OTP'),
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
