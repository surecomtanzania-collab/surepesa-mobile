import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:surepesa/core/theme.dart';
import 'package:surepesa/operations/preview.dart';
import 'package:surepesa/operations/workspace.dart';

void main() {
  testWidgets('Activity search combines with open-only and clears in privacy mode',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final scope = OperationsPreview();
    final completed = scope.start(Service.cashIn, 'WK-01', 20000, 'SAMPLE-COMPLETE');
    scope.resolve(completed, true);
    scope.start(Service.cashOut, 'WK-01', 40000, 'SAMPLE-PENDING',
        customerRef: 'SAMPLE-CUSTOMER');
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: OperationsWorkspace(
        workspace: WorkspaceType.wakala,
        initialAgencyPreview: scope,
      ),
    ));
    await tester.tap(find.byTooltip('Activity inbox'));
    await tester.pumpAndSettle();

    final search = find.byType(TextField);
    final completedReference = find.textContaining('SAMPLE-COMPLETE');
    final pendingReference = find.textContaining('SAMPLE-PENDING');
    await tester.enterText(search, '  sample-complete ');
    await tester.pumpAndSettle();
    expect(completedReference, findsOneWidget);
    expect(pendingReference, findsNothing);
    await tester.tap(find.text('Open only'));
    await tester.pumpAndSettle();
    expect(find.text('No transactions match your search.'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear activity search'));
    await tester.pumpAndSettle();
    expect(pendingReference, findsOneWidget);
    expect(completedReference, findsNothing);

    await tester.enterText(search, 'M-Pesa');
    await tester.pumpAndSettle();
    expect(pendingReference, findsOneWidget);
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide financial details'));
    await tester.pumpAndSettle();
    expect(search, findsNothing);
    expect(pendingReference, findsNothing);
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show financial details'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller!.text, isEmpty);
    expect(pendingReference, findsOneWidget);
  });
}
