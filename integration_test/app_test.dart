import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:reki/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('设备长按新建并取消', (tester) async {
    await app.main();
    await tester.pumpAndSettle();
    await tester.longPress(find.text('15'));
    await tester.pumpAndSettle();
    expect(find.text('想做什么？'), findsOneWidget);
    await tester.tapAt(const Offset(20, 100));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNothing);
  });
}
