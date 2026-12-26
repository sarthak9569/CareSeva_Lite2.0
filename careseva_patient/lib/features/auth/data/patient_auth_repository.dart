import 'package:careseva_core/careseva_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PatientAuthRepository {
  PatientAuthRepository(this._client);

  final SupabaseClient _client;

  Session? get currentSession => _client.auth.currentSession;
  User? get currentUser => _client.auth.currentUser;
  Stream<AuthState> get onAuthStateChange => _client.auth.onAuthStateChange;

  Future<void> sendOtp(String mobileNumber) async {
    final normalized = CareSevaFormatters.normalizeIndianMobile(mobileNumber);
    await _client.auth.signInWithOtp(phone: normalized);
  }

  Future<AuthResponse> verifyOtp({
    required String mobileNumber,
    required String otp,
  }) async {
    final normalized = CareSevaFormatters.normalizeIndianMobile(mobileNumber);
    return _client.auth.verifyOTP(
      type: OtpType.sms,
      phone: normalized,
      token: otp.trim(),
    );
  }

  Future<void> signOut() => _client.auth.signOut();

  Future<UserProfile?> loadProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;

    final row = await _client
        .from('profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle();
    if (row == null) return null;

    final profile = UserProfile.fromJson(Map<String, dynamic>.from(row));
    if (profile.role != UserRole.patient) {
      throw Exception(
        'This account is registered as a Doctor. Please use CareSeva Doctor or sign in with a patient mobile number.',
      );
    }
    return profile;
  }

  Future<UserProfile> upsertPatientProfile({
    required String fullName,
    required String mobileNumber,
    String? gender,
    DateTime? dateOfBirth,
  }) async {
    final dobStr = dateOfBirth != null
        ? '${dateOfBirth.year.toString().padLeft(4, '0')}-'
            '${dateOfBirth.month.toString().padLeft(2, '0')}-'
            '${dateOfBirth.day.toString().padLeft(2, '0')}'
        : null;

    final result = await _client.rpc(
      'upsert_patient_profile',
      params: {
        'p_full_name': fullName.trim(),
        'p_mobile_number':
            CareSevaFormatters.normalizeIndianMobile(mobileNumber),
        'p_gender': gender,
        'p_date_of_birth': dobStr,
      },
    );
    return UserProfile.fromJson(Map<String, dynamic>.from(result as Map));
  }
}
