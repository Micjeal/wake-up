import 'package:flutter_test/flutter_test.dart';

import 'package:wakeup/main.dart';

void main() {
  testWidgets('App builds smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const WakeUpApp());
    await tester.pumpAndSettle();
    expect(find.text('Laptops'), findsWidgets);
  });
}
