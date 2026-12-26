import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

/// Generates cryptographically random UUID v4 idempotency keys without extra dependencies.
class IdempotencyKeyGenerator {
  const IdempotencyKeyGenerator._();

  static final Random _random = Random.secure();

  static String generate() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
    bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant 1
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-'
        '${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }
}

/// Shared timeout wrapper for all Supabase RPC calls so slow mobile networks
/// never leave buttons hanging forever.
class CareSevaNetwork {
  const CareSevaNetwork._();

  static const Duration defaultTimeout = Duration(seconds: 15);

  static Future<T> withTimeout<T>(
    Future<T> future, {
    Duration timeout = defaultTimeout,
  }) {
    return future.timeout(timeout);
  }
}

/// Lightweight privacy-safe logger that redacts phone numbers and tokens
/// and emits logs only in debug builds unless a CrashReporter hook is attached.
class AppLogger {
  const AppLogger._();

  static final RegExp _tokenPattern = RegExp(r'\b[a-f0-9]{32,}\b');
  static final RegExp _phonePattern = RegExp(r'\+?\d{10,13}');
  static final RegExp _jwtPattern =
      RegExp(r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+');

  static void Function(String message, Object? error, StackTrace? stack)?
      onErrorHook;

  static String redact(String raw) {
    return raw
        .replaceAll(_jwtPattern, '[REDACTED_JWT]')
        .replaceAll(_tokenPattern, '[REDACTED_TOKEN]')
        .replaceAll(_phonePattern, '[REDACTED_PHONE]');
  }

  static void warn(String message) {
    if (kDebugMode) {
      debugPrint('[CareSeva] ${redact(message)}');
    }
  }

  static void reportError(String context, Object error, [StackTrace? stack]) {
    final safeMsg = redact('$context: $error');
    if (kDebugMode) {
      debugPrint('[CareSeva:ERROR] $safeMsg');
    }
    onErrorHook?.call(safeMsg, null, stack);
  }
}
