import 'package:flutter/material.dart';

import '../state/expense_store.dart';
import '../theme/app_colors.dart';

Future<bool> confirmDuplicateReceipt(
  BuildContext context,
  List<TransactionEntry> matches,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) {
        final textTheme = Theme.of(context).textTheme;
        return AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
          title: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: appTint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.receipt_long_outlined,
                  color: appPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Possible duplicate receipt',
                style: textTheme.titleLarge?.copyWith(
                  color: appInk,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'You already have an expense with this date and amount. '
                'Check the match before saving this receipt.',
                style: textTheme.bodyMedium?.copyWith(color: appMuted),
              ),
              const SizedBox(height: 16),
              Text(
                matches.length == 1 ? 'Existing expense' : 'Matching expenses',
                style: textTheme.labelLarge?.copyWith(color: appInk),
              ),
              for (final entry in matches.take(3))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _MatchingExpense(entry: entry),
                ),
            ],
          ),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          actionsOverflowButtonSpacing: 8,
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context, false),
              autofocus: true,
              child: const Text('Go back'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Add anyway'),
            ),
          ],
        );
      },
    ) ??
    false;

class _MatchingExpense extends StatelessWidget {
  const _MatchingExpense({required this.entry});

  final TransactionEntry entry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final merchant = entry.merchant?.trim();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: appTint,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            merchant == null || merchant.isEmpty ? entry.description : merchant,
            style: textTheme.bodyMedium?.copyWith(
              color: appInk,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                money(entry.amount),
                style: textTheme.titleMedium?.copyWith(
                  color: appPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                dateLabel(entry.date),
                style: textTheme.bodyMedium?.copyWith(color: appMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
