import 'package:flutter_test/flutter_test.dart';
import 'package:life_hub/main.dart';

void main() {
  testWidgets('launches LifeHub', (tester) async {
    await tester.pumpWidget(const LifeHubApp());
    expect(find.text('LifeHub'), findsOneWidget);
  });
}
