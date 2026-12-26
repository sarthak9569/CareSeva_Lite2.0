import 'package:careseva_core/careseva_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('StatusBadge renders open, paused, and closed states', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CareSevaTheme.light(),
        home: Scaffold(
          body: Column(
            children: [
              StatusBadge.clinicState(isOpen: true, isPaused: false),
              StatusBadge.clinicState(isOpen: true, isPaused: true),
              StatusBadge.clinicState(isOpen: false, isPaused: false),
            ],
          ),
        ),
      ),
    );

    expect(find.text('CLINIC OPEN'), findsOneWidget);
    expect(find.text('QUEUE PAUSED'), findsOneWidget);
    expect(find.text('CLINIC CLOSED'), findsOneWidget);
  });

  testWidgets('RealtimeConnectionBanner hides when live and shows when offline',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RealtimeConnectionBanner(state: LiveSyncState.live),
        ),
      ),
    );
    expect(find.text('Live updates paused. Data may be stale.'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RealtimeConnectionBanner(
            state: LiveSyncState.offline,
            onRetry: () {},
          ),
        ),
      ),
    );
    expect(find.text('Live updates paused. Data may be stale.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('MissingSupabaseConfigApp shows missing keys safely', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MissingSupabaseConfigApp(appTitle: 'CareSeva Doctor'),
    );
    expect(find.textContaining('SUPABASE_URL'), findsWidgets);
    expect(find.textContaining('SUPABASE_ANON_KEY'), findsWidgets);
    expect(find.textContaining('does not run on hardcoded mock data'),
        findsOneWidget);
  });
}
