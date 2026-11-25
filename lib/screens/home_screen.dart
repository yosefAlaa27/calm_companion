import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../l10n/app_localizations.dart';
import '../models/habit.dart';
import '../models/quote.dart';
import '../services/focus_service.dart';
import '../services/sound/sound_service.dart';
import '../services/storage_service.dart';
import '../theme/colors.dart';
import '../widgets/confetti_overlay.dart';
import 'habit_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  final StorageService storageService;
  final VoidCallback onJumpToFocus;

  const HomeScreen({
    super.key,
    required this.storageService,
    required this.onJumpToFocus,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Habit> _habits = [];
  late DateTime _selectedDate;
  late PageController _weekPageController;
  final int _initialWeekPage = 1000;
  late int _startOfWeekDay; // 1: Mon, 6: Sat, 7: Sun
  final Set<String> _expandedHabitIds = {};

  late FocusService _focusService;
  late GentleConfettiController _confettiController;
  late Quote _currentQuote;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _startOfWeekDay = widget.storageService.loadStartOfWeek();
    _weekPageController = PageController(initialPage: _initialWeekPage);
    _confettiController = GentleConfettiController();
    _focusService = FocusService.getInstance(widget.storageService);
    _currentQuote = Quote.getRandomQuote();

    // Listen to StorageService so ANY add/edit/delete/check updates this screen immediately
    widget.storageService.addListener(_onStorageChanged);
    _loadData();
  }

  void _onStorageChanged() {
    if (mounted) {
      _startOfWeekDay = widget.storageService.loadStartOfWeek();
      _loadData();
    }
  }

  @override
  void dispose() {
    widget.storageService.removeListener(_onStorageChanged);
    _weekPageController.dispose();
    _confettiController.dispose();
    super.dispose();
  }

  void _loadData() {
    final list = widget.storageService.loadHabits();
    setState(() {
      _habits = list;
    });
  }

  String _getGreeting(AppLocalizations l10n) {
    final hour = DateTime.now().hour;
    final userName = widget.storageService.loadUserName();
    final greeting = hour < 12
        ? l10n.translate('greeting_morning')
        : (hour < 18
            ? l10n.translate('greeting_afternoon')
            : l10n.translate('greeting_evening'));
    return '$greeting, $userName';
  }

  Future<void> _openHabitDetail(Habit habit) async {
    final result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute(
        builder: (context) => HabitDetailScreen(habit: habit),
      ),
    );

    if (result == 'delete') {
      await widget.storageService.deleteHabit(habit.id);
    } else if (result is Habit) {
      await widget.storageService.saveHabit(result);
    }
  }

  Future<void> _toggleHabit(Habit habit) async {
    final updated = await widget.storageService.toggleHabitForDate(habit.id, _selectedDate);

    if (updated != null && updated.isCompletedOn(_selectedDate)) {
      // Completed habit celebration!
      if (widget.storageService.loadExtraJoy()) {
        _confettiController.celebrate();
      }
      if (widget.storageService.loadCompletionSound()) {
        SoundService().playHabitCompletionSound();
      }

      // Check if all scheduled habits for this day are completed
      final items = _scheduledItemsForSelectedDate;
      final allDone = items.isNotEmpty && items.every((h) => h.isCompletedOn(_selectedDate));
      if (allDone && widget.storageService.loadAllDoneSound()) {
        SoundService().playAllDoneSound();
      }
    }
  }

  Future<void> _toggleSubStep(Habit habit, String subStepId) async {
    await widget.storageService.toggleSubStep(habit.id, subStepId, _selectedDate);
  }

  Future<void> _updateHabitProgress(Habit habit, int delta) async {
    await widget.storageService.updateHabitProgressForDate(habit.id, _selectedDate, delta);
  }

  List<Habit> get _scheduledItemsForSelectedDate {
    final scheduled = _habits.where((h) => h.isScheduledFor(_selectedDate, startOfWeek: _startOfWeekDay)).toList();

    final displayMode = widget.storageService.loadCompletedHabitsDisplayMode(); // 'bottom', 'hide', 'inline'
    final sortMode = widget.storageService.loadHabitSortMode(); // 'period', 'color', 'title'

    if (displayMode == 'hide') {
      scheduled.removeWhere((h) => h.isCompletedOn(_selectedDate));
    }

    int compareSort(Habit a, Habit b) {
      if (sortMode == 'color') {
        final colorComp = a.colorValue.compareTo(b.colorValue);
        if (colorComp != 0) return colorComp;
      } else if (sortMode == 'title') {
        final titleComp = a.title.compareTo(b.title);
        if (titleComp != 0) return titleComp;
      } else {
        // 'period' default
        final periodComp = a.earliestPeriod.priority.compareTo(b.earliestPeriod.priority);
        if (periodComp != 0) return periodComp;
      }
      return a.title.compareTo(b.title);
    }

    if (displayMode == 'inline') {
      scheduled.sort(compareSort);
    } else {
      // 'bottom' (default): Uncompleted items first, completed items sink to bottom
      scheduled.sort((a, b) {
        final aDone = a.isCompletedOn(_selectedDate);
        final bDone = b.isCompletedOn(_selectedDate);

        if (aDone != bDone) {
          return aDone ? 1 : -1;
        }
        return compareSort(a, b);
      });
    }

    return scheduled;
  }

  DateTime _getStartOfWeekForPage(int page) {
    final weekOffset = page - _initialWeekPage;
    final now = DateTime.now();

    final int daysSinceStart = (now.weekday - _startOfWeekDay + 7) % 7;
    final DateTime currentWeekStart = DateTime(now.year, now.month, now.day).subtract(Duration(days: daysSinceStart));

    return currentWeekStart.add(Duration(days: weekOffset * 7));
  }

  void _onFocusBannerTap() {
    if (!_focusService.isRunning) {
      _focusService.startTimer();
    }
    widget.onJumpToFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = Localizations.localeOf(context).languageCode;
    final isArabic = lang == 'ar';
    final dateFormatted = DateFormat.yMMMMd(isArabic ? 'ar' : 'en').format(_selectedDate);

    final items = _scheduledItemsForSelectedDate;

    return GentleConfettiOverlay(
      controller: _confettiController,
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDark
                      ? MizanColors.primaryLavenderDark.withValues(alpha: 0.2)
                      : MizanColors.primaryLavender.withValues(alpha: 0.15),
                ),
                child: Center(
                  child: Icon(
                    Icons.balance_rounded,
                    size: 18,
                    color: isDark ? MizanColors.primaryLavenderDark : MizanColors.primaryLavender,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                l10n.translate('app_title'),
                style: GoogleFonts.elMessiri(fontSize: 19, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          actions: [
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.bolt_rounded, size: 16, color: MizanColors.starGold),
                  const SizedBox(width: 4),
                  Text(
                    '${items.where((h) => h.isCompletedOn(_selectedDate)).length}/${items.length}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Greeting & Date
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dateFormatted,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _getGreeting(l10n),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.elMessiri(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: isDark ? MizanColors.textPrimaryDark : MizanColors.textPrimaryLight,
                      ),
                    ),
                  ],
                ),
              ),

              // Top Swipeable 7-Day Week Strip
              SizedBox(
                height: 70,
                child: PageView.builder(
                  controller: _weekPageController,
                  itemBuilder: (context, pageIndex) {
                    final weekStart = _getStartOfWeekForPage(pageIndex);
                    final weekDays = List.generate(7, (i) => weekStart.add(Duration(days: i)));

                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: weekDays.map((date) {
                          final isSelected = date.year == _selectedDate.year &&
                              date.month == _selectedDate.month &&
                              date.day == _selectedDate.day;
                          final isToday = date.year == DateTime.now().year &&
                              date.month == DateTime.now().month &&
                              date.day == DateTime.now().day;
                          final dayLetter = DateFormat('E').format(date).substring(0, 3);
                          final dayNum = '${date.day}';

                          return Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 2.5),
                              child: InkWell(
                                onTap: () => setState(() => _selectedDate = date),
                                borderRadius: BorderRadius.circular(15),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(vertical: 6),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? (isDark
                                            ? MizanColors.primaryLavenderDark
                                            : MizanColors.primaryLavender)
                                        : (isDark ? MizanColors.cardDark : MizanColors.cardLight),
                                    borderRadius: BorderRadius.circular(15),
                                    border: Border.all(
                                      color: isSelected
                                          ? (isDark
                                              ? MizanColors.primaryLavenderDark
                                              : MizanColors.primaryLavender)
                                          : (isToday
                                              ? (isDark
                                                  ? MizanColors.oliveSageDark
                                                  : MizanColors.oliveSagePrimary)
                                              : (isDark
                                                  ? MizanColors.borderDark
                                                  : MizanColors.borderLight)),
                                      width: isToday && !isSelected ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        dayLetter,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: isSelected
                                              ? Colors.white
                                              : (isDark
                                                  ? MizanColors.textMutedDark
                                                  : MizanColors.textMutedLight),
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        dayNum,
                                        style: GoogleFonts.cairo(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: isSelected
                                              ? Colors.white
                                              : (isDark
                                                  ? MizanColors.textPrimaryDark
                                                  : MizanColors.textPrimaryLight),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),

              // Today Dashboard Widgets (Active Focus Banner + Calm Islamic Quote)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    // Active Focus Banner Card (Reliably starts timer and navigates)
                    Expanded(
                      child: AnimatedBuilder(
                        animation: _focusService,
                        builder: (context, _) {
                          final isRunning = _focusService.isRunning;
                          final mins = _focusService.remainingSeconds ~/ 60;
                          final secs = (_focusService.remainingSeconds % 60).toString().padLeft(2, '0');

                          return InkWell(
                            onTap: _onFocusBannerTap,
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: (isDark
                                        ? MizanColors.primaryLavenderDark
                                        : MizanColors.primaryLavender)
                                    .withValues(alpha: isRunning ? 0.22 : 0.12),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: (isDark
                                          ? MizanColors.primaryLavenderDark
                                          : MizanColors.primaryLavender)
                                      .withValues(alpha: isRunning ? 0.6 : 0.3),
                                  width: isRunning ? 1.5 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isRunning
                                          ? MizanColors.oliveSagePrimary
                                          : (isDark
                                              ? MizanColors.primaryLavenderDark
                                              : MizanColors.primaryLavender),
                                    ),
                                    child: Icon(
                                      isRunning ? Icons.timer_rounded : Icons.play_arrow_rounded,
                                      size: 16,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          isRunning ? '$mins:$secs' : l10n.translate('focus_banner_title'),
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: isDark
                                                ? MizanColors.primaryLavenderDark
                                                : MizanColors.primaryLavender,
                                          ),
                                        ),
                                        Text(
                                          isRunning
                                              ? l10n.translate('focus_running_subtitle')
                                              : l10n.translate('focus_banner_subtitle'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            color: isDark
                                                ? MizanColors.textSecondaryDark
                                                : MizanColors.textSecondaryLight,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Rotating Islamic & Arabic Motivational Quote Card
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _currentQuote = Quote.getRandomQuote();
                          });
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isDark ? MizanColors.borderDark : MizanColors.borderLight,
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(
                                '“',
                                style: GoogleFonts.elMessiri(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? MizanColors.starGoldDark : MizanColors.starGold,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  _currentQuote.localized(lang),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    height: 1.3,
                                    fontStyle: FontStyle.italic,
                                    color: isDark
                                        ? MizanColors.textSecondaryDark
                                        : MizanColors.textSecondaryLight,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Unified Habits List (Compact Cards with Bottom Colored Accent Strip)
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 32),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.spa_outlined,
                                size: 42,
                                color: isDark ? MizanColors.oliveSageDark : MizanColors.oliveSagePrimary,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                l10n.translate('empty_state'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 1.4,
                                  color: isDark
                                      ? MizanColors.textSecondaryDark
                                      : MizanColors.textSecondaryLight,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 100, top: 2),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final item = items[index];
                          final isExpanded = _expandedHabitIds.contains(item.id);

                          return _CompactHabitCard(
                            habit: item,
                            selectedDate: _selectedDate,
                            isExpanded: isExpanded,
                            onToggleExpand: () {
                              setState(() {
                                if (isExpanded) {
                                  _expandedHabitIds.remove(item.id);
                                } else {
                                  _expandedHabitIds.add(item.id);
                                }
                              });
                            },
                            onToggle: () => _toggleHabit(item),
                            onToggleSubStep: (subId) => _toggleSubStep(item, subId),
                            onProgressDelta: (d) => _updateHabitProgress(item, d),
                            onOpenDetail: () => _openHabitDetail(item),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactHabitCard extends StatelessWidget {
  final Habit habit;
  final DateTime selectedDate;
  final bool isExpanded;
  final VoidCallback onToggleExpand;
  final VoidCallback onToggle;
  final ValueChanged<String> onToggleSubStep;
  final ValueChanged<int> onProgressDelta;
  final VoidCallback onOpenDetail;

  const _CompactHabitCard({
    required this.habit,
    required this.selectedDate,
    required this.isExpanded,
    required this.onToggleExpand,
    required this.onToggle,
    required this.onToggleSubStep,
    required this.onProgressDelta,
    required this.onOpenDetail,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDone = habit.isCompletedOn(selectedDate);
    final habitColor = Color(habit.colorValue);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      decoration: BoxDecoration(
        color: isDark ? MizanColors.cardDark : MizanColors.cardLight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDone
              ? (isDark ? MizanColors.borderDark : MizanColors.borderLight)
              : habitColor.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
              child: Row(
                children: [
                  // Circular Checkbox Toggle
                  InkWell(
                    onTap: onToggle,
                    borderRadius: BorderRadius.circular(20),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isDone ? habitColor : Colors.transparent,
                        border: Border.all(
                          color: isDone
                              ? habitColor
                              : (isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight),
                          width: 2,
                        ),
                      ),
                      child: isDone
                          ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
                          : null,
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Soft Tinted Icon Box
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: habitColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(habit.icon, size: 20, color: habitColor),
                  ),
                  const SizedBox(width: 10),

                  // Habit Title & Sub-steps Count
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          habit.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.cairo(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            decoration: isDone ? TextDecoration.lineThrough : null,
                            color: isDone
                                ? (isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight)
                                : (isDark ? MizanColors.textPrimaryDark : MizanColors.textPrimaryLight),
                          ),
                        ),
                        if (habit.subSteps.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          InkWell(
                            onTap: onToggleExpand,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${habit.subSteps.where((s) => s.isCompletedOn(selectedDate)).length}/${habit.subSteps.length} steps',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: habitColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Icon(
                                  isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                                  size: 16,
                                  color: habitColor,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Measurable Quick Progress Buttons (+ / -)
                  if (habit.isMeasurable) ...[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                          icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
                          color: isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight,
                          onPressed: () => onProgressDelta(-1),
                        ),
                        Text(
                          '${habit.progressOn(selectedDate)}/${habit.targetValue}',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                          icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                          color: habitColor,
                          onPressed: () => onProgressDelta(1),
                        ),
                      ],
                    ),
                  ],

                  // Edit & Analytics Button
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    icon: Icon(
                      Icons.more_vert_rounded,
                      size: 20,
                      color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                    ),
                    onPressed: onOpenDetail,
                  ),
                ],
              ),
            ),

            // Expandable Sub-steps List
            if (isExpanded && habit.subSteps.isNotEmpty) ...[
              Container(
                color: isDark ? MizanColors.darkBg : MizanColors.lightBg,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Column(
                  children: habit.subSteps.map((step) {
                    final isStepDone = step.isCompletedOn(selectedDate);
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          InkWell(
                            onTap: () => onToggleSubStep(step.id),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isStepDone ? habitColor : Colors.transparent,
                                border: Border.all(
                                  color: isStepDone
                                      ? habitColor
                                      : (isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight),
                                  width: 1.5,
                                ),
                              ),
                              child: isStepDone
                                  ? const Icon(Icons.check_rounded, size: 12, color: Colors.white)
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              step.title,
                              style: TextStyle(
                                fontSize: 12,
                                decoration: isStepDone ? TextDecoration.lineThrough : null,
                                color: isStepDone
                                    ? (isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight)
                                    : (isDark ? MizanColors.textSecondaryDark : MizanColors.textSecondaryLight),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],

            // Bottom Colored Accent Strip matching habit custom color
            Container(
              height: 3.5,
              width: double.infinity,
              color: isDone ? habitColor.withValues(alpha: 0.35) : habitColor,
            ),
          ],
        ),
      ),
    );
  }
}
