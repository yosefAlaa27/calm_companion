import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';

/// Converts Arabic-Indic (٠-٩) and Extended Arabic-Indic (۰-۹) digits to Latin (0-9).
String normalizeNumericDigits(String input) {
  const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
  const extArabicIndic = '۰۱۲۳۴۵۶۷۸۹';
  final sb = StringBuffer();
  for (final rune in input.trim().runes) {
    final ch = String.fromCharCode(rune);
    final idx1 = arabicIndic.indexOf(ch);
    if (idx1 >= 0) {
      sb.write(idx1);
      continue;
    }
    final idx2 = extArabicIndic.indexOf(ch);
    if (idx2 >= 0) {
      sb.write(idx2);
      continue;
    }
    if (ch == '٫' || ch == ',') {
      sb.write('.');
      continue;
    }
    sb.write(ch);
  }
  return sb.toString();
}

/// Parses a numeric habit quantity input.
/// Returns `null` when empty, negative, or non-numeric.
int? parseNumericHabitInput(
  String raw, {
  bool allowDecimal = false,
  int max = 100000,
}) {
  final normalized = normalizeNumericDigits(raw);
  if (normalized.isEmpty) return null;
  if (normalized.startsWith('-')) return null;

  if (allowDecimal) {
    final parsed = double.tryParse(normalized);
    if (parsed == null || parsed.isNaN || parsed.isInfinite || parsed < 0) {
      return null;
    }
    return parsed.round().clamp(0, max);
  }

  if (normalized.contains('.')) return null;
  final parsed = int.tryParse(normalized);
  if (parsed == null || parsed < 0) return null;
  return parsed.clamp(0, max);
}

Future<int?> showNumericProgressDialog(
  BuildContext context, {
  required int currentValue,
  required int targetValue,
  String? unit,
}) async {
  final allowDecimal = unit != null &&
      (unit.contains('كم') ||
          unit.contains('لتر') ||
          unit.toLowerCase().contains('km') ||
          unit.toLowerCase().contains('l'));
  final ctrl = TextEditingController(text: '$currentValue')
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: '$currentValue'.length,
    );
  final l10n = AppLocalizations.of(context);
  String? errorText;

  return showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        return AlertDialog(
          title: Text(l10n.translate('numeric_progress_title')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                keyboardType: TextInputType.numberWithOptions(
                  decimal: allowDecimal,
                ),
                decoration: InputDecoration(
                  hintText: '0',
                  suffixText: unit?.isNotEmpty == true ? unit : null,
                  errorText: errorText,
                ),
                onSubmitted: (_) {
                  final val = parseNumericHabitInput(
                    ctrl.text,
                    allowDecimal: allowDecimal,
                  );
                  if (val == null) {
                    setDialogState(() {
                      errorText = l10n.translate('numeric_progress_invalid');
                    });
                    return;
                  }
                  Navigator.of(ctx).pop(val);
                },
              ),
              const SizedBox(height: 6),
              Text(
                l10n.translate(
                  'numeric_progress_goal',
                  params: {
                    'target': '$targetValue',
                    'unit': unit ?? '',
                  },
                ).trim(),
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(l10n.translate('cancel')),
            ),
            FilledButton(
              onPressed: () {
                final val = parseNumericHabitInput(
                  ctrl.text,
                  allowDecimal: allowDecimal,
                );
                if (val == null) {
                  setDialogState(() {
                    errorText = l10n.translate('numeric_progress_invalid');
                  });
                  return;
                }
                Navigator.of(ctx).pop(val);
              },
              child: Text(l10n.translate('confirm')),
            ),
          ],
        );
      },
    ),
  );
}
