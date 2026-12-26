import 'dart:async';

import 'package:careseva_core/careseva_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('CareSevaErrorMapper hardening', () {
    test('masks raw PostgreSQL schema and constraint leaks', () {
      const leak = PostgrestException(
        message: 'insert or update on table violates foreign key constraint "fk_x"',
        code: '23503',
      );
      final mapped = CareSevaErrorMapper.friendlyMessage(leak);
      expect(mapped, isNot(contains('constraint')));
      expect(mapped, isNot(contains('fk_x')));
    });

    test('maps timeout, optimistic conflict, and rate limit cleanly', () {
      expect(
        CareSevaErrorMapper.friendlyMessage(TimeoutException('slow')),
        contains('timed out'),
      );
      expect(
        CareSevaErrorMapper.friendlyMessage(
          const PostgrestException(message: 'conflict', code: '40001'),
        ),
        contains('just updated'),
      );
      expect(
        CareSevaErrorMapper.friendlyMessage(
          const PostgrestException(message: 'limit', code: '42901'),
        ),
        contains('Too many requests'),
      );
    });

    test('detects auth expiration correctly', () {
      expect(
        CareSevaErrorMapper.isAuthExpired(
          const PostgrestException(message: 'JWT expired', code: 'PGRST301'),
        ),
        isTrue,
      );
      expect(
        CareSevaErrorMapper.isAuthExpired(
          const AuthException('Invalid JWT'),
        ),
        isTrue,
      );
    });
  });

  group('Resilience helpers', () {
    test('generates unique UUID v4 idempotency keys', () {
      final a = IdempotencyKeyGenerator.generate();
      final b = IdempotencyKeyGenerator.generate();
      expect(a, isNot(equals(b)));
      expect(
        RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')
            .hasMatch(a),
        isTrue,
      );
    });

    test('AppLogger redacts phone numbers, tokens, and JWTs', () {
      final clean = AppLogger.redact(
        'phone=+919876543210 token=0123456789abcdef0123456789abcdef jwt=eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.signature',
      );
      expect(clean, contains('[REDACTED_PHONE]'));
      expect(clean, contains('[REDACTED_TOKEN]'));
      expect(clean, contains('[REDACTED_JWT]'));
    });
  });

  group('ClinicRole permissions', () {
    test('enforces expected client capability matrix', () {
      expect(ClinicRole.owner.canManageStaff, isTrue);
      expect(ClinicRole.owner.canManageSettings, isTrue);
      expect(ClinicRole.doctor.canOperateQueue, isTrue);
      expect(ClinicRole.doctor.canManageStaff, isFalse);
      expect(ClinicRole.receptionist.canRegisterWalkIn, isTrue);
      expect(ClinicRole.receptionist.canOperateQueue, isFalse);
      expect(ClinicRole.patient.canRegisterWalkIn, isFalse);
    });
  });
}
