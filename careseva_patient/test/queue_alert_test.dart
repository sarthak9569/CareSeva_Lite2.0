import 'package:careseva_core/careseva_core.dart';
import 'package:careseva_patient/core/services/queue_alert_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('QueueAlertEvaluator', () {
    test('fires when waiting, 1 patient ahead, and someone is consulting', () {
      final key = QueueAlertEvaluator.keyForOnline(
        appointmentId: 'appt-4',
        queueNumber: 4,
      );
      expect(
        QueueAlertEvaluator.shouldAlertNextInLine(
          status: AppointmentStatus.waiting,
          patientsAhead: 1,
          isSomeoneConsulting: true,
          alertKey: key,
          alreadyNotifiedKeys: const {},
        ),
        isTrue,
      );
    });

    test('handles skipped/cancelled gap before user (still patientsAhead == 1)',
        () {
      // e.g. #03 cancelled, so when #02 is consulting, #04 has patientsAhead == 1
      final key = QueueAlertEvaluator.keyForWalkIn(
        trackingToken: '0123456789abcdef0123456789abcdef',
        queueNumber: 4,
      );
      expect(
        QueueAlertEvaluator.shouldAlertNextInLine(
          status: AppointmentStatus.waiting,
          patientsAhead: 1,
          isSomeoneConsulting: true,
          alertKey: key,
          alreadyNotifiedKeys: const {},
        ),
        isTrue,
      );
    });

    test('suppresses duplicate notifications for the same alert key', () {
      final key = QueueAlertEvaluator.keyForOnline(
        appointmentId: 'appt-4',
        queueNumber: 4,
      );
      expect(
        QueueAlertEvaluator.shouldAlertNextInLine(
          status: AppointmentStatus.waiting,
          patientsAhead: 1,
          isSomeoneConsulting: true,
          alertKey: key,
          alreadyNotifiedKeys: {key},
        ),
        isFalse,
      );
    });

    test('does not fire when >1 ahead, idle chair, or non-waiting status', () {
      final key = QueueAlertEvaluator.keyForOnline(
        appointmentId: 'appt-5',
        queueNumber: 5,
      );
      expect(
        QueueAlertEvaluator.shouldAlertNextInLine(
          status: AppointmentStatus.waiting,
          patientsAhead: 2,
          isSomeoneConsulting: true,
          alertKey: key,
          alreadyNotifiedKeys: const {},
        ),
        isFalse,
      );
      expect(
        QueueAlertEvaluator.shouldAlertNextInLine(
          status: AppointmentStatus.waiting,
          patientsAhead: 1,
          isSomeoneConsulting: false,
          alertKey: key,
          alreadyNotifiedKeys: const {},
        ),
        isFalse,
      );
      expect(
        QueueAlertEvaluator.shouldAlertNextInLine(
          status: AppointmentStatus.consulting,
          patientsAhead: 0,
          isSomeoneConsulting: true,
          alertKey: key,
          alreadyNotifiedKeys: const {},
        ),
        isFalse,
      );
    });
  });
}
