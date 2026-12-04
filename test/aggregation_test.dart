import 'package:flutter_test/flutter_test.dart';
import 'package:study_log/logic/aggregation.dart';
import 'package:study_log/logic/date_utils.dart';
import 'package:study_log/models/models.dart';

DateTime d(int y, int m, int day) => DateTime.utc(y, m, day);

StudyRecord rec(int id, DateTime date, int minutes, int resourceId,
        {int? goalId}) =>
    StudyRecord(
      id: id,
      studyDate: date,
      durationMinutes: minutes,
      resourceId: resourceId,
      goalId: goalId,
      createdAt: DateTime(2024),
      updatedAt: DateTime(2024),
    );

final resources = {
  1: const Resource(id: 1, name: 'Dart公式ドキュメント', color: 0xFFE5484D),
  2: const Resource(id: 2, name: 'Flutter UI実装', color: 0xFFF5B700),
  3: const Resource(id: 3, name: '個人開発', color: 0xFF12A594),
};

void main() {
  group('formatMinutes', () {
    test('時間と分の形式', () {
      expect(formatMinutes(278), '4時間38分');
      expect(formatMinutes(45), '45分');
      expect(formatMinutes(0), '0分');
      expect(formatMinutes(120), '2時間');
      expect(formatMinutes(1440), '24時間');
    });
  });

  group('217分・45分・16分の月集計', () {
    final records = [
      rec(1, d(2024, 5, 3), 217, 1),
      rec(2, d(2024, 5, 18), 45, 2),
      rec(3, d(2024, 5, 31), 16, 3),
    ];

    test('月の合計が278分（4時間38分）で、表とグラフの内訳が一致する', () {
      final window = PeriodWindow.forAnchor(Granularity.month, d(2024, 10, 31));
      expect(window.start, d(2024, 4, 1));
      expect(window.end, d(2024, 10, 31));
      expect(window.rangeLabel, '2024年04月01日〜2024年10月31日');

      final result =
          aggregate(records: records, resources: resources, window: window);
      final may = window.indexOf(d(2024, 5, 1))!;
      expect(may, 1);
      expect(result.total, 278);
      expect(formatMinutes(result.periodTotals[may]), '4時間38分');

      // 行（表）を合計すると列合計（グラフの棒）と一致する
      for (var i = 0; i < window.length; i++) {
        final sum = result.rows.fold(0, (s, r) => s + r.minutes[i]);
        expect(sum, result.periodTotals[i]);
      }
      expect(result.rows.map((r) => r.resource.id), [1, 2, 3]);
      expect(result.rows.map((r) => r.minutes[may]), [217, 45, 16]);

      // 記録のない月も 0 として軸に残る
      expect(result.periodTotals, [0, 278, 0, 0, 0, 0, 0]);
    });

    test('教材の絞り込みはグラフ・表・合計に同じく適用される', () {
      final window = PeriodWindow.forAnchor(Granularity.month, d(2024, 5, 31));
      final result = aggregate(
        records: records,
        resources: resources,
        window: window,
        filter: const TrendFilter(resourceIds: {1, 3}),
      );
      expect(result.total, 233);
      expect(result.rows.map((r) => r.resource.id), [1, 3]);
    });
  });

  group('期間の範囲', () {
    test('日: 月曜から日曜の7日、7日ずつ移動', () {
      // 2024-12-04 は水曜日
      final w = PeriodWindow.forAnchor(Granularity.day, d(2024, 12, 4));
      expect(w.start, d(2024, 12, 2));
      expect(w.end, d(2024, 12, 8));
      expect(w.length, 7);
      expect(w.start.weekday, DateTime.monday);
      final prev = w.shift(-1);
      expect(prev.start, d(2024, 11, 25));
      expect(prev.end, d(2024, 12, 1));
    });

    test('日: 年末をまたぐ週', () {
      final w = PeriodWindow.forAnchor(Granularity.day, d(2025, 1, 1));
      expect(w.start, d(2024, 12, 30));
      expect(w.end, d(2025, 1, 5));
      expect(w.indexOf(d(2024, 12, 31)), 1);
      expect(w.indexOf(d(2025, 1, 5)), 6);
      expect(w.indexOf(d(2025, 1, 6)), isNull);
    });

    test('週: 月曜始まりの連続4週間、4週間ずつ移動、月末をまたぐ', () {
      final w = PeriodWindow.forAnchor(Granularity.week, d(2024, 12, 4));
      expect(w.length, 4);
      expect(w.start, d(2024, 11, 11));
      expect(w.end, d(2024, 12, 8));
      for (final p in w.periods) {
        expect(p.start.weekday, DateTime.monday);
        expect(daysBetween(p.start, p.end), 6);
      }
      // 11/25〜12/1 の週は月末をまたぐ
      expect(w.indexOf(d(2024, 11, 30)), 2);
      expect(w.indexOf(d(2024, 12, 1)), 2);
      expect(w.indexOf(d(2024, 12, 2)), 3);

      final prev = w.shift(-1);
      expect(prev.end, d(2024, 11, 10));
      expect(daysBetween(prev.start, w.start), 28);
    });

    test('月: 暦月で連続7か月、7か月ずつ移動、年末をまたぐ', () {
      final w = PeriodWindow.forAnchor(Granularity.month, d(2025, 2, 10));
      expect(w.start, d(2024, 8, 1));
      expect(w.end, d(2025, 2, 28));
      expect(w.periods.map((p) => p.start.month), [8, 9, 10, 11, 12, 1, 2]);
      expect(w.indexOf(d(2024, 12, 31)), 4);
      expect(w.indexOf(d(2025, 1, 1)), 5);

      final prev = w.shift(-1);
      expect(prev.start, d(2024, 1, 1));
      expect(prev.end, d(2024, 7, 31));
      final next = prev.shift(1);
      expect(next.start, w.start);
      expect(next.end, w.end);
    });

    test('うるう年の2月末', () {
      final w = PeriodWindow.forAnchor(Granularity.month, d(2024, 2, 29));
      expect(w.end, d(2024, 2, 29));
    });

    test('単位切替: 今日を含む画面では今日、過去の画面では末日を基準にする', () {
      final today = d(2024, 12, 4);
      final current = PeriodWindow.forAnchor(Granularity.day, today);
      final toMonth = current.switchTo(Granularity.month, today);
      expect(toMonth.end, d(2024, 12, 31));

      final past = current.shift(-1).shift(-1); // 11/18〜11/24
      expect(past.end, d(2024, 11, 24));
      final pastWeeks = past.switchTo(Granularity.week, today);
      expect(pastWeeks.end, d(2024, 11, 24));
      final pastMonths = past.switchTo(Granularity.month, today);
      expect(pastMonths.end, d(2024, 11, 30));

      final backToDay = pastMonths.switchTo(Granularity.day, today);
      expect(backToDay.contains(d(2024, 11, 30)), isTrue);
    });

    test('今日を含む画面より先へは進めない', () {
      final today = d(2024, 12, 4);
      final current = PeriodWindow.forAnchor(Granularity.week, today);
      expect(current.canGoNext(today), isFalse);
      expect(current.shift(-1).canGoNext(today), isTrue);
    });
  });

  group('絞り込み・アーカイブ・空の期間', () {
    final records = [
      rec(1, d(2024, 12, 2), 30, 1, goalId: 10),
      rec(2, d(2024, 12, 3), 60, 2, goalId: 11),
      rec(3, d(2024, 12, 3), 20, 1),
    ];
    final window = PeriodWindow.forAnchor(Granularity.day, d(2024, 12, 4));

    test('目標で絞り込む', () {
      final r = aggregate(
        records: records,
        resources: resources,
        window: window,
        filter: const TrendFilter(goalId: 10),
      );
      expect(r.total, 30);
      expect(r.recordCount, 1);
    });

    test('教材と目標を組み合わせ、該当がなければ空', () {
      final r = aggregate(
        records: records,
        resources: resources,
        window: window,
        filter: const TrendFilter(resourceIds: {2}, goalId: 10),
      );
      expect(r.isEmpty, isTrue);
      expect(r.total, 0);
      expect(r.periodTotals, List.filled(7, 0));
    });

    test('アーカイブした教材の過去分も集計される', () {
      final archived = {
        ...resources,
        1: resources[1]!.copyWith(archivedAt: DateTime(2024, 12, 4)),
      };
      final r =
          aggregate(records: records, resources: archived, window: window);
      expect(r.total, 110);
      final row = r.rows.firstWhere((row) => row.resource.id == 1);
      expect(row.resource.isArchived, isTrue);
      expect(row.total, 50);
    });

    test('教材なしの記録は「教材なし」の行にまとまり、教材で絞り込むと除かれる', () {
      final withNone = [
        ...records,
        StudyRecord(
          id: 9,
          studyDate: d(2024, 12, 4),
          durationMinutes: 25,
          createdAt: DateTime(2024),
          updatedAt: DateTime(2024),
        ),
      ];
      final r =
          aggregate(records: withNone, resources: resources, window: window);
      expect(r.total, 135);
      final none = r.rows.singleWhere((row) => row.resource.id == null);
      expect(none.resource.name, '教材なし');
      expect(none.minutes[2], 25);

      final filtered = aggregate(
        records: withNone,
        resources: resources,
        window: window,
        filter: const TrendFilter(resourceIds: {1}),
      );
      expect(filtered.total, 50);
    });

    test('記録ゼロの期間でも7日分の列がある', () {
      final r = aggregate(
        records: records,
        resources: resources,
        window: window.shift(-1),
      );
      expect(r.isEmpty, isTrue);
      expect(r.periodTotals.length, 7);
    });
  });

  group('ラベル', () {
    test('月の横軸は年初と先頭に年を表示', () {
      final w = PeriodWindow.forAnchor(Granularity.month, d(2025, 2, 1));
      expect(w.axisLabel(0), '2024年\n8月');
      expect(w.axisLabel(1), '\n9月');
      expect(w.axisLabel(5), '2025年\n1月');
      expect(w.columnLabel(5), '2025/1');
    });

    test('日の列見出しと読み上げ', () {
      final w = PeriodWindow.forAnchor(Granularity.day, d(2024, 12, 4));
      expect(w.columnLabel(2), '12/4(水)');
      expect(w.spokenLabel(2), '2024年12月4日（水曜日）');
    });
  });
}
