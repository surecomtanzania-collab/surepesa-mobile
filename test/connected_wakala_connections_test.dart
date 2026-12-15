import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:surepesa/core/theme.dart';
import 'package:surepesa/operations/api.dart';
import 'package:surepesa/operations/connected_workspace.dart';

void main() {
  testWidgets(
      'Wakala self-onboards, completes a bank cash-out and replenishes telco float',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const wk = 'f596d700-5430-42a4-8e21-94de3ebd7250';
    const telco = 'f596d700-5430-42a4-8e21-94de3ebd7251';
    const bank = 'f596d700-5430-42a4-8e21-94de3ebd7252';
    const reg = 'f596d700-5430-42a4-8e21-94de3ebd7253';
    const tx = 'f596d700-5430-42a4-8e21-94de3ebd7254';
    const refill = 'f596d700-5430-42a4-8e21-94de3ebd7256';
    var workspaceCreated = false;
    var linked = false;
    var device = '';
    var transaction = '';
    var refillState = '';
    bool refillCredited() => refillState == 'SIMULATED_COMPLETED';
    var correctStatus = false;
    Map<String, dynamic>? receipt;
    const receiptId = 'f596d700-5430-42a4-8e21-94de3ebd7255';
    void saveReceipt(String action, String key, {bool isRefill = false}) {
      receipt = {
        'id': receiptId,
        'workspaceId': wk,
        'recordId': isRefill ? refill : tx,
        'requestKey': key,
        'action': action,
        'state': isRefill ? refillState : transaction,
        'amountMinor': '500000',
        'committedAt': '2026-12-15T10:00:00Z',
        'acknowledged': false,
      };
    }

    final methods = <String>[];
    Map<String, String> identity(String provider, String code, String outlet) =>
        {
          'displayName': 'Sample $provider agency',
          'outletName': '$outlet test outlet',
          'outletRef': 'SAMPLE-OUTLET-$code',
          'role': 'AGENT',
          'status': 'SAMPLE_ACTIVE',
        };
    Map<String, dynamic> registration() => {
          'sandbox': true,
          'id': reg,
          'provider': 'CRDB',
          'sampleRef': 'SAMPLE-CRDB',
          'state': device,
          'accountId': device == 'SAMPLE_ACTIVE' ? bank : null,
          'activationExpiresAt': '2099-01-01T00:00:00Z',
        };
    Map<String, dynamic> connection() => {
          'sandbox': true,
          'id': telco,
          'provider': 'Mixx by Yas',
          'sampleRef': 'SAMPLE-MIXX',
          'state': 'SAMPLE_VERIFIED',
          'accountId': telco,
        };
    Map<String, dynamic> account(
            String id, String provider, String reference, String float) =>
        {
          'id': id,
          'provider': provider,
          'sample_ref': reference,
          'state': 'SAMPLE_ACTIVE',
          'floatMinor': float
        };
    http.Response json(Map<String, dynamic> r) =>
        http.Response(jsonEncode({'sandbox': true, ...r}), 200);
    final api = OperationsApi(
      origin: Uri.parse('https://sandbox.example.test'),
      token: () async => 'sample-token',
      transport: MockClient((request) async {
        final path = request.url.path;
        if (path == '/v1/workspaces') {
          if (request.method == 'POST') {
            expect(workspaceCreated, isFalse);
            expect(jsonDecode(request.body),
                {'kind': 'WAKALA', 'displayName': 'Sample outlet'});
            workspaceCreated = true;
            return http.Response('', 504);
          }
          return json({
            'workspaces': [
              if (workspaceCreated)
                {'id': wk, 'kind': 'WAKALA', 'display_name': 'Sample outlet'},
            ]
          });
        }
        if (path == '/v1/recovery') return json({'receipt': receipt});
        if (path == '/v1/recovery/$receiptId/acknowledge') {
          expect(receipt, isNotNull);
          final accepted = {...receipt!, 'acknowledged': true};
          receipt = null;
          return json({'receipt': accepted});
        }
        expect(path, startsWith('/v1/workspaces/$wk/'));
        final route = path.substring('/v1/workspaces/$wk/'.length);
        if (request.method == 'GET') {
          return switch (route) {
            'agency/position' => json({
                'currency': 'TZS',
                'cashMinor': transaction == 'SIMULATED_COMPLETED'
                    ? '119500000'
                    : '120000000',
                'reserveMinor': refillCredited() ? '99500000' : '100000000',
                'accounts': [
                  if (linked)
                    account(telco, 'Mixx by Yas', 'SAMPLE-MIXX',
                        refillCredited() ? '8500000' : '8000000'),
                  if (device == 'SAMPLE_ACTIVE')
                    account(bank, 'CRDB', 'SAMPLE-CRDB', '45000000'),
                ],
                'lastCashCount': null,
              }),
            'agency/operations' => json({
                'operations': [
                  if (refillState.isNotEmpty)
                    {
                      'sandbox': true,
                      'id': refill,
                      'service': 'REFILL',
                      'accountId': telco,
                      'currency': 'TZS',
                      'state': refillState,
                      'reference': 'SAMPLE-REFILL',
                      'amountMinor': '500000',
                    },
                  if (transaction.isNotEmpty)
                    {
                      'sandbox': true,
                      'id': tx,
                      'service': 'CASH_OUT',
                      'accountId': bank,
                      'currency': 'TZS',
                      'state': transaction,
                      'reference': 'SAMPLE-TRANSACTION',
                      'amountMinor': '500000'
                    },
                ]
              }),
            'transaction-status/$tx' => json({
                'source': 'SUREPESA_SANDBOX',
                'recordId': tx,
                'provider': 'CRDB',
                'phase': switch (transaction) {
                  'AWAITING_PROVIDER' => 'PENDING',
                  'AWAITING_CASH_HANDOVER' => 'CASH_HANDOVER_REQUIRED',
                  'SIMULATED_COMPLETED' => 'SAMPLE_COMPLETED',
                  _ => throw StateError('Unexpected status'),
                },
                'recordedState': transaction,
                'amountMinor': correctStatus ? '500000' : '600000',
                'currency': 'TZS',
                'externalProviderStatus': 'NOT_CONNECTED',
                'actualPaymentConfirmed': false,
                'observedAt': '2026-12-15T10:00:00Z',
              }),
            'transaction-status/$refill' => json({
                'source': 'SUREPESA_SANDBOX',
                'recordId': refill,
                'provider': 'Mixx by Yas',
                'phase': refillCredited() ? 'SAMPLE_COMPLETED' : 'PENDING',
                'recordedState': refillState,
                'amountMinor': '500000',
                'currency': 'TZS',
                'externalProviderStatus': 'NOT_CONNECTED',
                'actualPaymentConfirmed': false,
                'observedAt': '2026-12-15T10:15:00Z',
              }),
            'agency/reconciliation' => json({
                'source': 'SUREPESA_SANDBOX',
                'currency': 'TZS',
                'observedAt': '2026-12-15T10:10:00Z',
                'businessDate': '2026-12-15',
                'expectedCashMinor': '119500000',
                'completedCount': 1,
                'failedCount': 0,
                'openCount': 0,
                'completedVolumeMinor': '500000',
                'lastCashMovementAt': '2026-12-15T10:05:00Z',
                'cashCountCurrent': false,
                'accounts': [
                  {
                    'provider': 'Mixx by Yas',
                    'sampleRef': 'SAMPLE-MIXX',
                    'floatMinor': '8000000'
                  },
                  {
                    'provider': 'CRDB',
                    'sampleRef': 'SAMPLE-CRDB',
                    'floatMinor': '45500000'
                  },
                ],
                'cashCounts': [
                  {
                    'sandbox': true,
                    'createdAt': '2026-12-15T10:00:00Z',
                    'expectedMinor': '120000000',
                    'countedMinor': '119000000',
                    'differenceMinor': '-1000000',
                  },
                ],
              }),
            'provider-catalog' => json({
                'providers': [
                  {
                    'provider': 'Mixx by Yas',
                    'mode': 'SIMULATED',
                    'liveEnabled': false,
                    'requiresBankDevice': false,
                    'sampleAgencyIdentifiers': {
                      'AGENT_NUMBER': 'SAMPLE-MIXX',
                      'AGENCY_LINE': 'SAMPLE-LINE-MIXX'
                    },
                  },
                  {
                    'provider': 'CRDB',
                    'mode': 'SIMULATED',
                    'liveEnabled': false,
                    'requiresBankDevice': true,
                    'sampleAgencyIdentifiers': {'AGENT_NUMBER': 'SAMPLE-CRDB'},
                  },
                ]
              }),
            'provider-connections' => json({
                'attempts': [if (linked) connection()]
              }),
            'provider-connections/$bank' when device == 'SAMPLE_ACTIVE' =>
              json({
                'source': 'SUREPESA_SANDBOX',
                'accountId': bank,
                'provider': 'CRDB',
                'sampleRef': 'SAMPLE-CRDB',
                'verification': 'SAMPLE_VERIFIED',
                'observedAt': '2026-12-15T10:10:00Z',
                'currency': 'TZS',
                'sandboxFloatMinor': '45000000',
                'agencyIdentity': identity('CRDB', 'CRDB', 'Mlimani'),
              }),
            'bank-devices' => json({
                'registrations': [if (device.isNotEmpty) registration()]
              }),
            _ => throw StateError('Unexpected read $route'),
          };
        }
        final body = jsonDecode(request.body) as Map;
        if (route == 'agency/identity-lookup') {
          final match = switch ((
            body['provider'],
            body['identifierType'],
            body['identifier']
          )) {
            ('Mixx by Yas', 'AGENCY_LINE', 'SAMPLE-LINE-MIXX') => {
                'provider': 'Mixx by Yas',
                'sampleRef': 'SAMPLE-MIXX',
                ...identity('Mixx by Yas', 'MIXX', 'Kariakoo'),
              },
            ('CRDB', 'AGENT_NUMBER', 'SAMPLE-CRDB') => {
                'provider': 'CRDB',
                'sampleRef': 'SAMPLE-CRDB',
                ...identity('CRDB', 'CRDB', 'Mlimani'),
              },
            ('Mixx by Yas', 'AGENT_NUMBER', 'SAMPLE-NO-MATCH') => null,
            _ => throw StateError('Unexpected lookup'),
          };
          return json({'source': 'SUREPESA_SANDBOX', 'match': match});
        }
        methods.add(route);
        switch (route) {
          case 'provider-connections':
            expect(body, {
              'provider': 'Mixx by Yas',
              'sampleRef': 'SAMPLE-MIXX',
              'confirmed': true,
              'sampleOutcome': 'APPROVED'
            });
            expect(request.headers['idempotency-key'], isNotEmpty);
            linked = true;
            return json({'connection': connection()});
          case 'bank-devices':
            expect(body, {
              'provider': 'CRDB',
              'sampleRef': 'SAMPLE-CRDB',
              'confirmed': true,
              'sampleOutcome': 'APPROVED'
            });
            expect(request.headers['idempotency-key'], isNotEmpty);
            device = 'SAMPLE_APPROVED';
            return json({'registration': registration()});
          case 'bank-devices/$reg/activate':
            expect(device, 'SAMPLE_APPROVED');
            expect(body, {'confirmed': true});
            device = 'SAMPLE_ACTIVE';
            return json({'registration': registration()});
          case 'agency/operations':
            if (body['service'] == 'REFILL') {
              expect(receipt, isNull);
              expect(body['accountId'], telco);
              expect(body['amountMinor'], '500000');
              refillState = 'AWAITING_PROVIDER';
              saveReceipt('AGENCY_CREATE', request.headers['idempotency-key']!,
                  isRefill: true);
              return json({});
            }
            expect(device, 'SAMPLE_ACTIVE');
            expect(body['accountId'], bank);
            expect(body['service'], 'CASH_OUT');
            expect(body['amountMinor'], '500000');
            transaction = 'AWAITING_PROVIDER';
            saveReceipt('AGENCY_CREATE', request.headers['idempotency-key']!);
            return json({});
          case 'agency/operations/$tx/simulate':
            expect(receipt, isNull);
            expect(transaction, 'AWAITING_PROVIDER');
            expect(body, {'success': true});
            transaction = 'AWAITING_CASH_HANDOVER';
            saveReceipt('AGENCY_SIMULATE', request.headers['idempotency-key']!);
            return json({});
          case 'agency/operations/$tx/handover':
            expect(receipt, isNull);
            expect(transaction, 'AWAITING_CASH_HANDOVER');
            expect(body, {'confirmed': true});
            transaction = 'SIMULATED_COMPLETED';
            saveReceipt('AGENCY_HANDOVER', request.headers['idempotency-key']!);
            return json({});
          case 'agency/operations/$refill/simulate':
            expect(receipt, isNull);
            expect(refillState, 'AWAITING_PROVIDER');
            expect(body, {'success': true});
            refillState = 'SIMULATED_COMPLETED';
            saveReceipt('AGENCY_SIMULATE', request.headers['idempotency-key']!,
                isRefill: true);
            return json({});
          default:
            throw StateError('Unexpected write $route');
        }
      }),
    );

    Future<void> tap(String label) async {
      final target = find.text(label).last;
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(MaterialApp(
        theme: buildTheme(), home: ConnectedOperationsDashboard(api: api)));
    await tester.pumpAndSettle();
    await tap('Set up Wakala');
    await tester.enterText(find.byType(TextFormField), 'Sample outlet');
    await tap('Continue to provider setup');
    expect(find.text('Connect Wakala accounts'), findsOneWidget);
    await tap('Provider');
    await tester.tap(find.text('Mixx by Yas').hitTestable().first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'SAMPLE-NO-MATCH');
    await tap('Find sample agency');
    expect(find.text('No sample agency matched this provider and identifier.'),
        findsOneWidget);
    expect(find.text('Authorize sample account'), findsNothing);
    await tap('Agent number');
    await tap('Agency line');
    await tester.enterText(find.byType(TextFormField), 'SAMPLE-LINE-MIXX');
    await tap('Find sample agency');
    expect(find.text('Sample Mixx by Yas agency'), findsOneWidget);
    expect(find.text('Kariakoo test outlet'), findsOneWidget);
    await tap('Authorize sample account');
    expect(find.text('Sample account linked'), findsOneWidget);

    await tester.tap(find.text('Mixx by Yas').hitTestable().first);
    await tester.pumpAndSettle();
    await tap('CRDB');
    await tester.enterText(find.byType(TextFormField), 'SAMPLE-CRDB');
    await tap('Find sample agency');
    expect(find.text('Sample CRDB agency'), findsOneWidget);
    await tap('Request bank approval');
    expect(find.text('Approved · device activation required'), findsOneWidget);
    expect(device, 'SAMPLE_APPROVED');
    await tap('Activate this device');
    await tap('Activate sample device');
    expect(find.text('Sample device active'), findsOneWidget);
    final bankProfile = find.byKey(const ValueKey('profile-$reg'));
    await tester.scrollUntilVisible(bankProfile, 240,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(bankProfile);
    await tester.pumpAndSettle();
    expect(find.text('Mlimani test outlet'), findsOneWidget);
    expect(find.text('Sample float · TZS 450000.00'), findsOneWidget);
    await tap('Close');

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('TZS 80,000'), findsOneWidget);
    expect(find.text('TZS 450,000'), findsOneWidget);
    await tap('New sample operation');
    await tap('Mixx by Yas · SAMPLE-MIXX');
    await tap('CRDB · SAMPLE-CRDB');
    await tap('Cash in');
    expect(find.text('Get float'), findsNothing);
    await tap('Cash out');
    await tester.enterText(find.byKey(const ValueKey('sample-amount')), '5000');
    await tester.pumpAndSettle();
    await tap('Create sample');
    expect(find.textContaining('Awaiting sample provider'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('View transaction').hitTestable(),
      280,
      scrollable: find.byType(Scrollable).first,
    );
    await tap('View transaction');
    expect(find.text('Server status could not be verified.'), findsOneWidget);
    expect(find.text('Simulate provider confirmation'), findsNothing);
    correctStatus = true;
    await tap('Try refreshing');
    expect(find.text('Awaiting sample provider'), findsOneWidget);
    expect(find.text('Reference · SAMPLE-TRANSACTION'), findsOneWidget);
    expect(find.text('Review sample cash handover'), findsNothing);
    await tap('Review receipt and continue');
    await tap('Simulate provider confirmation');
    await tap('Confirm sample action');
    expect(find.text('Sample cash handover pending'), findsOneWidget);
    expect(transaction, 'AWAITING_CASH_HANDOVER');
    await tap('Review receipt and continue');
    await tap('Review sample cash handover');
    await tap('Record sample handover');
    expect(find.text('Sample transaction completed'), findsOneWidget);
    expect(find.text('Review sample cash handover'), findsNothing);
    await tap('Review receipt and continue');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('TZS 1,195,000'), findsOneWidget);
    expect(methods, [
      'provider-connections',
      'bank-devices',
      'bank-devices/$reg/activate',
      'agency/operations',
      'agency/operations/$tx/simulate',
      'agency/operations/$tx/handover',
    ]);
    await tap('Review reconciliation');
    expect(find.text('Count before cash moved'), findsOneWidget);
    expect(find.text('TZS 1,195,000'), findsOneWidget);
    expect(find.text('-TZS 10,000'), findsOneWidget);
    expect(find.text('2026-12-15 · Tanzania business day'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('TZS 455,000').hitTestable(),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('TZS 80,000'), findsWidgets);
    expect(find.text('TZS 455,000'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap('Get sample float');
    expect(find.text('Mixx by Yas · SAMPLE-MIXX'), findsOneWidget);
    final amount = find.byKey(const ValueKey('sample-amount'));
    await tester.enterText(amount, '1000001');
    await tester.pumpAndSettle();
    expect(find.text('Amount exceeds the sample funding reserve.'),
        findsOneWidget);
    final request = find.widgetWithText(FilledButton, 'Request sample float');
    expect(tester.widget<FilledButton>(request).onPressed, isNull);
    await tester.enterText(amount, '5000');
    await tester.pumpAndSettle();
    expect(find.text('Sample float if approved'), findsOneWidget);
    expect(find.text('TZS 85,000'), findsOneWidget);
    await tap('Request sample float');
    expect(refillState, 'AWAITING_PROVIDER');
    expect(find.text('TZS 80,000'), findsOneWidget);
    expect(find.text('TZS 85,000'), findsNothing);
    final refillRecord = find.byKey(const ValueKey('agency-record-$refill'));
    await tester.scrollUntilVisible(refillRecord, 280,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(refillRecord);
    await tester.pumpAndSettle();
    await tester.tap(refillRecord);
    await tester.pumpAndSettle();
    expect(find.text('The sample provider has not credited this request yet.'),
        findsOneWidget);
    await tap('Review receipt and continue');
    await tap('Simulate provider confirmation');
    await tap('Confirm sample action');
    expect(find.text('Current Mixx by Yas sample float · TZS 85,000'),
        findsOneWidget);
    expect(find.text('Review sample cash handover'), findsNothing);
    await tap('Review receipt and continue');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('TZS 85,000'), findsOneWidget);
    expect(find.text('TZS 995,000'), findsOneWidget);
    expect(find.text('TZS 1,195,000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
