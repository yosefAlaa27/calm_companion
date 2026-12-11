"""Single-source generator for 160+ Mizan 360 outline habit icons.

Generates:
  1. lib/models/habit_icon_catalog.dart
  2. android/app/src/main/res/drawable/ic_habit_<key>.xml (160 vector drawables)
  3. android/app/src/main/kotlin/com/calmdaily/calm_companion/HabitIconMapper.kt
"""

import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DART_OUT = os.path.join(ROOT, "lib", "models", "habit_icon_catalog.dart")
DRAWABLE_DIR = os.path.join(ROOT, "android", "app", "src", "main", "res", "drawable")
KOTLIN_OUT = os.path.join(
    ROOT, "android", "app", "src", "main", "kotlin", "com", "calmdaily", "calm_companion", "HabitIconMapper.kt"
)

# Categories: (enumName, labelAr, labelEn)
CATEGORIES = [
    ("productivity", "الإنتاجية", "Productivity"),
    ("fitness", "الرياضة واللياقة", "Fitness"),
    ("health", "الصحة", "Health"),
    ("commitment", "الالتزام والانتظام", "Commitment"),
    ("timeOfDay", "أوقات اليوم", "Time of Day"),
    ("spiritual", "العبادة والروحانيات", "Spiritual"),
    ("homeLife", "المنزل والحياة", "Home & Life"),
    ("mindfulness", "تأمل وهدوء", "Mindfulness"),
    ("hobbies", "مهارات وهوايات", "Skills & Hobbies"),
]

# Simple clean geometric SVG paths (24x24 viewBox, 2px stroke)
P = {
    "check": "M9,12l2,2l4,-4M12,3a9,9 0 1,0 0,18a9,9 0 1,0 0,-18z",
    "edit": "M4,20h4l10.5,-10.5a2.1,2.1 0 0,0 -3,-3L5,17v3zM13.5,6.5l3,3",
    "book": "M2,6s3,-2 7,-2s5,2 5,2v13s-2,-1 -5,-1s-7,1 -7,1zM22,6s-3,-2 -7,-2s-5,2 -5,2v13s2,-1 5,-1s7,1 7,1z",
    "school": "M22,10l-10,-5l-10,5l10,5l10,-5zM6,12v5c0,2 3,3 6,3s6,-1 6,-3v-5",
    "laptop": "M4,6h16v10H4zM2,18h20",
    "timer": "M12,13v-4M10,2h4M12,5a8,8 0 1,0 0,16a8,8 0 1,0 0,-16z",
    "calendar": "M4,6h16v14H4zM4,10h16M8,3v3M16,3v3",
    "target": "M12,3a9,9 0 1,0 0,18a9,9 0 1,0 0,-18zM12,7a5,5 0 1,0 0,10a5,5 0 1,0 0,-10zM12,11a1,1 0 1,0 0,2a1,1 0 1,0 0,-2z",
    "weights": "M6,7v10M18,7v10M3,9v6M21,9v6M6,12h12",
    "run": "M13,4a2,2 0 1,0 0,4a2,2 0 1,0 0,-4zM7,21l3,-6l3,2v5M6,12l4,-2l4,1l3,3",
    "walk": "M12,4a2,2 0 1,0 0,4a2,2 0 1,0 0,-4zM12,8l-2,6l4,6M9,14l-3,6M8,10l4,1l4,2",
    "bike": "M5,17a3,3 0 1,0 0,-6a3,3 0 1,0 0,6zM19,17a3,3 0 1,0 0,-6a3,3 0 1,0 0,6zM12,17l-3,-6h6l2,3",
    "swim": "M2,18c2,1 4,-1 6,0s4,1 6,0s4,-1 6,0M6,14l3,-4l4,2l3,-2M15,7a2,2 0 1,0 0,4a2,2 0 1,0 0,-4z",
    "yoga": "M12,4a2,2 0 1,0 0,4a2,2 0 1,0 0,-4zM5,19h14M12,8v6M7,13l5,-2l5,2M8,19l4,-5l4,5",
    "soccer": "M12,3a9,9 0 1,0 0,18a9,9 0 1,0 0,-18zM12,8l4,3l-1.5,4.5h-5L8,11z",
    "martial": "M7,4l5,4l5,-4M6,10h12v5H6zM9,15l-2,6M15,15l2,6",
    "hike": "M12,4a2,2 0 1,0 0,4a2,2 0 1,0 0,-4zM18,7v14M9,21l2,-7l3,2v5M8,11l4,-1l4,2",
    "water": "M12,3c-4,5 -6,8 -6,11a6,6 0 0,0 12,0c0,-3 -2,-6 -6,-11z",
    "heart": "M12,20s-7,-4.5 -9,-8.5C1.5,8.5 4,5 7.5,5C9.5,5 11,6.2 12,7.5C13,6.2 14.5,5 16.5,5C20,5 22.5,8.5 21,11.5C19,15.5 12,20 12,20z",
    "sleep": "M20,14A8,8 0 1,1 10,4a6,6 0 0,0 10,10zM15,5h4l-4,4h4",
    "salad": "M4,12h16a8,8 0 0,1 -16,0zM8,12c0,-3 2,-5 4,-5s4,2 4,5",
    "leaf": "M5,19C5,11 11,5 19,5c0,8 -6,14 -14,14zM5,19l7,-7",
    "pill": "M10.5,13.5l3,-3M7,17a4.2,4.2 0 0,1 0,-6l4,-4a4.2,4.2 0 0,1 6,6l-4,4a4.2,4.2 0 0,1 -6,0z",
    "medical": "M6,4v5a4,4 0 0,0 8,0V4M10,13v3a4,4 0 0,0 8,0v-2M18,12a2,2 0 1,0 0,4a2,2 0 1,0 0,-4z",
    "no_smoke": "M3,14h15v3H3zM18,14v3M4,4l16,16M16,10c0,-2 2,-2 2,-4",
    "bath": "M4,12h16v4a4,4 0 0,1 -4,4H8a4,4 0 0,1 -4,-4v-4zM6,12V6a2,2 0 0,1 4,0",
    "fire": "M12,3c2,3 5,5 5,10a5,5 0 0,1 -10,0c0,-3 2,-5 3,-7c0,2 1,3 2,3c-1,-2 0,-4 0,-6z",
    "repeat": "M17,2l4,4l-4,4M3,11V9a4,4 0 0,1 4,-4h14M7,22l-4,-4l4,-4M21,13v2a4,4 0 0,1 -4,4H3",
    "flag": "M5,21V4M5,4h11l-2,4l2,4H5",
    "trophy": "M8,4h8v6a4,4 0 0,1 -8,0V4zM8,6H5a2,2 0 0,0 0,4h3M16,6h3a2,2 0 0,1 0,4h-3M12,14v5M8,20h8",
    "trending": "M3,17l6,-6l4,4l8,-8M15,7h6v6",
    "medal": "M12,11a5,5 0 1,0 0,10a5,5 0 1,0 0,-10zM8,3l4,7l4,-7",
    "sparkle": "M12,3l2,5l5,2l-5,2l-2,5l-2,-5l-5,-2l5,-2z",
    "sunrise": "M3,17h18M7,17a5,5 0 0,1 10,0M12,4v4M5.6,10.6l2.1,2.1M18.4,10.6l-2.1,2.1",
    "sun": "M12,7a5,5 0 1,0 0,10a5,5 0 1,0 0,-10zM12,2v2M12,20v2M4.9,4.9l1.4,1.4M17.7,17.7l1.4,1.4M2,12h2M20,12h2M4.9,19.1l1.4,-1.4M17.7,6.3l1.4,-1.4",
    "moon": "M21,12.8A9,9 0 1,1 11.2,3a7,7 0 0,0 9.8,9.8z",
    "night_sky": "M17,14A6,6 0 1,1 9,6a5,5 0 0,0 8,8zM5,5h2M19,5h2M18,19h2",
    "alarm": "M12,5a8,8 0 1,0 0,16a8,8 0 1,0 0,-16zM12,9v4l3,2M5,3L2,6M22,6l-3,-3",
    "day_cloud": "M10,7a4,4 0 0,1 7.7,1.5M7,18h10a4,4 0 0,0 0,-8h-.5a5,5 0 0,0 -9.5,2A3,3 0 0,0 7,18z",
    "mosque": "M4,20h16v-8l-8,-5l-8,5v8zM12,7V4M9,20v-5a3,3 0 0,1 6,0v5",
    "quran": "M3,6h7a2,2 0 0,1 2,2v11a2,2 0 0,0 -2,-2H3V6zM21,6h-7a2,2 0 0,0 -2,2v11a2,2 0 0,1 2,-2h7V6z",
    "pray": "M12,21s-6,-3.5 -8,-7a4,4 0 0,1 6,-5l2,2l2,-2a4,4 0 0,1 6,5c-2,3.5 -8,7 -8,7z",
    "kaaba": "M5,5h14v14H5zM5,10h14M10,14h4v5h-4z",
    "beads": "M12,4a2,2 0 1,0 0,4a2,2 0 1,0 0,-4zM17,8a2,2 0 1,0 0,4a2,2 0 1,0 0,-4zM17,14a2,2 0 1,0 0,4a2,2 0 1,0 0,-4zM12,16a2,2 0 1,0 0,4a2,2 0 1,0 0,-4zM7,14a2,2 0 1,0 0,4a2,2 0 1,0 0,-4zM7,8a2,2 0 1,0 0,4a2,2 0 1,0 0,-4z",
    "star": "M12,3l2.8,5.7l6.2,0.9l-4.5,4.4l1.1,6.2L12,17.3l-5.6,2.9l1.1,-6.2L3,9.6l6.2,-0.9z",
    "bed": "M3,18v-8h18v8M3,14h18M7,10V7h4v3",
    "clean": "M5,20l5,-10l4,2l-5,8H5zM10,10l4,-6M16,14l3,3",
    "family": "M8,5a2,2 0 1,0 0,4a2,2 0 1,0 0,-4zM16,5a2,2 0 1,0 0,4a2,2 0 1,0 0,-4zM5,19v-5a3,3 0 0,1 6,0v5M13,19v-5a3,3 0 0,1 6,0v5",
    "cart": "M3,4h2l2.4,10.5h10.2l2,-7.5H6M9,19a1,1 0 1,0 0,2a1,1 0 1,0 0,-2zM17,19a1,1 0 1,0 0,2a1,1 0 1,0 0,-2z",
    "money": "M12,3a9,9 0 1,0 0,18a9,9 0 1,0 0,-18zM12,7v10M9.5,9.5h4a1.5,1.5 0 0,1 0,3h-3a1.5,1.5 0 0,0 0,3h4",
    # Extra shared shapes for new icons
    "code": "M8,7l-5,5l5,5M16,7l5,5l-5,5M14,4l-4,16",
    "mail": "M4,6h16v12H4zM4,7l8,6l8,-6",
    "inbox": "M4,4h16v16H4zM4,14h5l2,3h2l2,-3h5",
    "list": "M8,6h13M8,12h13M8,18h13M3,6h1M3,12h1M3,18h1",
    "lang": "M4,5h8M8,3v2M6,5c0,5 4,8 7,9M12,5c-1,4 -3,7 -6,9M14,19l3,-8l3,8M15,17h4",
    "briefcase": "M3,7h18v12H3zM8,7V4h8v3",
    "bulb": "M9,18h6M10,21h4M12,3a6,6 0 0,0 -3,11.2V16h6v-1.8A6,6 0 0,0 12,3z",
    "doc": "M6,3h9l4,4v14H6zM15,3v4h4M9,12h6M9,16h6",
    "mic": "M12,3a3,3 0 0,0 -3,3v5a3,3 0 0,0 6,0V6a3,3 0 0,0 -3,-3zM5,11a7,7 0 0,0 14,0M12,18v3M8,21h8",
    "rocket": "M12,3c3,2 5,6 5,11l-5,4l-5,-4c0,-5 2,-9 5,-11zM9,18l-2,3M15,18l2,3",
    "phone_off": "M7,3h10v18H7zM3,3l18,18",
    "music": "M9,18V5l10,-2v13M9,18a3,3 0 1,1 -6,0a3,3 0 0,1 6,0zM19,16a3,3 0 1,1 -6,0a3,3 0 0,1 6,0z",
    "guitar": "M15,3l6,6l-2,2l-6,-6zM13,9l-6,6a4,4 0 1,0 5.6,5.6l6,-6",
    "palette": "M12,3a9,9 0 1,0 0,18c1.5,0 2.5,-1 2.5,-2.2c0,-0.8 -0.4,-1.3 -0.4,-2c0,-1 0.8,-1.8 1.9,-1.8h2A4,4 0 0,0 21,11a8,8 0 0,0 -9,-8z",
    "camera": "M4,7h4l2,-2h4l2,2h4v12H4zM12,10a3.5,3.5 0 1,0 0,7a3.5,3.5 0 1,0 0,-7z",
    "game": "M6,9h12a4,4 0 0,1 3,6l-1,3l-3,-2H7l-3,2l-1,-3a4,4 0 0,1 3,-6zM8,13h3M9.5,11.5v3",
    "chess": "M9,20h6M10,16h4l-1,-6h-2zM9,10h6M10,6a2,2 0 1,0 4,0a2,2 0 1,0 -4,0z",
    "car": "M5,11l2,-5h10l2,5v7H5zM7,15a1,1 0 1,0 0,2a1,1 0 1,0 0,-2zM17,15a1,1 0 1,0 0,2a1,1 0 1,0 0,-2z",
    "trash": "M4,7h16M9,7V4h6v3M6,7l1,13h10l1,-13",
    "plant": "M12,20V9M12,13c-4,0 -6,-3 -6,-6c4,0 6,3 6,6zM12,10c4,0 6,-3 6,-6c-4,0 -6,3 -6,6z",
    "pet": "M8,9a1.5,1.5 0 1,0 0,3a1.5,1.5 0 1,0 0,-3zM16,9a1.5,1.5 0 1,0 0,3a1.5,1.5 0 1,0 0,-3zM12,13c-2.5,0 -4,2 -4,4c0,1.5 1.5,2 4,2s4,-0.5 4,-2c0,-2 -1.5,-4 -4,-4z",
    "call": "M5,4h4l2,5l-2.5,1.5a11,11 0 0,0 5,5L15,13l5,2v4a2,2 0 0,1 -2,2A16,16 0 0,1 3,6a2,2 0 0,1 2,-2z",
    "bottle": "M10,3h4v3l2,2v12H8V8l2,-2z",
    "apple": "M12,7c-3,0 -6,2.5 -6,6.5c0,4 2.5,7 5,7c1,0 1,-0.5 1,-0.5s0,0.5 1,0.5c2.5,0 5,-3 5,-7c0,-4 -3,-6.5 -6,-6.5zM12,7c0,-2 1.5,-3.5 3,-4",
    "coffee_off": "M5,8h11v7a4,4 0 0,1 -4,4H9a4,4 0 0,1 -4,-4V8zM16,9h2a2,2 0 0,1 0,4h-2M3,3l18,18",
    "scale": "M5,4h14v16H5zM9,8h6l-1,3h-4z",
    "shield": "M12,3l7,3v5c0,5 -3,8.5 -7,10c-4,-1.5 -7,-5 -7,-10V6l7,-3z",
    "bolt": "M13,2L4,14h7l-1,8l9,-12h-7z",
    "compass": "M12,3a9,9 0 1,0 0,18a9,9 0 1,0 0,-18zM15,9l-2,5l-5,2l2,-5z",
    "laundry": "M5,3h14v18H5zM12,9a4,4 0 1,0 0,8a4,4 0 1,0 0,-8zM8,6h2",
    "dishes": "M4,12h16M6,12a6,6 0 0,0 12,0M9,6v2M15,6v2",
    "cooking": "M4,11h16v6a3,3 0 0,1 -3,3H7a3,3 0 0,1 -3,-3v-6zM9,7h6M12,4v3",
    "bill": "M6,3h12v18l-2,-1.5L14,21l-2,-1.5L10,21l-2,-1.5L6,21zM9,8h6M9,12h6M9,16h4",
    "wind": "M3,8h12a2,2 0 1,0 -2,-2M3,12h16a2,2 0 1,1 -2,2M3,16h9a2,2 0 1,1 -2,2",
    "shoe": "M4,16h16v3H4zM4,16l3,-6l4,2l3,-2l4,4v2",
    "tennis": "M12,3a9,9 0 1,0 0,18a9,9 0 1,0 0,-18zM5.6,5.6c3.5,3.5 3.5,9.3 0,12.8M18.4,5.6c-3.5,3.5 -3.5,9.3 0,12.8",
    "climb": "M4,20l6,-10l4,5l6,-11M14,6h6v6",
    "stairs": "M4,20h4v-4h4v-4h4v-4h4",
}

# (iconKey, symbolsName, legacyEmoji, category, labelAr, tags)
# First 50 preserve exact legacy keys & emojis!
ITEMS = [
    # الإنتاجية (original 8 + 12 = 20)
    ("check", "Symbols.check_circle", "✅", "productivity", "إنجاز ومهام", ["صح", "مهمة", "انجاز", "مكتمل"]),
    ("edit", "Symbols.edit_note", "📝", "productivity", "كتابة وملاحظات", ["تدوين", "مذكرة", "قلم", "ملاحظات"]),
    ("book", "Symbols.menu_book", "📚", "productivity", "قراءة وكتب", ["كتاب", "مطالعة", "مذاكرة", "قراءه"]),
    ("school", "Symbols.school", "🎓", "productivity", "تعلم ودراسة", ["تخرج", "جامعة", "علم", "دراسه"]),
    ("laptop", "Symbols.laptop_mac", "💻", "productivity", "عمل وبرمجة", ["حاسوب", "لابتوب", "شغل", "كمبيوتر"]),
    ("timer", "Symbols.timer", "⏱️", "productivity", "تركيز ومؤقت", ["ساعة", "بومودورو", "وقت", "مؤقت"]),
    ("calendar", "Symbols.calendar_today", "📅", "productivity", "تخطيط وجدول", ["تقويم", "تنظيم", "موعد", "جدول"]),
    ("target", "Symbols.target", "🎯", "productivity", "هدف وتركيز", ["أهداف", "تصويب", "تركيز"]),
    ("checklist", "Symbols.checklist", "", "productivity", "قائمة مهام", ["مهام", "قائمه", "تنظيم"], "list"),
    ("code", "Symbols.code", "", "productivity", "برمجة وتطوير", ["كود", "تطوير", "تقنية"], "code"),
    ("inbox", "Symbols.inbox", "", "productivity", "صندوق الوارد", ["بريد", "رسائل", "فرز"], "inbox"),
    ("email", "Symbols.mail", "", "productivity", "مراسلات وبريد", ["ايميل", "بريد", "رسالة"], "mail"),
    ("language", "Symbols.translate", "", "productivity", "تعلم لغة", ["لغات", "انجليزي", "ترجمة"], "lang"),
    ("deep_work", "Symbols.work_outline", "", "productivity", "عمل عميق", ["تركيز", "انتاج", "مكتب"], "briefcase"),
    ("ideas", "Symbols.lightbulb", "", "productivity", "أفكار وإبداع", ["فكرة", "ابتكار", "تفكير"], "bulb"),
    ("summary", "Symbols.description", "", "productivity", "ملخص ومستند", ["ملف", "تقرير", "مقال"], "doc"),
    ("podcast", "Symbols.mic", "", "productivity", "تحدث وإلقاء", ["صوت", "مايك", "تسجيل"], "mic"),
    ("launch", "Symbols.rocket_launch", "", "productivity", "مشروع وانطلاقة", ["انجاز", "مبادرة", "عمل"], "rocket"),
    ("review", "Symbols.fact_check", "", "productivity", "مراجعة يومية", ["تدقيق", "تقييم", "انجاز"], "check"),
    ("notes", "Symbols.sticky_note_2", "", "productivity", "تدوين سريع", ["دفتر", "كتابة", "يوميات"], "edit"),

    # الرياضة واللياقة (original 9 + 14 = 23)
    ("weights", "Symbols.fitness_center", "🏋️", "fitness", "رفع أثقال وتمارين", ["جيم", "حديد", "رياضة", "دمبل"]),
    ("run", "Symbols.directions_run", "🏃", "fitness", "جري وركض", ["عدو", "لياقة", "ركض"]),
    ("walk", "Symbols.directions_walk", "🚶", "fitness", "مشي يومي", ["خطوات", "تنزه", "مشي"]),
    ("bike", "Symbols.directions_bike", "🚴", "fitness", "ركوب الدراجة", ["دراجة", "عجلة", "سيكل"]),
    ("swim", "Symbols.pool", "🏊", "fitness", "سباحة", ["ماء", "مسبح", "سباحه"]),
    ("yoga", "Symbols.self_improvement", "🧘", "fitness", "تأمل ويوغا", ["استرخاء", "تنفس", "هدوء", "يوجا"]),
    ("soccer", "Symbols.sports_soccer", "⚽", "fitness", "كرة قدم", ["لعب", "فريق", "كورة"]),
    ("martial", "Symbols.sports_martial_arts", "🥋", "fitness", "فنون قتالية", ["كاراتيه", "دفاع", "تايكوندو"]),
    ("hike", "Symbols.hiking", "🥾", "fitness", "مشي جبلي", ["رحلة", "تسلق", "مشي"]),
    ("pushups", "Symbols.accessibility_new", "", "fitness", "تمارين ضغط", ["ضغط", "لياقة", "صدر"], "weights"),
    ("situps", "Symbols.airline_seat_recline_normal", "", "fitness", "تمارين بطن", ["بطن", "معدة", "لياقة"], "yoga"),
    ("jump_rope", "Symbols.sports_gymnastics", "", "fitness", "نط الحبل", ["حبل", "كارديو", "قفز"], "bolt"),
    ("boxing", "Symbols.sports_mma", "", "fitness", "ملاكمة", ["بوكس", "قتال", "كيس"], "martial"),
    ("stretch", "Symbols.accessibility", "", "fitness", "إطالة ومرونة", ["تمدد", "تسخين", "مرونة"], "yoga"),
    ("running_shoes", "Symbols.sprint", "", "fitness", "حذاء الجري", ["جري", "سباق", "ماراثون"], "shoe"),
    ("steps", "Symbols.footprint", "", "fitness", "هدف الخطوات", ["خطوة", "مشي", "حركة"], "walk"),
    ("basketball", "Symbols.sports_basketball", "", "fitness", "كرة سلة", ["سلة", "ملعب", "رياضة"], "soccer"),
    ("tennis", "Symbols.sports_tennis", "", "fitness", "تنس ومضرب", ["مضرب", "بادل", "كرة"], "tennis"),
    ("climbing", "Symbols.terrain", "", "fitness", "تسلق وصعود", ["جبل", "قمة", "مغامرة"], "climb"),
    ("stairs", "Symbols.stairs", "", "fitness", "صعود الدرج", ["سلالم", "درج", "حركة"], "stairs"),
    ("treadmill", "Symbols.directions_run", "", "fitness", "جهاز المشي", ["سير", "جري", "نادي"], "run"),
    ("cycling_indoor", "Symbols.pedal_bike", "", "fitness", "دراجة ثابتة", ["سبيننج", "كارديو", "نادي"], "bike"),
    ("warmup", "Symbols.bolt", "", "fitness", "إحماء ونشاط", ["نشاط", "طاقة", "تحمية"], "bolt"),

    # الصحة (original 9 + 14 = 23)
    ("water", "Symbols.water_drop", "💧", "health", "شرب الماء", ["ماء", "ترطيب", "مويه"]),
    ("heart", "Symbols.favorite", "❤️", "health", "صحة القلب", ["نبض", "حب", "عافية"]),
    ("sleep", "Symbols.bedtime", "😴", "health", "نوم مبكر", ["راحة", "نوم", "ليل"]),
    ("salad", "Symbols.nutrition", "🥗", "health", "أكل صحي", ["سلطة", "غذاء", "دايت", "خضار"]),
    ("leaf", "Symbols.eco", "🌿", "health", "طبيعة وأعشاب", ["نبات", "هدوء", "شاي"]),
    ("pill", "Symbols.medication", "💊", "health", "دواء وفيتامينات", ["علاج", "مكملات", "فيتامين"]),
    ("medical", "Symbols.stethoscope", "🩺", "health", "فحص طبي", ["طبيب", "صحة", "دكتور"]),
    ("no_smoke", "Symbols.smoke_free", "🚭", "health", "ترك التدخين", ["امتناع", "صحة", "اقلاع"]),
    ("bath", "Symbols.bathtub", "🛁", "health", "استحمام وعناية", ["نظافة", "استرخاء", "دش"]),
    ("water_bottle", "Symbols.local_drink", "", "health", "زجاجة ماء", ["قارورة", "ترطيب", "لتر"], "bottle"),
    ("fruit", "Symbols.bakery_dining", "", "health", "فاكهة طازجة", ["فواكه", "تفاح", "فيتامين"], "apple"),
    ("vegetables", "Symbols.spa", "", "health", "خضروات", ["خضار", "ألياف", "صحة"], "salad"),
    ("no_sugar", "Symbols.no_food", "", "health", "بدون سكر", ["سكر", "حلويات", "رجيم"], "shield"),
    ("no_soda", "Symbols.no_drinks", "", "health", "بدون غازيات", ["مشروبات", "صودا", "صحة"], "bottle"),
    ("no_caffeine", "Symbols.coffee", "", "health", "تقليل الكافيين", ["قهوة", "شاي", "كافيين"], "coffee_off"),
    ("wake_early", "Symbols.alarm_on", "", "health", "استيقاظ مبكر", ["فجر", "صباح", "صحوة"], "sunrise"),
    ("teeth", "Symbols.clean_hands", "", "health", "تنظيف الأسنان", ["اسنان", "فرشاة", "معجون"], "sparkle"),
    ("shower", "Symbols.shower", "", "health", "استحمام بارد/دافئ", ["شاور", "دش", "انتعاش"], "water"),
    ("sunscreen", "Symbols.wb_sunny", "", "health", "واقي شمس", ["بشرة", "حماية", "شمس"], "sun"),
    ("blood_pressure", "Symbols.monitor_heart", "", "health", "قياس الضغط", ["قلب", "ضغط", "نبض"], "heart"),
    ("weight_scale", "Symbols.monitor_weight", "", "health", "متابعة الوزن", ["ميزان", "وزن", "رشاقة"], "scale"),
    ("vitamins", "Symbols.vaccines", "", "health", "مكملات يومية", ["مكمل", "زنك", "حديد"], "pill"),
    ("posture", "Symbols.straighten", "", "health", "استقامة الظهر", ["جلسة", "ظهر", "رقبة"], "yoga"),

    # الالتزام والانتظام (original 7 + 8 = 15)
    ("fire", "Symbols.local_fire_department", "🔥", "commitment", "سلسلة التزام", ["حماس", "استمرار", "شعلة"]),
    ("repeat", "Symbols.repeat", "🔁", "commitment", "تكرار يومي", ["روتين", "استمرارية", "يومي"]),
    ("flag", "Symbols.flag", "🚩", "commitment", "محطة مهمة", ["تحدي", "بداية", "هدف"]),
    ("trophy", "Symbols.emoji_events", "🏆", "commitment", "فوز وإنجاز", ["كأس", "بطولة", "نجاح"]),
    ("trending", "Symbols.trending_up", "📈", "commitment", "تقدم ونمو", ["تطور", "إحصائيات", "صعود"]),
    ("medal", "Symbols.military_tech", "🎖️", "commitment", "وسام التزام", ["ميدالية", "تكريم", "شرف"]),
    ("sparkle", "Symbols.auto_awesome", "✨", "commitment", "إلهام وتألق", ["نجوم", "تجديد", "تألق"]),
    ("shield", "Symbols.shield", "", "commitment", "حماية وانضباط", ["التزام", "قوة", "درع"], "shield"),
    ("streak_star", "Symbols.workspace_premium", "", "commitment", "تميز يومي", ["ممتاز", "جودة", "تفوق"], "star"),
    ("milestone", "Symbols.outlined_flag", "", "commitment", "إنجاز مرحلي", ["مرحلة", "خطة", "تحدي"], "flag"),
    ("consistency", "Symbols.sync", "", "commitment", "مواظبة ثابتة", ["ثبات", "استمرار", "عادة"], "repeat"),
    ("focus_bolt", "Symbols.bolt", "", "commitment", "انطلاقة قوية", ["همة", "عزيمة", "طاقة"], "bolt"),
    ("crown", "Symbols.diamond", "", "commitment", "إتقان العادة", ["اتقان", "قمة", "انجاز"], "trophy"),
    ("compass_goal", "Symbols.explore", "", "commitment", "بوصلة الاتجاه", ["اتجاه", "رؤية", "هدف"], "compass"),
    ("habit_ring", "Symbols.track_changes", "", "commitment", "إغلاق الدائرة", ["تتبع", "حلقة", "اكتمال"], "target"),

    # أوقات اليوم (original 6 + 6 = 12)
    ("sunrise", "Symbols.wb_twilight", "🌅", "timeOfDay", "فجر وشروق", ["صباح", "بداية", "شروق"]),
    ("sun", "Symbols.wb_sunny", "☀️", "timeOfDay", "صباح مشرق", ["شمس", "نهار", "صبح"]),
    ("moon", "Symbols.dark_mode", "🌙", "timeOfDay", "مساء وليل", ["قمر", "هدوء", "مساء"]),
    ("night_sky", "Symbols.nights_stay", "🌌", "timeOfDay", "سكون الليل", ["نجوم", "آخر الليل", "ليل"]),
    ("alarm", "Symbols.alarm", "⏰", "timeOfDay", "منبه وموعد", ["تذكير", "وقت", "ساعة"]),
    ("day_cloud", "Symbols.partly_cloudy_day", "🌤️", "timeOfDay", "ظهيرة هادئة", ["ظهر", "عصر", "نهار"]),
    ("morning_coffee", "Symbols.local_cafe", "", "timeOfDay", "روتين الصباح", ["فطور", "بداية اليوم", "قهوة"], "sunrise"),
    ("sunset_time", "Symbols.wb_shade", "", "timeOfDay", "وقت الغروب", ["مغرب", "عصر", "غروب"], "sunrise"),
    ("noon", "Symbols.light_mode", "", "timeOfDay", "منتصف اليوم", ["ظهر", "شمس", "نشاط"], "sun"),
    ("evening_wind", "Symbols.air", "", "timeOfDay", "نسمة المساء", ["مغرب", "مساء", "راحة"], "moon"),
    ("bedtime_alarm", "Symbols.bedtime", "", "timeOfDay", "موعد النوم", ["نوم", "استعداد", "ليل"], "sleep"),
    ("hourly", "Symbols.schedule", "", "timeOfDay", "كل ساعة", ["دوري", "مؤقت", "ساعة"], "timer"),

    # العبادة والروحانيات (original 6 + 10 = 16)
    ("mosque", "Symbols.mosque", "🕌", "spiritual", "صلاة ومسجد", ["فروض", "جماعة", "مسجد"]),
    ("quran", "Symbols.auto_stories", "📖", "spiritual", "قرآن وورد يومي", ["تلاوة", "مصحف", "قران"]),
    ("pray", "Symbols.volunteer_activism", "🤲", "spiritual", "دعاء وأذكار", ["أذكار", "استغفار", "دعاء"]),
    ("kaaba", "Symbols.explore", "🕋", "spiritual", "عبادة وطاعة", ["كعبة", "قبلة", "عمرة"]),
    ("beads", "Symbols.grain", "📿", "spiritual", "تسبيح وذكر", ["سبحة", "ذكر", "تسبيح"]),
    ("star", "Symbols.star", "⭐", "spiritual", "نور وهداية", ["نجمة", "خير", "نور"]),
    ("fajr", "Symbols.wb_twilight", "", "spiritual", "صلاة الفجر", ["فجر", "قيام", "صلاة"], "sunrise"),
    ("charity", "Symbols.payments", "", "spiritual", "صدقة وإنفاق", ["تبرع", "زكاة", "خير"], "heart"),
    ("fasting", "Symbols.no_meals", "", "spiritual", "صيام التطوع", ["صوم", "اثنين", "خميس"], "moon"),
    ("dhikr_morning", "Symbols.wb_sunny", "", "spiritual", "أذكار الصباح", ["اذكار", "صباح", "تحصين"], "pray"),
    ("dhikr_evening", "Symbols.nights_stay", "", "spiritual", "أذكار المساء", ["اذكار", "مساء", "حصن"], "pray"),
    ("qiyam", "Symbols.nightlight", "", "spiritual", "قيام الليل", ["وتر", "تهجد", "ليل"], "moon"),
    ("istighfar", "Symbols.refresh", "", "spiritual", "استغفار", ["توبة", "ذكر", "مغفرة"], "beads"),
    ("salawat", "Symbols.favorite_border", "", "spiritual", "الصلاة على النبي", ["جمعة", "ذكر", "دعاء"], "star"),
    ("tafsir", "Symbols.menu_book", "", "spiritual", "تفسير وتدبر", ["علم شرعي", "آية", "تدبر"], "quran"),
    ("dua_parents", "Symbols.family_restroom", "", "spiritual", "بر الوالدين", ["أهل", "دعاء", "صلة"], "family"),

    # المنزل والحياة (original 5 + 14 = 19)
    ("bed", "Symbols.bed", "🛏️", "homeLife", "ترتيب السرير", ["غرفة", "نوم", "فراش"]),
    ("clean", "Symbols.cleaning_services", "🧹", "homeLife", "تنظيف وترتيب", ["بيت", "نظافة", "تنظيم"]),
    ("family", "Symbols.family_restroom", "👨‍👩‍👧", "homeLife", "وقت العائلة", ["أسرة", "صلة", "أهل"]),
    ("cart", "Symbols.shopping_cart", "🛒", "homeLife", "تسوق ومشتريات", ["مقاضي", "بيت", "سوق"]),
    ("money", "Symbols.savings", "💰", "homeLife", "ادخار وميزانية", ["مال", "مصروف", "توفير"]),
    ("laundry", "Symbols.local_laundry_service", "", "homeLife", "غسيل الملابس", ["غسيل", "ملابس", "كي"], "laundry"),
    ("dishes", "Symbols.kitchen", "", "homeLife", "تنظيف الأطباق", ["مطبخ", "صحون", "جلي"], "dishes"),
    ("cooking", "Symbols.soup_kitchen", "", "homeLife", "طبخ منزلي", ["طعام", "طبخ", "وجبة"], "cooking"),
    ("bills", "Symbols.receipt_long", "", "homeLife", "دفع الفواتير", ["فواتير", "التزامات", "حساب"], "bill"),
    ("plants", "Symbols.yard", "", "homeLife", "سقي النباتات", ["زرع", "حديقة", "نبات"], "plant"),
    ("pets", "Symbols.pets", "", "homeLife", "العناية بالحيوان", ["قطة", "حيوانات", "اطعام"], "pet"),
    ("call_friend", "Symbols.call", "", "homeLife", "اتصال بصديق", ["تواصل", "صلة رحم", "مكالمة"], "call"),
    ("kids", "Symbols.child_care", "", "homeLife", "وقت مع الأطفال", ["أبناء", "لعب", "تربية"], "family"),
    ("car", "Symbols.directions_car", "", "homeLife", "صيانة السيارة", ["سيارة", "غسيل", "قيادة"], "car"),
    ("trash", "Symbols.delete_outline", "", "homeLife", "إخراج النفايات", ["قمامة", "ترتيب", "تخلص"], "trash"),
    ("declutter", "Symbols.inventory_2", "", "homeLife", "ترتيب الأغراض", ["تنظيم", "خزانة", "مكتب"], "clean"),
    ("groceries", "Symbols.shopping_bag", "", "homeLife", "شراء الاحتياجات", ["مقاضي", "سوبرماركت"], "cart"),
    ("budget", "Symbols.account_balance_wallet", "", "homeLife", "مراجعة المصاريف", ["ميزانية", "محفظة", "مال"], "money"),
    ("repair", "Symbols.build", "", "homeLife", "إصلاحات منزلية", ["صيانة", "أدوات", "بيت"], "clean"),

    # تأمل وهدوء (16)
    ("meditation", "Symbols.self_improvement", "", "mindfulness", "جلسة تأمل", ["هدوء", "صفاء", "سكينة"], "yoga"),
    ("breathing", "Symbols.air", "", "mindfulness", "تمارين تنفس", ["شهيق", "زفير", "استرخاء"], "wind"),
    ("gratitude", "Symbols.volunteer_activism", "", "mindfulness", "تدوين الامتنان", ["شكر", "نعم", "ايجابية"], "heart"),
    ("journaling", "Symbols.book", "", "mindfulness", "كتابة اليوميات", ["فضفضة", "خواطر", "تدوين"], "edit"),
    ("no_phone", "Symbols.phonelink_off", "", "mindfulness", "صيام رقمي", ["بدون هاتف", "موبايل", "هدوء"], "phone_off"),
    ("nature_walk", "Symbols.park", "", "mindfulness", "مشي في الطبيعة", ["شجر", "هواء", "حديقة"], "plant"),
    ("silence", "Symbols.volume_off", "", "mindfulness", "وقت صمت وهدوء", ["سكون", "راحة", "عزلة"], "moon"),
    ("smile", "Symbols.sentiment_satisfied", "", "mindfulness", "ابتسامة ولطف", ["سعادة", "مزاج", "نفسية"], "sparkle"),
    ("self_care", "Symbols.spa", "", "mindfulness", "عناية بالنفس", ["دلال", "راحة", "استجمام"], "leaf"),
    ("tea_time", "Symbols.emoji_food_beverage", "", "mindfulness", "كوب شاي هادئ", ["مشروب", "استراحة", "دافئ"], "sunrise"),
    ("sunlight", "Symbols.wb_sunny", "", "mindfulness", "التعرض للشمس", ["فيتامين د", "صباح", "هواء"], "sun"),
    ("digital_sunset", "Symbols.nights_stay", "", "mindfulness", "إغلاق الشاشات ليلاً", ["نوم", "شاشة", "هدوء"], "phone_off"),
    ("affirmation", "Symbols.psychology", "", "mindfulness", "توكيدات إيجابية", ["تفكير", "عقل", "نفس"], "bulb"),
    ("listen_calm", "Symbols.headphones", "", "mindfulness", "استماع هادئ", ["صوت", "تلاوة", "تركيز"], "music"),
    ("slow_down", "Symbols.hourglass_empty", "", "mindfulness", "إبطاء الوتيرة", ["تمهل", "توازن", "راحة"], "timer"),
    ("window_break", "Symbols.window", "", "mindfulness", "استراحة بصرية", ["عيون", "شاشة", "راحة"], "day_cloud"),

    # مهارات وهوايات (16)
    ("music", "Symbols.music_note", "", "hobbies", "موسيقى وألحان", ["عزف", "نغم", "صوت"], "music"),
    ("guitar", "Symbols.queue_music", "", "hobbies", "تدريب عزف", ["آلة", "وتر", "موسيقى"], "guitar"),
    ("drawing", "Symbols.palette", "", "hobbies", "رسم وتلوين", ["فن", "لوحة", "ابداع"], "palette"),
    ("photography", "Symbols.photo_camera", "", "hobbies", "تصوير فوتوغرافي", ["كاميرا", "صور", "لقطة"], "camera"),
    ("gaming_limit", "Symbols.sports_esports", "", "hobbies", "تحديد وقت اللعب", ["ألعاب", "بلايستيشن", "جيمنج"], "game"),
    ("chess", "Symbols.extension", "", "hobbies", "شطرنج وذكاء", ["تفكير", "الغاز", "لعبة"], "chess"),
    ("calligraphy", "Symbols.draw", "", "hobbies", "خط عربي", ["قلم", "فن", "كتابة"], "edit"),
    ("crafting", "Symbols.handyman", "", "hobbies", "أشغال يدوية", ["صناعة", "هواية", "فن"], "palette"),
    ("podcast_listen", "Symbols.podcasts", "", "hobbies", "استماع لبودكاست", ["تعلم", "ثقافة", "صوت"], "mic"),
    ("video_edit", "Symbols.videocam", "", "hobbies", "مونتاج وفيديو", ["تصوير", "محتوى", "يوتيوب"], "camera"),
    ("typing", "Symbols.keyboard", "", "hobbies", "سرعة الكتابة", ["كيبورد", "مهارة", "كمبيوتر"], "laptop"),
    ("memory", "Symbols.memory", "", "hobbies", "تدريب الذاكرة", ["حفظ", "عقل", "تركيز"], "bulb"),
    ("public_speak", "Symbols.record_voice_over", "", "hobbies", "تطوير الإلقاء", ["خطابة", "ثقة", "تحدث"], "mic"),
    ("design", "Symbols.brush", "", "hobbies", "تصميم جرافيك", ["ألوان", "ابداع", "فن"], "palette"),
    ("reading_novel", "Symbols.auto_stories", "", "hobbies", "قراءة رواية", ["أدب", "قصة", "كتاب"], "book"),
    ("cooking_new", "Symbols.restaurant", "", "hobbies", "تجربة وصفة جديدة", ["مطبخ", "شيف", "طعام", "recipe", "cooking"], "cooking"),

    # Expanded library (+40 icons -> 201 total across all categories)
    ("presentation", "Symbols.slideshow", "", "productivity", "عرض تقديمي", ["شرائح", "عمل", "presentation", "slides"], "laptop"),
    ("spreadsheet", "Symbols.table_chart", "", "productivity", "جداول وبيانات", ["إكسل", "حسابات", "spreadsheet", "data"], "calendar"),
    ("bookmark", "Symbols.bookmark", "", "productivity", "حفظ وقراءة لاحقاً", ["مرجعية", "مقالات", "bookmark", "save"], "book"),
    ("folder_organize", "Symbols.folder", "", "productivity", "تنظيم الملفات", ["مجلدات", "أرشفة", "folder", "files"], "clean"),
    ("meeting", "Symbols.groups", "", "productivity", "اجتماع وفريق", ["تعاون", "عمل", "meeting", "team"], "family"),
    ("deadline", "Symbols.event_available", "", "productivity", "موعد نهائي", ["تسليم", "إنجاز", "deadline", "schedule"], "calendar"),
    ("flashcards", "Symbols.style", "", "productivity", "بطاقات مراجعة", ["حفظ", "دراسة", "flashcards", "study"], "book"),
    ("math_practice", "Symbols.calculate", "", "productivity", "رياضيات وحساب", ["مسائل", "أرقام", "math", "calculate"], "school"),
    ("pullups", "Symbols.fitness_center", "", "fitness", "تمرين العقلة", ["ظهر", "قوة", "pullups", "bar"], "weights"),
    ("squats", "Symbols.directions_walk", "", "fitness", "تمرين السكوات", ["أرجل", "قوة", "squats", "legs"], "walk"),
    ("plank", "Symbols.timer", "", "fitness", "تمرين البلانك", ["بطن", "ثبات", "plank", "core"], "timer"),
    ("volleyball", "Symbols.sports_volleyball", "", "fitness", "كرة طائرة", ["رياضة", "فريق", "volleyball", "sport"], "soccer"),
    ("badminton", "Symbols.sports_tennis", "", "fitness", "ريشة وتنس", ["مضرب", "لعب", "badminton", "racket"], "soccer"),
    ("skating", "Symbols.roller_skating", "", "fitness", "تزلج وحركة", ["نشاط", "هواية", "skating", "skate"], "run"),
    ("rowing", "Symbols.rowing", "", "fitness", "تجديف وكارديو", ["لياقة", "مقاومة", "rowing", "cardio"], "swim"),
    ("fresh_fruit", "Symbols.nutrition", "", "health", "تناول الفاكهة", ["فيتامينات", "أكل صحي", "fruit", "healthy"], "salad"),
    ("cut_sugar", "Symbols.no_food", "", "health", "تقليل السكر", ["دايت", "حلويات", "sugar", "diet"], "salad"),
    ("cut_caffeine", "Symbols.local_cafe", "", "health", "تقليل الكافيين", ["قهوة", "نوم", "caffeine", "coffee"], "sunrise"),
    ("back_posture", "Symbols.accessibility_new", "", "health", "تصحيح القوام", ["ظهر", "جلوس", "posture", "back"], "yoga"),
    ("dental_floss", "Symbols.clean_hands", "", "health", "تنظيف الأسنان بالخيط", ["أسنان", "عناية", "floss", "dental"], "bath"),
    ("skin_routine", "Symbols.face", "", "health", "العناية بالبشرة", ["وجه", "ترطيب", "skincare", "skin"], "bath"),
    ("eye_rest", "Symbols.visibility", "", "health", "راحة العينين", ["نظر", "شاشة", "eyes", "vision"], "heart"),
    ("body_weight", "Symbols.monitor_weight", "", "health", "متابعة الوزن", ["ميزان", "لياقة", "weight", "scale"], "medical"),
    ("streak_shield", "Symbols.verified_user", "", "commitment", "حماية السلسلة", ["ثبات", "استمرار", "shield", "streak"], "check"),
    ("goal_milestone", "Symbols.flag", "", "commitment", "محطة إنجاز", ["هدف", "تقدم", "milestone", "goal"], "target"),
    ("gold_medal", "Symbols.military_tech", "", "commitment", "وسام الالتزام", ["جائزة", "تفوق", "medal", "award"], "star"),
    ("habit_chain", "Symbols.link", "", "commitment", "سلسلة العادات", ["ربط", "استمرارية", "chain", "link"], "repeat"),
    ("sunrise_wake", "Symbols.wb_twilight", "", "timeOfDay", "استيقاظ الفجر", ["صباح", "مبكر", "wake", "sunrise"], "sunrise"),
    ("noon_reset", "Symbols.light_mode", "", "timeOfDay", "تجديد منتصف اليوم", ["ظهر", "طاقة", "noon", "midday"], "sun"),
    ("bedtime_routine", "Symbols.bedtime", "", "timeOfDay", "روتين قبل النوم", ["مساء", "راحة", "bedtime", "night"], "sleep"),
    ("friday_kahf", "Symbols.menu_book", "", "spiritual", "سورة الكهف", ["جمعة", "قرآن", "kahf", "friday"], "quran"),
    ("duha_prayer", "Symbols.wb_sunny", "", "spiritual", "صلاة الضحى", ["ضحى", "نافلة", "duha", "prayer"], "mosque"),
    ("sunnah_prayers", "Symbols.mosque", "", "spiritual", "السنن الرواتب", ["صلاة", "نوافل", "sunnah", "prayer"], "mosque"),
    ("wudu", "Symbols.water_drop", "", "spiritual", "الوضوء والطهارة", ["وضوء", "صلاة", "wudu", "purity"], "water"),
    ("ironing", "Symbols.iron", "", "homeLife", "كي الملابس", ["ملابس", "ترتيب", "ironing", "clothes"], "laundry"),
    ("vacuum", "Symbols.cleaning_services", "", "homeLife", "تنظيف الأرضيات", ["مكنسة", "بيت", "vacuum", "clean"], "clean"),
    ("donate", "Symbols.card_giftcard", "", "homeLife", "إهداء وتبرع", ["كرم", "هدية", "donate", "gift"], "heart"),
    ("deep_breath", "Symbols.spa", "", "mindfulness", "تنفس عميق", ["استرخاء", "هدوء", "breath", "calm"], "leaf"),
    ("unplug", "Symbols.wifi_off", "", "mindfulness", "فصل الإنترنت", ["هدوء", "تركيز", "unplug", "offline"], "phone_off"),
    ("origami_art", "Symbols.auto_awesome", "", "hobbies", "إبداع وفن", ["هواية", "تشكيل", "art", "creative"], "palette"),
]

# Verify unique iconKeys
seen_keys = set()
for item in ITEMS:
    k = item[0]
    assert k not in seen_keys, f"Duplicate iconKey: {k}"
    seen_keys.add(k)

print(f"Total habit icons: {len(ITEMS)}")

# 1. Generate Android vector drawables
os.makedirs(DRAWABLE_DIR, exist_ok=True)
XML_TPL = """<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="22dp"
    android:height="22dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#00000000"
        android:pathData="{path}"
        android:strokeColor="#FFFFFFFF"
        android:strokeLineCap="round"
        android:strokeLineJoin="round"
        android:strokeWidth="2" />
</vector>
"""

for item in ITEMS:
    key = item[0]
    path_key = item[6] if len(item) > 6 else key
    path_data = P[path_key]
    with open(os.path.join(DRAWABLE_DIR, f"ic_habit_{key}.xml"), "w", encoding="utf-8") as f:
        f.write(XML_TPL.format(path=path_data))

# 2. Generate Kotlin HabitIconMapper.kt
kotlin_cases = []
for item in ITEMS:
    key = item[0]
    kotlin_cases.append(f'        "{key}" -> R.drawable.ic_habit_{key}')

kotlin_code = """package com.calmdaily.calm_companion

// GENERATED FILE — do not edit manually. Generated by tools/generate_habit_icons.py.
object HabitIconMapper {
    fun resolveDrawable(iconKey: String): Int = when (iconKey) {
""" + "\n".join(kotlin_cases) + """
        else -> R.drawable.ic_habit_check
    }
}
"""
with open(KOTLIN_OUT, "w", encoding="utf-8") as f:
    f.write(kotlin_code)

# 3. Generate Dart lib/models/habit_icon_catalog.dart
cat_lines = []
for cname, car, cen in CATEGORIES:
    cat_lines.append(f"  {cname}('{car}', '{cen}'),")

item_lines = []
for item in ITEMS:
    key, sym, emoji, cat, label_ar, tags = item[:6]
    tags_str = ", ".join(f"'{t}'" for t in tags)
    item_lines.append(
        f"    HabitOutlineIconItem(iconKey: '{key}', icon: {sym}, legacyEmoji: '{emoji}', "
        f"category: HabitOutlineCategory.{cat}, labelAr: '{label_ar}', tags: [{tags_str}]),"
    )

dart_code = """import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

// GENERATED FILE — kept in sync with Android drawables via tools/generate_habit_icons.py.

enum HabitOutlineCategory {
""" + "\n".join(cat_lines[:-1]) + "\n" + cat_lines[-1].rstrip(",") + """;

  final String labelAr;
  final String labelEn;

  const HabitOutlineCategory(this.labelAr, this.labelEn);
}

/// Normalizes Arabic text for search: strips diacritics (tashkeel),
/// unifies alef/hamza variants (أ إ آ -> ا), alef maksura (ى -> ي), and ta marbuta (ة -> ه).
String normalizeArabicSearch(String input) {
  final stripped = input.replaceAll(RegExp(r'[\\u064B-\\u065F\\u0670\\u0640]'), '');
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
""" + "\n".join(item_lines) + """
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
"""
with open(DART_OUT, "w", encoding="utf-8") as f:
    f.write(dart_code)

print("Generated Dart catalog, Kotlin mapper, and 160 XML drawables.")
