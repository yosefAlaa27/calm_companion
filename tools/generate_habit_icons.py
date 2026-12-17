"""Single-source generator for 300+ unique Mizan 360 outline habit icons.

Icon pack: Google Material Symbols Rounded (package: material_symbols_icons, Apache-2.0 license).

Generates:
  1. lib/models/habit_icon_catalog.dart
  2. android/app/src/main/res/drawable/ic_habit_<key>.xml
  3. android/app/src/main/kotlin/com/calmdaily/calm_companion/HabitIconMapper.kt
"""

import os
import pathlib
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DART_OUT = os.path.join(ROOT, "lib", "models", "habit_icon_catalog.dart")
DRAWABLE_DIR = os.path.join(ROOT, "android", "app", "src", "main", "res", "drawable")
KOTLIN_OUT = os.path.join(
    ROOT, "android", "app", "src", "main", "kotlin", "com", "calmdaily", "calm_companion", "HabitIconMapper.kt"
)

# 16 Categories: (enumName, labelAr, labelEn)
CATEGORIES = [
    ("timeOfDay", "أوقات اليوم", "Time of Day"),
    ("spiritual", "العبادة والروحانيات", "Worship & Spirituality"),
    ("health", "الصحة والجسم", "Health & Body"),
    ("fitness", "اللياقة والرياضة", "Fitness & Sport"),
    ("foodWater", "الطعام والماء", "Food & Water"),
    ("sleepRest", "النوم والراحة", "Sleep & Rest"),
    ("study", "الدراسة والتعلم", "Study & Learning"),
    ("work", "العمل والإنتاجية", "Work & Productivity"),
    ("home", "المنزل والأعمال المنزلية", "Home & Chores"),
    ("family", "العائلة والتواصل", "Family & Social"),
    ("finance", "المال والادخار", "Finance"),
    ("mind", "العقل والمزاج", "Mind & Mood"),
    ("nature", "الطبيعة والهواء الطلق", "Nature & Outdoors"),
    ("hobbies", "الهوايات والإبداع", "Hobbies & Creativity"),
    ("travel", "السفر والتنقل", "Travel & Transport"),
    ("quit", "عادات للإقلاع", "Habits to Quit"),
]

# Simple clean geometric SVG paths (24x24 viewBox, 2px stroke) for Android Home Widget / Alarm drawables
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
    "water": "M12,3c-4,5 -6,8 -6,11a6,6 0 0,0 12,0c0,-3 -2,-6 -6,-11z",
    "heart": "M12,20s-7,-4.5 -9,-8.5C1.5,8.5 4,5 7.5,5C9.5,5 11,6.2 12,7.5C13,6.2 14.5,5 16.5,5C20,5 22.5,8.5 21,11.5C19,15.5 12,20 12,20z",
    "sleep": "M20,14A8,8 0 1,1 10,4a6,6 0 0,0 10,10zM15,5h4l-4,4h4",
    "salad": "M4,12h16a8,8 0 0,1 -16,0zM8,12c0,-3 2,-5 4,-5s4,2 4,5",
    "leaf": "M5,19C5,11 11,5 19,5c0,8 -6,14 -14,14zM5,19l7,-7",
    "pill": "M10.5,13.5l3,-3M7,17a4.2,4.2 0 0,1 0,-6l4,-4a4.2,4.2 0 0,1 6,6l-4,4a4.2,4.2 0 0,1 -6,0z",
    "medical": "M6,4v5a4,4 0 0,0 8,0V4M10,13v3a4,4 0 0,0 8,0v-2M18,12a2,2 0 1,0 0,4a2,2 0 1,0 0,-4z",
    "no_smoke": "M3,14h15v3H3zM18,14v3M4,4l16,16M16,10c0,-2 2,-2 2,-4",
    "fire": "M12,3c2,3 5,5 5,10a5,5 0 0,1 -10,0c0,-3 2,-5 3,-7c0,2 1,3 2,3c-1,-2 0,-4 0,-6z",
    "flag": "M5,21V4M5,4h11l-2,4l2,4H5",
    "trophy": "M8,4h8v6a4,4 0 0,1 -8,0V4zM8,6H5a2,2 0 0,0 0,4h3M16,6h3a2,2 0 0,1 0,4h-3M12,14v5M8,20h8",
    "sparkle": "M12,3l2,5l5,2l-5,2l-2,5l-2,-5l-5,-2l5,-2z",
    "sunrise": "M3,17h18M7,17a5,5 0 0,1 10,0M12,4v4M5.6,10.6l2.1,2.1M18.4,10.6l-2.1,2.1",
    "sun": "M12,7a5,5 0 1,0 0,10a5,5 0 1,0 0,-10zM12,2v2M12,20v2M4.9,4.9l1.4,1.4M17.7,17.7l1.4,1.4M2,12h2M20,12h2M4.9,19.1l1.4,-1.4M17.7,6.3l1.4,-1.4",
    "moon": "M21,12.8A9,9 0 1,1 11.2,3a7,7 0 0,0 9.8,9.8z",
    "alarm": "M12,5a8,8 0 1,0 0,16a8,8 0 1,0 0,-16zM12,9v4l3,2M5,3L2,6M22,6l-3,-3",
    "mosque": "M4,20h16v-8l-8,-5l-8,5v8zM12,7V4M9,20v-5a3,3 0 0,1 6,0v5",
    "star": "M12,3l2.8,5.7l6.2,0.9l-4.5,4.4l1.1,6.2L12,17.3l-5.6,2.9l1.1,-6.2L3,9.6l6.2,-0.9z",
    "bed": "M3,18v-8h18v8M3,14h18M7,10V7h4v3",
    "clean": "M5,20l5,-10l4,2l-5,8H5zM10,10l4,-6M16,14l3,3",
    "family": "M8,5a2,2 0 1,0 0,4a2,2 0 1,0 0,-4zM16,5a2,2 0 1,0 0,4a2,2 0 1,0 0,-4zM5,19v-5a3,3 0 0,1 6,0v5M13,19v-5a3,3 0 0,1 6,0v5",
    "cart": "M3,4h2l2.4,10.5h10.2l2,-7.5H6M9,19a1,1 0 1,0 0,2a1,1 0 1,0 0,-2zM17,19a1,1 0 1,0 0,2a1,1 0 1,0 0,-2z",
    "money": "M12,3a9,9 0 1,0 0,18a9,9 0 1,0 0,-18zM12,7v10M9.5,9.5h4a1.5,1.5 0 0,1 0,3h-3a1.5,1.5 0 0,0 0,3h4",
    "code": "M8,7l-5,5l5,5M16,7l5,5l-5,5M14,4l-4,16",
    "mail": "M4,6h16v12H4zM4,7l8,6l8,-6",
    "briefcase": "M3,7h18v12H3zM8,7V4h8v3",
    "bulb": "M9,18h6M10,21h4M12,3a6,6 0 0,0 -3,11.2V16h6v-1.8A6,6 0 0,0 12,3z",
    "music": "M9,18a3,3 0 1,0 0,-6a3,3 0 1,0 0,6zM19,16a3,3 0 1,0 0,-6a3,3 0 1,0 0,6zM12,15V5l7,-2v10",
    "palette": "M12,3a9,9 0 1,0 0,18c1.5,0 2,-1 2,-2c0,-1 -1,-1.5 -1,-2.5c0,-1 1,-1.5 2,-1.5h2a4,4 0 0,0 4,-4c0,-4.4 -4,-8 -9,-8z",
    "camera": "M4,8h16v11H4zM9,8l1.5,-3h3L15,8M12,11a3,3 0 1,0 0,6a3,3 0 1,0 0,-6z",
    "coffee": "M4,8h12v7a5,5 0 0,1 -5,5H9a5,5 0 0,1 -5,-5V8zM16,9h2a2,2 0 0,1 0,4h-2",
    "smile": "M12,3a9,9 0 1,0 0,18a9,9 0 1,0 0,-18zM9,10h.01M15,10h.01M8,14c1,2 3,3 4,3s3,-1 4,-3",
    "phone_off": "M7,3h10v18H7zM4,4l16,16",
    "car": "M5,16h14v-4l-2,-5H7l-2,5v4zM7,16v2M17,16v2",
    "plane": "M2,16l9,-4V4a1,1 0 0,1 2,0v8l9,4v2l-9,-2v4l2,1v1l-3,-1l-3,1v-1l2,-1v-4l-9,2z",
    "shield": "M12,3l7,3v6c0,4.5 -3,7.5 -7,9c-4,-1.5 -7,-4.5 -7,-9V6l7,-3z",
    "ban": "M12,3a9,9 0 1,0 0,18a9,9 0 1,0 0,-18zM5.6,5.6l12.8,12.8",
}

CAT_DEFAULT_PATH = {
    "timeOfDay": "sun",
    "spiritual": "mosque",
    "health": "heart",
    "fitness": "weights",
    "foodWater": "water",
    "sleepRest": "sleep",
    "study": "book",
    "work": "briefcase",
    "home": "clean",
    "family": "family",
    "finance": "money",
    "mind": "smile",
    "nature": "leaf",
    "hobbies": "palette",
    "travel": "plane",
    "quit": "ban",
}

# Format: (iconKey, symbolBaseName, legacyEmoji, category, labelAr, labelEn, tagsAr, tagsEn, pathKey)
# symbolBaseName maps to `Symbols.<symbolBaseName>_rounded`
ITEMS = [
    # ==================== 1. timeOfDay (18) ====================
    ("sunrise", "wb_twilight", "🌅", "timeOfDay", "شروق الفجر", "Sunrise", ["فجر", "صباح", "بداية"], ["dawn", "morning", "sunrise"], "sunrise"),
    ("sun", "wb_sunny", "☀️", "timeOfDay", "الشمس والنهار", "Sunny Day", ["شمس", "صباح", "نهار"], ["sun", "day", "bright"], "sun"),
    ("noon", "light_mode", "", "timeOfDay", "الظهيرة", "Noon", ["ظهر", "نهار", "ضوء"], ["noon", "midday", "light"], "sun"),
    ("day_cloud", "partly_cloudy_day", "🌤️", "timeOfDay", "نهار غائم", "Partly Cloudy", ["سحاب", "نهار", "طقس"], ["cloudy", "day", "weather"], "sun"),
    ("sunset_time", "sunny_snowing", "", "timeOfDay", "الغروب والعصر", "Sunset", ["غروب", "عصر", "مساء"], ["sunset", "afternoon", "dusk"], "sunrise"),
    ("evening_wind", "air", "", "timeOfDay", "نسيم المساء", "Evening Breeze", ["هواء", "نسيم", "تنفس"], ["air", "breeze", "wind", "breath"], "sun"),
    ("moon", "dark_mode", "🌙", "timeOfDay", "المساء والليل", "Night", ["ليل", "قمر", "مساء"], ["moon", "night", "dark"], "moon"),
    ("night_sky", "nights_stay", "🌌", "timeOfDay", "سماء الليل", "Night Sky", ["ليل", "نجوم", "سكون"], ["night", "stars", "evening"], "moon"),
    ("alarm", "alarm", "⏰", "timeOfDay", "منبه واستيقاظ", "Alarm", ["تنبيه", "صحو", "موعد"], ["alarm", "wake", "clock"], "alarm"),
    ("hourly", "schedule", "", "timeOfDay", "تذكير بالساعة", "Hourly Schedule", ["ساعة", "ميعاد", "وقت"], ["clock", "hourly", "schedule", "time"], "alarm"),
    ("wake_early", "alarm_on", "", "timeOfDay", "استيقاظ مبكر", "Early Wake", ["صحو", "فجر", "مبكر"], ["early", "wake", "morning"], "alarm"),
    ("hourglass", "hourglass_top", "", "timeOfDay", "ساعة رملية", "Hourglass", ["وقت", "انتظار", "عد"], ["hourglass", "time", "sand"], "timer"),
    ("stopwatch", "av_timer", "", "timeOfDay", "مؤقت سريع", "Stopwatch", ["مؤقت", "زمن", "قياس"], ["stopwatch", "timer", "speed"], "timer"),
    ("today_cal", "today", "", "timeOfDay", "جدول اليوم", "Today", ["يوم", "تاريخ", "تقويم"], ["today", "date", "daily"], "calendar"),
    ("week_cal", "date_range", "", "timeOfDay", "جدول الأسبوع", "Weekly Range", ["أسبوع", "أيام", "تقويم"], ["week", "range", "days"], "calendar"),
    ("month_cal", "calendar_month", "", "timeOfDay", "جدول الشهر", "Monthly Calendar", ["شهر", "تقويم", "خطة"], ["month", "calendar", "plan"], "calendar"),
    ("update_cycle", "update", "", "timeOfDay", "تحديث دوري", "Periodic Update", ["دوري", "تجديد", "تحديث"], ["periodic", "cycle", "update"], "alarm"),
    ("history_time", "history", "", "timeOfDay", "سجل الوقت", "Time History", ["سجل", "ماضي", "مراجعة"], ["history", "log", "past"], "alarm"),
    ("timer_10", "timer_10", "", "timeOfDay", "10 دقائق سريعة", "10-Min Sprint", ["عشر", "دقائق", "سريع"], ["10 min", "sprint", "quick"], "timer"),
    ("pace_clock", "pace", "", "timeOfDay", "إيقاع اليوم", "Daily Pace", ["إيقاع", "سرعة", "تنظيم"], ["pace", "rhythm", "tempo"], "alarm"),

    # ==================== 2. spiritual (18) ====================
    ("mosque", "mosque", "🕌", "spiritual", "الصلاة والمسجد", "Mosque & Prayer", ["صلاة", "مسجد", "جماعة", "فرض"], ["mosque", "prayer", "salah", "worship"], "mosque"),
    ("quran", "auto_stories", "📖", "spiritual", "تلاوة القرآن", "Quran Reading", ["قرآن", "مصحف", "تلاوة", "ورد"], ["quran", "recite", "reading", "scripture"], "book"),
    ("pray", "volunteer_activism", "🤲", "spiritual", "دعاء وصدقة", "Dua & Kindness", ["دعاء", "صدقة", "امتنان", "خير"], ["dua", "pray", "charity", "gratitude"], "heart"),
    ("beads", "grain", "📿", "spiritual", "تسبيح وذكر", "Tasbih & Dhikr", ["تسبيح", "ذكر", "أذكار", "سبحة"], ["dhikr", "tasbih", "beads", "remembrance"], "sparkle"),
    ("star", "star", "⭐", "spiritual", "نور وإيمان", "Faith Star", ["إيمان", "نور", "نجمة"], ["star", "faith", "light"], "star"),
    ("charity", "payments", "", "spiritual", "صدقة وإنفاق", "Charity & Zakat", ["زكاة", "تبرع", "صدقة", "إحسان"], ["charity", "zakat", "donate", "giving"], "money"),
    ("donate", "redeem", "", "spiritual", "هدية وصدقة", "Gift & Giving", ["تبرع", "هدية", "إحسان"], ["gift", "donate", "generosity"], "heart"),
    ("fasting", "no_meals", "", "spiritual", "صيام", "Fasting", ["صوم", "إثنين", "خميس", "رمضان"], ["fasting", "fast", "ramadan"], "ban"),
    ("qiyam", "bedtime_off", "", "spiritual", "قيام الليل", "Night Prayer", ["تهجد", "وتر", "قيام", "ليل"], ["qiyam", "tahajjud", "night prayer"], "moon"),
    ("istighfar", "autorenew", "", "spiritual", "استغفار وتوبة", "Istighfar", ["استغفار", "توبة", "ذكر"], ["istighfar", "forgiveness", "renew"], "sparkle"),
    ("salawat", "heart_check", "", "spiritual", "الصلاة على النبي", "Salawat", ["صلاة", "نبي", "ذكر"], ["salawat", "blessings", "love"], "heart"),
    ("dua_parents", "family_restroom", "", "spiritual", "بر الوالدين", "Honoring Parents", ["والدين", "بر", "دعاء", "أهل"], ["parents", "family", "respect"], "family"),
    ("compass_qibla", "explore", "🕋", "spiritual", "القبلة والتوجه", "Qibla & Direction", ["قبلة", "كعبة", "بوصلة", "اتجاه"], ["qibla", "kaaba", "compass", "direction"], "star"),
    ("candle_peace", "candle", "", "spiritual", "سكينة وخشوع", "Serenity", ["خشوع", "سكينة", "نور"], ["candle", "peace", "serenity"], "sparkle"),
    ("diversity_ummah", "diversity_1", "", "spiritual", "إخاء ومودة", "Brotherhood", ["إخاء", "محبة", "تعاون"], ["brotherhood", "community", "love"], "family"),
    ("temple_worship", "synagogue", "", "spiritual", "دار عبادة", "Worship Place", ["عبادة", "صلاة", "روحانية"], ["worship", "spiritual", "sanctuary"], "mosque"),
    ("hands_help", "handshake", "", "spiritual", "إصلاح وتعاون", "Helping Others", ["تعاون", "صلح", "مساعدة"], ["help", "handshake", "peace"], "family"),
    ("sparkles_blessing", "auto_awesome", "✨", "spiritual", "بركة وتألق", "Blessings", ["بركة", "نور", "إشراق"], ["blessing", "sparkle", "shine"], "sparkle"),
    ("menu_scroll", "import_contacts", "", "spiritual", "ورد الأذكار", "Daily Adhkar", ["أذكار", "ورد", "قراءة"], ["adhkar", "daily", "reading"], "book"),
    ("heart_handshake", "partner_exchange", "", "spiritual", "تآلف وتراحم", "Compassion", ["رحمة", "تآلف", "خير"], ["compassion", "mercy", "kindness"], "heart"),

    # ==================== 3. health (20) ====================
    ("heart", "favorite", "❤️", "health", "صحة القلب", "Heart Health", ["قلب", "نبض", "عافية"], ["heart", "pulse", "health"], "heart"),
    ("pill", "medication", "💊", "health", "دواء وعلاج", "Medication", ["دواء", "علاج", "حبوب"], ["medicine", "pill", "medication"], "pill"),
    ("vitamins", "vaccines", "", "health", "فيتامينات ومكملات", "Vitamins", ["فيتامين", "مكملات", "مناعة"], ["vitamins", "supplements", "immunity"], "pill"),
    ("medical", "stethoscope", "🩺", "health", "فحص طبي", "Medical Checkup", ["طبيب", "فحص", "دكتور"], ["doctor", "checkup", "medical"], "medical"),
    ("blood_pressure", "monitor_heart", "", "health", "قياس الضغط والنبض", "Heart Monitor", ["ضغط", "نبض", "قلب"], ["blood pressure", "bpm", "heart rate"], "heart"),
    ("weight_scale", "monitor_weight", "", "health", "قياس الوزن", "Body Weight", ["وزن", "ميزان", "جسم"], ["weight", "scale", "body"], "medical"),
    ("teeth", "clean_hands", "", "health", "نظافة شخصية", "Personal Hygiene", ["نظافة", "غسل", "يدين", "أسنان"], ["hygiene", "wash", "clean", "teeth"], "water"),
    ("dental_care", "dentistry", "", "health", "العناية بالأسنان", "Dental Care", ["أسنان", "فرشاة", "سواك", "خيط"], ["dental", "teeth", "brush", "floss"], "medical"),
    ("bath", "bathtub", "🛁", "health", "استحمام دافئ", "Warm Bath", ["حمام", "استرخاء", "نظافة"], ["bath", "tub", "relax"], "water"),
    ("shower", "shower", "", "health", "استحمام منعش", "Shower", ["دش", "استحمام", "انتعاش"], ["shower", "fresh", "clean"], "water"),
    ("skin_routine", "face_retouching_natural", "", "health", "العناية بالبشرة", "Skincare", ["بشرة", "وجه", "عناية", "ترطيب"], ["skin", "skincare", "face", "glow"], "heart"),
    ("sunscreen", "wb_iridescent", "", "health", "واقي شمس", "Sunscreen", ["شمس", "واقي", "بشرة"], ["sunscreen", "spf", "uv", "protection"], "sun"),
    ("eye_rest", "visibility", "", "health", "إراحة العينين", "Eye Rest", ["عين", "نظر", "راحة", "شاشة"], ["eye", "vision", "rest", "screen break"], "medical"),
    ("posture", "straighten", "", "health", "استقامة الظهر", "Posture", ["ظهر", "جلسة", "قوام", "عمود فقري"], ["posture", "back", "spine", "straight"], "medical"),
    ("thermometer", "thermostat", "", "health", "درجة الحرارة", "Temperature", ["حرارة", "قياس", "صحة"], ["temperature", "thermometer", "fever"], "medical"),
    ("hearing_care", "hearing", "", "health", "صحة السمع", "Hearing Care", ["سمع", "أذن", "هدوء"], ["hearing", "ear", "sound"], "medical"),
    ("blood_type", "bloodtype", "", "health", "فحص الدم", "Blood Health", ["دم", "تبرع", "تحليل"], ["blood", "lab", "health"], "water"),
    ("health_safety", "health_and_safety", "", "health", "وقاية وسلامة", "Health & Safety", ["وقاية", "سلامة", "حماية"], ["safety", "protection", "health"], "shield"),
    ("foot_care", "podiatry", "", "health", "العناية بالقدمين", "Foot Care", ["قدم", "مشي", "عناية"], ["foot", "care", "podiatry"], "walk"),
    ("medical_bag", "medical_services", "", "health", "إسعافات وعناية", "First Aid", ["إسعاف", "صحة", "حقيبة"], ["first aid", "clinic", "care"], "medical"),

    # ==================== 4. fitness (22) ====================
    ("weights", "fitness_center", "🏋️", "fitness", "رفع الأثقال", "Weightlifting", ["جيم", "حديد", "أثقال", "دمبل", "رياضة"], ["gym", "weights", "workout", "sport", "fitness"], "weights"),
    ("run", "directions_run", "🏃", "fitness", "جري وركض", "Running", ["جري", "ركض", "عدو", "رياضة"], ["run", "running", "jog", "cardio", "sport"], "run"),
    ("walk", "directions_walk", "🚶", "fitness", "مشي يومي", "Walking", ["مشي", "تنزه", "حركة"], ["walk", "walking", "stroll"], "walk"),
    ("bike", "directions_bike", "🚴", "fitness", "ركوب الدراجة", "Cycling", ["دراجة", "عجلة", "سيكل", "رياضة"], ["bike", "cycling", "bicycle", "sport"], "bike"),
    ("cycling_indoor", "pedal_bike", "", "fitness", "دراجة ثابتة", "Indoor Cycling", ["سبيننج", "دراجة", "كارديو"], ["indoor bike", "spinning", "pedal"], "bike"),
    ("swim", "pool", "🏊", "fitness", "سباحة", "Swimming", ["سباحة", "مسبح", "ماء", "رياضة"], ["swim", "swimming", "pool", "sport"], "swim"),
    ("yoga", "self_improvement", "🧘", "fitness", "يوغا وتمدد", "Yoga", ["يوغا", "تمدد", "مرونة", "توازن"], ["yoga", "stretch", "balance", "flexibility"], "yoga"),
    ("soccer", "sports_soccer", "⚽", "fitness", "كرة القدم", "Football / Soccer", ["كرة", "قدم", "ملعب", "رياضة"], ["soccer", "football", "ball", "sport"], "soccer"),
    ("basketball", "sports_basketball", "", "fitness", "كرة السلة", "Basketball", ["سلة", "كرة", "رياضة"], ["basketball", "hoop", "sport"], "soccer"),
    ("tennis", "sports_tennis", "", "fitness", "تنس وبادل", "Tennis & Padel", ["تنس", "مضرب", "بادل", "رياضة"], ["tennis", "padel", "racket", "sport"], "soccer"),
    ("volleyball", "sports_volleyball", "", "fitness", "كرة الطائرة", "Volleyball", ["طائرة", "كرة", "فريق"], ["volleyball", "ball", "sport"], "soccer"),
    ("martial", "sports_martial_arts", "🥋", "fitness", "فنون قتالية", "Martial Arts", ["كاراتيه", "تايكوندو", "دفاع"], ["martial arts", "karate", "judo"], "run"),
    ("boxing", "sports_mma", "", "fitness", "ملاكمة", "Boxing & MMA", ["ملاكمة", "بوكس", "قتال"], ["boxing", "mma", "fight"], "weights"),
    ("jump_rope", "sports_gymnastics", "", "fitness", "جمباز ونط حبل", "Gymnastics", ["جمباز", "حبل", "قفز", "كارديو"], ["gymnastics", "jump rope", "cardio"], "run"),
    ("pushups", "accessibility_new", "", "fitness", "تمارين الضغط", "Pushups & Core", ["ضغط", "لياقة", "تمارين"], ["pushups", "calisthenics", "exercise"], "weights"),
    ("situps", "airline_seat_recline_normal", "", "fitness", "تمارين البطن", "Abs & Situps", ["بطن", "معدة", "تمارين"], ["abs", "situps", "core"], "yoga"),
    ("stretch", "accessibility", "", "fitness", "إطالة ومرونة", "Stretching", ["إطالة", "تمدد", "تسخين"], ["stretch", "flexibility", "warmup"], "yoga"),
    ("running_shoes", "sprint", "", "fitness", "جري سريع", "Sprint", ["سباق", "سرعة", "جري"], ["sprint", "fast", "track"], "run"),
    ("steps", "footprint", "", "fitness", "هدف الخطوات", "Daily Steps", ["خطوات", "مشي", "هدف"], ["steps", "pedometer", "walk"], "walk"),
    ("stairs", "stairs", "", "fitness", "صعود الدرج", "Stairs Workout", ["درج", "سلالم", "صعود"], ["stairs", "climb", "steps"], "walk"),
    ("rowing", "rowing", "", "fitness", "تجديف", "Rowing", ["تجديف", "قارب", "لياقة"], ["rowing", "boat", "cardio"], "swim"),
    ("skating", "skateboarding", "", "fitness", "تزلج ولوح", "Skateboarding", ["تزلج", "سكيت", "رياضة"], ["skate", "skateboarding", "board"], "bike"),

    # ==================== 5. foodWater (18) ====================
    ("water", "water_drop", "💧", "foodWater", "شرب الماء", "Drink Water", ["ماء", "مويه", "شرب", "ترطيب"], ["water", "hydrate", "drink"], "water"),
    ("water_bottle", "water_full", "", "foodWater", "زجاجة ماء", "Water Bottle", ["زجاجة", "ماء", "لتر"], ["bottle", "water", "hydration"], "water"),
    ("salad", "nutrition", "🥗", "foodWater", "أكل صحي", "Healthy Eating", ["سلطة", "غذاء", "دايت", "صحي"], ["salad", "healthy", "nutrition", "diet"], "salad"),
    ("fruit", "eco", "🍎", "foodWater", "فاكهة وخضار", "Fresh Produce", ["فاكهة", "خضار", "طبيعي"], ["fruit", "fresh", "organic", "produce"], "salad"),
    ("cooking", "cooking", "🍳", "foodWater", "طبخ منزلي", "Home Cooking", ["طبخ", "مطبخ", "طعام", "وجبة"], ["cooking", "kitchen", "meal", "chef"], "salad"),
    ("breakfast", "egg_alt", "", "foodWater", "فطور صحي", "Healthy Breakfast", ["فطور", "إفطار", "بيض", "صباح"], ["breakfast", "eggs", "morning meal"], "salad"),
    ("dining", "restaurant", "", "foodWater", "وجبة متوازنة", "Balanced Meal", ["وجبة", "غداء", "عشاء", "أكل"], ["meal", "dining", "lunch", "dinner"], "salad"),
    ("soup_bowl", "ramen_dining", "", "foodWater", "شوربة ودافئ", "Warm Bowl", ["شوربة", "حساء", "طعام"], ["soup", "bowl", "warm meal"], "salad"),
    ("morning_coffee", "local_cafe", "☕", "foodWater", "قهوة معتدلة", "Coffee", ["قهوة", "كافيين", "فنجان"], ["coffee", "cafe", "espresso"], "coffee"),
    ("tea_cup", "emoji_food_beverage", "", "foodWater", "شاي وأعشاب", "Herbal Tea", ["شاي", "أعشاب", "مشروب"], ["tea", "herbal", "drink"], "coffee"),
    ("smoothie", "blender", "", "foodWater", "عصير وسموذي", "Smoothie", ["عصير", "سموذي", "خلاط"], ["smoothie", "juice", "blender"], "water"),
    ("grocery_bag", "grocery", "", "foodWater", "مقاضي صحية", "Healthy Groceries", ["بقالة", "خضار", "تسوق"], ["groceries", "market", "food"], "cart"),
    ("bakery", "bakery_dining", "", "foodWater", "مخبوزات صحية", "Whole Grains", ["خبز", "شوفان", "حبوب"], ["bread", "grains", "bakery"], "salad"),
    ("kitchen_scale", "kitchen", "", "foodWater", "تحضير وجبات", "Meal Prep", ["ثلاجة", "تحضير", "وجبات"], ["meal prep", "fridge", "kitchen"], "salad"),
    ("ice_water", "local_drink", "", "foodWater", "كوب ماء", "Glass of Water", ["كوب", "ماء", "مشروب"], ["glass", "cup", "water", "drink"], "water"),
    ("protein_meal", "set_meal", "", "foodWater", "بروتين وسمك", "Protein Meal", ["بروتين", "سمك", "تغذية"], ["protein", "fish", "meal"], "salad"),
    ("lunch_box", "bento", "", "foodWater", "صندوق الغداء", "Lunch Box", ["غداء", "علبة", "عمل"], ["lunchbox", "bento", "meal prep"], "salad"),
    ("rice_bowl", "rice_bowl", "", "foodWater", "وعاء غذائي", "Grain Bowl", ["أرز", "وعاء", "وجبة"], ["bowl", "rice", "food"], "salad"),
    ("water_glass", "water_medium", "", "foodWater", "نصف لتر ماء", "Hydration Check", ["ماء", "شرب", "ترطيب"], ["hydration", "water", "check"], "water"),
    ("soup_kitchen", "soup_kitchen", "", "foodWater", "طعام دافئ", "Warm Soup", ["طعام", "شوربة", "مطبخ"], ["soup", "kitchen", "warm"], "salad"),

    # ==================== 6. sleepRest (16) ====================
    ("sleep", "bedtime", "😴", "sleepRest", "نوم مبكر", "Early Sleep", ["نوم", "راحة", "ليل", "مبكر"], ["sleep", "bedtime", "rest", "night"], "sleep"),
    ("bed", "bed", "🛏️", "sleepRest", "ترتيب السرير", "Make Bed", ["سرير", "فراش", "غرفة"], ["bed", "make bed", "bedroom"], "bed"),
    ("nap", "snooze", "", "sleepRest", "قيلولة قصيرة", "Power Nap", ["قيلولة", "غفوة", "راحة"], ["nap", "snooze", "rest"], "sleep"),
    ("relax_chair", "chair", "", "sleepRest", "استراحة وهدوء", "Lounge & Rest", ["استراحة", "جلوس", "هدوء"], ["chair", "rest", "lounge"], "bed"),
    ("weekend_rest", "weekend", "", "sleepRest", "إجازة وراحة", "Weekend Rest", ["إجازة", "راحة", "أريكة"], ["weekend", "couch", "relax"], "bed"),
    ("hot_tub", "hot_tub", "", "sleepRest", "استرخاء عميق", "Deep Relax", ["استرخاء", "دفء", "راحة"], ["spa", "relax", "warm"], "water"),
    ("night_light", "nightlight", "", "sleepRest", "إضاءة ليلية هادئة", "Dim Nightlight", ["إضاءة", "ليل", "هادئ"], ["nightlight", "dim", "sleep"], "moon"),
    ("do_not_disturb", "do_not_disturb_on", "", "sleepRest", "عدم الإزعاج", "Do Not Disturb", ["هدوء", "صامت", "إزعاج"], ["dnd", "quiet", "silent"], "moon"),
    ("silence", "volume_off", "", "sleepRest", "صمت وسكون", "Quiet Time", ["صمت", "هدوء", "سكون"], ["silence", "mute", "quiet"], "moon"),
    ("battery_recharge", "battery_charging_full", "", "sleepRest", "شحن الطاقة", "Recharge Energy", ["طاقة", "شحن", "نشاط"], ["recharge", "energy", "battery"], "sparkle"),
    ("hammock_beach", "beach_access", "", "sleepRest", "استجمام", "Unwind", ["استجمام", "راحة", "هدوء"], ["unwind", "vacation", "rest"], "sun"),
    ("pillow_king", "king_bed", "", "sleepRest", "نوم 8 ساعات", "8 Hours Sleep", ["نوم", "ساعات", "كافي"], ["full sleep", "8 hours", "bed"], "bed"),
    ("single_bed", "single_bed", "", "sleepRest", "روتين قبل النوم", "Bedtime Routine", ["روتين", "نوم", "استعداد"], ["routine", "bedtime", "sleep"], "bed"),
    ("crib_rest", "hotel", "", "sleepRest", "نوم عميق", "Deep Sleep", ["عميق", "نوم", "راحة"], ["deep sleep", "rest", "night"], "sleep"),
    ("self_care", "spa", "", "sleepRest", "عناية وسبا", "Self-Care & Spa", ["عناية", "سبا", "راحة", "تنفس"], ["self care", "spa", "wellness", "breath"], "leaf"),
    ("eye_mask", "visibility_off", "", "sleepRest", "ظلام كامل للنوم", "Dark Room", ["ظلام", "نوم", "إغلاق"], ["darkness", "eye mask", "sleep"], "moon"),
    ("pillow_soft", "airline_seat_flat", "", "sleepRest", "استلقاء وراحة", "Lie Down & Rest", ["استلقاء", "راحة", "نوم"], ["rest", "lie down", "nap"], "bed"),
    ("dim_mode", "brightness_2", "", "sleepRest", "تخفيف الإضاءة", "Dim Lights", ["إضاءة", "خافت", "نوم"], ["dim", "brightness", "evening"], "moon"),

    # ==================== 7. study (18) ====================
    ("book", "menu_book", "📚", "study", "قراءة وكتب", "Reading & Books", ["قراءة", "كتاب", "مطالعة", "مذاكرة"], ["read", "reading", "book", "study"], "book"),
    ("school", "school", "🎓", "study", "تعلم ودراسة", "Study & Courses", ["تعلم", "دراسة", "جامعة", "تخرج"], ["study", "school", "learn", "course"], "school"),
    ("language", "translate", "", "study", "تعلم لغة", "Language Learning", ["لغة", "لغات", "إنجليزي", "ترجمة"], ["language", "translate", "english", "vocab"], "book"),
    ("flashcards", "style", "", "study", "بطاقات مراجعة", "Flashcards", ["بطاقات", "حفظ", "مراجعة"], ["flashcards", "memorize", "cards"], "book"),
    ("math_practice", "calculate", "", "study", "رياضيات وحساب", "Math Practice", ["رياضيات", "حساب", "مسائل"], ["math", "calculate", "numbers"], "school"),
    ("science", "science", "", "study", "علوم وتجارب", "Science", ["علوم", "كيمياء", "تجربة"], ["science", "lab", "chemistry"], "school"),
    ("library", "local_library", "", "study", "المكتبة والبحث", "Library", ["مكتبة", "بحث", "قراءة"], ["library", "research", "books"], "book"),
    ("bookmark", "bookmark", "", "study", "حفظ التقدم", "Bookmark", ["علامة", "حفظ", "صفحة"], ["bookmark", "save", "page"], "book"),
    ("quiz", "quiz", "", "study", "اختبار ومراجعة", "Quiz & Test", ["اختبار", "امتحان", "أسئلة"], ["quiz", "exam", "test"], "school"),
    ("history_edu", "history_edu", "", "study", "أدب وتاريخ", "Literature & History", ["تاريخ", "أدب", "كتابة"], ["history", "literature", "essay"], "edit"),
    ("audiobook", "headphones", "", "study", "كتب صوتية وبودكاست", "Audiobooks", ["صوتي", "سماعات", "بودكاست", "استماع"], ["audiobook", "headphones", "podcast", "listen"], "music"),
    ("dictionary", "dictionary", "", "study", "مفردات ومعجم", "Vocabulary", ["مفردات", "معجم", "كلمات"], ["vocabulary", "dictionary", "words"], "book"),
    ("biotech", "biotech", "", "study", "أحياء وبحث", "Biology", ["أحياء", "مختبر", "علم"], ["biology", "microscope", "study"], "school"),
    ("architecture", "architecture", "", "study", "هندسة وتصميم", "Engineering", ["هندسة", "رسم", "تصميم"], ["engineering", "geometry", "design"], "edit"),
    ("cast_edu", "cast_for_education", "", "study", "دورة أونلاين", "Online Course", ["دورة", "كورس", "فيديو", "تعلم"], ["course", "online", "lecture", "video"], "laptop"),
    ("draw_notes", "draw", "", "study", "خرائط ذهنية", "Mind Mapping", ["خريطة", "رسم", "تلخيص"], ["mindmap", "sketch", "notes"], "edit"),
    ("spellcheck", "spellcheck", "", "study", "تدقيق وإملاء", "Grammar & Proofread", ["إملاء", "نحو", "تدقيق"], ["grammar", "spelling", "writing"], "check"),
    ("public_speaking", "record_voice_over", "", "study", "خطابة وإلقاء", "Public Speaking", ["إلقاء", "خطابة", "نطق"], ["speaking", "pronunciation", "voice"], "music"),
    ("notebook_study", "menu_book_2", "", "study", "دفتر المذاكرة", "Study Notebook", ["دفتر", "مذاكرة", "ملخص"], ["notebook", "study", "review"], "book"),
    ("abacus_learn", "functions", "", "study", "مسائل وتفكير", "Problem Solving", ["مسائل", "تفكير", "منطق"], ["logic", "problems", "math"], "school"),

    # ==================== 8. work (22) ====================
    ("check", "check_circle", "✅", "work", "إنجاز ومهام", "Complete Task", ["صح", "إنجاز", "مهمة", "مكتمل"], ["check", "done", "task", "complete"], "check"),
    ("edit", "edit_note", "📝", "work", "كتابة وملاحظات", "Write Notes", ["كتابة", "تدوين", "مذكرة", "قلم"], ["write", "notes", "journal", "edit"], "edit"),
    ("laptop", "laptop_mac", "💻", "work", "عمل وحاسوب", "Computer Work", ["حاسوب", "لابتوب", "عمل", "شغل"], ["laptop", "computer", "work"], "laptop"),
    ("timer", "timer", "⏱️", "work", "تركيز وبومودورو", "Focus Timer", ["تركيز", "مؤقت", "بومودورو"], ["focus", "pomodoro", "timer"], "timer"),
    ("calendar", "calendar_today", "📅", "work", "تخطيط وجدول", "Daily Planning", ["تخطيط", "تقويم", "جدول"], ["plan", "calendar", "schedule"], "calendar"),
    ("target", "target", "🎯", "work", "هدف وتركيز", "Goal & Target", ["هدف", "أهداف", "تصويب", "تركيز"], ["goal", "target", "focus"], "target"),
    ("checklist", "checklist", "", "work", "قائمة مهام", "Checklist", ["قائمة", "مهام", "تنظيم"], ["checklist", "todo", "tasks"], "check"),
    ("code", "code", "", "work", "برمجة وتطوير", "Coding", ["برمجة", "كود", "تطوير", "تقنية"], ["code", "programming", "dev", "software"], "code"),
    ("inbox", "inbox", "", "work", "صندوق الوارد", "Inbox Zero", ["وارد", "بريد", "فرز"], ["inbox", "zero", "messages"], "mail"),
    ("email", "mail", "", "work", "مراسلات وبريد", "Email", ["بريد", "إيميل", "رسالة"], ["email", "mail", "message"], "mail"),
    ("deep_work", "work_outline", "", "work", "عمل عميق", "Deep Work", ["عمل", "مكتب", "إنتاجية"], ["work", "office", "deep work", "career"], "briefcase"),
    ("ideas", "lightbulb", "", "work", "أفكار وإبداع", "Ideas", ["فكرة", "أفكار", "ابتكار"], ["idea", "lightbulb", "brainstorm"], "bulb"),
    ("summary", "description", "", "work", "ملخص ومستند", "Document", ["مستند", "تقرير", "ملخص", "مقال"], ["document", "report", "summary"], "edit"),
    ("podcast", "mic", "", "work", "تحدث وتسجيل", "Microphone", ["صوت", "مايك", "تسجيل", "بودكاست"], ["mic", "record", "podcast"], "music"),
    ("launch", "rocket_launch", "", "work", "مشروع وانطلاقة", "Project Launch", ["مشروع", "انطلاق", "إنجاز"], ["launch", "rocket", "startup", "project"], "target"),
    ("review", "fact_check", "", "work", "مراجعة يومية", "Daily Review", ["مراجعة", "تدقيق", "تقييم"], ["review", "audit", "check"], "check"),
    ("notes", "sticky_note_2", "", "work", "تدوين سريع", "Quick Notes", ["ملاحظة", "دفتر", "كتابة"], ["sticky note", "memo", "notes"], "edit"),
    ("meeting", "groups", "", "work", "اجتماع فريق", "Team Meeting", ["اجتماع", "فريق", "عمل"], ["meeting", "team", "sync"], "family"),
    ("presentation", "present_to_all", "", "work", "عرض تقديمي", "Presentation", ["عرض", "تقديم", "شرائح"], ["presentation", "slides", "pitch"], "laptop"),
    ("spreadsheet", "table_chart", "", "work", "جداول وبيانات", "Spreadsheets", ["جدول", "بيانات", "إكسل"], ["spreadsheet", "data", "table"], "laptop"),
    ("folder_organize", "folder_open", "", "work", "ترتيب الملفات", "Organize Files", ["ملفات", "مجلد", "تنظيم"], ["folder", "files", "organize"], "briefcase"),
    ("deadline", "event_available", "", "work", "الالتزام بالمواعيد", "Deadlines", ["موعد", "تسليم", "التزام"], ["deadline", "event", "commitment"], "calendar"),

    # ==================== 9. home (18) ====================
    ("clean", "cleaning_services", "🧹", "home", "تنظيف وترتيب", "Cleaning", ["تنظيف", "ترتيب", "بيت", "مكنسة"], ["clean", "cleaning", "tidy", "chores"], "clean"),
    ("laundry", "local_laundry_service", "", "home", "غسيل الملابس", "Laundry", ["غسيل", "ملابس", "غسالة"], ["laundry", "wash", "clothes"], "clean"),
    ("ironing", "iron", "", "home", "كيّ الملابس", "Ironing", ["كي", "مكواة", "ملابس"], ["iron", "ironing", "clothes"], "clean"),
    ("dishes", "countertops", "", "home", "ترتيب المطبخ", "Kitchen & Dishes", ["مطبخ", "صحون", "جلي", "تنظيف"], ["dishes", "kitchen", "counter"], "clean"),
    ("trash_out", "delete_outline", "", "home", "إخراج النفايات", "Take Out Trash", ["قمامة", "نفايات", "تنظيف"], ["trash", "garbage", "declutter"], "clean"),
    ("recycle", "recycling", "", "home", "إعادة التدوير", "Recycling", ["تدوير", "بيئة", "فرز"], ["recycle", "eco", "sort"], "leaf"),
    ("home_repair", "build", "", "home", "صيانة منزلية", "Home Repair", ["صيانة", "تصليح", "أدوات"], ["repair", "fix", "tools", "diy"], "clean"),
    ("home_house", "home", "", "home", "شؤون المنزل", "Home Routine", ["منزل", "بيت", "شؤون"], ["home", "house", "routine"], "clean"),
    ("water_plants", "yard", "", "home", "سقي النباتات", "Water Plants", ["نبات", "زرع", "حديقة", "سقي"], ["plants", "garden", "yard"], "leaf"),
    ("pet_care", "pets", "", "home", "العناية بالحيوانات", "Pet Care", ["حيوان", "قطة", "عناية"], ["pets", "dog", "cat", "animal"], "heart"),
    ("cart", "shopping_cart", "🛒", "home", "تسوق المنزل", "Home Shopping", ["تسوق", "شراء", "مقاضي"], ["shopping", "cart", "buy"], "cart"),
    ("keys_check", "key", "", "home", "تفقد المفاتيح والأبواب", "Lock & Keys", ["مفتاح", "باب", "أمان"], ["keys", "lock", "security"], "shield"),
    ("closet", "checkroom", "", "home", "ترتيب الخزانة", "Organize Closet", ["خزانة", "دولاب", "ملابس"], ["closet", "wardrobe", "clothes"], "clean"),
    ("mail_box", "markunread_mailbox", "", "home", "تفقد البريد", "Check Mail", ["صندوق", "بريد", "فواتير"], ["mailbox", "letters", "bills"], "mail"),
    ("light_off", "light", "", "home", "توفير الكهرباء", "Save Electricity", ["كهرباء", "إضاءة", "توفير"], ["electricity", "lights", "energy"], "bulb"),
    ("desk_tidy", "desk", "", "home", "ترتيب المكتب", "Tidy Desk", ["مكتب", "ترتيب", "تنظيم"], ["desk", "tidy", "workspace"], "clean"),
    ("air_filter", "air_purifier_gen", "", "home", "تهوية الغرفة", "Air Out Room", ["تهوية", "هواء", "غرفة"], ["ventilation", "fresh air", "room"], "sun"),
    ("declutter", "inventory_2", "", "home", "تقليل الفوضى", "Declutter", ["فوضى", "تخزين", "ترتيب"], ["declutter", "box", "storage"], "clean"),

    # ==================== 10. family (16) ====================
    ("call_family", "call", "", "family", "اتصال بالأهل", "Call Family", ["اتصال", "هاتف", "أهل", "صلة رحم"], ["call", "phone", "family", "parents"], "family"),
    ("chat_friends", "chat", "", "family", "تواصل مع الأصدقاء", "Message Friends", ["رسالة", "دردشة", "أصدقاء", "تواصل"], ["chat", "message", "friends", "social"], "family"),
    ("couple_love", "diversity_3", "", "family", "وقت العائلة", "Family Time", ["عائلة", "أسرة", "أبناء", "اجتماع"], ["family", "together", "social"], "family"),
    ("child_care", "child_care", "", "family", "وقت مع الأطفال", "Kids Time", ["أطفال", "أبناء", "تربية", "لعب"], ["kids", "children", "parenting"], "family"),
    ("gift_social", "featured_seasonal_and_gifts", "", "family", "تهادي وتقدير", "Give Appreciation", ["هدية", "شكر", "تقدير"], ["gift", "appreciation", "kindness"], "heart"),
    ("dinner_together", "brunch_dining", "", "family", "وجبة عائلية", "Family Meal", ["عشاء", "غداء", "عائلة"], ["family dinner", "brunch", "together"], "salad"),
    ("celebrate", "celebration", "", "family", "مناسبات وتهنئة", "Celebrations", ["تهنئة", "مناسبة", "فرح"], ["celebrate", "birthday", "party"], "sparkle"),
    ("support_friend", "support_agent", "", "family", "الاستماع للآخرين", "Active Listening", ["استماع", "دعم", "مساعدة"], ["listen", "support", "help"], "family"),
    ("forum_social", "forum", "", "family", "حوار بنّاء", "Meaningful Talk", ["حوار", "نقاش", "تواصل"], ["conversation", "talk", "discussion"], "family"),
    ("elderly_care", "elderly", "", "family", "زيارة الكبار", "Visit Elders", ["جد", "جدة", "زيارة", "بر"], ["elders", "grandparents", "visit"], "family"),
    ("volunteer", "diversity_2", "", "family", "عمل تطوعي", "Volunteering", ["تطوع", "مجتمع", "خير"], ["volunteer", "community", "service"], "heart"),
    ("person_add", "person_add", "", "family", "تكوين صداقات", "Networking", ["صداقة", "تعارف", "علاقات"], ["friends", "network", "meet"], "family"),
    ("wave_hello", "waving_hand", "", "family", "إلقاء السلام", "Say Hello", ["سلام", "تحية", "ترحيب"], ["hello", "greet", "wave"], "family"),
    ("mail_card", "outgoing_mail", "", "family", "إرسال رسالة شكر", "Thank You Note", ["شكر", "رسالة", "امتنان"], ["thank you", "note", "gratitude"], "mail"),
    ("share_care", "share", "", "family", "مشاركة الخير", "Share", ["مشاركة", "نشر", "تواصل"], ["share", "connect", "social"], "family"),
    ("baby_stroller", "stroller", "", "family", "نزهة مع الصغار", "Family Stroll", ["نزهة", "طفل", "عربة"], ["stroller", "baby", "walk"], "family"),
    ("video_call_family", "video_call", "", "family", "مكالمة فيديو مع الأهل", "Family Video Call", ["فيديو", "مكالمة", "أهل"], ["video call", "family", "connect"], "family"),
    ("coffee_date", "nightlife", "", "family", "لقاء الأصدقاء", "Hang Out", ["لقاء", "أصدقاء", "تجمع"], ["hangout", "friends", "meetup"], "family"),

    # ==================== 11. finance (16) ====================
    ("money", "attach_money", "💰", "finance", "ادخار وميزانية", "Save Money", ["مال", "ادخار", "ميزانية", "توفير"], ["money", "save", "budget", "finance"], "money"),
    ("savings", "savings", "", "finance", "حصّالة التوفير", "Piggy Bank", ["توفير", "ادخار", "حصالة"], ["savings", "piggy bank", "save"], "money"),
    ("wallet", "account_balance_wallet", "", "finance", "متابعة المصاريف", "Expense Tracking", ["محفظة", "مصاريف", "إنفاق"], ["wallet", "expenses", "spending"], "money"),
    ("bank", "account_balance", "", "finance", "حساب بنكي", "Banking", ["بنك", "حساب", "مالية"], ["bank", "account", "finance"], "money"),
    ("receipt", "receipt_long", "", "finance", "تسجيل الفواتير", "Log Receipts", ["فاتورة", "إيصال", "حساب"], ["receipt", "bills", "log"], "money"),
    ("trending", "trending_up", "📈", "finance", "نمو واستثمار", "Growth & Investing", ["استثمار", "نمو", "أرباح", "تقدم"], ["invest", "growth", "stocks", "trending"], "money"),
    ("no_spend", "money_off", "", "finance", "يوم بلا إنفاق", "No-Spend Day", ["توفير", "عدم شراء", "اقتصاد"], ["no spend", "frugal", "save"], "ban"),
    ("credit_card", "credit_card", "", "finance", "مراجعة البطاقة", "Card Review", ["بطاقة", "سداد", "مراجعة"], ["credit card", "payment", "review"], "money"),
    ("pie_budget", "pie_chart", "", "finance", "تقسيم الميزانية", "Budget Split", ["ميزانية", "تخطيط", "نسب"], ["budget", "chart", "plan"], "money"),
    ("paid_coin", "paid", "", "finance", "دخل إضافي", "Extra Income", ["دخل", "ربح", "عملة"], ["income", "earn", "coin"], "money"),
    ("sell_items", "sell", "", "finance", "بيع غير المستخدم", "Sell Unused Items", ["بيع", "توفير", "تخفيف"], ["sell", "declutter", "earn"], "money"),
    ("price_check", "price_check", "", "finance", "سداد الالتزامات", "Pay Bills", ["سداد", "دفع", "فاتورة"], ["pay", "bills", "paid"], "check"),
    ("shield_fund", "verified_user", "", "finance", "صندوق الطوارئ", "Emergency Fund", ["طوارئ", "أمان", "حماية"], ["emergency fund", "security", "safe"], "shield"),
    ("shop_smart", "shopping_bag", "", "finance", "تسوق واعٍ", "Mindful Shopping", ["تسوق", "شراء", "وعي"], ["shopping", "bag", "mindful"], "cart"),
    ("currency", "currency_exchange", "", "finance", "تحويل وادخار", "Transfer Savings", ["تحويل", "ادخار", "عملة"], ["transfer", "exchange", "save"], "money"),
    ("bar_finance", "bar_chart", "", "finance", "مراجعة مالية شهرية", "Monthly Finance", ["تقرير", "مالي", "شهري"], ["finance report", "monthly", "stats"], "money"),
    ("percent_save", "percent", "", "finance", "نسبة الادخار", "Savings Rate", ["نسبة", "ادخار", "توفير"], ["percent", "savings", "rate"], "money"),
    ("payments_bill", "request_quote", "", "finance", "خطة مالية", "Financial Plan", ["خطة", "مالية", "ميزانية"], ["financial plan", "quote", "budget"], "money"),

    # ==================== 12. mind (20) ====================
    ("mood_happy", "sentiment_satisfied", "😊", "mind", "تتبع المزاج", "Mood Check-in", ["مزاج", "سعادة", "مشاعر", "ابتسامة"], ["mood", "happy", "smile", "feelings"], "smile"),
    ("journal", "book_2", "", "mind", "يوميات وامتنان", "Daily Journal", ["يوميات", "امتنان", "كتابة", "خواطر"], ["journal", "diary", "gratitude", "reflect"], "book"),
    ("psychology", "psychology", "", "mind", "صحة نفسية وتفكير", "Mental Health", ["نفسية", "عقل", "تفكير", "وعي"], ["mental", "mind", "psychology", "therapy"], "bulb"),
    ("calm_mind", "mood", "", "mind", "هدوء ورضا", "Calm & Content", ["هدوء", "رضا", "طمأنينة"], ["calm", "peace", "content"], "smile"),
    ("fire", "local_fire_department", "🔥", "mind", "حماس واستمرارية", "Streak & Drive", ["سلسلة", "حماس", "شغف", "نار"], ["fire", "streak", "motivation", "drive"], "fire"),
    ("repeat", "repeat", "🔁", "mind", "تكرار وانتظام", "Consistency", ["تكرار", "انتظام", "عادة"], ["repeat", "routine", "consistency"], "check"),
    ("flag", "flag", "🚩", "mind", "إنجاز مرحلي", "Milestone", ["علم", "مرحلة", "هدف"], ["flag", "milestone", "goal"], "flag"),
    ("trophy", "emoji_events", "🏆", "mind", "إنجاز وفوز", "Achievement", ["كأس", "فوز", "بطولة", "إنجاز"], ["trophy", "win", "achievement"], "trophy"),
    ("medal", "military_tech", "🏅", "mind", "وسام تميز", "Medal", ["وسام", "ميدالية", "تميز"], ["medal", "award", "excellence"], "trophy"),
    ("shield", "shield", "", "mind", "حماية الالتزام", "Streak Shield", ["درع", "حماية", "ثبات"], ["shield", "protect", "discipline"], "shield"),
    ("streak_star", "stars", "", "mind", "نجمة التميز", "Star Streak", ["نجمة", "تألق", "سلسلة"], ["stars", "excellence", "streak"], "star"),
    ("consistency", "published_with_changes", "", "mind", "ثبات وتطور", "Steady Progress", ["ثبات", "تطور", "تحسن"], ["progress", "steady", "improve"], "check"),
    ("crown", "workspace_premium", "", "mind", "إتقان وتميز", "Mastery", ["تاج", "إتقان", "قمة"], ["crown", "mastery", "premium"], "trophy"),
    ("habit_ring", "track_changes", "", "mind", "دائرة العادة", "Habit Loop", ["دائرة", "عادة", "متابعة"], ["habit", "track", "loop"], "target"),
    ("habit_chain", "link", "", "mind", "سلسلة العادات", "Habit Chain", ["سلسلة", "رابط", "عدم قطع"], ["chain", "link", "streak"], "check"),
    ("streak_shield", "verified", "", "mind", "توثيق الإنجاز", "Verified Habit", ["توثيق", "التزام", "صح"], ["verified", "badge", "commit"], "check"),
    ("warmup", "bolt", "", "mind", "طاقة وتركيز", "Energy Boost", ["طاقة", "نشاط", "تركيز"], ["bolt", "energy", "focus", "power"], "fire"),
    ("affirmation", "format_quote", "", "mind", "تأكيدات إيجابية", "Affirmations", ["اقتباس", "إيجابية", "تحفيز"], ["quote", "affirmation", "positive"], "smile"),
    ("focus_eye", "center_focus_strong", "", "mind", "حضور ذهني", "Mindfulness", ["حضور", "وعي", "تركيز"], ["mindful", "present", "focus"], "target"),
    ("balance_scale", "balance", "", "mind", "توازن الحياة", "Life Balance", ["توازن", "ميزان", "اعتدال"], ["balance", "scale", "harmony"], "smile"),

    # ==================== 13. nature (16) ====================
    ("leaf", "park", "🌿", "nature", "نزهة في الحديقة", "Park & Nature", ["حديقة", "شجر", "طبيعة", "هواء"], ["park", "nature", "trees", "outdoors"], "leaf"),
    ("hike", "hiking", "🥾", "nature", "مشي جبلي", "Hiking", ["جبل", "رحلة", "مشي", "طبيعة"], ["hike", "hiking", "trail", "mountain"], "walk"),
    ("climbing", "terrain", "", "nature", "جبال وقمم", "Mountains", ["جبل", "قمة", "مغامرة"], ["mountain", "terrain", "peak"], "leaf"),
    ("forest", "forest", "", "nature", "غابة وأشجار", "Forest Walk", ["غابة", "أشجار", "هدوء"], ["forest", "woods", "trees"], "leaf"),
    ("flower", "local_florist", "", "nature", "زهور وحديقة", "Flowers", ["ورد", "زهرة", "بستنة"], ["flower", "bloom", "garden"], "leaf"),
    ("grass", "grass", "", "nature", "مشي على العشب", "Grounding", ["عشب", "أرض", "طبيعة"], ["grass", "grounding", "outdoors"], "leaf"),
    ("waves", "waves", "", "nature", "بحر وأمواج", "Ocean & Sea", ["بحر", "موج", "شاطئ"], ["ocean", "waves", "sea", "beach"], "water"),
    ("rain", "rainy", "", "nature", "تأمل المطر", "Rain", ["مطر", "غيم", "طقس"], ["rain", "weather", "calm"], "water"),
    ("camping", "camping", "", "nature", "تخييم وخلاء", "Camping", ["تخييم", "خيمة", "بر"], ["camping", "tent", "outdoors"], "leaf"),
    ("compost", "compost", "", "nature", "زراعة وسماد", "Gardening", ["زراعة", "نبات", "بيئة"], ["gardening", "compost", "eco"], "leaf"),
    ("potted_plant", "potted_plant", "", "nature", "نباتات منزلية", "Houseplants", ["نبات", "أصيص", "زرع"], ["plant", "potted", "indoor"], "leaf"),
    ("sun_flower", "flare", "", "nature", "التعرض للشمس", "Morning Sunlight", ["شمس", "فيتامين د", "ضوء"], ["sunlight", "vitamin d", "sun"], "sun"),
    ("landscape", "panorama", "", "nature", "تأمل الطبيعة", "Scenic View", ["منظر", "طبيعة", "تأمل"], ["landscape", "scenic", "view"], "leaf"),
    ("water_ec", "water", "", "nature", "نهر وماء جارٍ", "River & Water", ["نهر", "ماء", "طبيعة"], ["river", "stream", "nature"], "water"),
    ("cruelty_free", "cruelty_free", "", "nature", "رفق بالحيوان", "Animal Kindness", ["حيوان", "رفق", "طبيعة"], ["animal", "rabbit", "kindness"], "leaf"),
    ("public_earth", "public", "", "nature", "حماية البيئة", "Earth Care", ["أرض", "بيئة", "كوكب"], ["earth", "planet", "environment"], "leaf"),

    # ==================== 14. hobbies (20) ====================
    ("art", "palette", "🎨", "hobbies", "رسم وفنون", "Drawing & Art", ["رسم", "ألوان", "فن", "تلوين"], ["art", "paint", "palette", "draw"], "palette"),
    ("music", "music_note", "🎵", "hobbies", "موسيقى وأناشيد", "Music & Audio", ["موسيقى", "نشيد", "عزف", "صوت"], ["music", "audio", "song", "instrument"], "music"),
    ("camera", "photo_camera", "📷", "hobbies", "تصوير فوتوغرافي", "Photography", ["تصوير", "كاميرا", "صورة"], ["camera", "photo", "photography"], "camera"),
    ("brush", "brush", "", "hobbies", "خط عربي ورسم", "Calligraphy & Brush", ["خط", "فرشاة", "رسم"], ["brush", "calligraphy", "paint"], "palette"),
    ("chess", "extension", "", "hobbies", "ألغاز وشطرنج", "Puzzles & Games", ["ألغاز", "شطرنج", "تفكير"], ["puzzle", "chess", "brain"], "bulb"),
    ("gaming", "sports_esports", "", "hobbies", "ألعاب بوقت محدد", "Gaming", ["ألعاب", "بلايستيشن", "ترفيه"], ["gaming", "esports", "controller"], "hobbies" if False else "palette"),
    ("movie", "movie", "", "hobbies", "وثائقي وأفلام", "Film & Documentary", ["فيلم", "وثائقي", "سينما"], ["movie", "film", "documentary"], "camera"),
    ("theater", "theater_comedy", "", "hobbies", "مسرح وإبداع", "Theater & Drama", ["مسرح", "تمثيل", "إبداع"], ["theater", "drama", "acting"], "smile"),
    ("piano", "piano", "", "hobbies", "عزف وتدريب", "Instrument Practice", ["بيانو", "عزف", "تدريب"], ["piano", "practice", "music"], "music"),
    ("writing_pen", "ink_pen", "", "hobbies", "كتابة إبداعية", "Creative Writing", ["كتابة", "قصة", "مقال", "قلم"], ["writing", "story", "author", "pen"], "edit"),
    ("crafts", "handyman", "", "hobbies", "أعمال يدوية", "DIY & Crafts", ["يدوية", "حرف", "إبداع"], ["crafts", "diy", "handmade"], "palette"),
    ("sewing", "content_cut", "", "hobbies", "خياطة وتصميم", "Sewing & Design", ["خياطة", "قص", "تصميم"], ["sewing", "tailor", "craft"], "palette"),
    ("baking", "cake", "", "hobbies", "خبز وحلويات", "Baking", ["خبز", "كيك", "حلويات"], ["baking", "cake", "pastry"], "salad"),
    ("podcast_create", "podcasts", "", "hobbies", "إنشاء محتوى", "Content Creation", ["محتوى", "بودكاست", "بث"], ["podcast", "content", "creator"], "music"),
    ("video_edit", "videocam", "", "hobbies", "مونتاج وفيديو", "Video Editing", ["فيديو", "مونتاج", "تصوير"], ["video", "filming", "edit"], "camera"),
    ("design_3d", "view_in_ar", "", "hobbies", "تصميم ثلاثي الأبعاد", "3D Design", ["تصميم", "ثلاثي", "إبداع"], ["3d", "design", "modeling"], "palette"),
    ("guitar_radio", "radio", "", "hobbies", "إذاعة واستماع", "Radio & Audio", ["إذاعة", "راديو", "استماع"], ["radio", "audio", "broadcast"], "music"),
    ("board_game", "casino", "", "hobbies", "ألعاب لوحية", "Board Games", ["لوحية", "ألعاب", "عائلة"], ["board games", "dice", "fun"], "palette"),
    ("collections", "collections_bookmark", "", "hobbies", "ألبوم وذكريات", "Scrapbooking", ["ألبوم", "ذكريات", "صور"], ["scrapbook", "album", "memories"], "camera"),
    ("guitar_tune", "graphic_eq", "", "hobbies", "هندسة صوتية", "Audio Mixing", ["صوت", "موجة", "تسجيل"], ["audio", "sound", "eq"], "music"),

    # ==================== 15. travel (16) ====================
    ("flight", "flight", "✈️", "travel", "سفر ورحلات", "Travel & Flights", ["سفر", "طائرة", "رحلة"], ["flight", "travel", "plane", "trip"], "plane"),
    ("car", "directions_car", "🚗", "travel", "قيادة آمنة", "Safe Driving", ["سيارة", "قيادة", "مشوار"], ["car", "drive", "commute"], "car"),
    ("train", "train", "", "travel", "مواصلات وقطار", "Train & Transit", ["قطار", "مترو", "مواصلات"], ["train", "metro", "transit"], "car"),
    ("bus", "directions_bus", "", "travel", "حافلة وتنقل", "Bus Commute", ["حافلة", "باص", "تنقل"], ["bus", "commute", "transport"], "car"),
    ("map_explore", "map", "", "travel", "استكشاف أماكن جديدة", "Explore Places", ["خريطة", "استكشاف", "مكان"], ["map", "explore", "adventure"], "plane"),
    ("luggage", "luggage", "", "travel", "تجهيز الحقيبة", "Pack Bag", ["حقيبة", "سفر", "تجهيز"], ["luggage", "pack", "suitcase"], "plane"),
    ("compass_goal", "navigation", "", "travel", "توجيه وبوصلة", "Navigation", ["اتجاه", "بوصلة", "طريق"], ["navigation", "direction", "route"], "plane"),
    ("gas_car", "local_gas_station", "", "travel", "تعبئة الوقود", "Refuel Car", ["بنزين", "وقود", "سيارة"], ["gas", "fuel", "car"], "car"),
    ("car_wash", "local_car_wash", "", "travel", "غسيل السيارة", "Wash Car", ["غسيل", "سيارة", "نظافة"], ["car wash", "clean car"], "car"),
    ("ev_charge", "ev_station", "", "travel", "شحن السيارة", "EV Charging", ["شحن", "كهرباء", "سيارة"], ["ev", "charge", "electric car"], "car"),
    ("scooter", "electric_scooter", "", "travel", "سكوتر وتنقل", "Scooter", ["سكوتر", "تنقل", "سريع"], ["scooter", "commute", "ride"], "bike"),
    ("boat_sail", "sailing", "", "travel", "إبحار وقارب", "Sailing", ["إبحار", "قارب", "بحر"], ["sailing", "boat", "sea"], "swim"),
    ("location_pin", "location_on", "", "travel", "زيارة مكان", "Visit Location", ["موقع", "زيارة", "خروج"], ["location", "place", "visit"], "plane"),
    ("passport", "badge", "", "travel", "أوراق وهوية", "Documents & ID", ["جواز", "هوية", "أوراق"], ["passport", "id", "documents"], "plane"),
    ("subway", "subway", "", "travel", "المترو", "Subway", ["مترو", "نفق", "تنقل"], ["subway", "underground", "commute"], "car"),
    ("globe_trip", "travel_explore", "", "travel", "رحلة ثقافية", "Cultural Trip", ["رحلة", "ثقافة", "سفر"], ["explore", "world", "trip"], "plane"),

    # ==================== 16. quit (16) ====================
    ("no_smoke", "smoke_free", "🚭", "quit", "ترك التدخين", "Quit Smoking", ["تدخين", "سجائر", "إقلاع", "امتناع"], ["smoke", "smoking", "quit", "cigarettes"], "no_smoke"),
    ("no_sugar", "no_food", "", "quit", "تقليل السكر والحلويات", "Quit Sugar", ["سكر", "حلويات", "امتناع", "دايت"], ["sugar", "sweets", "quit", "no junk"], "ban"),
    ("no_soda", "no_drinks", "", "quit", "ترك المشروبات الغازية", "Quit Soda", ["غازية", "مشروبات", "صودا", "امتناع"], ["soda", "soft drinks", "quit"], "ban"),
    ("no_caffeine", "coffee_maker", "", "quit", "تقليل الكافيين", "Cut Caffeine", ["كافيين", "قهوة", "تقليل"], ["caffeine", "less coffee", "quit"], "coffee"),
    ("unplug", "phonelink_off", "", "quit", "ترك الشاشات", "Digital Detox", ["شاشات", "هاتف", "فصل", "توقف"], ["unplug", "screen free", "detox", "phone"], "phone_off"),
    ("no_phone", "mobile_off", "", "quit", "بلا هاتف", "No Phone", ["هاتف", "جوال", "موبايل", "امتناع"], ["no phone", "mobile off", "focus"], "phone_off"),
    ("no_social", "comments_disabled", "", "quit", "تقليل السوشيال ميديا", "Quit Social Media", ["سوشيال", "تواصل", "تشتت"], ["social media", "quit", "scroll"], "ban"),
    ("no_fast_food", "fastfood", "", "quit", "ترك الوجبات السريعة", "Quit Fast Food", ["وجبات سريعة", "برجر", "مقلي"], ["fast food", "junk food", "quit"], "ban"),
    ("no_alcohol", "no_bar" if False else "local_bar", "", "quit", "الامتناع عن الضار", "Stay Sober", ["امتناع", "صحة", "إقلاع"], ["sober", "quit", "clean"], "ban"),
    ("no_tv", "tv_off", "", "quit", "إغلاق التلفاز", "No TV / Binge", ["تلفاز", "مسلسلات", "مشاهدة"], ["tv off", "no binge", "quit"], "phone_off"),
    ("no_gaming", "videogame_asset_off", "", "quit", "تقليل الألعاب", "Quit Gaming", ["ألعاب", "فيديو", "إقلاع"], ["no gaming", "quit games"], "ban"),
    ("no_shopping", "remove_shopping_cart", "", "quit", "وقف الشراء العشوائي", "No Impulse Buying", ["شراء", "تسوق", "إسراف"], ["no impulse", "quit shopping"], "ban"),
    ("no_notifications", "notifications_off", "", "quit", "إيقاف الإشعارات", "Mute Notifications", ["إشعارات", "تشتت", "صامت"], ["mute", "notifications off", "focus"], "ban"),
    ("no_procrastinate", "hourglass_disabled", "", "quit", "ترك التسويف", "Stop Procrastinating", ["تسويف", "تأجيل", "كسل"], ["procrastination", "quit", "focus"], "ban"),
    ("no_gossip", "voice_over_off", "", "quit", "حفظ اللسان", "No Gossip / Complaining", ["غيبة", "شكوى", "لسان", "صمت"], ["no gossip", "no complaining", "speech"], "ban"),
    ("no_late_night", "wifi_off", "", "quit", "إيقاف الإنترنت ليلاً", "Offline at Night", ["واي فاي", "نت", "ليل", "فصل"], ["wifi off", "offline", "night"], "phone_off"),
]

# Legacy aliases for removed duplicates + old keys so saved habits still resolve cleanly
LEGACY_ALIASES = {
    "treadmill": "run",
    "focus_bolt": "warmup",
    "bedtime_alarm": "sleep",
    "kaaba": "compass_qibla",
    "fajr": "sunrise",
    "dhikr_morning": "sun",
    "dhikr_evening": "night_sky",
    "tafsir": "book",
    "family": "dua_parents",
    "meditation": "yoga",
    "breathing": "evening_wind",
    "gratitude": "pray",
    "sunlight": "sun_flower",
    "digital_sunset": "night_sky",
    "reading_novel": "quran",
    "pullups": "weights",
    "squats": "walk",
    "plank": "timer",
    "badminton": "tennis",
    "fresh_fruit": "fruit",
    "cut_sugar": "no_sugar",
    "cut_caffeine": "no_caffeine",
    "back_posture": "posture",
    "dental_floss": "dental_care",
    "body_weight": "weight_scale",
    "goal_milestone": "flag",
    "gold_medal": "medal",
    "sunrise_wake": "sunrise",
    "noon_reset": "noon",
    "bedtime_routine": "single_bed",
    "friday_kahf": "quran",
    "duha_prayer": "sun",
    "sunnah_prayers": "mosque",
    "wudu": "water",
    "vacuum": "clean",
    "deep_breath": "self_care",
    "origami_art": "sparkles_blessing",
    "vegetables": "salad",
    "bills": "receipt",
    "budget": "pie_budget",
    "call_friend": "call_family",
    "calligraphy": "brush",
    "cooking_new": "cooking",
    "crafting": "crafts",
    "design": "architecture",
    "drawing": "art",
    "gaming_limit": "no_gaming",
    "groceries": "grocery_bag",
    "guitar": "piano",
    "journaling": "journal",
    "kids": "child_care",
    "listen_calm": "audiobook",
    "memory": "psychology",
    "milestone": "flag",
    "nature_walk": "leaf",
    "pets": "pet_care",
    "photography": "camera",
    "plants": "water_plants",
    "podcast_listen": "podcast_create",
    "public_speak": "public_speaking",
    "repair": "home_repair",
    "slow_down": "calm_mind",
    "smile": "mood_happy",
    "sparkle": "sparkles_blessing",
    "tea_time": "tea_cup",
    "trash": "trash_out",
    "typing": "laptop",
    "window_break": "eye_rest",
}

def load_valid_material_symbols():
    pub = pathlib.Path(os.environ.get("LOCALAPPDATA", "")) / "Pub" / "Cache" / "hosted" / "pub.dev"
    matches = list(pub.glob("material_symbols_icons-*/lib/symbols.dart"))
    if not matches:
        return None
    txt = matches[0].read_text(encoding="utf-8", errors="ignore")
    return dict(re.findall(r"static const IconData ([a-z0-9_]+)\s*=\s*IconData\(\s*(0x[0-9a-fA-F]+)", txt))

valid_syms = load_valid_material_symbols()

# Validate catalog strictly
cat_set = {c[0] for c in CATEGORIES}
seen_keys = set()
seen_syms = set()
seen_cps = {}
cat_counts = {c[0]: 0 for c in CATEGORIES}

resolved_items = []
cp_collisions = []
for item in ITEMS:
    key, sym_base, emoji, cat, label_ar, label_en, tags_ar, tags_en, path_key = item
    assert key not in seen_keys, f"Duplicate iconKey: {key}"
    seen_keys.add(key)
    assert cat in cat_set, f"Unknown category {cat} for {key}"
    cat_counts[cat] += 1

    # Prefer `<sym_base>_rounded` if available in material_symbols_icons, else `<sym_base>`
    sym_rounded = f"{sym_base}_rounded"
    if valid_syms is not None:
        if sym_rounded in valid_syms:
            sym_name = sym_rounded
        elif sym_base in valid_syms:
            sym_name = sym_base
        else:
            raise AssertionError(f"Symbol not found in material_symbols_icons: {sym_base} (for {key})")
        cp = valid_syms[sym_name]
        if cp in seen_cps:
            cp_collisions.append(f"{key} ({sym_name}) == {seen_cps[cp]} (cp={cp})")
        else:
            seen_cps[cp] = f"{key} ({sym_name})"
    else:
        sym_name = sym_rounded

    assert sym_name not in seen_syms, f"Duplicate symbol {sym_name} for {key}"
    seen_syms.add(sym_name)
    assert label_ar.strip(), f"Empty labelAr for {key}"
    assert label_en.strip(), f"Empty labelEn for {key}"
    assert len(tags_ar) > 0, f"Empty tagsAr for {key}"
    assert len(tags_en) > 0, f"Empty tagsEn for {key}"
    resolved_items.append((key, f"Symbols.{sym_name}", emoji, cat, label_ar, label_en, tags_ar, tags_en, path_key))

if cp_collisions:
    raise AssertionError("CodePoint collisions:\n" + "\n".join(cp_collisions))

for alias, target in LEGACY_ALIASES.items():
    assert target in seen_keys, f"Alias {alias} -> {target} not in ITEMS"
    assert alias not in seen_keys, f"Alias {alias} conflicts with active key"

print(f"Validated {len(resolved_items)} unique icons across {len(CATEGORIES)} categories.")
for c, cnt in cat_counts.items():
    print(f"  {c}: {cnt}")
    assert 15 <= cnt <= 30, f"Category {c} count {cnt} out of [15..30]"

# 1. Generate Android Vector Drawables
os.makedirs(DRAWABLE_DIR, exist_ok=True)
for key, _, _, cat, _, _, _, _, path_key in resolved_items:
    d_path = P.get(path_key) or P[CAT_DEFAULT_PATH[cat]]
    xml = f"""<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#00000000"
        android:pathData="{d_path}"
        android:strokeWidth="2"
        android:strokeColor="#FFFFFFFF"
        android:strokeLineCap="round"
        android:strokeLineJoin="round" />
</vector>
"""
    with open(os.path.join(DRAWABLE_DIR, f"ic_habit_{key}.xml"), "w", encoding="utf-8") as f:
        f.write(xml)

# 2. Generate Kotlin HabitIconMapper.kt (active keys + legacy aliases)
kotlin_lines = [
    "package com.calmdaily.calm_companion",
    "",
    "// GENERATED FILE — do not edit manually. Generated by tools/generate_habit_icons.py.",
    "object HabitIconMapper {",
    "    fun resolveDrawable(iconKey: String): Int = when (iconKey) {",
]
for key, _, _, _, _, _, _, _, _ in resolved_items:
    kotlin_lines.append(f'        "{key}" -> R.drawable.ic_habit_{key}')
for alias, target in sorted(LEGACY_ALIASES.items()):
    kotlin_lines.append(f'        "{alias}" -> R.drawable.ic_habit_{target}')
kotlin_lines.append("        else -> R.drawable.ic_habit_check")
kotlin_lines.append("    }")
kotlin_lines.append("}")
with open(KOTLIN_OUT, "w", encoding="utf-8") as f:
    f.write("\n".join(kotlin_lines) + "\n")

# 3. Generate Dart lib/models/habit_icon_catalog.dart
cat_lines = []
for enum_name, label_ar, label_en in CATEGORIES:
    cat_lines.append(f"  {enum_name}('{label_ar}', '{label_en}'),")

item_lines = []
for key, sym, emoji, cat, label_ar, label_en, tags_ar, tags_en, _ in resolved_items:
    ar_lit = ", ".join(f"'{t}'" for t in tags_ar)
    en_lit = ", ".join(f"'{t}'" for t in tags_en)
    all_tags_lit = ", ".join(f"'{t}'" for t in (tags_ar + tags_en))
    item_lines.append(
        f"    HabitOutlineIconItem(iconKey: '{key}', icon: {sym}, legacyEmoji: '{emoji}', "
        f"category: HabitOutlineCategory.{cat}, labelAr: '{label_ar}', labelEn: '{label_en}', "
        f"tagsAr: [{ar_lit}], tagsEn: [{en_lit}], tags: [{all_tags_lit}]),"
    )

alias_lines = [f"    '{a}': '{t}'," for a, t in sorted(LEGACY_ALIASES.items())]

dart_code = """import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

// GENERATED FILE — kept in sync with Android drawables via tools/generate_habit_icons.py.
// Icon pack: Google Material Symbols Rounded (Apache-2.0 license).

enum HabitOutlineCategory {
""" + "\n".join(cat_lines[:-1]) + "\n" + cat_lines[-1].rstrip(",") + """;

  final String labelAr;
  final String labelEn;

  const HabitOutlineCategory(this.labelAr, this.labelEn);

  String labelForLocale(Locale locale) =>
      locale.languageCode == 'ar' ? labelAr : labelEn;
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
  final String labelEn;
  final List<String> tagsAr;
  final List<String> tagsEn;
  final List<String> tags;

  const HabitOutlineIconItem({
    required this.iconKey,
    required this.icon,
    required this.legacyEmoji,
    required this.category,
    required this.labelAr,
    required this.labelEn,
    this.tagsAr = const [],
    this.tagsEn = const [],
    this.tags = const [],
  });

  String labelForLocale(Locale locale) =>
      locale.languageCode == 'ar' ? labelAr : labelEn;

  /// Matches BOTH Arabic and English keywords regardless of the active UI language.
  bool matches(String query) {
    final q = normalizeArabicSearch(query);
    if (q.isEmpty) return true;
    if (iconKey.toLowerCase().contains(q)) return true;
    if (normalizeArabicSearch(labelAr).contains(q)) return true;
    if (labelEn.toLowerCase().contains(q)) return true;
    if (normalizeArabicSearch(category.labelAr).contains(q)) return true;
    if (category.labelEn.toLowerCase().contains(q)) return true;
    if (tagsAr.any((t) => normalizeArabicSearch(t).contains(q))) return true;
    if (tagsEn.any((t) => t.toLowerCase().contains(q))) return true;
    return tags.any((t) => normalizeArabicSearch(t).contains(q));
  }
}

class HabitIconCatalog {
  static const String defaultIconKey = 'check';

  /// Maps removed duplicate/legacy icon keys to their kept twin so saved habits never break.
  static const Map<String, String> legacyAliases = {
""" + "\n".join(alias_lines) + """
  };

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

  static String resolveKey(String? key) {
    if (key == null || key.isEmpty) return defaultIconKey;
    if (_byKey.containsKey(key)) return key;
    final aliased = legacyAliases[key];
    if (aliased != null && _byKey.containsKey(aliased)) return aliased;
    return defaultIconKey;
  }

  static IconData iconForKey(String? key) =>
      _byKey[resolveKey(key)]?.icon ?? Symbols.check_circle_rounded;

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

print(f"Generated Dart catalog ({len(resolved_items)} icons), Kotlin mapper (+{len(LEGACY_ALIASES)} aliases), and XML drawables.")
