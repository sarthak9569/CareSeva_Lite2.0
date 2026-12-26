import 'dart:async';
import 'dart:typed_data';

import 'package:careseva_core/careseva_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DoctorAccountState {
  const DoctorAccountState({
    this.profile,
    this.doctor,
    this.clinics = const [],
  });

  final UserProfile? profile;
  final DoctorProfile? doctor;
  final List<ClinicInfo> clinics;

  bool get hasDoctorProfile => profile != null && doctor != null;
  bool get hasClinic => clinics.isNotEmpty;
  ClinicInfo? get primaryClinic => clinics.isNotEmpty ? clinics.first : null;
}

class DoctorAuthRepository {
  DoctorAuthRepository(this._client);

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

  Future<DoctorAccountState> loadAccountState() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      return const DoctorAccountState();
    }

    final profileRow = await _client
        .from('profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle();

    if (profileRow == null) {
      return const DoctorAccountState();
    }

    final profile = UserProfile.fromJson(Map<String, dynamic>.from(profileRow));
    if (profile.role != UserRole.doctor) {
      throw Exception(
        'This account is registered as a Patient. Please use CareSeva Patient or sign in with a doctor mobile number.',
      );
    }

    final doctorRow = await _client
        .from('doctors')
        .select()
        .eq('user_id', user.id)
        .maybeSingle();

    final doctor = doctorRow != null
        ? DoctorProfile.fromJson(Map<String, dynamic>.from(doctorRow))
        : null;

    if (doctor == null) {
      return DoctorAccountState(profile: profile);
    }

    final clinicsRaw = await _client.rpc('get_doctor_clinics');
    final clinics = clinicsRaw is List
        ? clinicsRaw
            .map((e) => ClinicInfo.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList()
        : <ClinicInfo>[];

    return DoctorAccountState(
      profile: profile,
      doctor: doctor,
      clinics: clinics,
    );
  }

  Future<String> uploadAvatar({
    required Uint8List bytes,
    required String extension,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw Exception('Authentication required.');

    final cleanExt = extension.toLowerCase().replaceAll('.', '');
    final contentType = switch (cleanExt) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    final path =
        '$uid/avatar_${DateTime.now().millisecondsSinceEpoch}.$cleanExt';

    await _client.storage.from('doctor-avatars').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        );

    return _client.storage.from('doctor-avatars').getPublicUrl(path);
  }

  Future<void> upsertDoctorProfile({
    required String fullName,
    required String mobileNumber,
    required String specialization,
    String? qualification,
    String? email,
    String? registrationNumber,
    String? profileImageUrl,
  }) async {
    await _client.rpc(
      'upsert_doctor_profile',
      params: {
        'p_full_name': fullName.trim(),
        'p_mobile_number':
            CareSevaFormatters.normalizeIndianMobile(mobileNumber),
        'p_specialization': specialization.trim(),
        'p_qualification': qualification?.trim(),
        'p_email': email?.trim(),
        'p_registration_number': registrationNumber?.trim(),
        'p_profile_image': profileImageUrl,
      },
    );
  }
}
