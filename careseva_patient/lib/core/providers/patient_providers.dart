import 'dart:async';
import 'dart:math';

import 'package:careseva_core/careseva_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/data/patient_auth_repository.dart';
import '../../features/sanctuary/data/patient_clinic_repository.dart';
import '../services/queue_alert_service.dart';

final queueAlertServiceProvider = Provider<QueueAlertService>(
  (ref) => QueueAlertService(),
);

final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

final patientAuthRepositoryProvider = Provider<PatientAuthRepository>(
  (ref) => PatientAuthRepository(ref.watch(supabaseClientProvider)),
);

final patientClinicRepositoryProvider = Provider<PatientClinicRepository>(
  (ref) => PatientClinicRepository(ref.watch(supabaseClientProvider)),
);

final patientAuthStateStreamProvider = StreamProvider<AuthState>((ref) {
  return ref.watch(patientAuthRepositoryProvider).onAuthStateChange;
});

final patientProfileProvider = FutureProvider<UserProfile?>((ref) async {
  ref.watch(patientAuthStateStreamProvider);
  return ref.watch(patientAuthRepositoryProvider).loadProfile();
});

final pendingDeepLinkClinicCodeProvider = StateProvider<String?>((ref) => null);
final pendingDeepLinkTrackingTokenProvider =
    StateProvider<String?>((ref) => null);
final activeSanctuaryClinicIdProvider = StateProvider<String?>((ref) => null);
final patientLastSyncedAtProvider = StateProvider<DateTime?>((ref) => null);

/// Maps clinicId -> active walk-in tracking tokens so Realtime invalidates only
/// the relevant tracking screen instead of the entire provider family.
final activeTrackingTokensByClinicProvider =
    StateProvider<Map<String, Set<String>>>((ref) => const {});

final joinedClinicsProvider =
    FutureProvider<List<JoinedClinicSummary>>((ref) async {
  final profile = ref.watch(patientProfileProvider).valueOrNull;
  if (profile == null) return [];
  return ref.watch(patientClinicRepositoryProvider).getJoinedClinics();
});

final sanctuaryStateProvider =
    FutureProvider.family<SanctuaryState, String>((ref, clinicId) async {
  final state = await ref
      .watch(patientClinicRepositoryProvider)
      .getSanctuaryState(clinicId);
  ref.read(patientLastSyncedAtProvider.notifier).state = DateTime.now();

  final myAppt = state.myAppointment;
  if (myAppt != null) {
    unawaited(
      ref.read(queueAlertServiceProvider).checkAndNotifyNextInLine(
            alertKey: QueueAlertEvaluator.keyForOnline(
              appointmentId: myAppt.id,
              queueNumber: myAppt.queueNumber,
            ),
            clinicName: state.clinic.clinicName,
            currentQueueNumber: state.queue.currentQueueNumber,
            myQueueNumber: myAppt.queueNumber,
            estimatedWaitMinutes: myAppt.estimatedWaitMinutes,
            status: myAppt.status,
            patientsAhead: myAppt.patientsAhead,
            isSomeoneConsulting: state.queue.isSomeoneConsulting,
          ),
    );
  }
  return state;
});

final walkInTrackingProvider =
    FutureProvider.family<WalkInTrackingState, String>((ref, token) async {
  final state = await ref
      .watch(patientClinicRepositoryProvider)
      .trackWalkInByToken(token);
  ref.read(patientLastSyncedAtProvider.notifier).state = DateTime.now();
  final current = ref.read(activeTrackingTokensByClinicProvider);
  final existingSet = {...(current[state.clinicId] ?? const <String>{}), token};
  if (!(current[state.clinicId]?.contains(token) ?? false)) {
    ref.read(activeTrackingTokensByClinicProvider.notifier).state = {
      ...current,
      state.clinicId: existingSet,
    };
  }

  unawaited(
    ref.read(queueAlertServiceProvider).checkAndNotifyNextInLine(
          alertKey: QueueAlertEvaluator.keyForWalkIn(
            trackingToken: state.trackingToken,
            queueNumber: state.queueNumber,
          ),
          clinicName: state.clinicName,
          currentQueueNumber: state.currentQueueNumber,
          myQueueNumber: state.queueNumber,
          estimatedWaitMinutes: state.estimatedWaitMinutes,
          status: state.status,
          patientsAhead: state.patientsAhead,
          isSomeoneConsulting: state.isSomeoneConsulting,
        ),
  );
  return state;
});

final patientAppointmentsFilterProvider =
    StateProvider<String>((ref) => 'all');

final patientAppointmentsProvider =
    FutureProvider<List<PatientAppointmentRecord>>((ref) async {
  final profile = ref.watch(patientProfileProvider).valueOrNull;
  if (profile == null) return [];
  final filter = ref.watch(patientAppointmentsFilterProvider);
  return ref
      .watch(patientClinicRepositoryProvider)
      .getAppointments(filter: filter);
});

/// Subscribes ONLY to zero-PII aggregate `queue_sessions` for the clinic
/// AND the authenticated patient's OWN rows in `appointments`.
/// Features exponential-backoff reconnect, fallback polling when degraded,
/// scoped invalidation, and explicit channel disposal.
class PatientSanctuaryRealtimeNotifier extends StateNotifier<LiveSyncState> {
  PatientSanctuaryRealtimeNotifier(this._ref, this._clinicId)
      : super(LiveSyncState.connecting) {
    _subscribe();
  }

  final Ref _ref;
  final String _clinicId;
  RealtimeChannel? _channel;
  Timer? _debounce;
  Timer? _retryTimer;
  Timer? _fallbackPoll;
  int _retryAttempt = 0;

  void _refreshAuthoritative() {
    if (!mounted) return;
    _ref.invalidate(sanctuaryStateProvider(_clinicId));
    _ref.invalidate(patientAppointmentsProvider);
    _ref.invalidate(joinedClinicsProvider);

    final tokens = _ref.read(activeTrackingTokensByClinicProvider)[_clinicId];
    if (tokens != null) {
      for (final token in tokens) {
        _ref.invalidate(walkInTrackingProvider(token));
      }
    }
  }

  void _startFallbackPolling() {
    _fallbackPoll?.cancel();
    _fallbackPoll = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      _refreshAuthoritative();
    });
  }

  void _stopFallbackPolling() {
    _fallbackPoll?.cancel();
    _fallbackPoll = null;
  }

  void _scheduleReconnect() {
    if (!mounted) return;
    _retryTimer?.cancel();
    final delaySec = min(30, pow(2, _retryAttempt).toInt() * 2);
    _retryAttempt = min(_retryAttempt + 1, 5);
    _retryTimer = Timer(Duration(seconds: delaySec), () {
      if (!mounted) return;
      unawaited(reconnect());
    });
  }

  void _subscribe() {
    state = LiveSyncState.connecting;
    final client = _ref.read(supabaseClientProvider);
    final uid = client.auth.currentUser?.id;

    void scheduleRefresh() {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 220), _refreshAuthoritative);
    }

    var channel = client
        .channel('patient_sanctuary_$_clinicId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'queue_sessions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'clinic_id',
            value: _clinicId,
          ),
          callback: (_) => scheduleRefresh(),
        );

    if (uid != null) {
      channel = channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'appointments',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'patient_id',
          value: uid,
        ),
        callback: (_) => scheduleRefresh(),
      );
    }

    _channel = channel.subscribe((status, error) {
      if (!mounted) return;
      switch (status) {
        case RealtimeSubscribeStatus.subscribed:
          _retryAttempt = 0;
          _retryTimer?.cancel();
          _stopFallbackPolling();
          state = LiveSyncState.live;
          _refreshAuthoritative();
        case RealtimeSubscribeStatus.timedOut:
          state = LiveSyncState.reconnecting;
          _startFallbackPolling();
          _scheduleReconnect();
        case RealtimeSubscribeStatus.closed:
        case RealtimeSubscribeStatus.channelError:
          if (error != null) {
            AppLogger.warn('Patient realtime error: $error');
          }
          state = LiveSyncState.offline;
          _startFallbackPolling();
          _scheduleReconnect();
      }
    });
  }

  Future<void> reconnect() async {
    await _disposeChannel();
    if (!mounted) return;
    _subscribe();
    _refreshAuthoritative();
  }

  Future<void> _disposeChannel() async {
    _debounce?.cancel();
    _retryTimer?.cancel();
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      await _ref.read(supabaseClientProvider).removeChannel(ch);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _retryTimer?.cancel();
    _stopFallbackPolling();
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      unawaited(_ref.read(supabaseClientProvider).removeChannel(ch));
    }
    super.dispose();
  }
}

final patientSanctuaryRealtimeProvider = StateNotifierProvider.autoDispose
    .family<PatientSanctuaryRealtimeNotifier, LiveSyncState, String>(
  (ref, clinicId) => PatientSanctuaryRealtimeNotifier(ref, clinicId),
);
