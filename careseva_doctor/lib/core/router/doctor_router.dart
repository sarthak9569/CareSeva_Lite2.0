import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/appointments/presentation/appointments_screen.dart';
import '../../features/auth/presentation/doctor_profile_setup_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/otp_verification_screen.dart';
import '../../features/auth/presentation/splash_screen.dart';
import '../../features/clinic/presentation/clinic_create_screen.dart';
import '../../features/clinic/presentation/clinic_profile_screen.dart';
import '../../features/clinic/presentation/clinic_qr_screen.dart';
import '../../features/clinic/presentation/clinic_settings_screen.dart';
import '../../features/clinic/presentation/staff_management_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/queue/presentation/queue_screen.dart';
import '../../features/queue/presentation/walk_in_registration_screen.dart';
import '../../features/queue/presentation/walk_in_ticket_screen.dart';
import '../providers/doctor_providers.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

class _DoctorRouterRefresh extends ChangeNotifier {
  _DoctorRouterRefresh(this._ref) {
    _ref.listen(doctorAccountProvider, (_, __) => notifyListeners());
    _ref.listen(authStateStreamProvider, (_, __) => notifyListeners());
  }

  final Ref _ref;
}

final doctorRouterProvider = Provider<GoRouter>((ref) {
  final refresh = _DoctorRouterRefresh(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final isAuthRoute = loc == '/login' || loc == '/otp';
      final session = ref.read(doctorAuthRepositoryProvider).currentSession;
      final accountAsync = ref.read(doctorAccountProvider);

      if (session == null) {
        return isAuthRoute ? null : '/login';
      }

      if (accountAsync.hasError) {
        return isAuthRoute ? null : '/login';
      }

      if (accountAsync.isLoading && !accountAsync.hasValue) {
        return loc == '/splash' ? null : null;
      }

      final account = accountAsync.valueOrNull;
      if (account == null) {
        return loc == '/splash' ? null : '/splash';
      }

      if (!account.hasDoctorProfile) {
        return loc == '/profile-setup' ? null : '/profile-setup';
      }

      if (!account.hasClinic) {
        return loc == '/clinic/create' ? null : '/clinic/create';
      }

      if (loc == '/splash' || isAuthRoute || loc == '/profile-setup') {
        return '/dashboard';
      }

      if (loc == '/clinic/create' &&
          state.uri.queryParameters['add'] != 'true') {
        return '/dashboard';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, __) => const DoctorSplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (_, __) => const DoctorLoginScreen(),
      ),
      GoRoute(
        path: '/otp',
        builder: (_, state) {
          final phone = (state.extra as String?) ?? '';
          return DoctorOtpVerificationScreen(mobileNumber: phone);
        },
      ),
      GoRoute(
        path: '/profile-setup',
        builder: (_, __) => const DoctorProfileSetupScreen(),
      ),
      GoRoute(
        path: '/profile-edit',
        builder: (_, __) => const DoctorProfileSetupScreen(isEditing: true),
      ),
      GoRoute(
        path: '/clinic/create',
        builder: (_, __) => const ClinicCreateScreen(),
      ),
      GoRoute(
        path: '/clinic/qr',
        builder: (_, __) => const ClinicQrScreen(),
      ),
      GoRoute(
        path: '/clinic/settings',
        builder: (_, __) => const ClinicSettingsScreen(),
      ),
      GoRoute(
        path: '/clinic/staff',
        builder: (_, __) => const StaffManagementScreen(),
      ),
      GoRoute(
        path: '/queue/walk-in',
        builder: (_, __) => const WalkInRegistrationScreen(),
      ),
      GoRoute(
        path: '/queue/walk-in/ticket',
        builder: (_, state) => WalkInTicketScreen(
          ticket: state.extra! as WalkInTicket,
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _DoctorShellScaffold(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dashboard',
                builder: (_, __) => const DoctorDashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/queue',
                builder: (_, __) => const DoctorQueueScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/appointments',
                builder: (_, __) => const DoctorAppointmentsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/clinic',
                builder: (_, __) => const ClinicProfileScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

class _DoctorShellScaffold extends ConsumerWidget {
  const _DoctorShellScaffold({required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clinicId = ref.watch(activeClinicIdProvider);
    if (clinicId != null) {
      ref.watch(doctorQueueRealtimeProvider(clinicId));
    }

    return Scaffold(
      body: shell,
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: CareSevaColors.border)),
        ),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: (index) {
            shell.goBranch(
              index,
              initialLocation: index == shell.currentIndex,
            );
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard_rounded),
              label: 'Dashboard',
            ),
            NavigationDestination(
              icon: Icon(Icons.queue_outlined),
              selectedIcon: Icon(Icons.queue_rounded),
              label: 'Queue',
            ),
            NavigationDestination(
              icon: Icon(Icons.event_note_outlined),
              selectedIcon: Icon(Icons.event_note_rounded),
              label: 'Appointments',
            ),
            NavigationDestination(
              icon: Icon(Icons.local_hospital_outlined),
              selectedIcon: Icon(Icons.local_hospital_rounded),
              label: 'Clinic',
            ),
          ],
        ),
      ),
    );
  }
}
