import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

class CareSevaErrorMapper {
  const CareSevaErrorMapper._();

  static final List<RegExp> _rawDbLeakPatterns = [
    RegExp(r'\brelation\s+"', caseSensitive: false),
    RegExp(r'\bcolumn\s+"', caseSensitive: false),
    RegExp(r'\bconstraint\s+"', caseSensitive: false),
    RegExp(r'\bsyntax error\b', caseSensitive: false),
    RegExp(r'\bpermission denied for\b', caseSensitive: false),
    RegExp(r'\bviolates\s+(foreign key|check|not-null|unique)\b',
        caseSensitive: false),
    RegExp(r'\bstack trace\b', caseSensitive: false),
    RegExp(r'\bpg_', caseSensitive: false),
  ];

  static bool isAuthExpired(Object error) {
    if (error is AuthException) {
      final lower = error.message.toLowerCase();
      return lower.contains('jwt expired') ||
          lower.contains('session expired') ||
          lower.contains('refresh token') ||
          lower.contains('invalid jwt');
    }
    if (error is PostgrestException) {
      return error.code == 'PGRST301' ||
          error.message.toLowerCase().contains('jwt expired');
    }
    return false;
  }

  static String friendlyMessage(Object error) {
    if (error is TimeoutException) {
      return 'The request timed out. Please check your internet connection and try again.';
    }

    if (error is PostgrestException) {
      final code = error.code ?? '';
      if (code == 'PGRST301') {
        return 'Your session has expired. Please sign in again.';
      }
      if (code == '42901') {
        return 'Too many requests. Please wait a minute and try again.';
      }
      if (code == '40001') {
        return 'The queue was just updated. Please review the latest turn and try again.';
      }
      if (code == '23505') {
        return 'This request conflicts with an existing active booking today.';
      }
      if (code == '22P02') {
        return 'Some input information looks invalid. Please check and try again.';
      }

      final msg = error.message.trim();
      if (msg.isNotEmpty && !_looksLikeRawDbError(msg)) {
        return msg;
      }
      return 'The clinic server could not complete this request. Please try again.';
    }

    if (error is AuthException) {
      final lower = error.message.toLowerCase();
      if (lower.contains('invalid') && lower.contains('otp') ||
          lower.contains('token')) {
        return 'The verification code is invalid or expired. Please request a new OTP.';
      }
      if (lower.contains('rate limit') || lower.contains('too many')) {
        return 'Too many attempts. Please wait a minute before trying again.';
      }
      if (lower.contains('phone') && lower.contains('disabled')) {
        return 'Phone OTP login is not enabled on the Supabase project yet.';
      }
      if (isAuthExpired(error)) {
        return 'Your session has expired. Please sign in again.';
      }
      return 'Authentication could not be completed. Please try again.';
    }

    final text = error.toString();
    if (text.contains('SocketException') ||
        text.contains('Failed host lookup') ||
        text.contains('ClientException') ||
        text.contains('HandshakeException')) {
      return 'Unable to reach CareSeva servers. Please check your internet connection.';
    }

    final cleaned = text.replaceFirst('Exception: ', '').trim();
    if (cleaned.isEmpty || _looksLikeRawDbError(cleaned)) {
      return 'Something unexpected happened. Please try again.';
    }
    return cleaned;
  }

  static bool _looksLikeRawDbError(String message) {
    return _rawDbLeakPatterns.any((pattern) => pattern.hasMatch(message));
  }
}
