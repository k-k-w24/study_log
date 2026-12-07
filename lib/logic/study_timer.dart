/// 記録入力のストップウォッチ・タイマーの計測ロジック（Flutter 非依存）。
///
/// 経過時間は「止めるまでに積み上げた時間 + 動作中なら開始時刻からの差」で求める。
/// 画面の更新間隔やアプリのバックグラウンド化に左右されない。
library;

import 'validation.dart';

enum TimerMode {
  manual('手動入力'),
  stopwatch('ストップウォッチ'),
  countdown('タイマー');

  const TimerMode(this.label);
  final String label;
}

class StudyTimer {
  StudyTimer({this.target = const Duration(minutes: 25)});

  /// タイマー（カウントダウン）の設定時間。
  Duration target;

  /// 保存しておいた状態から作り直す（アプリを閉じても計測を続けるため）。
  StudyTimer.restore({
    required this.target,
    required Duration accumulated,
    DateTime? runningSince,
  })  : _accumulated = accumulated,
        _runningSince = runningSince;

  Duration _accumulated = Duration.zero;
  DateTime? _runningSince;

  /// 止めるまでに積み上げた時間（保存用）。
  Duration get accumulated => _accumulated;

  /// 動作中なら開始（再開）した時刻（保存用）。
  DateTime? get runningSince => _runningSince;

  bool get isRunning => _runningSince != null;

  /// 一度でも動かしたか（リセットで戻る）。
  bool get hasStarted => isRunning || _accumulated > Duration.zero;

  Duration elapsed(DateTime now) {
    final since = _runningSince;
    return since == null ? _accumulated : _accumulated + now.difference(since);
  }

  /// タイマーの残り時間（0未満にはしない）。
  Duration remaining(DateTime now) {
    final r = target - elapsed(now);
    return r.isNegative ? Duration.zero : r;
  }

  bool isFinished(DateTime now) => elapsed(now) >= target;

  void start(DateTime now) {
    _runningSince ??= now;
  }

  void pause(DateTime now) {
    final since = _runningSince;
    if (since == null) return;
    _accumulated += now.difference(since);
    _runningSince = null;
  }

  /// タイマーの終了時に、経過時間を設定時間ちょうどにして止める。
  void finish() {
    _accumulated = target;
    _runningSince = null;
  }

  void reset() {
    _accumulated = Duration.zero;
    _runningSince = null;
  }

  /// 設定時間を分単位で増減する（1〜1,440分）。動かす前だけ変更できる。
  void adjustTarget(int deltaMinutes) =>
      setTargetMinutes(target.inMinutes + deltaMinutes);

  void setTargetMinutes(int minutes) {
    target = Duration(
        minutes: minutes.clamp(minDurationMinutes, maxDurationMinutes));
  }
}

/// アナログ文字盤（60分で1周）の角度から分数を求める。
///
/// [angle] は真上を0とした時計回りのラジアン。1分単位に丸め、真上付近は
/// 直前の設定に近い方（1分または60分）にする。
int dialMinutesFromAngle(double angle, {required int current}) {
  const fullTurn = 6.283185307179586;
  final a = angle % fullTurn;
  final m = (a / fullTurn * 60).round();
  if (m == 0 || m == 60) return current > 30 ? 60 : 1;
  return m;
}

/// 記録する分数。分未満は四捨五入（30秒以上で切り上げ）し、1〜1,440分に収める。
/// 1秒も計測していなければ 0。
int minutesForRecord(Duration elapsed) {
  if (elapsed.inSeconds <= 0) return 0;
  final m = (elapsed.inSeconds + 30) ~/ 60;
  return m.clamp(minDurationMinutes, maxDurationMinutes);
}

/// 00:00:00 形式。
String formatClock(Duration d) {
  final s = d.inSeconds;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(s ~/ 3600)}:${two(s % 3600 ~/ 60)}:${two(s % 60)}';
}
