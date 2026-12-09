import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:app/screens/home_screen.dart';

void main() {
  testWidgets('FellFinder HomeScreen smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    expect(find.text('FellFinder UK'), findsOneWidget);
  });
}
