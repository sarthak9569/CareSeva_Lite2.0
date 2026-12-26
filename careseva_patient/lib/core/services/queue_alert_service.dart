import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pure, testable decision helper determining whether the patient should
/// receive a "You're Next!" alert notification.
class QueueAlertEvaluator {
  const QueueAlertEvaluator._();

  /// Returns true when the patient's appointment is still waiting, the person
  /// immediately before them is actively consulting (handles skipped/cancelled
  /// gaps cleanly), and we haven't already alerted for this alertKey.
  static bool shouldAlertNextInLine({
    required AppointmentStatus status,
    required int patientsAhead,
    required bool isSomeoneConsulting,
    required String alertKey,
    required Set<String> alreadyNotifiedKeys,
  }) {
    if (status != AppointmentStatus.waiting) return false;
    if (!isSomeoneConsulting) return false;
    if (patientsAhead != 1) return false;
    return !alreadyNotifiedKeys.contains(alertKey);
  }

  static String keyForOnline({
    required String appointmentId,
    required int queueNumber,
  }) =>
      'next:online:$appointmentId:$queueNumber';

  static String keyForWalkIn({
    required String trackingToken,
    required int queueNumber,
  }) =>
      'next:walkin:${trackingToken.toLowerCase()}:$queueNumber';
}

/// Manages local high-priority "You're Next!" queue alert notifications and
/// persists sent alert keys so Realtime refreshes never fire duplicates.
class QueueAlertService {
  QueueAlertService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String _prefsKey = 'careseva_notified_queue_alerts';
  static const String _channelId = 'careseva_queue_alerts';
  static const String _channelName = 'Queue Turn Alerts';
  static const String _channelDescription =
      'Alerts when the patient right before your turn is called.';

  final FlutterLocalNotificationsPlugin _plugin;
  final Set<String> _notifiedKeys = <String>{};
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_prefsKey);
      if (saved != null) {
        _notifiedKeys.addAll(saved);
      }
    } catch (e) {
      AppLogger.warn('Could not load persisted alert keys: $e');
    }

    if (kIsWeb) return;

    try {
      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidSettings);
      await _plugin.initialize(initSettings);

      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDescription,
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );
    } catch (e) {
      AppLogger.warn('Local notifications initialization skipped: $e');
    }
  }

  Future<bool> checkAndNotifyNextInLine({
    required String alertKey,
    required String clinicName,
    required int currentQueueNumber,
    required int myQueueNumber,
    required int estimatedWaitMinutes,
    required AppointmentStatus status,
    required int patientsAhead,
    required bool isSomeoneConsulting,
  }) async {
    if (!_initialized) {
      await initialize();
    }

    final shouldFire = QueueAlertEvaluator.shouldAlertNextInLine(
      status: status,
      patientsAhead: patientsAhead,
      isSomeoneConsulting: isSomeoneConsulting,
      alertKey: alertKey,
      alreadyNotifiedKeys: _notifiedKeys,
    );
    if (!shouldFire) return false;

    _notifiedKeys.add(alertKey);
    await _persistKeys();

    final currentLabel = CareSevaFormatters.tokenNumber(currentQueueNumber);
    final myLabel = CareSevaFormatters.tokenNumber(myQueueNumber);
    final waitLabel = CareSevaFormatters.estimatedWait(estimatedWaitMinutes);
    const title = 'Get ready — You’re next!';
    final body =
        'Token $currentLabel is now consulting at $clinicName. '
        'Your turn ($myLabel) is next ($waitLabel*).';

    try {
      await HapticFeedback.mediumImpact();
    } catch (_) {}

    if (!kIsWeb) {
      try {
        await _plugin.show(
          alertKey.hashCode & 0x7fffffff,
          title,
          body,
          const NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              _channelName,
              channelDescription: _channelDescription,
              importance: Importance.high,
              priority: Priority.high,
              playSound: true,
              enableVibration: true,
              icon: '@mipmap/ic_launcher',
            ),
          ),
        );
      } catch (e) {
        AppLogger.warn('Failed to show local queue alert: $e');
      }
    }

    return true;
  }

  Future<void> _persistKeys() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = _notifiedKeys.toList();
      // Keep storage bounded to the most recent 100 alerts.
      final trimmed =
          list.length > 100 ? list.sublist(list.length - 100) : list;
      await prefs.setStringList(_prefsKey, trimmed);
    } catch (e) {
      AppLogger.warn('Could not persist alert keys: $e');
    }
  }
}
