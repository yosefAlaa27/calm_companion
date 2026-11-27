import 'dart:math';
import '../data/quotes.dart';

enum QuoteKind {
  poetry,
  wisdom,
}

class Quote {
  final String id;
  final String ar;
  final String en;
  final String? author;
  final QuoteKind kind;

  const Quote({
    required this.id,
    required this.ar,
    required this.en,
    this.author,
    this.kind = QuoteKind.wisdom,
  });

  String get arabic => ar;
  String get english => en;

  String localized(String languageCode) {
    return languageCode == 'ar' ? ar : en;
  }

  /// Formats poetry with its two hemistichs on two separate lines.
  String formattedForDisplay(String languageCode) {
    final text = localized(languageCode);
    if (kind == QuoteKind.poetry && text.contains('/')) {
      final parts = text
          .split('/')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (parts.length >= 2) {
        return '${parts[0]}\n${parts[1]}';
      }
    }
    return text;
  }

  static List<Quote> get pool => mizanQuotesLibrary;

  static Quote getRandomQuote() {
    final rand = Random();
    return pool[rand.nextInt(pool.length)];
  }
}
