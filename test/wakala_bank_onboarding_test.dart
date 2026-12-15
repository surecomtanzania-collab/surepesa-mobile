import 'dart:ui' show Size;

import 'package:flutter/material.dart' show TextField;
import 'package:flutter_test/flutter_test.dart';
import 'package:surepesa/main.dart';

void main() {
  testWidgets('an existing NMB agent can onboard and register a sample phone',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const OperationsPreviewApp());
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    await tester.tap(find.text('I am a Wakala'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Other providers'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other providers'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('NMB'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('NMB'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'SAMPLE-NMB');
    await tester.ensureVisible(find.text('Find sample agency'));
    await tester.tap(find.text('Find sample agency'));
    await tester.pumpAndSettle();
    expect(find.text('Mbezi test outlet'), findsOneWidget);
    await tester.tap(find.text('Request bank approval'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pumpAndSettle();
    expect(find.text('Register this phone'), findsOneWidget);
    expect(find.text('Open workspace'), findsNothing);

    await tester.tap(find.text('Activate test phone'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pumpAndSettle();
    expect(find.text('Test phone registration ready'), findsOneWidget);
    await tester.tap(find.text('Open workspace'));
    await tester.pumpAndSettle();
    expect(find.text('Quick services'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
