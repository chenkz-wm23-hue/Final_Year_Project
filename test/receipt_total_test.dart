import 'package:flutter_test/flutter_test.dart';
import 'package:final_year_project/business_logic/receipt_reader.dart';

void main() {
  test('reads split OCR totals with spaced cents and a misread zero', () {
    const restaurant = [
      '6ST SUB TOTAL RM216., 03',
      '61 GST RM12.97',
      'TOTAL',
      'RM229. 0O',
      'RM250. 00',
      'CASH RM21. 00',
    ];
    expect(receiptTotal(restaurant), '229.00');
    expect(receiptCurrencyForTotal(restaurant), isNull);
    expect(receiptTotal(['Total 229. 0O']), isNull);
    expect(receiptTotal(['Total RM229. NO']), isNull);
    expect(receiptTotal(['Total RM229. 0O', 'Total RM250. 00']), isNull);
    expect(receiptTotal(['Grand total (RM):', '229. 0O']), '229.00');
  });

  test(
    'reads whole yen totals without treating unmarked integers as money',
    () {
      const yen = ['TOKYO STORE', 'Grand Total JPY 1,200'];
      expect(receiptTotal(yen), '1200.00');
      expect(receiptCurrencyForTotal(yen), 'JPY');
      const symbolOnly = ['Grand Total ¥1200'];
      expect(receiptTotal(symbolOnly), '1200.00');
      expect(receiptCurrencyForTotal(symbolOnly), '¥');
      expect(receiptTotal(['Grand Total 1200']), isNull);
    },
  );
  test('ignores a foreign-currency equivalent below an unmarked total', () {
    const lines = [
      'Subtotal RM 70.00',
      'Grand total 73.40',
      'USD equivalent 18.00',
    ];
    expect(receiptTotal(lines), '73.40');
    expect(receiptCurrencyForTotal(lines), isNull);
  });
  test('suggests unambiguous receipt dates and rejects uncertain dates', () {
    expect(receiptPurchaseDate(['Date: 2026-10-29']), DateTime(2026, 10, 29));
    expect(
      receiptPurchaseDate(['Tarikh', '29/10/2026']),
      DateTime(2026, 10, 29),
    );
    expect(receiptPurchaseDate(['Date: 11/21/2024']), DateTime(2024, 11, 21));
    expect(receiptPurchaseDate(['Date: 06/07/2026']), isNull);
    expect(receiptPurchaseDate(['Date: 2026-02-30']), isNull);
    expect(receiptPurchaseDate(['Expiry: 2026-10-29']), isNull);
    expect(receiptPurchaseDate(['2026-10-29', '2026-11-05']), isNull);
    expect(
      receiptPurchaseDate(['16/08/72'], now: DateTime.utc(2026, 11, 28)),
      isNull,
    );
  });
  test(
    'prefers the currency next to the payable total over reference rates',
    () {
      expect(
        receiptCurrencyForTotal([
          'Grand Total RM 73.40',
          'Exchange rate USD 1 = RM 4.10',
        ]),
        isNull,
      );
      expect(
        receiptCurrencyForTotal([
          'Grand Total USD 73.40',
          'Exchange rate USD 1 = MYR 4.10',
        ]),
        'USD',
      );
      expect(
        receiptCurrencyForTotal([
          'Grand Total (RM):',
          '73.40',
          'Cash USD 20.00',
        ]),
        isNull,
      );
      expect(receiptCurrencyForTotal(['Grand Total USD 73.40 MYR']), '?');
      expect(
        receiptCurrencyForTotal([r'Denver, CO 80205', r'Total $15.88']),
        'USD',
      );
    },
  );
  test(
    'identifies explicit currencies and leaves ambiguous dollars for review',
    () {
      expect(detectReceiptCurrency(r'Total S$12.80'), 'SGD');
      expect(detectReceiptCurrency('Total £5.08'), 'GBP');
      expect(detectReceiptCurrency(r'Denver, CO 80205 Total $15.88'), 'USD');
      expect(detectReceiptCurrency(r'Total $15.88'), r'$');
      expect(receiptTotal(['Total 1.234,56 EUR']), '1234.56');
      expect(receiptTotal(['Total TAX 12.30']), isNull);
    },
  );
  test('reads payable totals and ignores cash, change and item counts', () {
    expect(
      receiptTotal([
        'SUB TOTAL 20.00',
        'TOTAL 21.20',
        'CASH RM 50.00',
        'CHANGE 28.80',
      ]),
      '21.20',
    );
    expect(
      receiptTotal(['Total 10.00', 'Grand Total (RM) 1,234.56']),
      '1234.56',
    );
    expect(receiptTotal(['Jumlah Bayaran:', 'RM 24.70']), '24.70');
    expect(
      receiptTotal(['Total items: 2', 'Tax 5.00', 'Change 11.00']),
      isNull,
    );
    expect(receiptTotal(['Total 12.00', 'Total 15.00']), isNull);
    expect(receiptTotal(['Total -4.00']), isNull);
    expect(receiptTotal([r'Total $15,88']), '15.88');
    expect(receiptTotal(['Rounded Total (RM): 20.00']), '20.00');
    expect(receiptTotal(['Total [24] 53.28']), '53.28');
  });
}
