import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TrackingTokenParser', () {
    const sampleToken = '0123456789abcdef0123456789abcdef';

    test('extracts token from URL, deep link, and raw hex', () {
      expect(
        TrackingTokenParser.extract('https://careseva.app/t/$sampleToken'),
        sampleToken,
      );
      expect(
        TrackingTokenParser.extract('careseva://track/$sampleToken'),
        sampleToken,
      );
      expect(TrackingTokenParser.extract(sampleToken), sampleToken);
    });

    test('rejects clinic codes and malformed strings', () {
      expect(TrackingTokenParser.extract('CS-7K4M92'), isNull);
      expect(TrackingTokenParser.extract('https://careseva.app/c/CS-7K4M92'),
          isNull);
      expect(TrackingTokenParser.extract('too-short'), isNull);
    });
  });

  group('Walk-in DTOs & Badge', () {
    test('DoctorQueueEntry parses walk-in metadata', () {
      final entry = DoctorQueueEntry.fromJson({
        'id': 'a-1',
        'queue_number': 4,
        'patient_id': null,
        'patient_name': 'Ramesh Kumar',
        'mobile_number': '',
        'booking_source': 'walk_in',
        'walk_in_age': 42,
        'walk_in_gender': 'male',
        'tracking_token': '0123456789abcdef0123456789abcdef',
        'status': 'waiting',
      });

      expect(entry.patientId, isNull);
      expect(entry.bookingSource, BookingSource.walkIn);
      expect(entry.age, 42);
      expect(entry.gender, 'male');
    });

    test('WalkInTicket and WalkInTrackingState deserialize cleanly', () {
      final ticket = WalkInTicket.fromJson({
        'appointment_id': 'a-1',
        'clinic_id': 'c-1',
        'clinic_name': 'Sunrise Clinic',
        'clinic_code': 'CS-7K4M92',
        'doctor_name': 'Dr. Sharma',
        'patient_name': 'Ramesh Kumar',
        'queue_number': 4,
        'appointment_date': '2026-12-23',
        'booking_source': 'walk_in',
        'status': 'waiting',
        'current_queue_number': 2,
        'waiting_count': 2,
        'tracking_token': '0123456789abcdef0123456789abcdef',
        'tracking_url':
            'https://careseva.app/t/0123456789abcdef0123456789abcdef',
      });
      expect(ticket.bookingSource.isWalkIn, isTrue);
      expect(ticket.queueNumber, 4);

      final track = WalkInTrackingState.fromJson({
        'clinic_id': 'c-1',
        'clinic_name': 'Sunrise Clinic',
        'clinic_code': 'CS-7K4M92',
        'doctor_name': 'Dr. Sharma',
        'specialization': 'General Physician',
        'queue_number': 4,
        'appointment_date': '2026-12-23',
        'booking_source': 'walk_in',
        'status': 'waiting',
        'current_queue_number': 2,
        'is_someone_consulting': true,
        'waiting_count': 2,
        'is_clinic_open': true,
        'is_queue_paused': false,
        'patients_ahead': 2,
        'estimated_wait_minutes': 20,
        'tracking_token': '0123456789abcdef0123456789abcdef',
      });
      expect(track.patientsAhead, 2);
      expect(track.estimatedWaitMinutes, 20);
    });

    testWidgets('BookingSourceBadge distinguishes Online and Walk-in', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                BookingSourceBadge(source: BookingSource.online),
                BookingSourceBadge(source: BookingSource.walkIn),
              ],
            ),
          ),
        ),
      );
      expect(find.text('Online Booking'), findsOneWidget);
      expect(find.text('Walk-in Registration'), findsOneWidget);
    });
  });
}
