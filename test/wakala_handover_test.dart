import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:surepesa/core/theme.dart';
import 'package:surepesa/operations/connectivity.dart';
import 'package:surepesa/operations/preview.dart';
import 'package:surepesa/operations/provider_connection.dart';
import 'package:surepesa/operations/workspace.dart';

void main() {
  testWidgets('Bank cash-out can resume from details after data reconnects',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final scope = OperationsPreview();
    final bank = scope.account('WK-05');
    final link = SampleProviderConnection(scope.providerFixture(bank));
    link.authorize(TransactionChannel.data);
    link.receive(SampleProviderOutcome.approved, TransactionChannel.data);
    link.activateSampleBankDevice(TransactionChannel.data);
    link.synchronize(TransactionChannel.data);
    scope.connectVerifiedSample(bank.id, link.snapshot!);
    final entry = scope.start(Service.cashOut, bank.id, 20000, 'SAMPLE-BANK');
    final originalCash = scope.cash;
    final originalFloat = bank.balance;
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: OperationsWorkspace(
        workspace: WorkspaceType.wakala,
        initialAgencyPreview: scope,
        initialEnvironment: SampleEnvironment.dataUnavailable,
      ),
    ));

    await tester.tap(find.byTooltip('Activity inbox'));
    await tester.pumpAndSettle();
    final approve = find.widgetWithText(FilledButton, 'Simulate provider confirmation');
    expect(tester.widget<FilledButton>(approve).onPressed, isNull);
    final details = find.text('Transaction details');
    final review = find.text('Review provider response');
    await tester.tap(details);
    await tester.pumpAndSettle();
    expect(review, findsNothing);
    expect(find.text('Reconnect to data to check this bank transaction.'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(entry.status, PreviewStatus.pending);
    expect(bank.balance, originalFloat);

    await tester.tap(find.byTooltip('Preview controls · USSD'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<SampleEnvironment>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No data bundle').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(details);
    await tester.pumpAndSettle();
    await tester.tap(review);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep pending'));
    await tester.pumpAndSettle();
    expect(entry.status, PreviewStatus.pending);
    await tester.tap(review);
    await tester.pumpAndSettle();
    await tester.tap(approve);
    await tester.pumpAndSettle();
    expect(entry.status, PreviewStatus.confirmed);
    expect(entry.lastChannel, TransactionChannel.zeroRated);
    expect(scope.cash, originalCash);
    expect(bank.balance, originalFloat + entry.amount);
    expect(review, findsNothing);

    await tester.tap(find.text('Review cash handover'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record handover'));
    await tester.pumpAndSettle();
    expect(entry.status, PreviewStatus.completed);
    expect(scope.entries, [entry]);
    expect(scope.cash, originalCash - entry.amount);
    expect(find.text('Transaction completed'), findsOneWidget);
  });

  testWidgets('A pending transaction guides the agent back to open activity',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final scope = OperationsPreview();
    final entry = scope.start(Service.cashIn, 'WK-01', 20000, 'SAMPLE-CASH-IN');
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: OperationsWorkspace(
        workspace: WorkspaceType.wakala,
        initialAgencyPreview: scope,
      ),
    ));

    final review = find.text('Review open activity');
    final navigation = find.byType(NavigationBar);
    expect(find.text('Provider confirmation pending'), findsOneWidget);
    await tester.ensureVisible(review);
    await tester.tap(review);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue);
    expect(find.textContaining(entry.reference), findsOneWidget);

    await tester.tap(find.descendant(
        of: navigation, matching: find.text('Reports')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(review, 150,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Record cash count'), findsNothing);
    // "Today at a glance" pushes the button low; keep it clear of the navigation bar.
    await tester.ensureVisible(review);
    await tester.pumpAndSettle();
    await tester.tap(review);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simulate provider confirmation'));
    await tester.pumpAndSettle();
    expect(entry.status, PreviewStatus.completed);
    expect(find.text('No matching records.'), findsOneWidget);

    await tester.tap(find.descendant(of: navigation, matching: find.text('Home')));
    await tester.pumpAndSettle();
    expect(find.text('Provider confirmation pending'), findsNothing);
    expect(review, findsNothing);
  });

  testWidgets(
      'Wakala handover can be deferred and completed from private details',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final scope = OperationsPreview();
    final entry = scope.start(
      Service.cashOut,
      'WK-01',
      20000,
      'SAMPLE-CASH-OUT',
      customerRef: 'SAMPLE-CUSTOMER',
    );
    scope.resolve(entry, true);
    final originalCash = scope.cash;
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: OperationsWorkspace(
        workspace: WorkspaceType.wakala,
        initialAgencyPreview: scope,
      ),
    ));
    await tester.tap(find.byTooltip('Hide financial details'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(NavigationBar), matching: find.text('Activity')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review cash handover'));
    await tester.pumpAndSettle();
    expect(find.text('TZS 20,000'), findsNothing);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(entry.status, PreviewStatus.confirmed);
    expect(scope.cash, originalCash);

    await tester.tap(find.text('Transaction details'));
    await tester.pumpAndSettle();
    expect(find.text('Cash handover pending'), findsOneWidget);
    expect(find.text(entry.reference), findsNothing);
    expect(find.text(entry.customerRef!), findsNothing);
    expect(find.text('Agency line •4521'), findsNothing);
    await tester.tap(find.text('Review cash handover'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record handover'));
    await tester.pumpAndSettle();
    expect(entry.status, PreviewStatus.completed);
    expect(scope.cash, originalCash - 20000);
    expect(find.text('Transaction completed'), findsOneWidget);
    expect(find.text('Review cash handover'), findsNothing);
    expect(find.text('Receipt messages'), findsNothing);
    expect(find.text('TZS 20,000'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
