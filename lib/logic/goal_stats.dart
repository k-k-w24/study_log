import '../models/models.dart';
import 'date_utils.dart';

/// 目標の振り返り用の集計（学習カレンダー・連続日数など）。Flutter 非依存。

/// 日ごとの学習分数（キーは暦日）。
Map<DateTime, int> dailyMinutes(Iterable<StudyRecord> records) {
  final map = <DateTime, int>{};
  for (final r in records) {
    final d = dateOnly(r.studyDate);
    map[d] = (map[d] ?? 0) + r.durationMinutes;
  }
  return map;
}

/// その日を「達成した日」とみなすか。1日の目標時間 [target] があればそれ以上、
/// なければ1分でも学習していれば達成。
bool metTarget(int minutes, int? target) =>
    target == null ? minutes > 0 : minutes >= target;

/// 今日まで続いている連続達成日数。今日がまだ未達成なら昨日から数える。
int currentStreak(Map<DateTime, int> daily, DateTime today, {int? target}) {
  bool ok(DateTime d) => metTarget(daily[d] ?? 0, target);
  var day = dateOnly(today);
  if (!ok(day)) day = addDays(day, -1);
  var count = 0;
  while (ok(day)) {
    count++;
    day = addDays(day, -1);
  }
  return count;
}

/// 最長の連続達成日数。
int longestStreak(Map<DateTime, int> daily, {int? target}) {
  final days = daily.entries
      .where((e) => metTarget(e.value, target))
      .map((e) => e.key)
      .toList()
    ..sort();
  var best = 0;
  var run = 0;
  DateTime? prev;
  for (final d in days) {
    run = (prev != null && daysBetween(prev, d) == 1) ? run + 1 : 1;
    if (run > best) best = run;
    prev = d;
  }
  return best;
}

/// カレンダーの色の濃さ（0〜4）。0分=0、30分未満=1、1時間未満=2、2時間未満=3、それ以上=4。
int heatLevel(int minutes) {
  if (minutes <= 0) return 0;
  if (minutes < 30) return 1;
  if (minutes < 60) return 2;
  if (minutes < 120) return 3;
  return 4;
}

/// 連続記録バッジ（連続日数 → 表示名）。
const Map<int, String> streakMilestones = {
  3: '3日',
  7: '1週間',
  14: '2週間',
  30: '30日',
  100: '100日',
};

/// まだ獲得していない次のバッジの日数（最長の連続日数 [best] より大きい最初のもの）。
/// すべて獲得済みなら null。
int? nextMilestone(int best) {
  for (final m in streakMilestones.keys) {
    if (m > best) return m;
  }
  return null;
}

/// 今週（月曜始まり）の達成日数。
int weekAchievedDays(Map<DateTime, int> daily, DateTime today, {int? target}) {
  final start = startOfWeek(today);
  var count = 0;
  for (var i = 0; i < 7; i++) {
    final d = addDays(start, i);
    if (d.isAfter(dateOnly(today))) break;
    if (metTarget(daily[d] ?? 0, target)) count++;
  }
  return count;
}

/// 1か月分のカレンダーに並べる週の初日（月曜）。[month] の1日を含む週から末日を含む週まで。
List<DateTime> monthWeeks(DateTime month) {
  final first = startOfWeek(firstOfMonth(month));
  final last = startOfWeek(endOfMonth(month));
  final n = daysBetween(first, last) ~/ 7 + 1;
  return [for (var i = 0; i < n; i++) addDays(first, 7 * i)];
}

/// [month] の合計分数。
int monthTotal(Map<DateTime, int> daily, DateTime month) => daily.entries
    .where((e) => e.key.year == month.year && e.key.month == month.month)
    .fold(0, (sum, e) => sum + e.value);
