import 'package:flutter_test/flutter_test.dart';
import 'package:study_log/logic/goal_stats.dart';
import 'package:study_log/models/models.dart';

DateTime d(int m, int day) => DateTime.utc(2024, m, day);

StudyRecord rec(DateTime date, int minutes) => StudyRecord(
      studyDate: date,
      durationMinutes: minutes,
      createdAt: date,
      updatedAt: date,
    );

void main() {
  test('日ごとの分数を合計する', () {
    final daily = dailyMinutes([
      rec(d(12, 1), 30),
      rec(d(12, 1), 15),
      rec(d(12, 3), 60),
    ]);
    expect(daily[d(12, 1)], 45);
    expect(daily[d(12, 3)], 60);
    expect(daily[d(12, 2)], isNull);
  });

  test('連続日数: 今日まで／今日未学習なら昨日まで', () {
    final daily = {d(12, 2): 10, d(12, 3): 20, d(12, 4): 5, d(11, 30): 10};
    expect(currentStreak(daily, d(12, 4)), 3);
    expect(currentStreak(daily, d(12, 5)), 3); // 今日まだ0分
    expect(currentStreak(daily, d(12, 7)), 0); // 途切れた
  });

  test('最長の連続日数（月をまたぐ）', () {
    final daily = {
      d(11, 29): 10,
      d(11, 30): 10,
      d(12, 1): 10,
      d(12, 2): 10,
      d(12, 5): 10,
      d(12, 6): 0,
    };
    expect(longestStreak(daily), 4);
    expect(longestStreak({}), 0);
  });

  test('色の濃さの段階', () {
    expect(heatLevel(0), 0);
    expect(heatLevel(1), 1);
    expect(heatLevel(29), 1);
    expect(heatLevel(30), 2);
    expect(heatLevel(60), 3);
    expect(heatLevel(119), 3);
    expect(heatLevel(120), 4);
  });

  test('1か月分の週: 1日を含む週から末日を含む週まで（月曜始まり）', () {
    // 2024年12月: 1日は日曜、31日は火曜 → 11/25〜12/30 の6週
    final w = monthWeeks(d(12, 15));
    expect(w.first, d(11, 25));
    expect(w.last, d(12, 30));
    expect(w.length, 6);
    expect(w.every((x) => x.weekday == DateTime.monday), isTrue);

    // 2024年4月: 1日は月曜、30日は火曜 → 5週
    expect(monthWeeks(d(4, 10)).length, 5);
  });

  test('月の合計', () {
    final daily = {d(11, 30): 10, d(12, 1): 20, d(12, 31): 30};
    expect(monthTotal(daily, d(12, 1)), 50);
    expect(monthTotal(daily, d(11, 1)), 10);
  });

  group('習慣の目標', () {
    test('1日の目標時間があれば、その時間に届いた日だけを達成とする', () {
      expect(metTarget(10, null), isTrue);
      expect(metTarget(0, null), isFalse);
      expect(metTarget(14, 15), isFalse);
      expect(metTarget(15, 15), isTrue);
    });

    test('連続日数は目標時間に届いた日で数える', () {
      // 12/2: 20分, 12/3: 10分（未達）, 12/4: 30分
      final daily = {d(12, 2): 20, d(12, 3): 10, d(12, 4): 30};
      expect(currentStreak(daily, d(12, 4)), 3); // 目標なしなら3日連続
      expect(currentStreak(daily, d(12, 4), target: 15), 1);
      expect(longestStreak(daily, target: 15), 1);
      expect(longestStreak(daily, target: 5), 3);
    });

    test('今週の達成日数（未来の日は数えない）', () {
      // 2024/12/2(月)〜 今日は12/4(水)
      final daily = {d(12, 1): 60, d(12, 2): 20, d(12, 3): 10, d(12, 4): 15};
      expect(weekAchievedDays(daily, d(12, 4)), 3);
      expect(weekAchievedDays(daily, d(12, 4), target: 15), 2);
    });

    test('表示ラベル', () {
      String? label(int? days, int? minutes) => habitLabel(
          Goal(title: 'x', daysPerWeek: days, dailyTargetMinutes: minutes));
      expect(label(7, 15), '毎日 15分');
      expect(label(3, 60), '週3日 1時間');
      expect(label(5, null), '週5日');
      expect(label(null, 90), '1日1時間30分');
      expect(label(null, null), isNull);
    });
  });
}
