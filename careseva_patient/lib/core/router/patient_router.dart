import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/appointments/presentation/patient_appointments_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/otp_verification_screen.dart';
import '../../features/auth/presentation/patient_profile_screen.dart';
import '../../features/auth/presentation/patient_profile_setup_screen.dart';
import '../../features/auth/presentation/splash_screen.dart';
import '../../features/home/presentation/enter_clinic_id_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/home/presentation/qr_scanner_screen.dart';
import '../../features/sanctuary/presentation/booking_confirmation_screen.dart';
import '../../features/sanctuary/presentation/clinical_sanctuary_screen.dart';
import '../../features/sanctuary/presentation/live_queue_tracking_screen.dart';
import '../../features/sanctuary/presentation/walk_in_tracking_screen.dart';
import '../providers/patient_providers.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

class _PatientRouterRefresh extends ChangeNotifier {
  _PatientRouterRefresh(this._ref) {
    _ref.listen(patientProfileProvider, (_, __) => notifyListeners());
    _ref.listen(patientAuthStateStreamProvider, (_, __) => notifyListeners());
  }

  final Ref _ref;
}

final patientRouterProvider = Provider<GoRouter>((ref) {
  final refresh = _PatientRouterRefresh(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final isAuthRoute = loc == '/login' || loc == '/otp';
      final session = ref.read(patientAuthRepositoryProvider).currentSession;
      final profileAsync = ref.read(patientProfileProvider);

      if (session == null) {
        return isAuthRoute ? null : '/login';
      }

      if (profileAsync.hasError) {
        return isAuthRoute ? null : '/login';
      }

      if (profileAsync.isLoading && !profileAsync.hasValue) {
        return loc == '/splash' ? null : null;
      }

      final profile = profileAsync.valueOrNull;
      if (profile == null) {
        return loc == '/profile-setup' ? null : '/profile-setup';
      }

      if (loc == '/splash' || isAuthRoute || loc == '/profile-setup') {
        return '/home';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, __) => const PatientSplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (_, __) => const PatientLoginScreen(),
      ),
      GoRoute(
        path: '/otp',
        builder: (_, state) {
          final phone = (state.extra as String?) ?? '';
          return PatientOtpVerificationScreen(mobileNumber: phone);
        },
      ),
      GoRoute(
        path: '/profile-setup',
        builder: (_, __) => const PatientProfileSetupScreen(),
      ),
      GoRoute(
        path: '/profile-edit',
        builder: (_, __) => const PatientProfileSetupScreen(isEditing: true),
      ),
      GoRoute(
        path: '/join/id',
        builder: (_, state) => EnterClinicIdScreen(
          initialCode: state.uri.queryParameters['code'],
        ),
      ),
      GoRoute(
        path: '/join/qr',
        builder: (_, __) => const QrScannerScreen(),
      ),
      GoRoute(
        path: '/sanctuary/:clinicId',
        builder: (_, state) => ClinicalSanctuaryScreen(
          clinicId: state.pathParameters['clinicId']!,
        ),
      ),
      GoRoute(
        path: '/sanctuary/:clinicId/track',
        builder: (_, state) => LiveQueueTrackingScreen(
          clinicId: state.pathParameters['clinicId']!,
        ),
      ),
      GoRoute(
        path: '/track-token/:token',
        builder: (_, state) => WalkInTrackingScreen(
          trackingToken: state.pathParameters['token']!,
        ),
      ),
      GoRoute(
        path: '/booking/confirmed',
        builder: (_, state) => BookingConfirmationScreen(
          confirmation: state.extra! as BookingConfirmation,
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _PatientShellScaffold(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (_, __) => const PatientHomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/appointments',
                builder: (_, __) => const PatientAppointmentsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (_, __) => const PatientProfileScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

class _PatientShellScaffold extends StatelessWidget {
  const _PatientShellScaffold({required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: CareSevaColors.border)),
        ),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: (index) => shell.goBranch(
            index,
            initialLocation: index == shell.currentIndex,
          ),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.confirmation_number_outlined),
              selectedIcon: Icon(Icons.confirmation_number_rounded),
              label: 'My Appointments',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}
