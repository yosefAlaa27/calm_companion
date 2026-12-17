import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../l10n/app_localizations.dart';
import '../models/habit.dart';
import '../models/quote.dart';
import '../services/focus_controller.dart';
import '../services/sound/sound_service.dart';
import '../services/habit_ordering.dart';
import '../services/storage_service.dart';
import '../theme/colors.dart';
import '../theme/tokens.dart';
import '../theme/week_progress_color.dart';
import '../widgets/confetti_overlay.dart';
import '../widgets/numeric_progress_dialog.dart';
import 'habit_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  final StorageService storageService;
  final FocusController focusController;
  final VoidCallback onJumpToFocus;

  const HomeScreen({
    super.key,
    required this.storageService,
    required this.focusController,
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
  late int _displayedWeekPage;
  late int _startOfWeekDay;
  final Set<String> _expandedHabitIds = {};

  late GentleConfettiController _confettiController;
  late int _currentQuoteIndex;
  String _lastCustomQuote = '';

  List<Quote> get _effectiveQuotePool {
    final custom = (widget.storageService.loadCustomQuote() ?? '').trim();
    final customOnly = widget.storageService.loadCustomQuoteOnly();
    if (custom.isNotEmpty && customOnly) {
      return [
        Quote(id: 'custom_quote', ar: custom, en: custom, kind: QuoteKind.wisdom),
      ];
    }
    if (custom.isEmpty) return Quote.pool;
    return [
      ...Quote.pool,
      Quote(id: 'custom_quote', ar: custom, en: custom, kind: QuoteKind.wisdom),
    ];
  }

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _displayedWeekPage = _initialWeekPage;
    _startOfWeekDay = widget.storageService.loadStartOfWeek();
    _weekPageController = PageController(initialPage: _initialWeekPage);
    _confettiController = GentleConfettiController();
    _lastCustomQuote = (widget.storageService.loadCustomQuote() ?? '').trim();
    _currentQuoteIndex = _resolveInitialQuoteIndex();

    widget.storageService.addListener(_onStorageChanged);
    _loadData();
  }

  int _resolveInitialQuoteIndex() {
    final pool = _effectiveQuotePool;
    if (pool.length <= 1) return 0;
    final lastIdx = widget.storageService.loadSelectedQuoteIndex();
    final rand = math.Random();
    int nextIdx;
    if (lastIdx != null && lastIdx >= 0 && lastIdx < pool.length) {
      nextIdx = (lastIdx + 1 + rand.nextInt(pool.length - 1)) % pool.length;
    } else {
      nextIdx = rand.nextInt(pool.length);
    }
    widget.storageService.saveSelectedQuoteIndex(nextIdx);
    return nextIdx;
  }

  void _nextQuote() {
    final pool = _effectiveQuotePool;
    if (pool.isEmpty) return;
    setState(() {
      _currentQuoteIndex = (_currentQuoteIndex + 1) % pool.length;
    });
    widget.storageService.saveSelectedQuoteIndex(_currentQuoteIndex);
  }

  void _onStorageChanged() {
    if (mounted) {
      _startOfWeekDay = widget.storageService.loadStartOfWeek();
      final custom = (widget.storageService.loadCustomQuote() ?? '').trim();
      if (custom != _lastCustomQuote) {
        _lastCustomQuote = custom;
        if (custom.isNotEmpty) {
          final pool = _effectiveQuotePool;
          final idx = pool.indexWhere((q) => q.id == 'custom_quote');
          if (idx >= 0) {
            _currentQuoteIndex = idx;
          }
        }
      }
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

  DateTime _getStartOfWeekForPage(int page) {
    final weekOffset = page - _initialWeekPage;
    final now = DateTime.now();
    final int daysSinceStart = (now.weekday - _startOfWeekDay + 7) % 7;
    final DateTime currentWeekStart =
        DateTime(now.year, now.month, now.day).subtract(Duration(days: daysSinceStart));
    return currentWeekStart.add(Duration(days: weekOffset * 7));
  }

  Future<void> _pickDateFromHeader() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null || !mounted) return;
    final currentWeekStart = _getStartOfWeekForPage(_initialWeekPage);
    final diffDays =
        dateOnlyUtc(picked).difference(dateOnlyUtc(currentWeekStart)).inDays;
    final weekOffset = (diffDays / 7).floor();
    final targetPage = _initialWeekPage + weekOffset;
    setState(() {
      _selectedDate = picked;
      _displayedWeekPage = targetPage;
    });
    _weekPageController.animateToPage(
      targetPage,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  String _getGreetingPrefix(AppLocalizations l10n) {
    final hour = DateTime.now().hour;
    return hour < 12
        ? l10n.translate('greeting_morning')
        : (hour < 18
            ? l10n.translate('greeting_afternoon')
            : l10n.translate('greeting_evening'));
  }

  IconData _greetingIcon() {
    final hour = DateTime.now().hour;
    if (hour < 12) return Symbols.wb_twilight_rounded;
    if (hour < 18) return Symbols.wb_sunny_rounded;
    return Symbols.nights_stay_rounded;
  }

  String _formatHeaderMonth(DateTime date, bool isArabic) {
    final formatted = DateFormat('MMM yyyy', isArabic ? 'ar' : 'en').format(date);
    const arDigits = '٠١٢٣٤٥٦٧٨٩';
    final buf = StringBuffer();
    for (int i = 0; i < formatted.length; i++) {
      final idx = arDigits.indexOf(formatted[i]);
      buf.write(idx >= 0 ? idx.toString() : formatted[i]);
    }
    return buf.toString();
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
      if (widget.storageService.loadExtraJoy()) {
        _confettiController.celebrate();
      }
      if (widget.storageService.loadCompletionSound()) {
        SoundService().playHabitCompletionSound();
      }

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

  Future<void> _setHabitProgress(Habit habit, int value) async {
    await widget.storageService.setHabitProgressForDate(habit.id, _selectedDate, value);
  }

  List<Habit> get _scheduledItemsForSelectedDate {
    return orderHabitsForDate(
      _habits,
      date: _selectedDate,
      startOfWeek: _startOfWeekDay,
      sortMode: widget.storageService.loadHabitSortMode(),
      completedDisplayMode: widget.storageService.loadCompletedHabitsDisplayMode(),
      customOrder: widget.storageService.loadCustomHabitOrder(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = Localizations.localeOf(context).languageCode;
    final isArabic = lang == 'ar';
    final items = _scheduledItemsForSelectedDate;

    final quotesEnabled = widget.storageService.loadQuotesEnabled();
    final pool = _effectiveQuotePool;
    final safeIdx = pool.isEmpty ? 0 : (_currentQuoteIndex % pool.length);
    final activeQuote = pool[safeIdx];
    final displayQuote = activeQuote.formattedForDisplay(lang);

    final scheme = Theme.of(context).colorScheme;
    final doneCount = items.where((h) => h.isCompletedOn(_selectedDate)).length;
    final totalCount = items.length;
    final progressRatio = totalCount == 0 ? 0.0 : (doneCount / totalCount).clamp(0.0, 1.0);
    final userName = widget.storageService.loadUserName().trim();
    final greetingPrefix = _getGreetingPrefix(l10n);

    return GentleConfettiOverlay(
      controller: _confettiController,
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Option C: Single Compact Header Row (Greeting Icon + 2-Line Micro Greeting | Month Picker + Inline Progress Micro-Bar)
              Padding(
                key: const Key('home_compact_header'),
                padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 14, 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: scheme.primary.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Icon(
                        _greetingIcon(),
                        size: 19,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: userName.isNotEmpty
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  greetingPrefix,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    height: 1.15,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  userName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.elMessiri(
                                    fontSize: 16.5,
                                    height: 1.2,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.onSurface,
                                  ),
                                ),
                              ],
                            )
                          : Text(
                              greetingPrefix,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.elMessiri(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurface,
                              ),
                            ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          key: const Key('home_month_picker_btn'),
                          onTap: _pickDateFromHeader,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _formatHeaderMonth(
                                    _getStartOfWeekForPage(_displayedWeekPage)
                                        .add(const Duration(days: 3)),
                                    isArabic,
                                  ),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.onSurface,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 16,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 46,
                              height: 4,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: progressRatio,
                                  backgroundColor:
                                      scheme.outline.withValues(alpha: 0.45),
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    scheme.primary,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '$doneCount/$totalCount ${l10n.translate('today_done_short')}',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Compact 7-Day Swipeable Week Strip with Pie-Slice Progress Rings
              SizedBox(
                height: 70,
                child: PageView.builder(
                  controller: _weekPageController,
                  onPageChanged: (page) {
                    setState(() => _displayedWeekPage = page);
                  },
                  itemBuilder: (context, pageIndex) {
                    final weekStart = _getStartOfWeekForPage(pageIndex);
                    final weekDays = List.generate(7, (i) => weekStart.add(Duration(days: i)));
                    final scheme = Theme.of(context).colorScheme;

                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: weekDays.map((date) {
                          final isSelected = date.year == _selectedDate.year &&
                              date.month == _selectedDate.month &&
                              date.day == _selectedDate.day;
                          final isToday = date.year == DateTime.now().year &&
                              date.month == DateTime.now().month &&
                              date.day == DateTime.now().day;
                          final dayShort = DateFormat('E', isArabic ? 'ar' : 'en').format(date);

                          final dayScheduled = _habits
                              .where((h) => h.isScheduledFor(date, startOfWeek: _startOfWeekDay))
                              .toList();
                          final completedCount = dayScheduled
                              .where((h) => h.isCompletedOn(date))
                              .length;
                          final circleColor = weekStripCircleColorForDay(
                            date: date,
                            today: DateTime.now(),
                            scheduledCount: dayScheduled.length,
                            completedCount: completedCount,
                          );

                          return Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 2),
                              child: InkWell(
                                onTap: () => setState(() => _selectedDate = date),
                                borderRadius: BorderRadius.circular(18),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  padding: const EdgeInsets.symmetric(vertical: 5),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? scheme.primary.withValues(alpha: 0.22)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(18),
                                    border: isSelected
                                        ? Border.all(color: scheme.primary, width: 1.5)
                                        : (isToday
                                            ? Border.all(
                                                color: scheme.primary.withValues(alpha: 0.45),
                                                width: 1,
                                              )
                                            : null),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        dayShort,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: isSelected || isToday
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          color: isSelected
                                              ? scheme.primary
                                              : (isDark
                                                  ? MizanColors.textMutedDark
                                                  : MizanColors.textMutedLight),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Builder(
                                        builder: (_) {
                                          final fillColor = circleColor ??
                                              (isDark
                                                  ? MizanTokens.statusNeutralDark
                                                  : MizanTokens.statusNeutralLight);
                                          final textColor = circleColor == null
                                              ? (isDark
                                                  ? MizanColors.textPrimaryDark
                                                  : MizanColors.textPrimaryLight)
                                              : weekStripDayTextColor(fillColor);
                                          return Container(
                                            width: 32,
                                            height: 32,
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: fillColor,
                                            ),
                                            child: Text(
                                              '${date.day}',
                                              style: GoogleFonts.cairo(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w800,
                                                color: textColor,
                                              ),
                                            ),
                                          );
                                        },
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
              const SizedBox(height: 6),

              // Dashboard Row: Slim Focus Card (flex 3) + Wider Quote Block (flex 7)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: SizedBox(
                  height: 62,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: quotesEnabled ? 3 : 1,
                        child: AnimatedBuilder(
                          animation: widget.focusController,
                          builder: (context, _) {
                            final fc = widget.focusController;
                            final isActive = fc.isRunning || fc.hasStarted;
                            final scheme = Theme.of(context).colorScheme;

                            return InkWell(
                              onTap: widget.onJumpToFocus,
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                key: const Key('home_focus_card'),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                decoration: BoxDecoration(
                                  color: scheme.primary
                                      .withValues(alpha: fc.isRunning ? 0.22 : 0.12),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: scheme.primary
                                        .withValues(alpha: fc.isRunning ? 0.65 : 0.35),
                                    width: fc.isRunning ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(5),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: fc.isInOvertime
                                            ? MizanColors.clayTerracotta
                                            : (fc.isRunning
                                                ? scheme.secondary
                                                : scheme.primary),
                                      ),
                                      child: Icon(
                                        fc.isRunning ? Symbols.timer : Symbols.play_arrow,
                                        size: 14,
                                        color: scheme.onPrimary,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: AlignmentDirectional.centerStart,
                                            child: Text(
                                              isActive
                                                  ? fc.formattedTime
                                                  : l10n.translate('start_focus'),
                                              maxLines: 1,
                                              style: GoogleFonts.cairo(
                                                fontSize: isActive ? 14 : 12,
                                                fontWeight: FontWeight.w700,
                                                color: fc.isInOvertime
                                                    ? MizanColors.clayTerracotta
                                                    : scheme.primary,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            isActive
                                                ? fc.selectedCategoryName
                                                : '${fc.settings.focusMin} ${l10n.translate('mins_suffix')}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              color: scheme.onSurfaceVariant,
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
                      if (quotesEnabled) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 7,
                          child: InkWell(
                            onTap: _nextQuote,
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              key: const Key('home_quote_card'),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.surfaceContainer,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Theme.of(context).colorScheme.outline,
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Text(
                                    '“',
                                    style: GoogleFonts.amiri(
                                      fontSize: 18,
                                      height: 1.0,
                                      fontWeight: FontWeight.w700,
                                      color: Theme.of(context).colorScheme.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: AnimatedSwitcher(
                                      duration: const Duration(milliseconds: 220),
                                      child: Column(
                                        key: ValueKey('${activeQuote.id}_$safeIdx'),
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            displayQuote,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontFamily: isArabic ? 'Amiri' : null,
                                              fontSize: 11.5,
                                              height: 1.3,
                                              fontStyle: isArabic ? FontStyle.normal : FontStyle.italic,
                                              color: Theme.of(context).colorScheme.onSurface,
                                            ),
                                          ),
                                          if (activeQuote.author != null &&
                                              activeQuote.author!.isNotEmpty)
                                            Text(
                                              activeQuote.author!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '”',
                                    style: GoogleFonts.amiri(
                                      fontSize: 18,
                                      height: 1.0,
                                      fontWeight: FontWeight.w700,
                                      color: Theme.of(context).colorScheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),

              // Habits List (No drag-reordering on Home; reordering lives in Settings -> More Customization)
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 32),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Symbols.spa,
                                size: 40,
                                color: isDark
                                    ? MizanColors.oliveSageDark
                                    : MizanColors.oliveSagePrimary,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                l10n.translate('empty_state'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13.5,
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
                        padding: EdgeInsets.only(
                          bottom: MediaQuery.paddingOf(context).bottom > 0
                              ? MediaQuery.paddingOf(context).bottom + 44
                              : 120,
                          top: 2,
                        ),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final item = items[index];
                          final isExpanded = _expandedHabitIds.contains(item.id);
                          final isFutureDay = dateOnlyUtc(_selectedDate)
                              .isAfter(dateOnlyUtc(DateTime.now()));
                          return _CompactHabitCard(
                            habit: item,
                            selectedDate: _selectedDate,
                            isExpanded: isExpanded,
                            readOnly: isFutureDay,
                            onToggleExpand: () {
                              setState(() {
                                if (isExpanded) {
                                  _expandedHabitIds.remove(item.id);
                                } else {
                                  _expandedHabitIds.add(item.id);
                                }
                              });
                            },
                            onToggle: () {
                              if (!isFutureDay) _toggleHabit(item);
                            },
                            onToggleSubStep: (subId) {
                              if (!isFutureDay) _toggleSubStep(item, subId);
                            },
                            onProgressDelta: (d) {
                              if (!isFutureDay) _updateHabitProgress(item, d);
                            },
                            onSetProgress: (v) {
                              if (!isFutureDay) _setHabitProgress(item, v);
                            },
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
  final bool readOnly;
  final VoidCallback onToggleExpand;
  final VoidCallback onToggle;
  final ValueChanged<String> onToggleSubStep;
  final ValueChanged<int> onProgressDelta;
  final ValueChanged<int> onSetProgress;
  final VoidCallback onOpenDetail;

  const _CompactHabitCard({
    required this.habit,
    required this.selectedDate,
    required this.isExpanded,
    this.readOnly = false,
    required this.onToggleExpand,
    required this.onToggle,
    required this.onToggleSubStep,
    required this.onProgressDelta,
    required this.onSetProgress,
    required this.onOpenDetail,
  });

  Widget _buildPeriodSlot(HabitPeriod period, IconData icon, Color habitColor, bool isDark) {
    final isSelected = habit.periods.contains(period);
    return SizedBox(
      width: 20,
      height: 18,
      child: Center(
        child: Opacity(
          opacity: isSelected ? 1.0 : 0.0,
          child: Icon(
            icon,
            size: 14,
            color: isDark ? habitColor.withValues(alpha: 0.9) : habitColor,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDone = habit.isCompletedOn(selectedDate);
    final habitColor = Color(habit.colorValue);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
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
              padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 8, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Circular Checkbox Toggle
                  InkWell(
                    onTap: readOnly ? null : onToggle,
                    borderRadius: BorderRadius.circular(18),
                    child: Opacity(
                      opacity: readOnly ? 0.45 : 1.0,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 26,
                        height: 26,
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
                            ? const Icon(Symbols.check, size: 16, color: Colors.white)
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Compact Tinted Outline Icon Box
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: habit
                          .effectiveAccentColor(Theme.of(context).colorScheme.primary)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      habit.icon,
                      size: 18,
                      color: habit.effectiveAccentColor(
                        Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Habit Title (full, maxLines: 2, softWrap: true) + 3 fixed-width period slots
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          habit.title,
                          maxLines: 2,
                          softWrap: true,
                          style: GoogleFonts.cairo(
                            fontSize: 13.5,
                            height: 1.25,
                            fontWeight: FontWeight.w600,
                            decoration: isDone ? TextDecoration.lineThrough : null,
                            color: isDone
                                ? (isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight)
                                : (isDark ? MizanColors.textPrimaryDark : MizanColors.textPrimaryLight),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Exactly 3 fixed-width slots in order: sunrise (morning), sun (afternoon), moon (evening)
                            _buildPeriodSlot(HabitPeriod.morning, Symbols.wb_twilight, habitColor, isDark),
                            const SizedBox(width: 4),
                            _buildPeriodSlot(HabitPeriod.afternoon, Symbols.wb_sunny, habitColor, isDark),
                            const SizedBox(width: 4),
                            _buildPeriodSlot(HabitPeriod.evening, Symbols.bedtime, habitColor, isDark),
                            if (habit.subSteps.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              InkWell(
                                onTap: onToggleExpand,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '${habit.subSteps.where((s) => s.isCompletedOn(selectedDate)).length}/${habit.subSteps.length}',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: habitColor,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Icon(
                                      isExpanded
                                          ? Symbols.keyboard_arrow_up
                                          : Symbols.keyboard_arrow_down,
                                      size: 15,
                                      color: habitColor,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Compact Measurable Progress Counter (supports +/- and direct numeric tap)
                  if (habit.isMeasurable) ...[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: readOnly ? null : () => onProgressDelta(-1),
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Symbols.do_not_disturb_on,
                              size: 18,
                              color: isDark
                                  ? MizanColors.textSecondaryDark
                                  : MizanColors.textSecondaryLight,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: readOnly
                              ? null
                              : () async {
                                  final val = await showNumericProgressDialog(
                                    context,
                                    currentValue: habit.progressOn(selectedDate),
                                    targetValue: habit.targetValue ?? 1,
                                    unit: habit.unit,
                                  );
                                  if (val != null) {
                                    onSetProgress(val);
                                  }
                                },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: habitColor.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${habit.progressOn(selectedDate)}/${habit.targetValue}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: readOnly ? null : () => onProgressDelta(1),
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Symbols.add_circle,
                              size: 18,
                              color: habitColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],

                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                    icon: Icon(
                      Symbols.more_vert,
                      size: 18,
                      color: isDark ? MizanColors.textMutedDark : MizanColors.textMutedLight,
                    ),
                    onPressed: onOpenDetail,
                  ),
                ],
              ),
            ),

            if (isExpanded && habit.subSteps.isNotEmpty)
              Container(
                color: isDark ? MizanColors.darkBg : MizanColors.lightBg,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Column(
                  children: habit.subSteps.map((step) {
                    final isStepDone = step.isCompletedOn(selectedDate);
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          InkWell(
                            onTap: () => onToggleSubStep(step.id),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              width: 17,
                              height: 17,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isStepDone ? habitColor : Colors.transparent,
                                border: Border.all(
                                  color: isStepDone
                                      ? habitColor
                                      : (isDark
                                          ? MizanColors.textMutedDark
                                          : MizanColors.textMutedLight),
                                  width: 1.5,
                                ),
                              ),
                              child: isStepDone
                                  ? const Icon(Symbols.check, size: 11, color: Colors.white)
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              step.title,
                              style: TextStyle(
                                fontSize: 12,
                                decoration: isStepDone ? TextDecoration.lineThrough : null,
                                color: isStepDone
                                    ? (isDark
                                        ? MizanColors.textMutedDark
                                        : MizanColors.textMutedLight)
                                    : (isDark
                                        ? MizanColors.textSecondaryDark
                                        : MizanColors.textSecondaryLight),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),

            Container(
              height: 3,
              width: double.infinity,
              color: isDone ? habitColor.withValues(alpha: 0.35) : habitColor,
            ),
          ],
        ),
      ),
    );
  }
}
