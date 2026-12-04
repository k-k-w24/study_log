/// 日付（時刻なし）を扱うユーティリティ。
///
/// 学習日はローカル暦の `YYYY-MM-DD` として扱う。夏時間などの影響を受けないよう、
/// 内部では UTC の 0 時を「暦日」として表現する。
library;

DateTime dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// 端末のローカル時刻から今日の暦日を求める。
DateTime todayFrom(DateTime localNow) => dateOnly(localNow);

String _two(int v) => v.toString().padLeft(2, '0');

String toYmd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

DateTime parseYmd(String s) {
  final parts = s.split('-');
  if (parts.length != 3) {
    throw FormatException('Invalid date: $s');
  }
  return DateTime.utc(
      int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
}

DateTime addDays(DateTime d, int days) =>
    DateTime.utc(d.year, d.month, d.day + days);

/// 月曜始まりの週の初日。
DateTime startOfWeek(DateTime d) => addDays(dateOnly(d), -(d.weekday - 1));

DateTime firstOfMonth(DateTime d) => DateTime.utc(d.year, d.month, 1);

DateTime addMonths(DateTime d, int months) =>
    DateTime.utc(d.year, d.month + months, 1);

DateTime endOfMonth(DateTime d) => DateTime.utc(d.year, d.month + 1, 0);

int daysBetween(DateTime from, DateTime to) =>
    dateOnly(to).difference(dateOnly(from)).inDays;

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

const List<String> weekdayJa = ['月', '火', '水', '木', '金', '土', '日'];

String weekdayLabel(DateTime d) => weekdayJa[d.weekday - 1];

/// 2024/5/1(水)
String formatDateShort(DateTime d) =>
    '${d.year}/${d.month}/${d.day}(${weekdayLabel(d)})';

/// 2024年5月1日
String formatDateJa(DateTime d) => '${d.year}年${d.month}月${d.day}日';

/// 2024年05月01日
String formatDatePadded(DateTime d) =>
    '${d.year}年${_two(d.month)}月${_two(d.day)}日';
