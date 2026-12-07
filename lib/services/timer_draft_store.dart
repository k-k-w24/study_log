import 'dart:convert';
import 'dart:io';

import '../logic/study_timer.dart';

/// 計測中の記録（新規追加画面の入力途中の内容）。
///
/// アプリを閉じたり、OS に終了されたりしても計測を続けられるように保存する。
/// 動作中のタイマーは「開始時刻」を持つので、閉じている間の時間もそのまま数える。
class TimerDraft {
  const TimerDraft({
    required this.mode,
    required this.targetMinutes,
    required this.accumulated,
    this.runningSince,
    this.finished = false,
    this.analogDial = true,
    this.studyDate,
    this.resourceId,
    this.goalId,
    this.note = '',
  });

  final TimerMode mode;
  final int targetMinutes;
  final Duration accumulated;
  final DateTime? runningSince;
  final bool finished;
  final bool analogDial;
  final DateTime? studyDate;
  final int? resourceId;
  final int? goalId;
  final String note;

  Map<String, Object?> toJson() => {
        'mode': mode.name,
        'targetMinutes': targetMinutes,
        'accumulatedMs': accumulated.inMilliseconds,
        'runningSinceMs': runningSince?.millisecondsSinceEpoch,
        'finished': finished,
        'analogDial': analogDial,
        'studyDate': studyDate == null
            ? null
            : DateTime.utc(studyDate!.year, studyDate!.month, studyDate!.day)
                .millisecondsSinceEpoch,
        'resourceId': resourceId,
        'goalId': goalId,
        'note': note,
      };

  /// 壊れた内容なら null。
  static TimerDraft? fromJson(Object? json) {
    if (json is! Map) return null;
    try {
      final mode = TimerMode.values
          .firstWhere((m) => m.name == json['mode'], orElse: () => TimerMode.countdown);
      final running = json['runningSinceMs'] as int?;
      final date = json['studyDate'] as int?;
      final dateUtc = date == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(date, isUtc: true);
      return TimerDraft(
        mode: mode,
        targetMinutes: json['targetMinutes'] as int,
        accumulated: Duration(milliseconds: json['accumulatedMs'] as int),
        runningSince: running == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(running),
        finished: json['finished'] as bool? ?? false,
        analogDial: json['analogDial'] as bool? ?? true,
        studyDate: dateUtc == null
            ? null
            : DateTime(dateUtc.year, dateUtc.month, dateUtc.day),
        resourceId: json['resourceId'] as int?,
        goalId: json['goalId'] as int?,
        note: json['note'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}

/// 計測中の記録の保存先。[current] は起動時に読み込んでおき、同期的に参照できる。
abstract class TimerDraftStore {
  TimerDraft? get current;
  Future<void> save(TimerDraft draft);
  Future<void> clear();
}

/// メモリだけに持つ実装（テスト用・既定）。
class MemoryTimerDraftStore implements TimerDraftStore {
  MemoryTimerDraftStore([this._current]);

  TimerDraft? _current;

  @override
  TimerDraft? get current => _current;

  @override
  Future<void> save(TimerDraft draft) async => _current = draft;

  @override
  Future<void> clear() async => _current = null;
}

/// JSON ファイルに保存する実装。
class FileTimerDraftStore implements TimerDraftStore {
  FileTimerDraftStore._(this._file, this._current);

  final File _file;
  TimerDraft? _current;

  /// 書き込みを順番に行う（古い内容で上書きしないように）。
  Future<void> _pending = Future.value();

  static Future<FileTimerDraftStore> open(File file) async {
    TimerDraft? draft;
    try {
      if (await file.exists()) {
        draft = TimerDraft.fromJson(jsonDecode(await file.readAsString()));
      }
    } catch (_) {}
    return FileTimerDraftStore._(file, draft);
  }

  @override
  TimerDraft? get current => _current;

  @override
  Future<void> save(TimerDraft draft) {
    _current = draft;
    final text = jsonEncode(draft.toJson());
    return _enqueue(() async {
      await _file.parent.create(recursive: true);
      await _file.writeAsString(text, flush: true);
    });
  }

  @override
  Future<void> clear() {
    _current = null;
    return _enqueue(() async {
      if (await _file.exists()) await _file.delete();
    });
  }

  Future<void> _enqueue(Future<void> Function() action) =>
      _pending = _pending.then((_) => action()).catchError((_) {});
}

/// アプリ全体で使う保存先。main で [FileTimerDraftStore] に差し替える。
TimerDraftStore timerDraftStore = MemoryTimerDraftStore();
