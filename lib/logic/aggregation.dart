import '../models/models.dart';
import 'date_utils.dart';

/// 集計単位。
enum Granularity {
  day('日'),
  week('週'),
  month('月');

  const Granularity(this.label);
  final String label;
}

/// 分数を「4時間38分」の形式で表す。
String formatMinutes(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m分';
  if (m == 0) return '$h時間';
  return '$h時間$m分';
}

/// 集計の1区間（開始日・終了日とも含む）。
class Period {
  const Period(this.start, this.end);
  final DateTime start;
  final DateTime end;

  bool contains(DateTime d) => !d.isBefore(start) && !d.isAfter(end);

  @override
  bool operator ==(Object other) =>
      other is Period && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'Period(${toYmd(start)}..${toYmd(end)})';
}

/// 1画面に表示する期間の並び。
///
/// | 単位 | 1画面の範囲 | 移動幅 |
/// | 日 | 基準日を含む月曜〜日曜の7日 | 7日 |
/// | 週 | 基準日を含む週で終わる、月曜始まりの連続4週間 | 4週間 |
/// | 月 | 基準日を含む月で終わる、連続7か月 | 7か月 |
class PeriodWindow {
  PeriodWindow._(this.granularity, this.periods);

  factory PeriodWindow.forAnchor(Granularity granularity, DateTime anchor) {
    final a = dateOnly(anchor);
    switch (granularity) {
      case Granularity.day:
        final start = startOfWeek(a);
        return PeriodWindow._(
          granularity,
          List.generate(7, (i) {
            final d = addDays(start, i);
            return Period(d, d);
          }),
        );
      case Granularity.week:
        final first = addDays(startOfWeek(a), -7 * 3);
        return PeriodWindow._(
          granularity,
          List.generate(4, (i) {
            final s = addDays(first, 7 * i);
            return Period(s, addDays(s, 6));
          }),
        );
      case Granularity.month:
        final first = addMonths(a, -6);
        return PeriodWindow._(
          granularity,
          List.generate(7, (i) {
            final s = addMonths(first, i);
            return Period(s, endOfMonth(s));
          }),
        );
    }
  }

  final Granularity granularity;
  final List<Period> periods;

  DateTime get start => periods.first.start;
  DateTime get end => periods.last.end;
  int get length => periods.length;

  bool contains(DateTime d) => !d.isBefore(start) && !d.isAfter(end);

  /// 日付が属する区間の番号。範囲外なら null。
  int? indexOf(DateTime date) {
    final d = dateOnly(date);
    if (!contains(d)) return null;
    switch (granularity) {
      case Granularity.day:
        return daysBetween(start, d);
      case Granularity.week:
        return daysBetween(start, d) ~/ 7;
      case Granularity.month:
        return (d.year * 12 + d.month) - (start.year * 12 + start.month);
    }
  }

  /// [direction] が -1 なら前の画面、+1 なら次の画面。
  PeriodWindow shift(int direction) {
    switch (granularity) {
      case Granularity.day:
        return PeriodWindow.forAnchor(granularity, addDays(end, 7 * direction));
      case Granularity.week:
        return PeriodWindow.forAnchor(
            granularity, addDays(end, 28 * direction));
      case Granularity.month:
        return PeriodWindow.forAnchor(
            granularity, addMonths(end, 7 * direction));
    }
  }

  /// 単位を切り替えるときの基準日。
  /// 今日を含む画面なら今日、過去の画面なら末日を基準にする。
  DateTime anchorForSwitch(DateTime today) =>
      contains(today) ? dateOnly(today) : end;

  PeriodWindow switchTo(Granularity next, DateTime today) =>
      PeriodWindow.forAnchor(next, anchorForSwitch(today));

  /// 未来だけの画面には進めない。
  bool canGoNext(DateTime today) => end.isBefore(dateOnly(today));

  /// 「2024年04月01日〜2024年10月31日」
  String get rangeLabel =>
      '${formatDatePadded(start)}〜${formatDatePadded(end)}';

  /// グラフ横軸のラベル（改行で2行まで）。
  String axisLabel(int index) {
    final p = periods[index];
    switch (granularity) {
      case Granularity.day:
        return '${p.start.month}/${p.start.day}\n(${weekdayLabel(p.start)})';
      case Granularity.week:
        return '${p.start.month}/${p.start.day}\n〜${p.end.month}/${p.end.day}';
      case Granularity.month:
        final showYear = index == 0 || p.start.month == 1;
        return '${showYear ? '${p.start.year}年' : ''}\n${p.start.month}月';
    }
  }

  /// 内訳表の列見出し。
  String columnLabel(int index) {
    final p = periods[index];
    switch (granularity) {
      case Granularity.day:
        return '${p.start.month}/${p.start.day}(${weekdayLabel(p.start)})';
      case Granularity.week:
        return '${p.start.month}/${p.start.day}〜';
      case Granularity.month:
        return '${p.start.year}/${p.start.month}';
    }
  }

  /// 読み上げ用の区間名。
  String spokenLabel(int index) {
    final p = periods[index];
    switch (granularity) {
      case Granularity.day:
        return '${formatDateJa(p.start)}（${weekdayLabel(p.start)}曜日）';
      case Granularity.week:
        return '${formatDateJa(p.start)}から${formatDateJa(p.end)}までの週';
      case Granularity.month:
        return '${p.start.year}年${p.start.month}月';
    }
  }
}

/// 学習推移の絞り込み条件。
class TrendFilter {
  const TrendFilter({this.resourceIds = const {}, this.goalId});

  static const none = TrendFilter();

  /// 空ならすべての教材・活動。
  final Set<int> resourceIds;

  /// null ならすべての目標（目標なしの記録も含む）。
  final int? goalId;

  bool get isActive => resourceIds.isNotEmpty || goalId != null;

  bool matches(StudyRecord r) =>
      (resourceIds.isEmpty || resourceIds.contains(r.resourceId)) &&
      (goalId == null || r.goalId == goalId);
}

/// 教材を選ばずに記録した分をまとめる行（グラフ・表では灰色で表示）。
const Resource noResource = Resource(name: '教材なし', color: 0xFF9AA5B1);

/// 内訳表の1行（教材・活動ごと）。
class TrendRow {
  TrendRow(this.resource, this.minutes);
  final Resource resource;
  final List<int> minutes;
  int get total => minutes.fold(0, (a, b) => a + b);
}

/// グラフ・内訳表・合計で共有する集計結果。
class TrendResult {
  TrendResult({
    required this.window,
    required this.rows,
    required this.periodTotals,
    required this.recordCount,
  });

  final PeriodWindow window;

  /// 合計の多い順。グラフでは下から積み上げる。
  final List<TrendRow> rows;
  final List<int> periodTotals;
  final int recordCount;

  int get total => periodTotals.fold(0, (a, b) => a + b);
  bool get isEmpty => recordCount == 0;
}

/// 期間・教材・目標で記録を絞り込み、期間×教材ごとに分数を加算する。
TrendResult aggregate({
  required Iterable<StudyRecord> records,
  required Map<int, Resource> resources,
  required PeriodWindow window,
  TrendFilter filter = TrendFilter.none,
}) {
  final n = window.length;
  final perResource = <int?, List<int>>{}; // null は「教材なし」
  var count = 0;
  for (final r in records) {
    if (!filter.matches(r)) continue;
    final idx = window.indexOf(r.studyDate);
    if (idx == null) continue;
    perResource.putIfAbsent(r.resourceId, () => List.filled(n, 0))[idx] +=
        r.durationMinutes;
    count++;
  }

  final rows = perResource.entries
      .map((e) => TrendRow(
            e.key == null
                ? noResource
                : resources[e.key] ??
                    Resource(id: e.key, name: '（不明な教材）', color: 0xFF9E9E9E),
            e.value,
          ))
      .toList()
    ..sort((a, b) {
      final c = b.total.compareTo(a.total);
      return c != 0 ? c : a.resource.name.compareTo(b.resource.name);
    });

  final totals = List<int>.filled(n, 0);
  for (final row in rows) {
    for (var i = 0; i < n; i++) {
      totals[i] += row.minutes[i];
    }
  }

  return TrendResult(
    window: window,
    rows: rows,
    periodTotals: totals,
    recordCount: count,
  );
}
