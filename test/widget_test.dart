import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:harmonymusic/ui/widgets/loader.dart';

void main() {
  testWidgets('LoadingIndicator renders a determinate progress ring',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: LoadingIndicator(value: 0.5, dimension: 30),
      ),
    ));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final indicator = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(indicator.value, 0.5);
  });
}
