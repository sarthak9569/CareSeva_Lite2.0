# CareSeva Lite

> **A patient should not have to physically stand in a clinic just to know their turn.**

Two-sided digital clinic and real-time queue management ecosystem built with **Flutter**, **Riverpod**, **GoRouter**, and **Supabase** (PostgreSQL, Auth OTP, Realtime, RLS, Storage, Transactional RPCs).

## Project Structure

- [`careseva_doctor/`](careseva_doctor/) — Doctor & clinic administrator mobile app
- [`careseva_patient/`](careseva_patient/) — Patient & Clinical Sanctuary mobile app
- [`packages/careseva_core/`](packages/careseva_core/) — Shared Material 3 design system, models, config, validators, and reusable widgets
- [`supabase/`](supabase/) — PostgreSQL migrations, RLS policies, transactional queue RPCs, Realtime publication, Storage bucket config, and SQL invariant tests
- [`shared_documentation/`](shared_documentation/) — Architecture, database schema, wireframes, RPC reference, and setup guide

## Documentation

1. [Architecture](shared_documentation/ARCHITECTURE.md)
2. [Database Schema & RLS Matrix](shared_documentation/DATABASE_SCHEMA.md)
3. [UI/UX Wireframes](shared_documentation/WIREFRAMES.md)
4. [RPC & Backend API Reference](shared_documentation/API_RPC_REFERENCE.md)
5. [Setup & Deployment Guide](shared_documentation/SETUP_GUIDE.md)

## Quick Start

1. Push SQL migrations in `supabase/migrations/` to your Supabase project.
2. Enable Phone OTP authentication in Supabase Dashboard.
3. Run `flutter pub get` and launch either app with `--dart-define`:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_ANON_KEY
```
