import 'package:ekboond_app/theme/app_theme.dart';
import 'package:ekboond_app/widgets/app_card.dart';
import 'package:ekboond_app/widgets/home_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Widget tests for the pieces that have no plugin dependencies.
///
/// The screens themselves are not tested here on purpose: they need
/// SharedPreferences, path_provider and the camera, which are platform
/// channels with no implementation in the test harness. Testing them would
/// mean mocking three plugins to assert that a Column contains a Text -
/// cost without much return. The content checks in
/// content_integrity_test.dart catch the failures that actually matter.
///
/// (This file replaces the counter-app smoke test that `flutter create`
/// generates, which referenced a `MyApp` class this project does not have.)
void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: Center(child: SizedBox(width: 200, child: child))),
    );
  }

  group('HomeTile', () {
    testWidgets('shows its label and icon', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          HomeTile(
            icon: Icons.translate_rounded,
            label: 'Language',
            onTap: () {},
          ),
        ),
      );

      expect(find.text('Language'), findsOneWidget);
      expect(find.byIcon(Icons.translate_rounded), findsOneWidget);
    });

    testWidgets('reports a tap', (WidgetTester tester) async {
      int taps = 0;
      await tester.pumpWidget(
        wrap(
          HomeTile(
            icon: Icons.center_focus_strong_rounded,
            label: 'Scan',
            onTap: () => taps++,
          ),
        ),
      );

      await tester.tap(find.byType(HomeTile));
      await tester.pump();

      expect(taps, 1);
    });

    testWidgets('renders a long label in a non-Latin script without '
        'overflowing', (WidgetTester tester) async {
      // Telugu and Devanagari labels are taller and wider than their English
      // equivalents - the most likely place the grid breaks.
      await tester.pumpWidget(
        wrap(
          SizedBox(
            width: 160,
            height: 180,
            child: HomeTile(
              icon: Icons.cloud_off_rounded,
              label: 'ఇంటర్నెట్ లేకుండా',
              onTap: () {},
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('ఇంటర్నెట్ లేకుండా'), findsOneWidget);
    });

    testWidgets('highlighted variant still shows the label',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          HomeTile(
            icon: Icons.center_focus_strong_rounded,
            label: 'Scan & Upload',
            highlighted: true,
            onTap: () {},
          ),
        ),
      );

      expect(find.text('Scan & Upload'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('AppCard', () {
    testWidgets('renders its child', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const AppCard(child: Text('inside'))),
      );

      expect(find.text('inside'), findsOneWidget);
    });
  });
}
