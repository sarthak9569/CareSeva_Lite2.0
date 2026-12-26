import 'package:careseva_core/careseva_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DoctorClinicRepository {
  DoctorClinicRepository(this._client);

  final SupabaseClient _client;

  Future<ClinicInfo> createClinic({
    required String clinicName,
    required String doctorDisplayName,
    required String specialization,
    required String clinicAddress,
    required String city,
    required String state,
    required String pincode,
    required String contactNumber,
    required String consultationStartTime,
    required String consultationEndTime,
    required List<String> workingDays,
    required int averageConsultationDuration,
    required int dailyPatientCapacity,
  }) async {
    final result = await CareSevaNetwork.withTimeout(
      _client.rpc(
        'create_clinic',
        params: {
          'p_clinic_name': clinicName.trim(),
          'p_doctor_display_name': doctorDisplayName.trim(),
          'p_specialization': specialization.trim(),
          'p_clinic_address': clinicAddress.trim(),
          'p_city': city.trim(),
          'p_state': state.trim(),
          'p_pincode': pincode.trim(),
          'p_contact_number':
              CareSevaFormatters.normalizeIndianMobile(contactNumber),
          'p_consultation_start_time': consultationStartTime,
          'p_consultation_end_time': consultationEndTime,
          'p_working_days': workingDays,
          'p_average_consultation_duration': averageConsultationDuration,
          'p_daily_patient_capacity': dailyPatientCapacity,
          'p_share_base_url': SupabaseConfig.clinicShareBaseUrl,
        },
      ),
    );
    return ClinicInfo.fromJson(Map<String, dynamic>.from(result as Map));
  }

  Future<ClinicInfo> updateClinicSettings({
    required String clinicId,
    required String clinicName,
    required String doctorDisplayName,
    required String specialization,
    required String clinicAddress,
    required String city,
    required String state,
    required String pincode,
    required String contactNumber,
    required String consultationStartTime,
    required String consultationEndTime,
    required List<String> workingDays,
    required int averageConsultationDuration,
    required int dailyPatientCapacity,
  }) async {
    final result = await CareSevaNetwork.withTimeout(
      _client.rpc(
        'update_clinic_settings',
        params: {
          'p_clinic_id': clinicId,
          'p_clinic_name': clinicName.trim(),
          'p_doctor_display_name': doctorDisplayName.trim(),
          'p_specialization': specialization.trim(),
          'p_clinic_address': clinicAddress.trim(),
          'p_city': city.trim(),
          'p_state': state.trim(),
          'p_pincode': pincode.trim(),
          'p_contact_number':
              CareSevaFormatters.normalizeIndianMobile(contactNumber),
          'p_consultation_start_time': consultationStartTime,
          'p_consultation_end_time': consultationEndTime,
          'p_working_days': workingDays,
          'p_average_consultation_duration': averageConsultationDuration,
          'p_daily_patient_capacity': dailyPatientCapacity,
        },
      ),
    );
    return ClinicInfo.fromJson(Map<String, dynamic>.from(result as Map));
  }

  Future<DoctorDashboardData> getDashboard(String clinicId) async {
    final result = await CareSevaNetwork.withTimeout(
      _client.rpc('get_doctor_dashboard', params: {'p_clinic_id': clinicId}),
    );
    return DoctorDashboardData.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  Future<DoctorQueueListData> getQueueList(String clinicId) async {
    final result = await CareSevaNetwork.withTimeout(
      _client.rpc('get_doctor_queue_list', params: {'p_clinic_id': clinicId}),
    );
    return DoctorQueueListData.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  Future<List<DoctorQueueEntry>> getAppointments({
    required String clinicId,
    required String filter,
  }) async {
    final result = await CareSevaNetwork.withTimeout(
      _client.rpc(
        'get_doctor_appointments',
        params: {'p_clinic_id': clinicId, 'p_filter': filter},
      ),
    );
    if (result is! List) return [];
    return result
        .map(
          (e) => DoctorQueueEntry.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
  }

  Future<void> setClinicOpenStatus(String clinicId, bool isOpen) async {
    await CareSevaNetwork.withTimeout(
      _client.rpc(
        'set_clinic_open_status',
        params: {'p_clinic_id': clinicId, 'p_is_open': isOpen},
      ),
    );
  }

  Future<void> setQueuePaused(String clinicId, bool isPaused) async {
    await CareSevaNetwork.withTimeout(
      _client.rpc(
        'set_queue_paused',
        params: {'p_clinic_id': clinicId, 'p_is_paused': isPaused},
      ),
    );
  }

  Future<void> setBookingsAccepting(String clinicId, bool accepting) async {
    await CareSevaNetwork.withTimeout(
      _client.rpc(
        'set_bookings_accepting',
        params: {'p_clinic_id': clinicId, 'p_accepting': accepting},
      ),
    );
  }

  Future<Map<String, dynamic>> callNextPatient(
    String clinicId, {
    bool completeCurrent = true,
    int? expectedVersion,
  }) async {
    final res = await CareSevaNetwork.withTimeout(
      _client.rpc(
        'doctor_call_next_patient',
        params: {
          'p_clinic_id': clinicId,
          'p_complete_current': completeCurrent,
          'p_expected_version': expectedVersion,
        },
      ),
    );
    return Map<String, dynamic>.from(res as Map);
  }

  Future<void> completeCurrentPatient(
    String clinicId, {
    String? appointmentId,
  }) async {
    await CareSevaNetwork.withTimeout(
      _client.rpc(
        'doctor_complete_current_patient',
        params: {
          'p_clinic_id': clinicId,
          'p_appointment_id': appointmentId,
        },
      ),
    );
  }

  Future<void> skipPatient(String clinicId, String appointmentId) async {
    await CareSevaNetwork.withTimeout(
      _client.rpc(
        'doctor_skip_patient',
        params: {'p_clinic_id': clinicId, 'p_appointment_id': appointmentId},
      ),
    );
  }

  Future<void> recallPatient(
    String clinicId,
    String appointmentId, {
    bool moveToConsulting = false,
  }) async {
    await CareSevaNetwork.withTimeout(
      _client.rpc(
        'doctor_recall_patient',
        params: {
          'p_clinic_id': clinicId,
          'p_appointment_id': appointmentId,
          'p_move_to_consulting': moveToConsulting,
        },
      ),
    );
  }

  Future<void> cancelAppointment(
    String appointmentId, {
    String? reason,
  }) async {
    await CareSevaNetwork.withTimeout(
      _client.rpc(
        'cancel_appointment',
        params: {'p_appointment_id': appointmentId, 'p_reason': reason},
      ),
    );
  }

  Future<WalkInTicket> registerWalkInPatient({
    required String clinicId,
    required String fullName,
    String? mobileNumber,
    int? age,
    String? gender,
    String? notes,
    String? idempotencyKey,
  }) async {
    final normalizedMobile = (mobileNumber != null &&
            mobileNumber.trim().isNotEmpty)
        ? CareSevaFormatters.normalizeIndianMobile(mobileNumber)
        : null;

    final result = await CareSevaNetwork.withTimeout(
      _client.rpc(
        'register_walk_in_patient',
        params: {
          'p_clinic_id': clinicId,
          'p_full_name': fullName.trim(),
          'p_mobile_number': normalizedMobile,
          'p_age': age,
          'p_gender': gender,
          'p_notes': (notes != null && notes.trim().isNotEmpty)
              ? notes.trim()
              : null,
          'p_track_base_url': SupabaseConfig.trackingBaseUrl,
          'p_idempotency_key': idempotencyKey,
        },
      ),
    );
    return WalkInTicket.fromJson(Map<String, dynamic>.from(result as Map));
  }

  Future<void> revokeWalkInTrackingToken(String appointmentId) async {
    await CareSevaNetwork.withTimeout(
      _client.rpc(
        'revoke_walk_in_tracking_token',
        params: {'p_appointment_id': appointmentId},
      ),
    );
  }

  Future<WalkInTicket> rotateWalkInTrackingToken(String appointmentId) async {
    final result = await CareSevaNetwork.withTimeout(
      _client.rpc(
        'rotate_walk_in_tracking_token',
        params: {
          'p_appointment_id': appointmentId,
          'p_track_base_url': SupabaseConfig.trackingBaseUrl,
        },
      ),
    );
    return WalkInTicket.fromJson(Map<String, dynamic>.from(result as Map));
  }

  Future<List<ClinicStaffMember>> listClinicStaff(String clinicId) async {
    final res = await CareSevaNetwork.withTimeout(
      _client.rpc('list_clinic_staff', params: {'p_clinic_id': clinicId}),
    );
    if (res is! List) return [];
    return res
        .map(
          (e) =>
              ClinicStaffMember.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
  }

  Future<void> addClinicStaffByMobile({
    required String clinicId,
    required String mobileNumber,
    required ClinicRole role,
  }) async {
    await CareSevaNetwork.withTimeout(
      _client.rpc(
        'add_clinic_staff_by_mobile',
        params: {
          'p_clinic_id': clinicId,
          'p_mobile_number':
              CareSevaFormatters.normalizeIndianMobile(mobileNumber),
          'p_role': role.value,
        },
      ),
    );
  }

  Future<void> removeClinicStaff({
    required String clinicId,
    required String userId,
  }) async {
    await CareSevaNetwork.withTimeout(
      _client.rpc(
        'remove_clinic_staff',
        params: {'p_clinic_id': clinicId, 'p_user_id': userId},
      ),
    );
  }

  Future<void> deleteMyAccount() async {
    await CareSevaNetwork.withTimeout(_client.rpc('delete_my_account'));
  }
}
