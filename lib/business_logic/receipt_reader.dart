import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'expense_validation.dart';

const receiptCurrencies = [
  'MYR',
  'USD',
  'GBP',
  'EUR',
  'SGD',
  'AUD',
  'CAD',
  'NZD',
  'HKD',
  'JPY',
  'CNY',
  'INR',
  'THB',
  'IDR',
  'PHP',
  'CHF',
];

String? detectReceiptCurrency(String text) {
  final upper = text.toUpperCase();
  for (final code in receiptCurrencies) {
    if (RegExp('\\b$code\\b').hasMatch(upper)) {
      return code == 'MYR' ? null : code;
    }
  }
  if (upper.contains('£')) return 'GBP';
  if (upper.contains('€')) return 'EUR';
  if (upper.contains('₹')) return 'INR';
  if (upper.contains('฿')) return 'THB';
  if (upper.contains('₱')) return 'PHP';
  if (upper.contains('¥')) return '¥';
  if (upper.contains(r'$')) {
    for (final entry in {
      r'US$': 'USD',
      r'S$': 'SGD',
      r'A$': 'AUD',
      r'C$': 'CAD',
      r'HK$': 'HKD',
      r'NZ$': 'NZD',
    }.entries) {
      if (upper.contains(entry.key)) return entry.value;
    }
    if (RegExp(
      r'\b(?:AL|AK|AZ|AR|CA|CO|CT|DE|FL|GA|HI|ID|IL|IN|IA|KS|KY|LA|ME|MD|MA|MI|MN|MS|MO|MT|NE|NV|NH|NJ|NM|NY|NC|ND|OH|OK|OR|PA|RI|SC|SD|TN|TX|UT|VT|VA|WA|WV|WI|WY|DC)\s+\d{5}\b',
    ).hasMatch(upper)) {
      return 'USD';
    }
    return r'$';
  }
  return null;
}

/// Prefer payable totals to subtotals, taxes, item prices and cash tendered.
String? receiptTotal(List<String> lines) => _receiptPayable(lines)?.amount;

({String amount, String? currency})? _receiptPayable(List<String> lines) {
  final label = RegExp(
    r'^\s*((?:grand|final|net|rounded)\s+total|total\s+(?:payable|due|amount)|amount\s+(?:due|payable)|jumlah\s+(?:besar|bayaran|keseluruhan)|total|jumlah)\b',
    caseSensitive: false,
  );
  final currencyToken = [
    r'RM|\(RM\)',
    ...receiptCurrencies,
    r'(?:US|HK|NZ|[SAC])?\$|[£€¥₹฿₱]',
  ].join('|');
  final amountOnly = RegExp(
    r'^\s*(?:\[\d+\]\s*)?[:=]?\s*(?:(' +
        currencyToken +
        r')\s*)?[:=]?\s*(\d{1,3}(?:[.,]\d{3})+|\d+)([.,]\s*[0-9O]{2})?\s*(?:' +
        '($currencyToken))?' +
        r'\s*$',
    caseSensitive: false,
  );
  final currencyOnly = RegExp(
    '^[:=]?\\s*($currencyToken)?'
    r'\s*[:=]?$',
    caseSensitive: false,
  );
  var bestRank = 0;
  final candidates = <String>{};
  final currencies = <String>{};
  for (var i = 0; i < lines.length; i++) {
    final match = label.firstMatch(lines[i]);
    if (match == null) continue;
    var tail = lines[i].substring(match.end).trim();
    final splitLabel = currencyOnly.firstMatch(tail);
    if (splitLabel != null && i + 1 < lines.length) {
      tail = lines[i + 1].trim();
    }
    final value = amountOnly.firstMatch(tail);
    if (value == null) continue;
    final rowCurrencies = <String>{};
    for (final marker in [
      splitLabel?.group(1),
      value.group(1),
      value.group(4),
    ].nonNulls) {
      final upper = marker.toUpperCase();
      final code = ['RM', '(RM)', 'MYR'].contains(upper)
          ? 'MYR'
          : detectReceiptCurrency(upper);
      if (code != null) rowCurrencies.add(code);
    }
    final cents = value.group(3)?.substring(1).trim().toUpperCase();
    if (cents == null &&
        !rowCurrencies.contains('JPY') &&
        !rowCurrencies.contains('¥')) {
      continue;
    }
    // OCR can mistake zeros for O. Only correct cents on a currency-marked total.
    if (rowCurrencies.isEmpty && (cents?.contains('O') ?? false)) continue;
    final whole = value.group(2)!.replaceAll(RegExp('[.,]'), '');
    final raw = '$whole.${cents?.replaceAll('O', '0') ?? '00'}';
    if (double.parse(raw) <= 0) {
      continue;
    }
    final rank = match.group(1)!.contains(' ') ? 2 : 1;
    if (rank < bestRank) continue;
    if (rank > bestRank) {
      candidates.clear();
      currencies.clear();
      bestRank = rank;
    }
    candidates.add(raw);
    currencies.addAll(rowCurrencies);
  }
  if (candidates.length != 1) return null;
  if (currencies.length > 1) {
    // A plain symbol adds no ambiguity when a specific code is also printed.
    if (currencies.any(_dollarCurrencies.contains)) currencies.remove(r'$');
    if (currencies.contains('JPY') || currencies.contains('CNY')) {
      currencies.remove('¥');
    }
  }
  return (
    amount: candidates.single,
    currency: currencies.length > 1 ? '?' : currencies.firstOrNull,
  );
}

const _dollarCurrencies = {'USD', 'SGD', 'AUD', 'CAD', 'NZD', 'HKD'};

String? receiptCurrencyForTotal(List<String> lines) =>
    _currencyForPayable(lines, _receiptPayable(lines)?.currency);

String? _currencyForPayable(List<String> lines, String? payableCurrency) {
  if (payableCurrency == 'MYR') return null;
  if (payableCurrency != null &&
      payableCurrency != r'$' &&
      payableCurrency != '¥') {
    return payableCurrency;
  }
  final referenceCurrencyLine = RegExp(
    r'\b(?:(?:exchange|conversion|fx)\s+rates?|equivalent)\b',
    caseSensitive: false,
  );
  final context = detectReceiptCurrency(
    lines.where((line) => !referenceCurrencyLine.hasMatch(line)).join('\n'),
  );
  return switch (payableCurrency) {
    r'$' => _dollarCurrencies.contains(context) ? context : r'$',
    '¥' => context == 'JPY' || context == 'CNY' ? context : '¥',
    _ => context,
  };
}

/// Suggest a date only when the calendar date and numeric order are clear.
DateTime? receiptPurchaseDate(List<String> lines, {DateTime? now}) {
  final date = _printedReceiptDate(lines);
  return date != null && !isFutureExpenseDate(date, now: now) ? date : null;
}

DateTime? _printedReceiptDate(List<String> lines) {
  final numeric = RegExp(
    r'(?<!\d)(\d{1,4})\s*([/.-])\s*(\d{1,2})\s*\2\s*(\d{2,4})(?!\d)',
  );
  final purchaseLabel = RegExp(
    r'^\s*(?:(?:transaction|purchase|receipt|invoice)\s+date|date\b|tarikh\b)',
    caseSensitive: false,
  );
  final unrelatedLabel = RegExp(
    r'\b(?:exp(?:iry|iration)?|valid|due|return by|printed)\b',
    caseSensitive: false,
  );
  final labelled = <DateTime?>{};
  final unlabelled = <DateTime?>{};
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (unrelatedLabel.hasMatch(line)) continue;
    final hasLabel =
        purchaseLabel.hasMatch(line) ||
        (i > 0 &&
            purchaseLabel.hasMatch(lines[i - 1]) &&
            !numeric.hasMatch(lines[i - 1]));
    final candidates = hasLabel ? labelled : unlabelled;
    for (final match in numeric.allMatches(line)) {
      final first = int.parse(match[1]!);
      final middle = int.parse(match[3]!);
      final last = int.parse(match[4]!);
      int year, month, day;
      if (match[1]!.length == 4) {
        year = first;
        month = middle;
        day = last;
      } else if (match[1]!.length <= 2 &&
          (match[4]!.length == 4 || match[4]!.length == 2) &&
          (first > 12 || middle > 12 || first == middle)) {
        year = match[4]!.length == 2 ? 2000 + last : last;
        month = first > 12 ? middle : first;
        day = first > 12 ? first : middle;
      } else {
        candidates.add(null);
        continue;
      }
      final date = DateTime(year, month, day);
      candidates.add(
        year >= 2000 &&
                year <= 2100 &&
                date.year == year &&
                date.month == month &&
                date.day == day
            ? date
            : null,
      );
    }
  }
  final choices = labelled.isNotEmpty ? labelled : unlabelled;
  return choices.length == 1 ? choices.single : null;
}

Future<
  ({
    String? total,
    String? foreignCurrency,
    List<String> lines,
    DateTime? date,
    bool futureDate,
  })
>
readReceipt(String path) async {
  final recognizer = TextRecognizer();
  try {
    final result = await recognizer.processImage(InputImage.fromFilePath(path));
    // OCR often separates the label and amount into different text blocks.
    final lines = result.blocks.expand((block) => block.lines).toList();
    final slopes = <double>[];
    for (final l in lines) {
      if (l.cornerPoints.length < 2) continue;
      final a = l.cornerPoints[0], b = l.cornerPoints[1];
      if (b.x - a.x < 40) continue;
      final slope = (b.y - a.y) / (b.x - a.x);
      if (slope.abs() < .5) slopes.add(slope);
    }
    slopes.sort();
    final slope = slopes.isEmpty ? 0.0 : slopes[slopes.length ~/ 2];
    double rowY(TextLine l) =>
        l.boundingBox.center.dy - slope * l.boundingBox.center.dx;
    lines.sort((a, b) => rowY(a).compareTo(rowY(b)));
    final rows = <String>[];
    var current = <TextLine>[];
    void finishRow() {
      current.sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
      rows.add(current.map((line) => line.text).join(' '));
      current = [];
    }

    for (final line in lines) {
      if (current.isNotEmpty &&
          (rowY(line) - rowY(current.first)).abs() >
              current.first.boundingBox.height * .55) {
        finishRow();
      }
      current.add(line);
    }
    if (current.isNotEmpty) finishRow();
    final payable = _receiptPayable(rows);
    final printedDate = _printedReceiptDate(rows);
    final future = printedDate != null && isFutureExpenseDate(printedDate);
    return (
      total: payable?.amount ?? _confirmedCardTotal(lines),
      foreignCurrency: _currencyForPayable(rows, payable?.currency),
      lines: rows,
      date: future ? null : printedDate,
      futureDate: future,
    );
  } finally {
    await recognizer.close();
  }
}

// Accept a displaced total only if a second card-payment row repeats it.
String? _confirmedCardTotal(List<TextLine> lines) {
  final matches = <String>{};
  final payment = RegExp(
    r'^(?:mastercard|visa|debit|credit card)\s+(?:sale|payment)$',
    caseSensitive: false,
  );
  final number = RegExp(r'^[£$]?\s*(\d+)[.,](\d{2})$');
  for (final label in lines.where(
    (l) => l.text.trim().toUpperCase() == 'TOTAL',
  )) {
    final box = label.boundingBox;
    final h = box.height;
    final nearby = lines
        .where(
          (l) =>
              l.boundingBox.left > box.right && number.hasMatch(l.text.trim()),
        )
        .toList();
    for (final card in lines.where((l) => payment.hasMatch(l.text.trim()))) {
      final gap = card.boundingBox.center.dy - box.center.dy;
      if (gap <= 0 || gap > 3 * h) continue;
      for (final first in nearby) {
        if ((first.boundingBox.center.dy - box.center.dy).abs() > 1.5 * h) {
          continue;
        }
        final repeated = nearby.any(
          (second) =>
              second.text.trim() == first.text.trim() &&
              second.boundingBox.center.dy > first.boundingBox.center.dy &&
              (second.boundingBox.center.dx - first.boundingBox.center.dx)
                      .abs() <
                  h &&
              (second.boundingBox.center.dy - card.boundingBox.center.dy)
                      .abs() <=
                  1.5 * h,
        );
        if (repeated) {
          final m = number.firstMatch(first.text.trim())!;
          matches.add('${m[1]}.${m[2]}');
        }
      }
    }
  }
  return matches.length == 1 ? matches.single : null;
}
