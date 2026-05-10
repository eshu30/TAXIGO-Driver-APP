// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter/material.dart';
import 'package:taxigo/constants.dart';
import 'package:taxigo/main.dart';
import 'package:taxigo/splash_screen.dart';

void main() {
  testWidgets('Taxigo loads the splash screen', (WidgetTester tester) async {
    await tester.pumpWidget(const TaxigoDriverApp());

    expect(find.byType(SplashScreen), findsOneWidget);
  });

  testWidgets('Splash screen forwards to session checker after timeout', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SplashScreen(),
        routes: {
          '/session-checker': (context) => const _SessionCheckerMarker(),
        },
      ),
    );

    await tester.pump(AppDurations.timeout);
    await tester.pumpAndSettle();

    expect(find.byType(_SessionCheckerMarker), findsOneWidget);
  });
}

class _SessionCheckerMarker extends StatelessWidget {
  const _SessionCheckerMarker();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Text('session-checker'),
    );
  }
}
