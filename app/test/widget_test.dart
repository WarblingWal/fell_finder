import 'package:flutter_test/flutter_test.dart';
import 'package:app/main.dart';

void main() {
  testWidgets('FellFinderApp smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const FellFinderApp());
    expect(find.text('FellFinder UK'), findsOneWidget);
  });
}
