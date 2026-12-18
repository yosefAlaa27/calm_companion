import 'package:flutter/material.dart';
import '../models/quote.dart';
import '../theme/colors.dart';

class SmartQuoteFitResult {
  final double fontSize;
  final bool fits;

  const SmartQuoteFitResult({
    required this.fontSize,
    required this.fits,
  });
}

/// Computes the largest font size in [16.0, 30.0] (step 1.0) that fits inside
/// [maxWidth] x [maxHeight]. Never goes below 16.0.
SmartQuoteFitResult computeBestQuoteFontSize({
  required String text,
  required double maxWidth,
  required double maxHeight,
  required TextDirection textDirection,
  required TextScaler textScaler,
  String? fontFamily,
  double minSize = 16.0,
  double maxSize = 30.0,
}) {
  if (maxWidth <= 0 || maxHeight <= 0) {
    return SmartQuoteFitResult(fontSize: minSize, fits: false);
  }

  for (double size = maxSize; size >= minSize; size -= 1.0) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: fontFamily,
          fontSize: size,
          height: 1.4,
          fontWeight: size > 20 ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: textDirection,
      textScaler: textScaler,
    )..layout(maxWidth: maxWidth);

    if (painter.height <= maxHeight && painter.width <= maxWidth + 0.5) {
      return SmartQuoteFitResult(fontSize: size, fits: true);
    }
  }

  return SmartQuoteFitResult(fontSize: minSize, fits: false);
}

class SmartQuoteCard extends StatelessWidget {
  final String text;
  final String? author;
  final QuoteKind kind;
  final bool isArabic;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const SmartQuoteCard({
    super.key,
    required this.text,
    this.author,
    this.kind = QuoteKind.wisdom,
    required this.isArabic,
    required this.onTap,
    required this.onLongPress,
  });

  void _showFullQuoteSheet(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            20,
            24,
            28 + MediaQuery.viewPaddingOf(ctx).bottom,
          ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: isArabic ? 'Amiri' : null,
                fontSize: 22,
                height: 1.6,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (author != null && author!.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                '— ${author!.trim()}',
                style: TextStyle(
                  fontSize: 13,
                  color: isDark
                      ? MizanColors.textMutedDark
                      : MizanColors.textMutedLight,
                ),
              ),
            ],
          ],
        ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final hasAuthor = author != null && author!.trim().isNotEmpty;

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        key: const Key('home_quote_card'),
        padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final authorReserve = hasAuthor ? 18.0 : 0.0;
            final availableHeight =
                (constraints.maxHeight.isFinite ? constraints.maxHeight : 100.0) -
                    authorReserve;
            final availableWidth = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : 180.0;

            final fit = computeBestQuoteFontSize(
              text: text,
              maxWidth: availableWidth,
              maxHeight: availableHeight > 20 ? availableHeight : 20,
              textDirection: textDirection,
              textScaler: textScaler,
              fontFamily: isArabic ? 'Amiri' : null,
            );

            final quoteText = Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: isArabic ? 'Amiri' : null,
                fontSize: fit.fontSize,
                height: 1.4,
                fontWeight: fit.fontSize > 20 ? FontWeight.w700 : FontWeight.w500,
                color: isDark
                    ? MizanColors.textPrimaryDark
                    : MizanColors.textPrimaryLight,
              ),
            );

            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: fit.fits
                      ? Center(child: quoteText)
                      : GestureDetector(
                          onDoubleTap: () => _showFullQuoteSheet(context),
                          child: SingleChildScrollView(
                            child: quoteText,
                          ),
                        ),
                ),
                if (hasAuthor) ...[
                  const SizedBox(height: 2),
                  Text(
                    author!.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? MizanColors.textMutedDark
                          : MizanColors.textMutedLight,
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
