import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers/doctor_providers.dart';
import 'core/router/doctor_router.dart';

class CareSevaDoctorApp extends ConsumerStatefulWidget {
  const CareSevaDoctorApp({super.key});

  @override
  ConsumerState<CareSevaDoctorApp> createState() => _CareSevaDoctorAppState();
}

class _CareSevaDoctorAppState extends ConsumerState<CareSevaDoctorApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Refresh authoritative clinic & queue state when returning to foreground.
      final clinicId = ref.read(activeClinicIdProvider);
      if (clinicId != null) {
        ref.invalidate(doctorDashboardProvider(clinicId));
        ref.invalidate(doctorQueueListProvider(clinicId));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(doctorRouterProvider);
    return MaterialApp.router(
      title: 'CareSeva Doctor',
      debugShowCheckedModeBanner: false,
      theme: CareSevaTheme.light(),
      routerConfig: router,
    );
  }
}
