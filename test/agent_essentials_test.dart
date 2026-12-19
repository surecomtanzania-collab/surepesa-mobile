import 'package:flutter_test/flutter_test.dart';
import 'package:surepesa/core/strings.dart';
import 'package:surepesa/operations/preview.dart';

void main() {
  tearDown(() => appLang.value = AppLang.en);

  test('balances after a transaction match what resolving it does', () {
    final scope = OperationsPreview();
    final a = scope.connected.first;
    final float = a.balance, cash = scope.cash;

    final out = scope.balancesAfter(Service.cashOut, a, 50000)!;
    expect(out.float, float + 50000);
    expect(out.cash, cash - 50000);

    final cashIn = scope.balancesAfter(Service.cashIn, a, 20000)!;
    expect(cashIn.float, float - 20000);
    expect(cashIn.cash, cash + 20000);

    final refill = scope.balancesAfter(Service.refill, a, 30000)!;
    expect(refill.float, float + 30000);
    expect(refill.cash, cash);
  });

  test('business collections never show agent balances', () {
    final scope = OperationsPreview(wakala: false);
    expect(scope.balancesAfter(Service.collection, scope.accounts.first, 1000), isNull);
  });

  test('each account has its own low-float level', () {
    final scope = OperationsPreview();
    final a = scope.connected.first;
    a.lowFloatAt = a.balance + 1;
    expect(a.lowFloat, isTrue);
    a.lowFloatAt = a.balance;
    expect(a.lowFloat, isFalse);
    a.connected = false;
    a.lowFloatAt = a.balance + 1;
    expect(a.lowFloat, isFalse, reason: 'disconnected accounts do not raise alerts');
  });

  test('Kiswahili switches labels and falls back to English', () {
    expect(Service.cashOut.label, 'Cash out');
    appLang.value = AppLang.sw;
    expect(Service.cashOut.label, 'Toa pesa');
    expect(tr('Home'), 'Nyumbani');
    expect(tr('Untranslated text'), 'Untranslated text');
  });
}
