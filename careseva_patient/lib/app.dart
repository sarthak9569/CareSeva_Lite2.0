import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers/patient_providers.dart';
import 'core/router/patient_router.dart';

class CareSevaPatientApp extends ConsumerStatefulWidget {
  const CareSevaPatientApp({super.key});

  @override
  ConsumerState<CareSevaPatientApp> createState() => _CareSevaPatientAppState();
}

class _CareSevaPatientAppState extends ConsumerState<CareSevaPatientApp>
    with WidgetsBindingObserver {
  final _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(ref.read(queueAlertServiceProvider).initialize());
    _initDeepLinks();
  }

  Future<void> _initDeepLinks() async {
    try {
      final initial = await _appLinks.getInitialLink();
      if (initial != null) _handleIncomingUri(initial);
    } catch (_) {
      // Ignore platform deep-link read failures during cold boot.
    }

    _linkSub = _appLinks.uriLinkStream.listen(
      _handleIncomingUri,
      onError: (_) {},
    );
  }

  void _handleIncomingUri(Uri uri) {
    final trackingToken = TrackingTokenParser.extract(uri.toString());
    if (trackingToken != null) {
      ref.read(pendingDeepLinkTrackingTokenProvider.notifier).state =
          trackingToken;
      _consumePendingDeepLinkIfReady();
      return;
    }

    final code = ClinicCodeParser.extract(uri.toString());
    if (code == null) return;
    ref.read(pendingDeepLinkClinicCodeProvider.notifier).state = code;
    _consumePendingDeepLinkIfReady();
  }

  Future<void> _consumePendingDeepLinkIfReady() async {
    final profile = ref.read(patientProfileProvider).valueOrNull;
    if (profile == null) return;

    final trackingToken = ref.read(pendingDeepLinkTrackingTokenProvider);
    if (trackingToken != null) {
      ref.read(pendingDeepLinkTrackingTokenProvider.notifier).state = null;
      ref.read(patientRouterProvider).go('/track-token/$trackingToken');
      return;
    }

    final code = ref.read(pendingDeepLinkClinicCodeProvider);
    if (code == null) return;

    ref.read(pendingDeepLinkClinicCodeProvider.notifier).state = null;
    try {
      final sanctuary =
          await ref.read(patientClinicRepositoryProvider).joinClinic(code);
      ref.invalidate(joinedClinicsProvider);
      ref.read(patientRouterProvider).go('/sanctuary/${sanctuary.clinic.id}');
    } catch (_) {
      // Fallback: let the user retry cleanly from Home / Enter ID screen.
      ref.read(patientRouterProvider).go('/join/id?code=$code');
    }
  }

  @override
  void dispose() {
    _linkSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(patientAppointmentsProvider);
      ref.invalidate(joinedClinicsProvider);
      final activeSanctuary = ref.read(activeSanctuaryClinicIdProvider);
      if (activeSanctuary != null) {
        ref.invalidate(sanctuaryStateProvider(activeSanctuary));
      }
      ref.invalidate(walkInTrackingProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Attempt deep-link handoff as soon as profile loads after login.
    ref.listen<AsyncValue<UserProfile?>>(patientProfileProvider, (_, next) {
      if (next.valueOrNull != null) {
        _consumePendingDeepLinkIfReady();
      }
    });

    // Keep Realtime & alert evaluation active for every waiting booking across tabs.
    final appointments = ref.watch(patientAppointmentsProvider).valueOrNull;
    if (appointments != null) {
      final activeClinicIds = appointments
          .where((a) => a.status == AppointmentStatus.waiting)
          .map((a) => a.clinicId)
          .toSet();
      for (final clinicId in activeClinicIds) {
        ref.watch(patientSanctuaryRealtimeProvider(clinicId));
        ref.watch(sanctuaryStateProvider(clinicId));
      }
    }

    final router = ref.watch(patientRouterProvider);
    return MaterialApp.router(
      title: 'CareSeva Patient',
      debugShowCheckedModeBanner: false,
      theme: CareSevaTheme.light(seedColor: CareSevaColors.primary),
      routerConfig: router,
    );
  }
}
