import 'package:flutter_test/flutter_test.dart';
import 'package:study_log/logic/study_timer.dart';

void main() {
  final t0 = DateTime(2024, 12, 4, 9);
  DateTime at(int seconds) => t0.add(Duration(seconds: seconds));

  test('開始・一時停止・再開で経過時間を積み上げる', () {
    final t = StudyTimer();
    expect(t.hasStarted, isFalse);
    t.start(at(0));
    expect(t.elapsed(at(90)), const Duration(seconds: 90));
    t.pause(at(100));
    expect(t.elapsed(at(5000)), const Duration(seconds: 100)); // 停止中は進まない
    t.start(at(200));
    expect(t.elapsed(at(260)), const Duration(seconds: 160));
    t.reset();
    expect(t.hasStarted, isFalse);
    expect(t.elapsed(at(300)), Duration.zero);
  });

  test('画面の更新が止まっても（バックグラウンドでも）時刻の差で正しく計る', () {
    final t = StudyTimer()..start(at(0));
    expect(t.elapsed(at(3600 + 5)), const Duration(hours: 1, seconds: 5));
  });

  test('タイマー: 残り時間と終了', () {
    final t = StudyTimer(target: const Duration(minutes: 1))..start(at(0));
    expect(t.remaining(at(20)), const Duration(seconds: 40));
    expect(t.isFinished(at(59)), isFalse);
    expect(t.isFinished(at(60)), isTrue);
    expect(t.remaining(at(90)), Duration.zero);
    t.finish();
    expect(t.elapsed(at(500)), const Duration(minutes: 1));
  });

  test('設定時間は1〜1440分', () {
    final t = StudyTimer(target: const Duration(minutes: 3));
    t.adjustTarget(-5);
    expect(t.target.inMinutes, 1);
    t.adjustTarget(5);
    expect(t.target.inMinutes, 6);
    t.target = const Duration(minutes: 1438);
    t.adjustTarget(5);
    expect(t.target.inMinutes, 1440);
  });

  test('記録する分数は四捨五入し、1秒以上なら最低1分', () {
    expect(minutesForRecord(Duration.zero), 0);
    expect(minutesForRecord(const Duration(seconds: 10)), 1);
    expect(minutesForRecord(const Duration(seconds: 89)), 1);
    expect(minutesForRecord(const Duration(seconds: 90)), 2);
    expect(minutesForRecord(const Duration(hours: 30)), 1440);
  });

  test('アナログ文字盤の角度から分数（60分で1周）', () {
    const pi = 3.141592653589793;
    expect(dialMinutesFromAngle(pi / 2, current: 25), 15); // 3時の位置
    expect(dialMinutesFromAngle(pi, current: 25), 30);
    expect(dialMinutesFromAngle(pi * 3 / 2, current: 25), 45);
    expect(dialMinutesFromAngle(2 * pi * 25.4 / 60, current: 25), 25);
    // 真上付近は直前の設定に近い側
    expect(dialMinutesFromAngle(0.01, current: 55), 60);
    expect(dialMinutesFromAngle(0.01, current: 3), 1);
  });

  test('時計表示', () {
    expect(formatClock(Duration.zero), '00:00:00');
    expect(formatClock(const Duration(hours: 1, minutes: 2, seconds: 3)),
        '01:02:03');
  });
}
