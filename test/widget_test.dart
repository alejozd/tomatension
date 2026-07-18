import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tomatension/main.dart';

void main() {
  testWidgets('App starts and shows the splash screen', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('TomaTension'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // Flush the splash screen's delayed navigation timer so the test
    // doesn't fail on a pending timer during teardown.
    await tester.pump(const Duration(seconds: 4));
  });
}
