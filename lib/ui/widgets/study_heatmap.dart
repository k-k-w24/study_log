import 'package:flutter/material.dart';

import '../../logic/aggregation.dart';
import '../../logic/date_utils.dart';
import '../../logic/goal_stats.dart';
import '../theme.dart';

/// 学習カレンダーの色（濃さ 0〜4）。
const List<Color> heatColors = [
  Color(0xFFEEF1F4),
  Color(0xFFC9EBDD),
  Color(0xFF8FD6B8),
  Color(0xFF3FB68B),
  Color(0xFF1F8A63),
];

/// 1か月分の学習カレンダー（上に曜日、1行が1週間）。
///
/// 達成した日（1日の目標時間 [target] に届いた日。目標時間がなければ学習した日）は濃い緑の丸、
/// 少しだけ学習した日は薄い緑。続けて達成した日同士は線でつなぐ（今週の丸と同じデザイン）。
/// 上部の矢印で前の月にさかのぼれる。マスをタップするとその日の時間を表示する。
class StudyHeatmap extends StatefulWidget {
  const StudyHeatmap({
    super.key,
    required this.daily,
    required this.today,
    this.target,
    this.dayDetailBuilder,
  });

  final Map<DateTime, int> daily;
  final DateTime today;
  final int? target;

  /// 日付をタップしたときに、カレンダーの下に出す内容（その日の学習内容など）。
  final Widget Function(DateTime day)? dayDetailBuilder;

  @override
  State<StudyHeatmap> createState() => _StudyHeatmapState();
}

class _StudyHeatmapState extends State<StudyHeatmap> {
  static const double dot = 34;
  static const double rowHeight = 44;

  late DateTime _month = firstOfMonth(widget.today);
  DateTime? _selected;

  void _moveMonth(int delta) => setState(() {
        _month = addMonths(_month, delta);
        _selected = null;
      });

  bool _achieved(DateTime day, DateTime today) =>
      day.month == _month.month &&
      !day.isAfter(today) &&
      metTarget(widget.daily[day] ?? 0, widget.target);

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(widget.today);
    final weeks = monthWeeks(_month);
    final canNext = _month.isBefore(firstOfMonth(today));
    final selected = _selected;
    final selectedMinutes = selected == null ? 0 : widget.daily[selected] ?? 0;
    final achievedDays = [
      for (final w in weeks)
        for (var i = 0; i < 7; i++)
          if (_achieved(addDays(w, i), today)) 1
    ].length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: '前の月',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.chevron_left),
              onPressed: () => _moveMonth(-1),
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    '${_month.year}年${_month.month}月',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '合計 ${formatMinutes(monthTotal(widget.daily, _month))}',
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.muted),
                      ),
                      const Text('　', style: TextStyle(fontSize: 11)),
                      Text(
                        '達成 $achievedDays日',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: heatColors[4],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: '次の月',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.chevron_right),
              onPressed: canNext ? () => _moveMonth(1) : null,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Center(
                  child: Text(
                    weekdayJa[i],
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: i == 5
                          ? AppColors.primary
                          : (i == 6 ? AppColors.danger : AppColors.muted),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (final w in weeks)
          SizedBox(
            height: rowHeight,
            child: Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(child: _cell(addDays(w, i), i, today)),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                selected == null
                    ? 'マスをタップで日ごとの学習'
                    // 下に日ごとの一覧を出す場合は、一覧の見出しと重ならないよう省く
                    : (widget.dayDetailBuilder != null
                        ? ''
                        : '${formatDateShort(selected)}　${formatMinutes(selectedMinutes)}'),
                style: TextStyle(
                  fontSize: 12,
                  color: selected == null ? AppColors.subtle : AppColors.navy,
                  fontWeight:
                      selected == null ? FontWeight.w400 : FontWeight.w700,
                ),
              ),
            ),
            _legend(heatColors[3], '達成'),
            if (widget.target != null) _legend(heatColors[1], '途中'),
          ],
        ),
        if (selected != null && widget.dayDetailBuilder != null) ...[
          const SizedBox(height: 10),
          widget.dayDetailBuilder!(selected),
        ],
      ],
    );
  }

  Widget _legend(Color color, String label) => Padding(
        padding: const EdgeInsets.only(left: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 4),
            Text(label,
                style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          ],
        ),
      );

  Widget _cell(DateTime day, int col, DateTime today) {
    if (day.month != _month.month) return const SizedBox.shrink();

    final future = day.isAfter(today);
    final minutes = widget.daily[day] ?? 0;
    final met = _achieved(day, today);
    final partial = !met && !future && minutes > 0;
    final isToday = isSameDay(day, today);
    final isSelected = _selected != null && isSameDay(day, _selected!);
    final leftOn = col > 0 && met && _achieved(addDays(day, -1), today);
    final rightOn = col < 6 && met && _achieved(addDays(day, 1), today);

    final Color fill;
    if (met) {
      fill = heatLevel(minutes) >= 4 ? heatColors[4] : heatColors[3];
    } else if (partial) {
      fill = heatColors[1];
    } else {
      fill = future ? Colors.transparent : heatColors[0];
    }

    final circle = Container(
      width: dot,
      height: dot,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill,
        border: isSelected
            ? Border.all(color: AppColors.navy, width: 2.5)
            : (isToday
                ? Border.all(color: AppColors.primary, width: 2.5)
                : null),
      ),
      child: Text(
        '${day.day}',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: met
              ? Colors.white
              : (partial
                  ? AppColors.navy
                  : (future ? AppColors.grid : AppColors.subtle)),
        ),
      ),
    );

    final content = Stack(
      alignment: Alignment.center,
      children: [
        // 連続して達成した日をつなぐ線
        Row(
          children: [
            Expanded(
              child: Container(
                height: 6,
                color: leftOn ? heatColors[2] : Colors.transparent,
              ),
            ),
            Expanded(
              child: Container(
                height: 6,
                color: rightOn ? heatColors[2] : Colors.transparent,
              ),
            ),
          ],
        ),
        circle,
      ],
    );

    if (future) return content;
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${formatDateJa(day)} ${formatMinutes(minutes)}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _selected = isSelected ? null : day),
        child: content,
      ),
    );
  }
}

/// 今週（月〜日）の取り組みを丸で示す。続けて達成した日は線でつなぐ。
///
/// 1日の目標時間 [target] があれば、届いた日は濃い緑、学習したが届かなかった日は薄い緑。
class WeekDots extends StatelessWidget {
  const WeekDots({
    super.key,
    required this.daily,
    required this.today,
    this.target,
  });

  final Map<DateTime, int> daily;
  final DateTime today;
  final int? target;

  @override
  Widget build(BuildContext context) {
    final t = dateOnly(today);
    final start = startOfWeek(t);
    final days = [for (var i = 0; i < 7; i++) addDays(start, i)];
    int minutes(int i) => daily[days[i]] ?? 0;
    bool past(int i) => i >= 0 && i < 7 && !days[i].isAfter(t);
    bool done(int i) => past(i) && metTarget(minutes(i), target);
    bool partial(int i) => past(i) && !done(i) && minutes(i) > 0;

    return Semantics(
      label: '今週の達成日 ${[
        for (var i = 0; i < 7; i++)
          if (done(i)) '${weekdayJa[i]}曜日'
      ].join('、')}',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Column(
                children: [
                  Text(weekdayJa[i],
                      style: const TextStyle(
                          fontSize: 10, color: AppColors.muted)),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 28,
                    child: Row(
                      children: [
                        Expanded(child: _line(done(i - 1) && done(i))),
                        _dot(days[i], done(i), partial(i), t),
                        Expanded(child: _line(done(i) && done(i + 1))),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _line(bool on) => Container(
        height: 3,
        color: on ? heatColors[3] : Colors.transparent,
      );

  Widget _dot(DateTime day, bool done, bool partial, DateTime today) {
    final future = day.isAfter(today);
    final isToday = isSameDay(day, today);
    final Color fill;
    if (done) {
      fill = heatColors[3];
    } else if (partial) {
      fill = heatColors[1];
    } else {
      fill = future ? Colors.transparent : heatColors[0];
    }
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill,
        border: isToday
            ? Border.all(color: AppColors.primary, width: 2)
            : (future ? Border.all(color: AppColors.grid) : null),
      ),
      child: Text(
        '${day.day}',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: done
              ? Colors.white
              : (partial
                  ? AppColors.navy
                  : (future ? AppColors.grid : AppColors.subtle)),
        ),
      ),
    );
  }
}
