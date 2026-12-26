import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/doctor_providers.dart';

class DoctorSplashScreen extends ConsumerWidget {
  const DoctorSplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(doctorAccountProvider);

    return Scaffold(
      backgroundColor: CareSevaColors.background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CareSevaBrandMark(size: 72),
            const SizedBox(height: 18),
            Text(
              'CareSeva Doctor',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Digital Clinic & Live Queue Console',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 28),
            if (account.hasError)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  children: [
                    Text(
                      CareSevaErrorMapper.friendlyMessage(account.error!),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: CareSevaColors.error),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => ref.invalidate(doctorAccountProvider),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              )
            else
              const SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 2.6),
              ),
          ],
        ),
      ),
    );
  }
}
