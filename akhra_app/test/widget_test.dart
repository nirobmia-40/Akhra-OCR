import 'package:flutter_test/flutter_test.dart';

import 'package:akhra_app/main.dart';

void main() {
  testWidgets('home screen shows both scan options', (tester) async {
    await tester.pumpWidget(const AkhraApp());
    await tester.pumpAndSettle();

    expect(find.text('Akhra OCR'), findsOneWidget);
    expect(find.text('Take a photo'), findsOneWidget);
    expect(find.text('Choose from gallery'), findsOneWidget);
  });
}
