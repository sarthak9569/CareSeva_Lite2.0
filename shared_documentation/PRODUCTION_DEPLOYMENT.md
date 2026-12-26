# CareSeva Lite — Production Deployment & Monitoring Checklist

## 1. Separate Supabase Environments
Maintain three isolated Supabase projects:
- **dev** (`.env.dev.example`): local QA, test OTPs allowed.
- **staging** (`.env.staging.example`): run `production_hardening_test.sql` and `concurrency_stress_test.mjs` here.
- **prod** (`.env.prod.example`): real SMS provider, test OTPs **disabled**, PITR backups enabled.

Promote migrations strictly in numerical order:
1. `20261222000001_initial_schema.sql`
2. `20261222000002_rls_policies.sql`
3. `20261222000003_rpc_functions.sql`
4. `20261222000004_realtime_and_storage.sql`
5. `20261223000001_walk_in_registration.sql`
6. `20261226000001_queue_engine_hardening.sql`
7. `20261226000002_rbac_and_permissions.sql`
8. `20261226000003_state_machine_and_audit.sql`
9. `20261226000004_tracking_security_and_privs.sql`

> **Verify**: After applying migrations on staging/prod, confirm `supabase_realtime` includes `queue_sessions` and `appointments`, and run `supabase/tests/production_hardening_test.sql`.

---

## 2. Production Authentication & SMS
- Replace placeholder Twilio values with live **Twilio**, **Vonage**, **MessageBird**, or an Indian **MSG91 Send SMS Hook**.
- Delete all test phone numbers and OTPs from Production.
- Review Auth Rate Limits (OTP sends per hour per IP/number).

---

## 3. Android Release Signing
Both `android/app/build.gradle.kts` files load release signing automatically from `android/key.properties` (gitignored):

```properties
storePassword=YOUR_STORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=careseva
storeFile=/secure/path/to/careseva-release.jks
```

Build release App Bundles using `--dart-define-from-file`:
```bash
flutter build appbundle --release --dart-define-from-file=../.env.prod.local
```

---

## 4. Deep Links (HTTPS App Links)
- Host `/.well-known/assetlinks.json` on `careseva.app` containing the Play App Signing SHA-256 fingerprint for `com.careseva.careseva_patient`.
- Custom scheme `careseva://clinic/<code>` and `careseva://track/<token>` are already configured in `AndroidManifest.xml`.

---

## 5. Backups & Restoration
- Enable daily automated backups (and PITR on Pro plan) in **Supabase Dashboard → Database → Backups**.
- Test quarterly restore drills into a temporary staging project.
- Schedule periodic cleanup of expired `idempotency_keys` (>7 days) and `rpc_rate_limits` (>1 day).

---

## 6. Monitoring & Crash Reporting
- Wire `AppLogger.onErrorHook` in `main.dart` to Sentry or Firebase Crashlytics using `SupabaseConfig.sentryDsn` (passed via `--dart-define`).
- Do **not** send phone numbers, OTPs, JWTs, or patient names in error payloads (`AppLogger.redact` strips them automatically).
- Monitor Supabase Dashboard → Logs (Postgres errors, `42901` rate limits, `42501` auth rejections, Realtime disconnects).

---

## 7. Play Store Privacy & Compliance
- Host live **Privacy Policy** and **Terms of Service** pages and pass their URLs via `PRIVACY_POLICY_URL` / `TERMS_URL`.
- **Account Deletion**: In-app deletion calls `delete_my_account()` (anonymizes PII & removes memberships). Pair with a Supabase Edge Function calling `auth.admin.deleteUser` (using service role server-side only) if hard `auth.users` removal is required.
- **Data Safety Form Disclosures**:
  - Phone number (authentication & appointment contact)
  - Name (displayed to the clinic booked)
  - Optional age / gender (walk-in registration)
  - Camera (QR code scanning — processed on-device, never uploaded)

---

## 8. Outage / Manual Paper Queue Fallback
During complete internet or backend outages:
1. Tap the **Print/Backup** icon in **CareSeva Doctor → Live Queue** to copy a plain-text queue snapshot of all active tokens.
2. Continue calling tokens sequentially on paper starting from `last_issued_queue_number + 1`.
3. Once connectivity returns, reconcile completed/cancelled entries in the app.
