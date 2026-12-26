import 'package:careseva_core/careseva_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PatientClinicRepository {
  PatientClinicRepository(this._client);

  final SupabaseClient _client;

  Future<ClinicLookupResult> lookupClinicByCode(String clinicCode) async {
    final normalized =
        ClinicCodeParser.extract(clinicCode) ?? clinicCode.trim();
    final res = await CareSevaNetwork.withTimeout(
      _client.rpc('lookup_clinic_by_code', params: {'p_clinic_code': normalized}),
    );
    return ClinicLookupResult.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<SanctuaryState> joinClinic(String clinicCode) async {
    final normalized =
        ClinicCodeParser.extract(clinicCode) ?? clinicCode.trim();
    final res = await CareSevaNetwork.withTimeout(
      _client.rpc('join_clinic', params: {'p_clinic_code': normalized}),
    );
    return SanctuaryState.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<List<JoinedClinicSummary>> getJoinedClinics() async {
    final res = await CareSevaNetwork.withTimeout(
      _client.rpc('get_joined_clinics'),
    );
    if (res is! List) return [];
    return res
        .map(
          (e) =>
              JoinedClinicSummary.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
  }

  Future<SanctuaryState> getSanctuaryState(String clinicId) async {
    final res = await CareSevaNetwork.withTimeout(
      _client.rpc(
        'get_clinic_sanctuary_state',
        params: {'p_clinic_id': clinicId},
      ),
    );
    return SanctuaryState.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<BookingConfirmation> bookAppointment({
    required String clinicId,
    String? notes,
    String? idempotencyKey,
  }) async {
    final res = await CareSevaNetwork.withTimeout(
      _client.rpc(
        'book_appointment',
        params: {
          'p_clinic_id': clinicId,
          'p_notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
          'p_idempotency_key': idempotencyKey,
        },
      ),
    );
    return BookingConfirmation.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<void> cancelAppointment(String appointmentId, {String? reason}) async {
    await CareSevaNetwork.withTimeout(
      _client.rpc(
        'cancel_appointment',
        params: {'p_appointment_id': appointmentId, 'p_reason': reason},
      ),
    );
  }

  Future<List<PatientAppointmentRecord>> getAppointments({
    String filter = 'all',
  }) async {
    final res = await CareSevaNetwork.withTimeout(
      _client.rpc('get_patient_appointments', params: {'p_filter': filter}),
    );
    if (res is! List) return [];
    return res
        .map(
          (e) => PatientAppointmentRecord.fromJson(
            Map<String, dynamic>.from(e as Map),
          ),
        )
        .toList();
  }

  Future<WalkInTrackingState> trackWalkInByToken(String trackingToken) async {
    final cleanToken =
        TrackingTokenParser.extract(trackingToken) ?? trackingToken.trim();
    final res = await CareSevaNetwork.withTimeout(
      _client.rpc(
        'track_walk_in_by_token',
        params: {'p_tracking_token': cleanToken},
      ),
    );
    return WalkInTrackingState.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<void> deleteMyAccount() async {
    await CareSevaNetwork.withTimeout(_client.rpc('delete_my_account'));
  }
}
