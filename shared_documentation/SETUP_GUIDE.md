# CareSeva Lite — Environment & Supabase Setup Guide

## 1. Environment Variables (`--dart-define`)

Both Flutter applications require your Supabase project URL and **public anon key** at build/run time.

| Variable | Required | Example |
|---|---|---|
| `SUPABASE_URL` | Yes | `https://your-project-ref.supabase.co` |
| `SUPABASE_ANON_KEY` | Yes | `eyJ...` (anon / publishable key ONLY) |
| `CLINIC_SHARE_BASE_URL` | Optional | `https://careseva.app/c` (defaults to this) |

> **Security**: NEVER pass `SUPABASE_SERVICE_ROLE_KEY` into either Flutter application.

---

## 2. Apply Supabase Migrations

Using the Supabase CLI (or SQL Editor in your Supabase Dashboard):

```bash
# Option A: Supabase CLI (linked project)
supabase login
supabase link --project-ref <your-project-ref>
supabase db push

# Option B: Manual SQL Editor
# Execute the files in supabase/migrations/ in exact numerical order:
#   1. 20261222000001_initial_schema.sql
#   2. 20261222000002_rls_policies.sql
#   3. 20261222000003_rpc_functions.sql
#   4. 20261222000004_realtime_and_storage.sql
```

### Verify Queue Invariants (optional, local DB only)
Run `supabase/tests/queue_logic_test.sql` against a local/staging database; it executes inside a transaction and rolls back automatically.

---

## 3. Configure Phone OTP Authentication

In **Supabase Dashboard → Authentication → Providers → Phone**:
1. Enable **Phone** provider.
2. Connect your SMS provider (e.g., Twilio, MessageBird, Vonage, or MSG91 hook for India).
3. For local QA/development, add test phone numbers and OTPs under **Test Phone Numbers** (do not commit production credentials).

---

## 4. Platform Setup (Android & iOS)

Generate native platform folders inside each app (this preserves `lib/` and `pubspec.yaml`):

```bash
cd careseva_doctor
flutter create --platforms=android,ios --org com.careseva .

cd ../careseva_patient
flutter create --platforms=android,ios --org com.careseva .
```

### Required Native Permissions & Deep Links
- **CareSeva Doctor**:
  - Camera/Photo library permission for doctor profile picture upload (`image_picker`).
- **CareSeva Patient**:
  - Camera permission for QR scanner (`mobile_scanner`):
    - Android: `<uses-permission android:name="android.permission.CAMERA" />`
    - iOS: `NSCameraUsageDescription` in `ios/Runner/Info.plist`
  - Deep linking (`app_links`):
    - Custom scheme `careseva://clinic/<CODE>`
    - Android App Links / iOS Universal Links for `https://careseva.app/c/<CODE>`

---

## 5. Run Both Applications

### CareSeva Doctor
```bash
cd careseva_doctor
flutter pub get
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_ANON_KEY
```

### CareSeva Patient
```bash
cd careseva_patient
flutter pub get
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_ANON_KEY
```

If either variable is omitted, the apps intentionally show a clear setup screen instead of silently substituting mock data.
