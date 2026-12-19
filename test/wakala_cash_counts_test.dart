import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:surepesa/core/theme.dart';
import 'package:surepesa/operations/agency_applications.dart';
import 'package:surepesa/operations/agency_network.dart';
import 'package:surepesa/operations/preview.dart';
import 'package:surepesa/operations/workspace.dart';

void main() {
  test(
      'cash count becomes stale at physical handover and retains its original difference',
      () {
    final scope = OperationsPreview();
    scope.recordCashCount(1190000);
    final firstCount = scope.latestCashCount!;
    final out = scope.start(Service.cashOut, 'WK-01', 50000, 'SAMPLE-OUT');
    scope.resolve(out, true);
    expect(scope.currentCashCount, same(firstCount));
    expect(scope.cashDifference, -10000);
    expect(() => scope.recordCashCount(1150000), throwsStateError);

    scope.recordCash(out);
    expect(scope.currentCashCount, isNull);
    expect(scope.isCashCountStale(firstCount), isTrue);
    expect(firstCount.expected, 1200000);
    expect(firstCount.counted, 1190000);
    expect(firstCount.difference, -10000);

    final deposit = scope.start(Service.cashIn, 'WK-01', 50000, 'SAMPLE-IN');
    scope.resolve(deposit, true);
    expect(scope.cash, 1200000);
    expect(scope.currentCashCount, isNull);
    scope.recordCashCount(scope.cash);
    expect(scope.cashCountHistory, [scope.currentCashCount!, firstCount]);
    expect(scope.cashCountHistory.clear, throwsUnsupportedError);
  });

  test('cash counts stay scoped to the outlet and do not change its balance',
      () {
    final main = OperationsPreview()..recordCashCount(1234000);
    final other =
        AgencyNetwork(main, AgencyApplications()).create('Branch outlet');
    other.recordSampleOpening(cash: 80000, reserve: 0, confirmed: true);
    other.scope.recordCashCount(79000);
    expect(main.cash, 1200000);
    expect(other.scope.cash, 80000);
    expect(main.cashCountHistory.single.difference, 34000);
    expect(other.scope.cashCountHistory.single.difference, -1000);
  });

  testWidgets('Wakala reports expand per-outlet history and obey privacy',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final scope = OperationsPreview()..recordCashCount(1190000);
    final deposit = scope.start(Service.cashIn, 'WK-01', 50000, 'SAMPLE-IN');
    scope.resolve(deposit, true);
    scope.recordCashCount(1240000);
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: OperationsWorkspace(
          workspace: WorkspaceType.wakala, initialAgencyPreview: scope),
    ));
    await tester.tap(find.text('Reports'));
    await tester.pumpAndSettle();
    // "Today at a glance" sits above the cash count, so scroll to it.
    await tester.scrollUntilVisible(find.text('Current count'), 150,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Current count'), findsOneWidget);
    expect(find.text('Counted: TZS 1,240,000'), findsOneWidget);
    // Centre it so the tap is not swallowed by the bottom navigation bar.
    await tester.scrollUntilVisible(find.text('Count history'), 150,
        scrollable: find.byType(Scrollable).first);
    await Scrollable.ensureVisible(tester.element(find.text('Count history')),
        alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Count history'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Count before cash moved'), 150,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Count before cash moved'), findsOneWidget);
    expect(find.text('Expected at count: TZS 1,200,000'), findsOneWidget);

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide financial details'));
    await tester.pumpAndSettle();
    expect(find.text('Count history'), findsNothing);
    expect(find.text('Counted: TZS 1,240,000'), findsNothing);
    expect(find.text('Expected at count: TZS 1,200,000'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
