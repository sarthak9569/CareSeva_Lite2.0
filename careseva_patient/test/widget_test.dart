import 'package:careseva_core/careseva_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('MissingSupabaseConfigApp renders for CareSeva Patient', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MissingSupabaseConfigApp(appTitle: 'CareSeva Patient'),
    );
    expect(find.textContaining('CareSeva Patient'), findsOneWidget);
  });
}
