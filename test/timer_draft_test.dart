import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:study_log/logic/study_timer.dart';
import 'package:study_log/services/timer_draft_store.dart';
import 'package:study_log/ui/widgets/study_timer_panel.dart';

void main() {
  final t0 = DateTime(2024, 12, 4, 9);

  test('保存した状態から作り直すと、閉じていた間の時間も数える', () {
    final t = StudyTimer.restore(
      target: const Duration(minutes: 25),
      accumulated: const Duration(minutes: 3),
      runningSince: t0,
    );
    expect(t.isRunning, isTrue);
    expect(t.elapsed(t0.add(const Duration(minutes: 10))),
        const Duration(minutes: 13));
  });

  test('TimerDraft は JSON で保存して読み戻せる', () {
    final d = TimerDraft(
      mode: TimerMode.stopwatch,
      targetMinutes: 30,
      accumulated: const Duration(seconds: 95),
      runningSince: t0,
      analogDial: false,
      studyDate: DateTime(2024, 12, 4),
      resourceId: 3,
      goalId: 7,
      note: 'メモ',
    );
    final r = TimerDraft.fromJson(d.toJson())!;
    expect(r.mode, TimerMode.stopwatch);
    expect(r.targetMinutes, 30);
    expect(r.accumulated, const Duration(seconds: 95));
    expect(r.runningSince, t0);
    expect(r.analogDial, isFalse);
    expect(r.studyDate, DateTime(2024, 12, 4));
    expect(r.resourceId, 3);
    expect(r.goalId, 7);
    expect(r.note, 'メモ');
    expect(TimerDraft.fromJson({'mode': 'x'}), isNull);
  });

  test('ファイルに保存し、開き直すと読み込まれる。消すとなくなる', () async {
    final dir = await Directory.systemTemp.createTemp('draft');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/timer_draft.json');
    final store = await FileTimerDraftStore.open(file);
    expect(store.current, isNull);
    await store.save(TimerDraft(
      mode: TimerMode.countdown,
      targetMinutes: 25,
      accumulated: Duration.zero,
      runningSince: t0,
    ));
    final reopened = await FileTimerDraftStore.open(file);
    expect(reopened.current?.runningSince, t0);
    await reopened.clear();
    expect((await FileTimerDraftStore.open(file)).current, isNull);
  });

  test('閉じている間にタイマーが終わっていたら、音を鳴らさず終了の状態で開く', () {
    var rang = false;
    final c = StudyTimerController(
      clock: () => t0.add(const Duration(minutes: 30)),
      initialMode: TimerMode.countdown,
      onFinished: () => rang = true,
      restoredTimer: StudyTimer.restore(
        target: const Duration(minutes: 25),
        accumulated: Duration.zero,
        runningSince: t0,
      ),
    );
    addTearDown(c.dispose);
    expect(c.isFinished, isTrue);
    expect(c.isRunning, isFalse);
    expect(c.recordMinutes, 25);
    expect(rang, isFalse);
  });

  test('動作中のまま開くと計測を続ける', () {
    final c = StudyTimerController(
      clock: () => t0.add(const Duration(minutes: 10)),
      initialMode: TimerMode.stopwatch,
      restoredTimer: StudyTimer.restore(
        target: const Duration(minutes: 25),
        accumulated: const Duration(minutes: 2),
        runningSince: t0,
      ),
    );
    addTearDown(c.dispose);
    expect(c.isRunning, isTrue);
    expect(c.recordMinutes, 12);
  });
}
