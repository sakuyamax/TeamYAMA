import 'package:flutter_test/flutter_test.dart';

import 'package:ai_hockey/main.dart';

void main() {
  testWidgets('AIホッケー starts on the title screen', (WidgetTester tester) async {
    await tester.pumpWidget(const AiHockeyApp());
    await tester.pump();

    expect(find.text('ゲームスタート'), findsOneWidget);
    expect(find.text('YOU'), findsOneWidget);
    expect(find.text('CPU'), findsOneWidget);
  });
}
