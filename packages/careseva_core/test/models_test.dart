import 'package:careseva_core/careseva_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('SanctuaryState deserializes full RPC contract accurately', () {
    final json = <String, dynamic>{
      'clinic': {
        'id': 'clinic-1',
        'clinic_name': 'Sunrise Family Clinic',
        'clinic_code': 'CS-7K4M92',
        'doctor_display_name': 'Dr. Anjali Sharma',
        'specialization': 'General Physician',
        'qualification': 'MBBS, MD',
        'clinic_address': '14 MG Road',
        'city': 'Bengaluru',
        'state': 'Karnataka',
        'pincode': '560001',
        'contact_number': '+918012345678',
        'consultation_start_time': '09:00:00',
        'consultation_end_time': '18:00:00',
        'working_days': ['mon', 'tue', 'wed', 'thu', 'fri', 'sat'],
        'average_consultation_duration': 10,
        'daily_patient_capacity': 40,
        'is_open': true,
        'is_queue_paused': false,
        'is_accepting_bookings': true,
        'share_url': 'https://careseva.app/c/CS-7K4M92',
      },
      'queue': {
        'session_id': 'sess-1',
        'session_date': '2026-12-22',
        'current_queue_number': 4,
        'is_someone_consulting': true,
        'waiting_count': 6,
        'completed_count': 3,
        'active_count': 7,
        'capacity_reached': false,
        'is_open': true,
        'is_paused': false,
        'is_accepting_bookings': true,
        'patients_ahead_if_booking_now': 7,
        'estimated_wait_minutes': 20,
        'version': 12,
      },
      'my_appointment': {
        'id': 'appt-9',
        'queue_number': 7,
        'appointment_date': '2026-12-22',
        'status': 'waiting',
        'patients_ahead': 2,
        'estimated_wait_minutes': 20,
      },
    };

    final state = SanctuaryState.fromJson(json);
    expect(state.clinic.clinicCode, 'CS-7K4M92');
    expect(state.queue.canBookNow, isTrue);
    expect(state.myAppointment?.queueNumber, 7);
    expect(state.myAppointment?.patientsAhead, 2);
    expect(state.myAppointment?.status, AppointmentStatus.waiting);
  });

  test('DoctorDashboardData deserializes current and next patient cleanly', () {
    final json = <String, dynamic>{
      'clinic': {
        'id': 'clinic-1',
        'clinic_name': 'Sunrise Family Clinic',
        'clinic_code': 'CS-7K4M92',
        'doctor_display_name': 'Dr. Anjali Sharma',
        'specialization': 'General Physician',
        'clinic_address': '14 MG Road',
        'city': 'Bengaluru',
        'state': 'Karnataka',
        'pincode': '560001',
        'contact_number': '+918012345678',
        'consultation_start_time': '09:00:00',
        'consultation_end_time': '18:00:00',
        'working_days': ['mon', 'tue'],
        'average_consultation_duration': 10,
        'daily_patient_capacity': 40,
        'is_open': true,
        'is_queue_paused': false,
        'is_accepting_bookings': true,
        'share_url': 'https://careseva.app/c/CS-7K4M92',
      },
      'session': {
        'id': 'sess-1',
        'current_queue_number': 5,
        'waiting_count': 3,
        'completed_count': 4,
        'skipped_count': 0,
        'cancelled_count': 1,
        'is_clinic_open': true,
        'is_paused': false,
        'is_accepting_bookings': true,
        'version': 9,
      },
      'session_date': '2026-12-22',
      'total_bookings_today': 9,
      'active_bookings_today': 8,
      'completed_count': 4,
      'waiting_count': 3,
      'skipped_count': 0,
      'cancelled_count': 1,
      'capacity_reached': false,
      'current_patient': {
        'id': 'appt-5',
        'queue_number': 5,
        'patient_name': 'Ananya Verma',
        'mobile_number': '+919876543210',
        'status': 'consulting',
      },
      'next_patient': {
        'id': 'appt-6',
        'queue_number': 6,
        'patient_name': 'Rohan Patel',
        'mobile_number': '+919811111111',
        'status': 'waiting',
      },
    };

    final data = DoctorDashboardData.fromJson(json);
    expect(data.currentPatient?.queueNumber, 5);
    expect(data.currentPatient?.status, AppointmentStatus.consulting);
    expect(data.nextPatient?.patientName, 'Rohan Patel');
    expect(data.waitingCount, 3);
  });
}
