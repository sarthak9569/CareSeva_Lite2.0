import 'dart:async';
import 'dart:math';

import 'package:careseva_core/careseva_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/data/doctor_auth_repository.dart';
import '../../features/clinic/data/doctor_clinic_repository.dart';

final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

final doctorAuthRepositoryProvider = Provider<DoctorAuthRepository>(
  (ref) => DoctorAuthRepository(ref.watch(supabaseClientProvider)),
);

final doctorClinicRepositoryProvider = Provider<DoctorClinicRepository>(
  (ref) => DoctorClinicRepository(ref.watch(supabaseClientProvider)),
);

final authStateStreamProvider = StreamProvider<AuthState>((ref) {
  return ref.watch(doctorAuthRepositoryProvider).onAuthStateChange;
});

final doctorAccountProvider = FutureProvider<DoctorAccountState>((ref) async {
  ref.watch(authStateStreamProvider);
  return ref.watch(doctorAuthRepositoryProvider).loadAccountState();
});

final selectedClinicIdOverrideProvider = StateProvider<String?>((ref) => null);

final activeClinicProvider = Provider<ClinicInfo?>((ref) {
  final account = ref.watch(doctorAccountProvider).valueOrNull;
  if (account == null || account.clinics.isEmpty) return null;
  final overrideId = ref.watch(selectedClinicIdOverrideProvider);
  if (overrideId != null) {
    final match = account.clinics.where((c) => c.id == overrideId);
    if (match.isNotEmpty) return match.first;
  }
  return account.clinics.first;
});

final activeClinicIdProvider = Provider<String?>((ref) {
  return ref.watch(activeClinicProvider)?.id;
});

final doctorLastSyncedAtProvider = StateProvider<DateTime?>((ref) => null);

/// Prevents accidental double-taps on queue mutation buttons until server confirms.
final doctorActionInFlightProvider = StateProvider<bool>((ref) => false);

final doctorDashboardProvider =
    FutureProvider.family<DoctorDashboardData, String>((ref, clinicId) async {
  final data =
      await ref.watch(doctorClinicRepositoryProvider).getDashboard(clinicId);
  ref.read(doctorLastSyncedAtProvider.notifier).state = DateTime.now();
  return data;
});

final doctorQueueListProvider =
    FutureProvider.family<DoctorQueueListData, String>((ref, clinicId) async {
  final data =
      await ref.watch(doctorClinicRepositoryProvider).getQueueList(clinicId);
  ref.read(doctorLastSyncedAtProvider.notifier).state = DateTime.now();
  return data;
});

final doctorAppointmentsFilterProvider =
    StateProvider<String>((ref) => 'today');

final doctorAppointmentsProvider =
    FutureProvider.family<List<DoctorQueueEntry>, String>((ref, clinicId) {
  final filter = ref.watch(doctorAppointmentsFilterProvider);
  return ref
      .watch(doctorClinicRepositoryProvider)
      .getAppointments(clinicId: clinicId, filter: filter);
});

final clinicStaffProvider =
    FutureProvider.family<List<ClinicStaffMember>, String>((ref, clinicId) {
  return ref.watch(doctorClinicRepositoryProvider).listClinicStaff(clinicId);
});

/// Single Realtime channel per active clinic with exponential-backoff reconnect,
/// fallback polling while degraded, debounced refetch, and explicit disposal.
class DoctorQueueRealtimeNotifier extends StateNotifier<LiveSyncState> {
  DoctorQueueRealtimeNotifier(this._ref, this._clinicId)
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
    _ref.invalidate(doctorDashboardProvider(_clinicId));
    _ref.invalidate(doctorQueueListProvider(_clinicId));
    _ref.invalidate(doctorAppointmentsProvider(_clinicId));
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

    void scheduleRefresh() {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 220), _refreshAuthoritative);
    }

    _channel = client
        .channel('doctor_clinic_$_clinicId')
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
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'appointments',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'clinic_id',
            value: _clinicId,
          ),
          callback: (_) => scheduleRefresh(),
        )
        .subscribe((status, error) {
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
            AppLogger.warn('Doctor realtime error: $error');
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

final doctorQueueRealtimeProvider = StateNotifierProvider.autoDispose
    .family<DoctorQueueRealtimeNotifier, LiveSyncState, String>(
  (ref, clinicId) => DoctorQueueRealtimeNotifier(ref, clinicId),
);
