import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/patient_providers.dart';

class PatientSplashScreen extends ConsumerWidget {
  const PatientSplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(patientProfileProvider);

    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CareSevaBrandMark(size: 72),
            const SizedBox(height: 18),
            Text(
              'CareSeva Lite',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Track your clinic turn from anywhere.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 28),
            if (profile.hasError)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  children: [
                    Text(
                      CareSevaErrorMapper.friendlyMessage(profile.error!),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: CareSevaColors.error),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => ref.invalidate(patientProfileProvider),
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
