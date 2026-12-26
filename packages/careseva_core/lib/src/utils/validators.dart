import 'clinic_code_parser.dart';

class CareSevaValidators {
  const CareSevaValidators._();

  static String? requiredText(String? value, {String label = 'This field'}) {
    if (value == null || value.trim().isEmpty) return '$label is required';
    return null;
  }

  static String? fullName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.length < 2) return 'Enter your full name';
    return null;
  }

  static String? indianMobile(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length == 10 || (digits.length == 12 && digits.startsWith('91'))) {
      return null;
    }
    return 'Enter a valid 10-digit mobile number';
  }

  static String? optionalIndianMobile(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return indianMobile(value);
  }

  static String? optionalAge(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final parsed = int.tryParse(trimmed);
    if (parsed == null || parsed < 0 || parsed > 120) {
      return 'Age must be between 0 and 120';
    }
    return null;
  }

  static String? otpCode(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length != 6) return 'Enter the 6-digit OTP';
    return null;
  }

  static String? optionalEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!emailRegex.hasMatch(trimmed)) return 'Enter a valid email address';
    return null;
  }

  static String? pincode(String? value) {
    final trimmed = value?.trim() ?? '';
    if (!RegExp(r'^[0-9]{6}$').hasMatch(trimmed)) {
      return 'Enter a 6-digit pincode';
    }
    return null;
  }

  static String? positiveInt(
    String? value, {
    required int min,
    required int max,
    required String label,
  }) {
    final parsed = int.tryParse((value ?? '').trim());
    if (parsed == null || parsed < min || parsed > max) {
      return '$label must be between $min and $max';
    }
    return null;
  }

  static String? clinicCode(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Enter a Clinic ID (e.g. CS-7K4M92)';
    }
    if (!ClinicCodeParser.isValid(value)) {
      return 'Invalid format. Expected CS-XXXXXX';
    }
    return null;
  }
}
