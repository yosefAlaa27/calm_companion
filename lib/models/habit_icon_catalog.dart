import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

// GENERATED FILE — kept in sync with Android drawables via tools/generate_habit_icons.py.

enum HabitOutlineCategory {
  productivity('الإنتاجية', 'Productivity'),
  fitness('الرياضة واللياقة', 'Fitness'),
  health('الصحة', 'Health'),
  commitment('الالتزام والانتظام', 'Commitment'),
  timeOfDay('أوقات اليوم', 'Time of Day'),
  spiritual('العبادة والروحانيات', 'Spiritual'),
  homeLife('المنزل والحياة', 'Home & Life'),
  mindfulness('تأمل وهدوء', 'Mindfulness'),
  hobbies('مهارات وهوايات', 'Skills & Hobbies');

  final String labelAr;
  final String labelEn;

  const HabitOutlineCategory(this.labelAr, this.labelEn);
}

/// Normalizes Arabic text for search: strips diacritics (tashkeel),
/// unifies alef/hamza variants (أ إ آ -> ا), alef maksura (ى -> ي), and ta marbuta (ة -> ه).
String normalizeArabicSearch(String input) {
  final stripped = input.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '');
  return stripped
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ٱ', 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .toLowerCase()
      .trim();
}

class HabitOutlineIconItem {
  final String iconKey;
  final IconData icon;
  final String legacyEmoji;
  final HabitOutlineCategory category;
  final String labelAr;
  final List<String> tags;

  const HabitOutlineIconItem({
    required this.iconKey,
    required this.icon,
    required this.legacyEmoji,
    required this.category,
    required this.labelAr,
    this.tags = const [],
  });

  bool matches(String query) {
    final q = normalizeArabicSearch(query);
    if (q.isEmpty) return true;
    if (iconKey.toLowerCase().contains(q)) return true;
    if (normalizeArabicSearch(labelAr).contains(q)) return true;
    if (normalizeArabicSearch(category.labelAr).contains(q)) return true;
    if (category.labelEn.toLowerCase().contains(q)) return true;
    return tags.any((t) => normalizeArabicSearch(t).contains(q));
  }
}

class HabitIconCatalog {
  static const String defaultIconKey = 'check';

  static const List<HabitOutlineIconItem> all = [
    HabitOutlineIconItem(iconKey: 'check', icon: Symbols.check_circle, legacyEmoji: '✅', category: HabitOutlineCategory.productivity, labelAr: 'إنجاز ومهام', tags: ['صح', 'مهمة', 'انجاز', 'مكتمل']),
    HabitOutlineIconItem(iconKey: 'edit', icon: Symbols.edit_note, legacyEmoji: '📝', category: HabitOutlineCategory.productivity, labelAr: 'كتابة وملاحظات', tags: ['تدوين', 'مذكرة', 'قلم', 'ملاحظات']),
    HabitOutlineIconItem(iconKey: 'book', icon: Symbols.menu_book, legacyEmoji: '📚', category: HabitOutlineCategory.productivity, labelAr: 'قراءة وكتب', tags: ['كتاب', 'مطالعة', 'مذاكرة', 'قراءه']),
    HabitOutlineIconItem(iconKey: 'school', icon: Symbols.school, legacyEmoji: '🎓', category: HabitOutlineCategory.productivity, labelAr: 'تعلم ودراسة', tags: ['تخرج', 'جامعة', 'علم', 'دراسه']),
    HabitOutlineIconItem(iconKey: 'laptop', icon: Symbols.laptop_mac, legacyEmoji: '💻', category: HabitOutlineCategory.productivity, labelAr: 'عمل وبرمجة', tags: ['حاسوب', 'لابتوب', 'شغل', 'كمبيوتر']),
    HabitOutlineIconItem(iconKey: 'timer', icon: Symbols.timer, legacyEmoji: '⏱️', category: HabitOutlineCategory.productivity, labelAr: 'تركيز ومؤقت', tags: ['ساعة', 'بومودورو', 'وقت', 'مؤقت']),
    HabitOutlineIconItem(iconKey: 'calendar', icon: Symbols.calendar_today, legacyEmoji: '📅', category: HabitOutlineCategory.productivity, labelAr: 'تخطيط وجدول', tags: ['تقويم', 'تنظيم', 'موعد', 'جدول']),
    HabitOutlineIconItem(iconKey: 'target', icon: Symbols.target, legacyEmoji: '🎯', category: HabitOutlineCategory.productivity, labelAr: 'هدف وتركيز', tags: ['أهداف', 'تصويب', 'تركيز']),
    HabitOutlineIconItem(iconKey: 'checklist', icon: Symbols.checklist, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'قائمة مهام', tags: ['مهام', 'قائمه', 'تنظيم']),
    HabitOutlineIconItem(iconKey: 'code', icon: Symbols.code, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'برمجة وتطوير', tags: ['كود', 'تطوير', 'تقنية']),
    HabitOutlineIconItem(iconKey: 'inbox', icon: Symbols.inbox, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'صندوق الوارد', tags: ['بريد', 'رسائل', 'فرز']),
    HabitOutlineIconItem(iconKey: 'email', icon: Symbols.mail, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'مراسلات وبريد', tags: ['ايميل', 'بريد', 'رسالة']),
    HabitOutlineIconItem(iconKey: 'language', icon: Symbols.translate, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'تعلم لغة', tags: ['لغات', 'انجليزي', 'ترجمة']),
    HabitOutlineIconItem(iconKey: 'deep_work', icon: Symbols.work_outline, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'عمل عميق', tags: ['تركيز', 'انتاج', 'مكتب']),
    HabitOutlineIconItem(iconKey: 'ideas', icon: Symbols.lightbulb, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'أفكار وإبداع', tags: ['فكرة', 'ابتكار', 'تفكير']),
    HabitOutlineIconItem(iconKey: 'summary', icon: Symbols.description, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'ملخص ومستند', tags: ['ملف', 'تقرير', 'مقال']),
    HabitOutlineIconItem(iconKey: 'podcast', icon: Symbols.mic, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'تحدث وإلقاء', tags: ['صوت', 'مايك', 'تسجيل']),
    HabitOutlineIconItem(iconKey: 'launch', icon: Symbols.rocket_launch, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'مشروع وانطلاقة', tags: ['انجاز', 'مبادرة', 'عمل']),
    HabitOutlineIconItem(iconKey: 'review', icon: Symbols.fact_check, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'مراجعة يومية', tags: ['تدقيق', 'تقييم', 'انجاز']),
    HabitOutlineIconItem(iconKey: 'notes', icon: Symbols.sticky_note_2, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'تدوين سريع', tags: ['دفتر', 'كتابة', 'يوميات']),
    HabitOutlineIconItem(iconKey: 'weights', icon: Symbols.fitness_center, legacyEmoji: '🏋️', category: HabitOutlineCategory.fitness, labelAr: 'رفع أثقال وتمارين', tags: ['جيم', 'حديد', 'رياضة', 'دمبل']),
    HabitOutlineIconItem(iconKey: 'run', icon: Symbols.directions_run, legacyEmoji: '🏃', category: HabitOutlineCategory.fitness, labelAr: 'جري وركض', tags: ['عدو', 'لياقة', 'ركض']),
    HabitOutlineIconItem(iconKey: 'walk', icon: Symbols.directions_walk, legacyEmoji: '🚶', category: HabitOutlineCategory.fitness, labelAr: 'مشي يومي', tags: ['خطوات', 'تنزه', 'مشي']),
    HabitOutlineIconItem(iconKey: 'bike', icon: Symbols.directions_bike, legacyEmoji: '🚴', category: HabitOutlineCategory.fitness, labelAr: 'ركوب الدراجة', tags: ['دراجة', 'عجلة', 'سيكل']),
    HabitOutlineIconItem(iconKey: 'swim', icon: Symbols.pool, legacyEmoji: '🏊', category: HabitOutlineCategory.fitness, labelAr: 'سباحة', tags: ['ماء', 'مسبح', 'سباحه']),
    HabitOutlineIconItem(iconKey: 'yoga', icon: Symbols.self_improvement, legacyEmoji: '🧘', category: HabitOutlineCategory.fitness, labelAr: 'تأمل ويوغا', tags: ['استرخاء', 'تنفس', 'هدوء', 'يوجا']),
    HabitOutlineIconItem(iconKey: 'soccer', icon: Symbols.sports_soccer, legacyEmoji: '⚽', category: HabitOutlineCategory.fitness, labelAr: 'كرة قدم', tags: ['لعب', 'فريق', 'كورة']),
    HabitOutlineIconItem(iconKey: 'martial', icon: Symbols.sports_martial_arts, legacyEmoji: '🥋', category: HabitOutlineCategory.fitness, labelAr: 'فنون قتالية', tags: ['كاراتيه', 'دفاع', 'تايكوندو']),
    HabitOutlineIconItem(iconKey: 'hike', icon: Symbols.hiking, legacyEmoji: '🥾', category: HabitOutlineCategory.fitness, labelAr: 'مشي جبلي', tags: ['رحلة', 'تسلق', 'مشي']),
    HabitOutlineIconItem(iconKey: 'pushups', icon: Symbols.accessibility_new, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'تمارين ضغط', tags: ['ضغط', 'لياقة', 'صدر']),
    HabitOutlineIconItem(iconKey: 'situps', icon: Symbols.airline_seat_recline_normal, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'تمارين بطن', tags: ['بطن', 'معدة', 'لياقة']),
    HabitOutlineIconItem(iconKey: 'jump_rope', icon: Symbols.sports_gymnastics, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'نط الحبل', tags: ['حبل', 'كارديو', 'قفز']),
    HabitOutlineIconItem(iconKey: 'boxing', icon: Symbols.sports_mma, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'ملاكمة', tags: ['بوكس', 'قتال', 'كيس']),
    HabitOutlineIconItem(iconKey: 'stretch', icon: Symbols.accessibility, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'إطالة ومرونة', tags: ['تمدد', 'تسخين', 'مرونة']),
    HabitOutlineIconItem(iconKey: 'running_shoes', icon: Symbols.sprint, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'حذاء الجري', tags: ['جري', 'سباق', 'ماراثون']),
    HabitOutlineIconItem(iconKey: 'steps', icon: Symbols.footprint, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'هدف الخطوات', tags: ['خطوة', 'مشي', 'حركة']),
    HabitOutlineIconItem(iconKey: 'basketball', icon: Symbols.sports_basketball, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'كرة سلة', tags: ['سلة', 'ملعب', 'رياضة']),
    HabitOutlineIconItem(iconKey: 'tennis', icon: Symbols.sports_tennis, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'تنس ومضرب', tags: ['مضرب', 'بادل', 'كرة']),
    HabitOutlineIconItem(iconKey: 'climbing', icon: Symbols.terrain, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'تسلق وصعود', tags: ['جبل', 'قمة', 'مغامرة']),
    HabitOutlineIconItem(iconKey: 'stairs', icon: Symbols.stairs, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'صعود الدرج', tags: ['سلالم', 'درج', 'حركة']),
    HabitOutlineIconItem(iconKey: 'treadmill', icon: Symbols.directions_run, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'جهاز المشي', tags: ['سير', 'جري', 'نادي']),
    HabitOutlineIconItem(iconKey: 'cycling_indoor', icon: Symbols.pedal_bike, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'دراجة ثابتة', tags: ['سبيننج', 'كارديو', 'نادي']),
    HabitOutlineIconItem(iconKey: 'warmup', icon: Symbols.bolt, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'إحماء ونشاط', tags: ['نشاط', 'طاقة', 'تحمية']),
    HabitOutlineIconItem(iconKey: 'water', icon: Symbols.water_drop, legacyEmoji: '💧', category: HabitOutlineCategory.health, labelAr: 'شرب الماء', tags: ['ماء', 'ترطيب', 'مويه']),
    HabitOutlineIconItem(iconKey: 'heart', icon: Symbols.favorite, legacyEmoji: '❤️', category: HabitOutlineCategory.health, labelAr: 'صحة القلب', tags: ['نبض', 'حب', 'عافية']),
    HabitOutlineIconItem(iconKey: 'sleep', icon: Symbols.bedtime, legacyEmoji: '😴', category: HabitOutlineCategory.health, labelAr: 'نوم مبكر', tags: ['راحة', 'نوم', 'ليل']),
    HabitOutlineIconItem(iconKey: 'salad', icon: Symbols.nutrition, legacyEmoji: '🥗', category: HabitOutlineCategory.health, labelAr: 'أكل صحي', tags: ['سلطة', 'غذاء', 'دايت', 'خضار']),
    HabitOutlineIconItem(iconKey: 'leaf', icon: Symbols.eco, legacyEmoji: '🌿', category: HabitOutlineCategory.health, labelAr: 'طبيعة وأعشاب', tags: ['نبات', 'هدوء', 'شاي']),
    HabitOutlineIconItem(iconKey: 'pill', icon: Symbols.medication, legacyEmoji: '💊', category: HabitOutlineCategory.health, labelAr: 'دواء وفيتامينات', tags: ['علاج', 'مكملات', 'فيتامين']),
    HabitOutlineIconItem(iconKey: 'medical', icon: Symbols.stethoscope, legacyEmoji: '🩺', category: HabitOutlineCategory.health, labelAr: 'فحص طبي', tags: ['طبيب', 'صحة', 'دكتور']),
    HabitOutlineIconItem(iconKey: 'no_smoke', icon: Symbols.smoke_free, legacyEmoji: '🚭', category: HabitOutlineCategory.health, labelAr: 'ترك التدخين', tags: ['امتناع', 'صحة', 'اقلاع']),
    HabitOutlineIconItem(iconKey: 'bath', icon: Symbols.bathtub, legacyEmoji: '🛁', category: HabitOutlineCategory.health, labelAr: 'استحمام وعناية', tags: ['نظافة', 'استرخاء', 'دش']),
    HabitOutlineIconItem(iconKey: 'water_bottle', icon: Symbols.local_drink, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'زجاجة ماء', tags: ['قارورة', 'ترطيب', 'لتر']),
    HabitOutlineIconItem(iconKey: 'fruit', icon: Symbols.bakery_dining, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'فاكهة طازجة', tags: ['فواكه', 'تفاح', 'فيتامين']),
    HabitOutlineIconItem(iconKey: 'vegetables', icon: Symbols.spa, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'خضروات', tags: ['خضار', 'ألياف', 'صحة']),
    HabitOutlineIconItem(iconKey: 'no_sugar', icon: Symbols.no_food, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'بدون سكر', tags: ['سكر', 'حلويات', 'رجيم']),
    HabitOutlineIconItem(iconKey: 'no_soda', icon: Symbols.no_drinks, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'بدون غازيات', tags: ['مشروبات', 'صودا', 'صحة']),
    HabitOutlineIconItem(iconKey: 'no_caffeine', icon: Symbols.coffee, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'تقليل الكافيين', tags: ['قهوة', 'شاي', 'كافيين']),
    HabitOutlineIconItem(iconKey: 'wake_early', icon: Symbols.alarm_on, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'استيقاظ مبكر', tags: ['فجر', 'صباح', 'صحوة']),
    HabitOutlineIconItem(iconKey: 'teeth', icon: Symbols.clean_hands, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'تنظيف الأسنان', tags: ['اسنان', 'فرشاة', 'معجون']),
    HabitOutlineIconItem(iconKey: 'shower', icon: Symbols.shower, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'استحمام بارد/دافئ', tags: ['شاور', 'دش', 'انتعاش']),
    HabitOutlineIconItem(iconKey: 'sunscreen', icon: Symbols.wb_sunny, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'واقي شمس', tags: ['بشرة', 'حماية', 'شمس']),
    HabitOutlineIconItem(iconKey: 'blood_pressure', icon: Symbols.monitor_heart, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'قياس الضغط', tags: ['قلب', 'ضغط', 'نبض']),
    HabitOutlineIconItem(iconKey: 'weight_scale', icon: Symbols.monitor_weight, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'متابعة الوزن', tags: ['ميزان', 'وزن', 'رشاقة']),
    HabitOutlineIconItem(iconKey: 'vitamins', icon: Symbols.vaccines, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'مكملات يومية', tags: ['مكمل', 'زنك', 'حديد']),
    HabitOutlineIconItem(iconKey: 'posture', icon: Symbols.straighten, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'استقامة الظهر', tags: ['جلسة', 'ظهر', 'رقبة']),
    HabitOutlineIconItem(iconKey: 'fire', icon: Symbols.local_fire_department, legacyEmoji: '🔥', category: HabitOutlineCategory.commitment, labelAr: 'سلسلة التزام', tags: ['حماس', 'استمرار', 'شعلة']),
    HabitOutlineIconItem(iconKey: 'repeat', icon: Symbols.repeat, legacyEmoji: '🔁', category: HabitOutlineCategory.commitment, labelAr: 'تكرار يومي', tags: ['روتين', 'استمرارية', 'يومي']),
    HabitOutlineIconItem(iconKey: 'flag', icon: Symbols.flag, legacyEmoji: '🚩', category: HabitOutlineCategory.commitment, labelAr: 'محطة مهمة', tags: ['تحدي', 'بداية', 'هدف']),
    HabitOutlineIconItem(iconKey: 'trophy', icon: Symbols.emoji_events, legacyEmoji: '🏆', category: HabitOutlineCategory.commitment, labelAr: 'فوز وإنجاز', tags: ['كأس', 'بطولة', 'نجاح']),
    HabitOutlineIconItem(iconKey: 'trending', icon: Symbols.trending_up, legacyEmoji: '📈', category: HabitOutlineCategory.commitment, labelAr: 'تقدم ونمو', tags: ['تطور', 'إحصائيات', 'صعود']),
    HabitOutlineIconItem(iconKey: 'medal', icon: Symbols.military_tech, legacyEmoji: '🎖️', category: HabitOutlineCategory.commitment, labelAr: 'وسام التزام', tags: ['ميدالية', 'تكريم', 'شرف']),
    HabitOutlineIconItem(iconKey: 'sparkle', icon: Symbols.auto_awesome, legacyEmoji: '✨', category: HabitOutlineCategory.commitment, labelAr: 'إلهام وتألق', tags: ['نجوم', 'تجديد', 'تألق']),
    HabitOutlineIconItem(iconKey: 'shield', icon: Symbols.shield, legacyEmoji: '', category: HabitOutlineCategory.commitment, labelAr: 'حماية وانضباط', tags: ['التزام', 'قوة', 'درع']),
    HabitOutlineIconItem(iconKey: 'streak_star', icon: Symbols.workspace_premium, legacyEmoji: '', category: HabitOutlineCategory.commitment, labelAr: 'تميز يومي', tags: ['ممتاز', 'جودة', 'تفوق']),
    HabitOutlineIconItem(iconKey: 'milestone', icon: Symbols.outlined_flag, legacyEmoji: '', category: HabitOutlineCategory.commitment, labelAr: 'إنجاز مرحلي', tags: ['مرحلة', 'خطة', 'تحدي']),
    HabitOutlineIconItem(iconKey: 'consistency', icon: Symbols.sync, legacyEmoji: '', category: HabitOutlineCategory.commitment, labelAr: 'مواظبة ثابتة', tags: ['ثبات', 'استمرار', 'عادة']),
    HabitOutlineIconItem(iconKey: 'focus_bolt', icon: Symbols.bolt, legacyEmoji: '', category: HabitOutlineCategory.commitment, labelAr: 'انطلاقة قوية', tags: ['همة', 'عزيمة', 'طاقة']),
    HabitOutlineIconItem(iconKey: 'crown', icon: Symbols.diamond, legacyEmoji: '', category: HabitOutlineCategory.commitment, labelAr: 'إتقان العادة', tags: ['اتقان', 'قمة', 'انجاز']),
    HabitOutlineIconItem(iconKey: 'compass_goal', icon: Symbols.explore, legacyEmoji: '', category: HabitOutlineCategory.commitment, labelAr: 'بوصلة الاتجاه', tags: ['اتجاه', 'رؤية', 'هدف']),
    HabitOutlineIconItem(iconKey: 'habit_ring', icon: Symbols.track_changes, legacyEmoji: '', category: HabitOutlineCategory.commitment, labelAr: 'إغلاق الدائرة', tags: ['تتبع', 'حلقة', 'اكتمال']),
    HabitOutlineIconItem(iconKey: 'sunrise', icon: Symbols.wb_twilight, legacyEmoji: '🌅', category: HabitOutlineCategory.timeOfDay, labelAr: 'فجر وشروق', tags: ['صباح', 'بداية', 'شروق']),
    HabitOutlineIconItem(iconKey: 'sun', icon: Symbols.wb_sunny, legacyEmoji: '☀️', category: HabitOutlineCategory.timeOfDay, labelAr: 'صباح مشرق', tags: ['شمس', 'نهار', 'صبح']),
    HabitOutlineIconItem(iconKey: 'moon', icon: Symbols.dark_mode, legacyEmoji: '🌙', category: HabitOutlineCategory.timeOfDay, labelAr: 'مساء وليل', tags: ['قمر', 'هدوء', 'مساء']),
    HabitOutlineIconItem(iconKey: 'night_sky', icon: Symbols.nights_stay, legacyEmoji: '🌌', category: HabitOutlineCategory.timeOfDay, labelAr: 'سكون الليل', tags: ['نجوم', 'آخر الليل', 'ليل']),
    HabitOutlineIconItem(iconKey: 'alarm', icon: Symbols.alarm, legacyEmoji: '⏰', category: HabitOutlineCategory.timeOfDay, labelAr: 'منبه وموعد', tags: ['تذكير', 'وقت', 'ساعة']),
    HabitOutlineIconItem(iconKey: 'day_cloud', icon: Symbols.partly_cloudy_day, legacyEmoji: '🌤️', category: HabitOutlineCategory.timeOfDay, labelAr: 'ظهيرة هادئة', tags: ['ظهر', 'عصر', 'نهار']),
    HabitOutlineIconItem(iconKey: 'morning_coffee', icon: Symbols.local_cafe, legacyEmoji: '', category: HabitOutlineCategory.timeOfDay, labelAr: 'روتين الصباح', tags: ['فطور', 'بداية اليوم', 'قهوة']),
    HabitOutlineIconItem(iconKey: 'sunset_time', icon: Symbols.wb_shade, legacyEmoji: '', category: HabitOutlineCategory.timeOfDay, labelAr: 'وقت الغروب', tags: ['مغرب', 'عصر', 'غروب']),
    HabitOutlineIconItem(iconKey: 'noon', icon: Symbols.light_mode, legacyEmoji: '', category: HabitOutlineCategory.timeOfDay, labelAr: 'منتصف اليوم', tags: ['ظهر', 'شمس', 'نشاط']),
    HabitOutlineIconItem(iconKey: 'evening_wind', icon: Symbols.air, legacyEmoji: '', category: HabitOutlineCategory.timeOfDay, labelAr: 'نسمة المساء', tags: ['مغرب', 'مساء', 'راحة']),
    HabitOutlineIconItem(iconKey: 'bedtime_alarm', icon: Symbols.bedtime, legacyEmoji: '', category: HabitOutlineCategory.timeOfDay, labelAr: 'موعد النوم', tags: ['نوم', 'استعداد', 'ليل']),
    HabitOutlineIconItem(iconKey: 'hourly', icon: Symbols.schedule, legacyEmoji: '', category: HabitOutlineCategory.timeOfDay, labelAr: 'كل ساعة', tags: ['دوري', 'مؤقت', 'ساعة']),
    HabitOutlineIconItem(iconKey: 'mosque', icon: Symbols.mosque, legacyEmoji: '🕌', category: HabitOutlineCategory.spiritual, labelAr: 'صلاة ومسجد', tags: ['فروض', 'جماعة', 'مسجد']),
    HabitOutlineIconItem(iconKey: 'quran', icon: Symbols.auto_stories, legacyEmoji: '📖', category: HabitOutlineCategory.spiritual, labelAr: 'قرآن وورد يومي', tags: ['تلاوة', 'مصحف', 'قران']),
    HabitOutlineIconItem(iconKey: 'pray', icon: Symbols.volunteer_activism, legacyEmoji: '🤲', category: HabitOutlineCategory.spiritual, labelAr: 'دعاء وأذكار', tags: ['أذكار', 'استغفار', 'دعاء']),
    HabitOutlineIconItem(iconKey: 'kaaba', icon: Symbols.explore, legacyEmoji: '🕋', category: HabitOutlineCategory.spiritual, labelAr: 'عبادة وطاعة', tags: ['كعبة', 'قبلة', 'عمرة']),
    HabitOutlineIconItem(iconKey: 'beads', icon: Symbols.grain, legacyEmoji: '📿', category: HabitOutlineCategory.spiritual, labelAr: 'تسبيح وذكر', tags: ['سبحة', 'ذكر', 'تسبيح']),
    HabitOutlineIconItem(iconKey: 'star', icon: Symbols.star, legacyEmoji: '⭐', category: HabitOutlineCategory.spiritual, labelAr: 'نور وهداية', tags: ['نجمة', 'خير', 'نور']),
    HabitOutlineIconItem(iconKey: 'fajr', icon: Symbols.wb_twilight, legacyEmoji: '', category: HabitOutlineCategory.spiritual, labelAr: 'صلاة الفجر', tags: ['فجر', 'قيام', 'صلاة']),
    HabitOutlineIconItem(iconKey: 'charity', icon: Symbols.payments, legacyEmoji: '', category: HabitOutlineCategory.spiritual, labelAr: 'صدقة وإنفاق', tags: ['تبرع', 'زكاة', 'خير']),
    HabitOutlineIconItem(iconKey: 'fasting', icon: Symbols.no_meals, legacyEmoji: '', category: HabitOutlineCategory.spiritual, labelAr: 'صيام التطوع', tags: ['صوم', 'اثنين', 'خميس']),
    HabitOutlineIconItem(iconKey: 'dhikr_morning', icon: Symbols.wb_sunny, legacyEmoji: '', category: HabitOutlineCategory.spiritual, labelAr: 'أذكار الصباح', tags: ['اذكار', 'صباح', 'تحصين']),
    HabitOutlineIconItem(iconKey: 'dhikr_evening', icon: Symbols.nights_stay, legacyEmoji: '', category: HabitOutlineCategory.spiritual, labelAr: 'أذكار المساء', tags: ['اذكار', 'مساء', 'حصن']),
    HabitOutlineIconItem(iconKey: 'qiyam', icon: Symbols.nightlight, legacyEmoji: '', category: HabitOutlineCategory.spiritual, labelAr: 'قيام الليل', tags: ['وتر', 'تهجد', 'ليل']),
    HabitOutlineIconItem(iconKey: 'istighfar', icon: Symbols.refresh, legacyEmoji: '', category: HabitOutlineCategory.spiritual, labelAr: 'استغفار', tags: ['توبة', 'ذكر', 'مغفرة']),
    HabitOutlineIconItem(iconKey: 'salawat', icon: Symbols.favorite_border, legacyEmoji: '', category: HabitOutlineCategory.spiritual, labelAr: 'الصلاة على النبي', tags: ['جمعة', 'ذكر', 'دعاء']),
    HabitOutlineIconItem(iconKey: 'tafsir', icon: Symbols.menu_book, legacyEmoji: '', category: HabitOutlineCategory.spiritual, labelAr: 'تفسير وتدبر', tags: ['علم شرعي', 'آية', 'تدبر']),
    HabitOutlineIconItem(iconKey: 'dua_parents', icon: Symbols.family_restroom, legacyEmoji: '', category: HabitOutlineCategory.spiritual, labelAr: 'بر الوالدين', tags: ['أهل', 'دعاء', 'صلة']),
    HabitOutlineIconItem(iconKey: 'bed', icon: Symbols.bed, legacyEmoji: '🛏️', category: HabitOutlineCategory.homeLife, labelAr: 'ترتيب السرير', tags: ['غرفة', 'نوم', 'فراش']),
    HabitOutlineIconItem(iconKey: 'clean', icon: Symbols.cleaning_services, legacyEmoji: '🧹', category: HabitOutlineCategory.homeLife, labelAr: 'تنظيف وترتيب', tags: ['بيت', 'نظافة', 'تنظيم']),
    HabitOutlineIconItem(iconKey: 'family', icon: Symbols.family_restroom, legacyEmoji: '👨‍👩‍👧', category: HabitOutlineCategory.homeLife, labelAr: 'وقت العائلة', tags: ['أسرة', 'صلة', 'أهل']),
    HabitOutlineIconItem(iconKey: 'cart', icon: Symbols.shopping_cart, legacyEmoji: '🛒', category: HabitOutlineCategory.homeLife, labelAr: 'تسوق ومشتريات', tags: ['مقاضي', 'بيت', 'سوق']),
    HabitOutlineIconItem(iconKey: 'money', icon: Symbols.savings, legacyEmoji: '💰', category: HabitOutlineCategory.homeLife, labelAr: 'ادخار وميزانية', tags: ['مال', 'مصروف', 'توفير']),
    HabitOutlineIconItem(iconKey: 'laundry', icon: Symbols.local_laundry_service, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'غسيل الملابس', tags: ['غسيل', 'ملابس', 'كي']),
    HabitOutlineIconItem(iconKey: 'dishes', icon: Symbols.kitchen, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'تنظيف الأطباق', tags: ['مطبخ', 'صحون', 'جلي']),
    HabitOutlineIconItem(iconKey: 'cooking', icon: Symbols.soup_kitchen, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'طبخ منزلي', tags: ['طعام', 'طبخ', 'وجبة']),
    HabitOutlineIconItem(iconKey: 'bills', icon: Symbols.receipt_long, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'دفع الفواتير', tags: ['فواتير', 'التزامات', 'حساب']),
    HabitOutlineIconItem(iconKey: 'plants', icon: Symbols.yard, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'سقي النباتات', tags: ['زرع', 'حديقة', 'نبات']),
    HabitOutlineIconItem(iconKey: 'pets', icon: Symbols.pets, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'العناية بالحيوان', tags: ['قطة', 'حيوانات', 'اطعام']),
    HabitOutlineIconItem(iconKey: 'call_friend', icon: Symbols.call, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'اتصال بصديق', tags: ['تواصل', 'صلة رحم', 'مكالمة']),
    HabitOutlineIconItem(iconKey: 'kids', icon: Symbols.child_care, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'وقت مع الأطفال', tags: ['أبناء', 'لعب', 'تربية']),
    HabitOutlineIconItem(iconKey: 'car', icon: Symbols.directions_car, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'صيانة السيارة', tags: ['سيارة', 'غسيل', 'قيادة']),
    HabitOutlineIconItem(iconKey: 'trash', icon: Symbols.delete_outline, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'إخراج النفايات', tags: ['قمامة', 'ترتيب', 'تخلص']),
    HabitOutlineIconItem(iconKey: 'declutter', icon: Symbols.inventory_2, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'ترتيب الأغراض', tags: ['تنظيم', 'خزانة', 'مكتب']),
    HabitOutlineIconItem(iconKey: 'groceries', icon: Symbols.shopping_bag, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'شراء الاحتياجات', tags: ['مقاضي', 'سوبرماركت']),
    HabitOutlineIconItem(iconKey: 'budget', icon: Symbols.account_balance_wallet, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'مراجعة المصاريف', tags: ['ميزانية', 'محفظة', 'مال']),
    HabitOutlineIconItem(iconKey: 'repair', icon: Symbols.build, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'إصلاحات منزلية', tags: ['صيانة', 'أدوات', 'بيت']),
    HabitOutlineIconItem(iconKey: 'meditation', icon: Symbols.self_improvement, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'جلسة تأمل', tags: ['هدوء', 'صفاء', 'سكينة']),
    HabitOutlineIconItem(iconKey: 'breathing', icon: Symbols.air, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'تمارين تنفس', tags: ['شهيق', 'زفير', 'استرخاء']),
    HabitOutlineIconItem(iconKey: 'gratitude', icon: Symbols.volunteer_activism, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'تدوين الامتنان', tags: ['شكر', 'نعم', 'ايجابية']),
    HabitOutlineIconItem(iconKey: 'journaling', icon: Symbols.book, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'كتابة اليوميات', tags: ['فضفضة', 'خواطر', 'تدوين']),
    HabitOutlineIconItem(iconKey: 'no_phone', icon: Symbols.phonelink_off, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'صيام رقمي', tags: ['بدون هاتف', 'موبايل', 'هدوء']),
    HabitOutlineIconItem(iconKey: 'nature_walk', icon: Symbols.park, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'مشي في الطبيعة', tags: ['شجر', 'هواء', 'حديقة']),
    HabitOutlineIconItem(iconKey: 'silence', icon: Symbols.volume_off, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'وقت صمت وهدوء', tags: ['سكون', 'راحة', 'عزلة']),
    HabitOutlineIconItem(iconKey: 'smile', icon: Symbols.sentiment_satisfied, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'ابتسامة ولطف', tags: ['سعادة', 'مزاج', 'نفسية']),
    HabitOutlineIconItem(iconKey: 'self_care', icon: Symbols.spa, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'عناية بالنفس', tags: ['دلال', 'راحة', 'استجمام']),
    HabitOutlineIconItem(iconKey: 'tea_time', icon: Symbols.emoji_food_beverage, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'كوب شاي هادئ', tags: ['مشروب', 'استراحة', 'دافئ']),
    HabitOutlineIconItem(iconKey: 'sunlight', icon: Symbols.wb_sunny, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'التعرض للشمس', tags: ['فيتامين د', 'صباح', 'هواء']),
    HabitOutlineIconItem(iconKey: 'digital_sunset', icon: Symbols.nights_stay, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'إغلاق الشاشات ليلاً', tags: ['نوم', 'شاشة', 'هدوء']),
    HabitOutlineIconItem(iconKey: 'affirmation', icon: Symbols.psychology, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'توكيدات إيجابية', tags: ['تفكير', 'عقل', 'نفس']),
    HabitOutlineIconItem(iconKey: 'listen_calm', icon: Symbols.headphones, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'استماع هادئ', tags: ['صوت', 'تلاوة', 'تركيز']),
    HabitOutlineIconItem(iconKey: 'slow_down', icon: Symbols.hourglass_empty, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'إبطاء الوتيرة', tags: ['تمهل', 'توازن', 'راحة']),
    HabitOutlineIconItem(iconKey: 'window_break', icon: Symbols.window, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'استراحة بصرية', tags: ['عيون', 'شاشة', 'راحة']),
    HabitOutlineIconItem(iconKey: 'music', icon: Symbols.music_note, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'موسيقى وألحان', tags: ['عزف', 'نغم', 'صوت']),
    HabitOutlineIconItem(iconKey: 'guitar', icon: Symbols.queue_music, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'تدريب عزف', tags: ['آلة', 'وتر', 'موسيقى']),
    HabitOutlineIconItem(iconKey: 'drawing', icon: Symbols.palette, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'رسم وتلوين', tags: ['فن', 'لوحة', 'ابداع']),
    HabitOutlineIconItem(iconKey: 'photography', icon: Symbols.photo_camera, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'تصوير فوتوغرافي', tags: ['كاميرا', 'صور', 'لقطة']),
    HabitOutlineIconItem(iconKey: 'gaming_limit', icon: Symbols.sports_esports, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'تحديد وقت اللعب', tags: ['ألعاب', 'بلايستيشن', 'جيمنج']),
    HabitOutlineIconItem(iconKey: 'chess', icon: Symbols.extension, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'شطرنج وذكاء', tags: ['تفكير', 'الغاز', 'لعبة']),
    HabitOutlineIconItem(iconKey: 'calligraphy', icon: Symbols.draw, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'خط عربي', tags: ['قلم', 'فن', 'كتابة']),
    HabitOutlineIconItem(iconKey: 'crafting', icon: Symbols.handyman, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'أشغال يدوية', tags: ['صناعة', 'هواية', 'فن']),
    HabitOutlineIconItem(iconKey: 'podcast_listen', icon: Symbols.podcasts, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'استماع لبودكاست', tags: ['تعلم', 'ثقافة', 'صوت']),
    HabitOutlineIconItem(iconKey: 'video_edit', icon: Symbols.videocam, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'مونتاج وفيديو', tags: ['تصوير', 'محتوى', 'يوتيوب']),
    HabitOutlineIconItem(iconKey: 'typing', icon: Symbols.keyboard, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'سرعة الكتابة', tags: ['كيبورد', 'مهارة', 'كمبيوتر']),
    HabitOutlineIconItem(iconKey: 'memory', icon: Symbols.memory, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'تدريب الذاكرة', tags: ['حفظ', 'عقل', 'تركيز']),
    HabitOutlineIconItem(iconKey: 'public_speak', icon: Symbols.record_voice_over, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'تطوير الإلقاء', tags: ['خطابة', 'ثقة', 'تحدث']),
    HabitOutlineIconItem(iconKey: 'design', icon: Symbols.brush, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'تصميم جرافيك', tags: ['ألوان', 'ابداع', 'فن']),
    HabitOutlineIconItem(iconKey: 'reading_novel', icon: Symbols.auto_stories, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'قراءة رواية', tags: ['أدب', 'قصة', 'كتاب']),
    HabitOutlineIconItem(iconKey: 'cooking_new', icon: Symbols.restaurant, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'تجربة وصفة جديدة', tags: ['مطبخ', 'شيف', 'طعام', 'recipe', 'cooking']),
    HabitOutlineIconItem(iconKey: 'presentation', icon: Symbols.slideshow, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'عرض تقديمي', tags: ['شرائح', 'عمل', 'presentation', 'slides']),
    HabitOutlineIconItem(iconKey: 'spreadsheet', icon: Symbols.table_chart, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'جداول وبيانات', tags: ['إكسل', 'حسابات', 'spreadsheet', 'data']),
    HabitOutlineIconItem(iconKey: 'bookmark', icon: Symbols.bookmark, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'حفظ وقراءة لاحقاً', tags: ['مرجعية', 'مقالات', 'bookmark', 'save']),
    HabitOutlineIconItem(iconKey: 'folder_organize', icon: Symbols.folder, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'تنظيم الملفات', tags: ['مجلدات', 'أرشفة', 'folder', 'files']),
    HabitOutlineIconItem(iconKey: 'meeting', icon: Symbols.groups, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'اجتماع وفريق', tags: ['تعاون', 'عمل', 'meeting', 'team']),
    HabitOutlineIconItem(iconKey: 'deadline', icon: Symbols.event_available, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'موعد نهائي', tags: ['تسليم', 'إنجاز', 'deadline', 'schedule']),
    HabitOutlineIconItem(iconKey: 'flashcards', icon: Symbols.style, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'بطاقات مراجعة', tags: ['حفظ', 'دراسة', 'flashcards', 'study']),
    HabitOutlineIconItem(iconKey: 'math_practice', icon: Symbols.calculate, legacyEmoji: '', category: HabitOutlineCategory.productivity, labelAr: 'رياضيات وحساب', tags: ['مسائل', 'أرقام', 'math', 'calculate']),
    HabitOutlineIconItem(iconKey: 'pullups', icon: Symbols.fitness_center, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'تمرين العقلة', tags: ['ظهر', 'قوة', 'pullups', 'bar']),
    HabitOutlineIconItem(iconKey: 'squats', icon: Symbols.directions_walk, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'تمرين السكوات', tags: ['أرجل', 'قوة', 'squats', 'legs']),
    HabitOutlineIconItem(iconKey: 'plank', icon: Symbols.timer, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'تمرين البلانك', tags: ['بطن', 'ثبات', 'plank', 'core']),
    HabitOutlineIconItem(iconKey: 'volleyball', icon: Symbols.sports_volleyball, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'كرة طائرة', tags: ['رياضة', 'فريق', 'volleyball', 'sport']),
    HabitOutlineIconItem(iconKey: 'badminton', icon: Symbols.sports_tennis, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'ريشة وتنس', tags: ['مضرب', 'لعب', 'badminton', 'racket']),
    HabitOutlineIconItem(iconKey: 'skating', icon: Symbols.roller_skating, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'تزلج وحركة', tags: ['نشاط', 'هواية', 'skating', 'skate']),
    HabitOutlineIconItem(iconKey: 'rowing', icon: Symbols.rowing, legacyEmoji: '', category: HabitOutlineCategory.fitness, labelAr: 'تجديف وكارديو', tags: ['لياقة', 'مقاومة', 'rowing', 'cardio']),
    HabitOutlineIconItem(iconKey: 'fresh_fruit', icon: Symbols.nutrition, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'تناول الفاكهة', tags: ['فيتامينات', 'أكل صحي', 'fruit', 'healthy']),
    HabitOutlineIconItem(iconKey: 'cut_sugar', icon: Symbols.no_food, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'تقليل السكر', tags: ['دايت', 'حلويات', 'sugar', 'diet']),
    HabitOutlineIconItem(iconKey: 'cut_caffeine', icon: Symbols.local_cafe, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'تقليل الكافيين', tags: ['قهوة', 'نوم', 'caffeine', 'coffee']),
    HabitOutlineIconItem(iconKey: 'back_posture', icon: Symbols.accessibility_new, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'تصحيح القوام', tags: ['ظهر', 'جلوس', 'posture', 'back']),
    HabitOutlineIconItem(iconKey: 'dental_floss', icon: Symbols.clean_hands, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'تنظيف الأسنان بالخيط', tags: ['أسنان', 'عناية', 'floss', 'dental']),
    HabitOutlineIconItem(iconKey: 'skin_routine', icon: Symbols.face, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'العناية بالبشرة', tags: ['وجه', 'ترطيب', 'skincare', 'skin']),
    HabitOutlineIconItem(iconKey: 'eye_rest', icon: Symbols.visibility, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'راحة العينين', tags: ['نظر', 'شاشة', 'eyes', 'vision']),
    HabitOutlineIconItem(iconKey: 'body_weight', icon: Symbols.monitor_weight, legacyEmoji: '', category: HabitOutlineCategory.health, labelAr: 'متابعة الوزن', tags: ['ميزان', 'لياقة', 'weight', 'scale']),
    HabitOutlineIconItem(iconKey: 'streak_shield', icon: Symbols.verified_user, legacyEmoji: '', category: HabitOutlineCategory.commitment, labelAr: 'حماية السلسلة', tags: ['ثبات', 'استمرار', 'shield', 'streak']),
    HabitOutlineIconItem(iconKey: 'goal_milestone', icon: Symbols.flag, legacyEmoji: '', category: HabitOutlineCategory.commitment, labelAr: 'محطة إنجاز', tags: ['هدف', 'تقدم', 'milestone', 'goal']),
    HabitOutlineIconItem(iconKey: 'gold_medal', icon: Symbols.military_tech, legacyEmoji: '', category: HabitOutlineCategory.commitment, labelAr: 'وسام الالتزام', tags: ['جائزة', 'تفوق', 'medal', 'award']),
    HabitOutlineIconItem(iconKey: 'habit_chain', icon: Symbols.link, legacyEmoji: '', category: HabitOutlineCategory.commitment, labelAr: 'سلسلة العادات', tags: ['ربط', 'استمرارية', 'chain', 'link']),
    HabitOutlineIconItem(iconKey: 'sunrise_wake', icon: Symbols.wb_twilight, legacyEmoji: '', category: HabitOutlineCategory.timeOfDay, labelAr: 'استيقاظ الفجر', tags: ['صباح', 'مبكر', 'wake', 'sunrise']),
    HabitOutlineIconItem(iconKey: 'noon_reset', icon: Symbols.light_mode, legacyEmoji: '', category: HabitOutlineCategory.timeOfDay, labelAr: 'تجديد منتصف اليوم', tags: ['ظهر', 'طاقة', 'noon', 'midday']),
    HabitOutlineIconItem(iconKey: 'bedtime_routine', icon: Symbols.bedtime, legacyEmoji: '', category: HabitOutlineCategory.timeOfDay, labelAr: 'روتين قبل النوم', tags: ['مساء', 'راحة', 'bedtime', 'night']),
    HabitOutlineIconItem(iconKey: 'friday_kahf', icon: Symbols.menu_book, legacyEmoji: '', category: HabitOutlineCategory.spiritual, labelAr: 'سورة الكهف', tags: ['جمعة', 'قرآن', 'kahf', 'friday']),
    HabitOutlineIconItem(iconKey: 'duha_prayer', icon: Symbols.wb_sunny, legacyEmoji: '', category: HabitOutlineCategory.spiritual, labelAr: 'صلاة الضحى', tags: ['ضحى', 'نافلة', 'duha', 'prayer']),
    HabitOutlineIconItem(iconKey: 'sunnah_prayers', icon: Symbols.mosque, legacyEmoji: '', category: HabitOutlineCategory.spiritual, labelAr: 'السنن الرواتب', tags: ['صلاة', 'نوافل', 'sunnah', 'prayer']),
    HabitOutlineIconItem(iconKey: 'wudu', icon: Symbols.water_drop, legacyEmoji: '', category: HabitOutlineCategory.spiritual, labelAr: 'الوضوء والطهارة', tags: ['وضوء', 'صلاة', 'wudu', 'purity']),
    HabitOutlineIconItem(iconKey: 'ironing', icon: Symbols.iron, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'كي الملابس', tags: ['ملابس', 'ترتيب', 'ironing', 'clothes']),
    HabitOutlineIconItem(iconKey: 'vacuum', icon: Symbols.cleaning_services, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'تنظيف الأرضيات', tags: ['مكنسة', 'بيت', 'vacuum', 'clean']),
    HabitOutlineIconItem(iconKey: 'donate', icon: Symbols.card_giftcard, legacyEmoji: '', category: HabitOutlineCategory.homeLife, labelAr: 'إهداء وتبرع', tags: ['كرم', 'هدية', 'donate', 'gift']),
    HabitOutlineIconItem(iconKey: 'deep_breath', icon: Symbols.spa, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'تنفس عميق', tags: ['استرخاء', 'هدوء', 'breath', 'calm']),
    HabitOutlineIconItem(iconKey: 'unplug', icon: Symbols.wifi_off, legacyEmoji: '', category: HabitOutlineCategory.mindfulness, labelAr: 'فصل الإنترنت', tags: ['هدوء', 'تركيز', 'unplug', 'offline']),
    HabitOutlineIconItem(iconKey: 'origami_art', icon: Symbols.auto_awesome, legacyEmoji: '', category: HabitOutlineCategory.hobbies, labelAr: 'إبداع وفن', tags: ['هواية', 'تشكيل', 'art', 'creative']),
  ];

  static final Map<String, HabitOutlineIconItem> _byKey = {
    for (final item in all) item.iconKey: item,
  };

  static final Map<String, String> _emojiToKey = {
    for (final item in all)
      if (item.legacyEmoji.isNotEmpty) item.legacyEmoji: item.iconKey,
  };

  static IconData iconForKey(String? key) =>
      _byKey[key]?.icon ?? Symbols.check_circle;

  static String iconKeyFromEmoji(String? emoji) {
    if (emoji == null) return defaultIconKey;
    final trimmed = emoji.trim();
    if (trimmed.isEmpty) return defaultIconKey;
    return _emojiToKey[trimmed] ?? defaultIconKey;
  }

  /// Curated palette of 11 accent swatches (plus null = app palette primary).
  static const List<int> accentSwatches = [
    0xFF6D28D9,
    0xFF1D4ED8,
    0xFF4338CA,
    0xFF0F766E,
    0xFFEA580C,
    0xFFDC2626,
    0xFF334155,
    0xFF78350F,
    0xFF0284C7,
    0xFFD97706,
    0xFF9333EA,
  ];
}
