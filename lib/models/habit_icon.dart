import 'package:flutter/material.dart';

enum HabitIconCategory {
  islamic,
  productivity,
  fitness,
  health,
  time,
  learning;

  String localized(String lang) {
    if (lang == 'ar') {
      switch (this) {
        case HabitIconCategory.islamic:
          return 'روحانيات';
        case HabitIconCategory.productivity:
          return 'إنتاجية';
        case HabitIconCategory.fitness:
          return 'رياضة ولياقة';
        case HabitIconCategory.health:
          return 'صحة ونظافة';
        case HabitIconCategory.time:
          return 'وقت ويوم';
        case HabitIconCategory.learning:
          return 'تعلم وقراءة';
      }
    } else {
      switch (this) {
        case HabitIconCategory.islamic:
          return 'Spiritual';
        case HabitIconCategory.productivity:
          return 'Productivity';
        case HabitIconCategory.fitness:
          return 'Fitness';
        case HabitIconCategory.health:
          return 'Health';
        case HabitIconCategory.time:
          return 'Time';
        case HabitIconCategory.learning:
          return 'Learning';
      }
    }
  }
}

class HabitIconItem {
  final IconData icon;
  final HabitIconCategory category;
  final String nameEn;
  final String nameAr;
  final List<String> tags;

  const HabitIconItem({
    required this.icon,
    required this.category,
    required this.nameEn,
    required this.nameAr,
    required this.tags,
  });

  bool matches(String query) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase().trim();
    if (nameEn.toLowerCase().contains(q) || nameAr.contains(q)) return true;
    return tags.any((t) => t.toLowerCase().contains(q));
  }
}

class HabitIconRegistry {
  static const List<HabitIconItem> allIcons = [
    // 1. Islamic / Spiritual (روحانيات وإسلاميات)
    HabitIconItem(
      icon: Icons.mosque_rounded,
      category: HabitIconCategory.islamic,
      nameEn: 'Mosque',
      nameAr: 'مسجد',
      tags: ['mosque', 'prayer', 'salah', 'jamaah', 'مسجد', 'صلاة', 'جامع'],
    ),
    HabitIconItem(
      icon: Icons.nights_stay_rounded,
      category: HabitIconCategory.islamic,
      nameEn: 'Crescent Moon',
      nameAr: 'هلال',
      tags: ['crescent', 'moon', 'ramadan', 'qiyam', 'night', 'هلال', 'قمر', 'قيام', 'رمضان'],
    ),
    HabitIconItem(
      icon: Icons.balance_rounded,
      category: HabitIconCategory.islamic,
      nameEn: 'Balance / Mizan',
      nameAr: 'ميزان',
      tags: ['balance', 'scale', 'mizan', 'justice', 'deeds', 'ميزان', 'عدل', 'حسنات', 'وزن'],
    ),
    HabitIconItem(
      icon: Icons.spa_rounded,
      category: HabitIconCategory.islamic,
      nameEn: 'Inner Peace / Dhikr',
      nameAr: 'سكينة وذكر',
      tags: ['dhikr', 'peace', 'serenity', 'tasbih', 'ذكر', 'تسبيح', 'سكينة', 'استغفار'],
    ),
    HabitIconItem(
      icon: Icons.self_improvement_rounded,
      category: HabitIconCategory.islamic,
      nameEn: 'Mindfulness & Dua',
      nameAr: 'خشوع ودعاء',
      tags: ['dua', 'khushoo', 'meditation', 'supplication', 'دعاء', 'خشوع', 'تأمل'],
    ),
    HabitIconItem(
      icon: Icons.volunteer_activism_rounded,
      category: HabitIconCategory.islamic,
      nameEn: 'Charity / Sadaqah',
      nameAr: 'صدقة وإحسان',
      tags: ['charity', 'sadaqah', 'giving', 'ihsan', 'صدقة', 'عطاء', 'إحسان', 'زكاة'],
    ),
    HabitIconItem(
      icon: Icons.favorite_rounded,
      category: HabitIconCategory.islamic,
      nameEn: 'Good Deed',
      nameAr: 'عمل صالح',
      tags: ['heart', 'good deed', 'love', 'birr', 'قلب', 'عمل صالح', 'بر'],
    ),
    HabitIconItem(
      icon: Icons.yard_rounded,
      category: HabitIconCategory.islamic,
      nameEn: 'Palm / Jannah',
      nameAr: 'نخلة وبركة',
      tags: ['palm', 'tree', 'nature', 'dates', 'نخلة', 'شجرة', 'جنة', 'تمر'],
    ),

    // 2. Productivity (إنتاجية وعمل)
    HabitIconItem(
      icon: Icons.check_circle_rounded,
      category: HabitIconCategory.productivity,
      nameEn: 'Checkmark',
      nameAr: 'إنجاز',
      tags: ['done', 'complete', 'check', 'إنجاز', 'تم', 'صح'],
    ),
    HabitIconItem(
      icon: Icons.task_alt_rounded,
      category: HabitIconCategory.productivity,
      nameEn: 'Task Done',
      nameAr: 'مهمة منجزة',
      tags: ['task', 'done', 'goal', 'مهمة', 'هدف'],
    ),
    HabitIconItem(
      icon: Icons.star_rounded,
      category: HabitIconCategory.productivity,
      nameEn: 'Star Priority',
      nameAr: 'أولوية',
      tags: ['star', 'priority', 'important', 'نجمة', 'مهم', 'مميز'],
    ),
    HabitIconItem(
      icon: Icons.flag_rounded,
      category: HabitIconCategory.productivity,
      nameEn: 'Milestone / Flag',
      nameAr: 'علامة هدف',
      tags: ['flag', 'milestone', 'target', 'راية', 'علم', 'مرحلة'],
    ),
    HabitIconItem(
      icon: Icons.lightbulb_rounded,
      category: HabitIconCategory.productivity,
      nameEn: 'Idea & Innovation',
      nameAr: 'فكرة وإلهام',
      tags: ['idea', 'creative', 'bulb', 'فكرة', 'إلهام', 'إبداع'],
    ),
    HabitIconItem(
      icon: Icons.work_rounded,
      category: HabitIconCategory.productivity,
      nameEn: 'Deep Work',
      nameAr: 'عمل مركز',
      tags: ['work', 'job', 'office', 'career', 'عمل', 'وظيفة', 'مكتب'],
    ),
    HabitIconItem(
      icon: Icons.rocket_launch_rounded,
      category: HabitIconCategory.productivity,
      nameEn: 'Launch / Focus',
      nameAr: 'انطلاقة',
      tags: ['rocket', 'launch', 'speed', 'صاروخ', 'انطلاق', 'همة'],
    ),
    HabitIconItem(
      icon: Icons.bolt_rounded,
      category: HabitIconCategory.productivity,
      nameEn: 'Energy & Habit',
      nameAr: 'طاقة ونشاط',
      tags: ['bolt', 'energy', 'streak', 'طاقة', 'قوة', 'نشاط'],
    ),
    HabitIconItem(
      icon: Icons.checklist_rounded,
      category: HabitIconCategory.productivity,
      nameEn: 'Routine List',
      nameAr: 'قائمة مهام',
      tags: ['list', 'routine', 'todo', 'قائمة', 'روتين', 'جدول'],
    ),

    // 3. Fitness & Sport (رياضة ولياقة)
    HabitIconItem(
      icon: Icons.fitness_center_rounded,
      category: HabitIconCategory.fitness,
      nameEn: 'Gym & Dumbbell',
      nameAr: 'حديد وأثقال',
      tags: ['gym', 'dumbbell', 'weights', 'حديد', 'أثقال', 'جيم'],
    ),
    HabitIconItem(
      icon: Icons.directions_run_rounded,
      category: HabitIconCategory.fitness,
      nameEn: 'Running',
      nameAr: 'جري وركض',
      tags: ['run', 'running', 'jogging', 'جري', 'ركض', 'عدو'],
    ),
    HabitIconItem(
      icon: Icons.directions_walk_rounded,
      category: HabitIconCategory.fitness,
      nameEn: 'Walking',
      nameAr: 'مشي وخطوات',
      tags: ['walk', 'steps', 'stroll', 'مشي', 'خطوات', 'رياضة'],
    ),
    HabitIconItem(
      icon: Icons.directions_bike_rounded,
      category: HabitIconCategory.fitness,
      nameEn: 'Cycling',
      nameAr: 'دراجة هوائية',
      tags: ['bike', 'cycling', 'bicycle', 'دراجة', 'سيكل'],
    ),
    HabitIconItem(
      icon: Icons.pool_rounded,
      category: HabitIconCategory.fitness,
      nameEn: 'Swimming',
      nameAr: 'سباحة',
      tags: ['swim', 'pool', 'water', 'سباحة', 'مسبح'],
    ),
    HabitIconItem(
      icon: Icons.sports_soccer_rounded,
      category: HabitIconCategory.fitness,
      nameEn: 'Football',
      nameAr: 'كرة قدم',
      tags: ['soccer', 'football', 'ball', 'كرة', 'قدم', 'مباراة'],
    ),
    HabitIconItem(
      icon: Icons.sports_basketball_rounded,
      category: HabitIconCategory.fitness,
      nameEn: 'Basketball',
      nameAr: 'كرة سلة',
      tags: ['basketball', 'sports', 'سلة'],
    ),
    HabitIconItem(
      icon: Icons.sports_tennis_rounded,
      category: HabitIconCategory.fitness,
      nameEn: 'Tennis',
      nameAr: 'تنس ومضرب',
      tags: ['tennis', 'racket', 'تنس', 'مضرب'],
    ),

    // 4. Health & Hygiene (صحة ونظافة)
    HabitIconItem(
      icon: Icons.water_drop_rounded,
      category: HabitIconCategory.health,
      nameEn: 'Water Hydration',
      nameAr: 'شرب ماء',
      tags: ['water', 'drink', 'hydrate', 'ماء', 'شرب', 'ترطيب', 'ارتواء'],
    ),
    HabitIconItem(
      icon: Icons.clean_hands_rounded,
      category: HabitIconCategory.health,
      nameEn: 'Wudu & Clean Hands',
      nameAr: 'وضوء ونظافة يدين',
      tags: ['wudu', 'hands', 'wash', 'clean', 'وضوء', 'يدين', 'نظافة', 'طهارة'],
    ),
    HabitIconItem(
      icon: Icons.face_rounded,
      category: HabitIconCategory.health,
      nameEn: 'Skin & Grooming',
      nameAr: 'عناية بالوجه ونظافة',
      tags: ['face', 'skin', 'teeth', 'hygiene', 'وجه', 'أسنان', 'عناية', 'نظافة'],
    ),
    HabitIconItem(
      icon: Icons.bedtime_rounded,
      category: HabitIconCategory.health,
      nameEn: 'Sleep & Rest',
      nameAr: 'نوم مبكر وراحة',
      tags: ['sleep', 'bed', 'rest', 'night', 'نوم', 'راحة', 'سرير'],
    ),
    HabitIconItem(
      icon: Icons.restaurant_rounded,
      category: HabitIconCategory.health,
      nameEn: 'Healthy Eating',
      nameAr: 'غذاء صحي',
      tags: ['food', 'healthy', 'diet', 'meal', 'طعام', 'أكل', 'صحي', 'حمية'],
    ),
    HabitIconItem(
      icon: Icons.apple_rounded,
      category: HabitIconCategory.health,
      nameEn: 'Fruits & Nutrition',
      nameAr: 'فواكه وتغذية',
      tags: ['apple', 'fruit', 'nutrition', 'تفاح', 'فواكه', 'تغذية'],
    ),
    HabitIconItem(
      icon: Icons.medical_services_rounded,
      category: HabitIconCategory.health,
      nameEn: 'Vitamins & Medicine',
      nameAr: 'أدوية وفيتامينات',
      tags: ['medicine', 'vitamins', 'health', 'دواء', 'فيتامين', 'صحة'],
    ),
    HabitIconItem(
      icon: Icons.air_rounded,
      category: HabitIconCategory.health,
      nameEn: 'Deep Breathing',
      nameAr: 'تنفس عميق',
      tags: ['breathe', 'air', 'lungs', 'relax', 'تنفس', 'استرخاء', 'هواء'],
    ),

    // 5. Time & Sun/Moon (وقت وشمس وقمر)
    HabitIconItem(
      icon: Icons.wb_sunny_rounded,
      category: HabitIconCategory.time,
      nameEn: 'Early Morning / Fajr',
      nameAr: 'بكور وفجر',
      tags: ['morning', 'sun', 'fajr', 'early', 'صباح', 'فجر', 'بكور', 'شمس'],
    ),
    HabitIconItem(
      icon: Icons.wb_twilight_rounded,
      category: HabitIconCategory.time,
      nameEn: 'Afternoon / Asr',
      nameAr: 'عصر وغروب',
      tags: ['afternoon', 'asr', 'sunset', 'twilight', 'عصر', 'ظهر', 'غروب'],
    ),
    HabitIconItem(
      icon: Icons.nightlight_rounded,
      category: HabitIconCategory.time,
      nameEn: 'Night & Isha',
      nameAr: 'مساء وعشاء',
      tags: ['night', 'evening', 'isha', 'moon', 'مساء', 'ليل', 'عشاء'],
    ),
    HabitIconItem(
      icon: Icons.alarm_rounded,
      category: HabitIconCategory.time,
      nameEn: 'Alarm & Waking',
      nameAr: 'منبه واستيقاظ',
      tags: ['alarm', 'wake', 'clock', 'منبه', 'استيقاظ', 'ساعة'],
    ),
    HabitIconItem(
      icon: Icons.hourglass_bottom_rounded,
      category: HabitIconCategory.time,
      nameEn: 'Hourglass / Time',
      nameAr: 'ساعة رملية',
      tags: ['hourglass', 'time', 'passing', 'ساعة', 'رملية', 'وقت'],
    ),
    HabitIconItem(
      icon: Icons.schedule_rounded,
      category: HabitIconCategory.time,
      nameEn: 'Schedule & Routine',
      nameAr: 'مواعيد وجدولة',
      tags: ['schedule', 'clock', 'appointment', 'موعد', 'جدول', 'تنظيم'],
    ),

    // 6. Learning & Knowledge (تعلم وقراءة)
    HabitIconItem(
      icon: Icons.menu_book_rounded,
      category: HabitIconCategory.learning,
      nameEn: 'Reading Quran & Books',
      nameAr: 'قراءة قرآن وكتب',
      tags: ['book', 'read', 'quran', 'knowledge', 'كتاب', 'قراءة', 'قرآن', 'تلاوة'],
    ),
    HabitIconItem(
      icon: Icons.auto_stories_rounded,
      category: HabitIconCategory.learning,
      nameEn: 'Literature & Pages',
      nameAr: 'مطالعة وصفحات',
      tags: ['story', 'pages', 'literature', 'مطالعة', 'صفحات', 'رواية'],
    ),
    HabitIconItem(
      icon: Icons.edit_note_rounded,
      category: HabitIconCategory.learning,
      nameEn: 'Journaling & Writing',
      nameAr: 'تدوين ومذكرات',
      tags: ['write', 'journal', 'notes', 'pen', 'كتابة', 'تدوين', 'مذكرات', 'قلم'],
    ),
    HabitIconItem(
      icon: Icons.school_rounded,
      category: HabitIconCategory.learning,
      nameEn: 'Study & Course',
      nameAr: 'دراسة وتحصيل',
      tags: ['study', 'school', 'course', 'degree', 'دراسة', 'مذاكرة', 'دورة', 'جامعة'],
    ),
    HabitIconItem(
      icon: Icons.psychology_rounded,
      category: HabitIconCategory.learning,
      nameEn: 'Wisdom & Mind',
      nameAr: 'حكمة وتفكير',
      tags: ['mind', 'wisdom', 'brain', 'think', 'حكمة', 'عقل', 'تفكير', 'ذكاء'],
    ),
    HabitIconItem(
      icon: Icons.language_rounded,
      category: HabitIconCategory.learning,
      nameEn: 'Language Learning',
      nameAr: 'تعلم لغات',
      tags: ['language', 'english', 'arabic', 'لغات', 'إنجليزي', 'عربي', 'ترجمة'],
    ),
    HabitIconItem(
      icon: Icons.computer_rounded,
      category: HabitIconCategory.learning,
      nameEn: 'Tech & Computer',
      nameAr: 'حاسوب وتطوير',
      tags: ['computer', 'laptop', 'tech', 'coding', 'كمبيوتر', 'برمجة', 'تقنية'],
    ),
    HabitIconItem(
      icon: Icons.headphones_rounded,
      category: HabitIconCategory.learning,
      nameEn: 'Audio Lessons & Podcasts',
      nameAr: 'استماع لبودكاست ودروس',
      tags: ['audio', 'podcast', 'listen', 'lessons', 'سماع', 'بودكاست', 'دروس', 'محاضرة'],
    ),
    HabitIconItem(
      icon: Icons.palette_rounded,
      category: HabitIconCategory.learning,
      nameEn: 'Art & Creativity',
      nameAr: 'رسم وإبداع',
      tags: ['art', 'draw', 'paint', 'creativity', 'رسم', 'فن', 'إبداع', 'تصميم'],
    ),
  ];
}
