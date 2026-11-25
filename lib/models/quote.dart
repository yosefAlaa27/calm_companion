import 'dart:math';

class Quote {
  final String arabic;
  final String english;

  const Quote({
    required this.arabic,
    required this.english,
  });

  String localized(String languageCode) {
    return languageCode == 'ar' ? arabic : english;
  }

  static const List<Quote> pool = [
    Quote(
      arabic: '«أحبُّ الأعمالِ إلى اللهِ أدومُها وإن قلَّ»',
      english: '"The most beloved deeds to Allah are those done consistently, even if small."',
    ),
    Quote(
      arabic: '«إذا عزمتَ فتوكل على الله»',
      english: '"Once you have decided, put your trust in Allah."',
    ),
    Quote(
      arabic: '«باركَ اللهُ لأمَّتي في بكورها»',
      english: '"Blessing lies in starting the day early."',
    ),
    Quote(
      arabic: '«ما لا يُدرَك كلُّه لا يُترَك جلُّه»',
      english: '"What cannot be achieved in full should not be abandoned in part."',
    ),
    Quote(
      arabic: '«قليلٌ دائمٌ خيرٌ من كثيرٍ منقطع»',
      english: '"A little done consistently is better than much done inconsistently."',
    ),
    Quote(
      arabic: '«قيمةُ كلِّ امرئٍ ما يُحسنُه»',
      english: '"A person\'s true value lies in what they master."',
    ),
    Quote(
      arabic: '«إنَّ مع العُسرِ يُسراً»',
      english: '"Indeed, with hardship comes ease."',
    ),
    Quote(
      arabic: '«الوقتُ كالسيفِ إن لم تقطعهُ قطعك»',
      english: '"Time is like a sword; guard it well before it slips away."',
    ),
  ];

  static Quote getRandomQuote() {
    final rand = Random();
    return pool[rand.nextInt(pool.length)];
  }
}
