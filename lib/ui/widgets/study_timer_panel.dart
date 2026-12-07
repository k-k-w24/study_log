import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';

import '../../logic/aggregation.dart';
import '../../logic/study_timer.dart';
import '../../models/models.dart';
import '../theme.dart';
import 'analog_timer_dial.dart';
import 'common.dart';

/// 記録入力画面のストップウォッチ・タイマーの状態。画面表示の更新だけを1秒ごとに行う。
class StudyTimerController extends ChangeNotifier {
  StudyTimerController({
    DateTime Function()? clock,
    this.onFinished,
    TimerMode initialMode = TimerMode.manual,
    StudyTimer? restoredTimer,
    bool finished = false,
    bool analogDial = true,
  })  : _clock = clock ?? _systemNow,
        _mode = initialMode,
        timer = restoredTimer ?? StudyTimer(),
        _finished = finished,
        _analogDial = analogDial {
    // 保存しておいた計測を続ける。閉じている間に時間になっていたら、
    // 音を鳴らさずに終了の状態にする（通知はすでに届いている）。
    if (timer.isRunning) {
      if (_mode == TimerMode.countdown && timer.isFinished(_now)) {
        timer.finish();
        _finished = true;
      } else {
        _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      }
    }
  }

  static DateTime _systemNow() => clock.now();

  final DateTime Function() _clock;

  /// タイマーが0になったとき（音・振動などの通知用）。
  final VoidCallback? onFinished;

  final StudyTimer timer;
  TimerMode _mode;
  bool _finished;
  Timer? _ticker;

  TimerMode get mode => _mode;
  bool get isRunning => timer.isRunning;
  bool get hasStarted => timer.hasStarted;
  bool get isFinished => _finished;
  DateTime get _now => _clock();

  Duration get elapsed => timer.elapsed(_now);

  /// 表示する時間（タイマーは残り時間）。
  Duration get display =>
      _mode == TimerMode.countdown ? timer.remaining(_now) : elapsed;

  /// 記録する分数。手動入力または未計測なら 0。
  int get recordMinutes =>
      _mode == TimerMode.manual ? 0 : minutesForRecord(elapsed);

  void setMode(TimerMode mode) {
    if (mode == _mode) return;
    _stopTicker();
    timer.reset();
    _finished = false;
    _mode = mode;
    notifyListeners();
  }

  void start() {
    if (_finished) return;
    timer.start(_now);
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    notifyListeners();
  }

  void pause() {
    timer.pause(_now);
    _stopTicker();
    notifyListeners();
  }

  void reset() {
    _stopTicker();
    timer.reset();
    _finished = false;
    notifyListeners();
  }

  void adjustTarget(int deltaMinutes) {
    if (hasStarted) return;
    timer.adjustTarget(deltaMinutes);
    notifyListeners();
  }

  void setTargetMinutes(int minutes) {
    if (hasStarted || minutes == timer.target.inMinutes) return;
    timer.setTargetMinutes(minutes);
    notifyListeners();
  }

  /// タイマーの表示。既定はアナログ（機械式タイマー風の文字盤）。
  bool _analogDial;
  bool get analogDial => _analogDial;

  void toggleDialStyle() {
    _analogDial = !_analogDial;
    notifyListeners();
  }

  void _tick() {
    if (_mode == TimerMode.countdown && timer.isFinished(_now)) {
      timer.finish();
      _stopTicker();
      _finished = true;
      onFinished?.call();
    }
    notifyListeners();
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  void dispose() {
    _stopTicker();
    super.dispose();
  }
}

/// 日付の前に置く計測パネル（手動入力・ストップウォッチ・タイマー）。
class StudyTimerPanel extends StatelessWidget {
  const StudyTimerPanel({
    super.key,
    required this.controller,
    required this.resource,
  });

  final StudyTimerController controller;

  /// 選択中の教材・活動（画像の表示用）。
  final Resource? resource;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final mode = controller.mode;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<TimerMode>(
              showSelectedIcon: false,
              style: ButtonStyle(
                backgroundColor: MaterialStateProperty.resolveWith((s) =>
                    s.contains(MaterialState.selected)
                        ? AppColors.surface
                        : AppColors.grid.withOpacity(0.6)),
                foregroundColor: MaterialStateProperty.resolveWith((s) =>
                    s.contains(MaterialState.selected)
                        ? AppColors.navy
                        : AppColors.muted),
              ),
              segments: [
                for (final m in TimerMode.values)
                  ButtonSegment(
                    value: m,
                    // 狭い画面でも1行に収める
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(m.label, maxLines: 1, softWrap: false),
                    ),
                  ),
              ],
              selected: {mode},
              onSelectionChanged: (s) => controller.setMode(s.first),
            ),
            if (mode != TimerMode.manual) ...[
              const SizedBox(height: 12),
              _MeasureCard(controller: controller, resource: resource),
            ],
          ],
        );
      },
    );
  }
}

class _MeasureCard extends StatelessWidget {
  const _MeasureCard({required this.controller, required this.resource});

  final StudyTimerController controller;
  final Resource? resource;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final countdown = c.mode == TimerMode.countdown;
    final analog = countdown && c.analogDial;
    final clock = formatClock(c.display);

    final String caption;
    if (countdown) {
      caption = c.isFinished
          ? '時間になりました。お疲れさまでした！'
          : '設定 ${formatMinutes(c.timer.target.inMinutes)}';
    } else {
      caption = c.hasStarted ? '記録する時間: ${formatMinutes(c.recordMinutes)}' : '';
    }
    final captionStyle = TextStyle(
      fontSize: 12,
      color: c.isFinished ? AppColors.primary : AppColors.muted,
      fontWeight: c.isFinished ? FontWeight.w700 : FontWeight.w400,
    );

    final startLabel =
        c.isRunning ? '一時停止' : (c.hasStarted && !c.isFinished ? '再開' : 'スタート');

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (countdown)
              _TimerHeader(controller: c, resource: resource)
            else
              const SizedBox(height: 8),
            if (analog) ...[
              LayoutBuilder(
                builder: (context, constraints) => Center(
                  child: AnalogTimerDial(
                    size: math.min(constraints.maxWidth, 260),
                    remaining: c.display,
                    target: c.timer.target,
                    onSetMinutes: c.hasStarted ? null : c.setTargetMinutes,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Semantics(
                liveRegion: c.isFinished,
                excludeSemantics: true,
                label: '残り時間 $clock',
                child: Text(
                  clock,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: c.isFinished ? AppColors.primary : AppColors.navy,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Text(
                c.hasStarted || c.isFinished ? caption : '$caption（文字盤をなぞって設定）',
                textAlign: TextAlign.center,
                style: captionStyle,
              ),
            ] else
              _DigitalRow(
                controller: c,
                resource: resource,
                clock: clock,
                caption: caption,
                captionStyle: captionStyle,
                showAvatar: !countdown,
              ),
            if (countdown && !c.hasStarted) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  for (final d in const [-5, -1, 1, 5]) ...[
                    if (d != -5) const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size.fromHeight(40),
                        ),
                        onPressed: () => c.adjustTarget(d),
                        child: Text(d < 0 ? '−${-d}分' : '+$d分'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed:
                  c.isFinished ? null : (c.isRunning ? c.pause : c.start),
              icon: Icon(c.isRunning ? Icons.pause : Icons.play_arrow),
              label: Text(startLabel),
            ),
            TextButton(
              onPressed: c.hasStarted ? c.reset : null,
              child: const Text('リセット'),
            ),
          ],
        ),
      ),
    );
  }
}

/// タイマーの見出し行（選択中の教材と、アナログ／デジタルの切替）。
class _TimerHeader extends StatelessWidget {
  const _TimerHeader({required this.controller, required this.resource});

  final StudyTimerController controller;
  final Resource? resource;

  @override
  Widget build(BuildContext context) {
    final r = resource;
    return Row(
      children: [
        if (r != null) ...[
          ResourceAvatar(resource: r, width: 30, height: 40),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Text(
            r?.name ?? '教材・活動を選んでください',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              color: r == null ? AppColors.subtle : AppColors.navy,
            ),
          ),
        ),
        TextButton.icon(
          onPressed: controller.toggleDialStyle,
          icon: Icon(
            controller.analogDial ? Icons.pin_outlined : Icons.timer_outlined,
            size: 18,
          ),
          label: Text(controller.analogDial ? 'デジタル表示' : 'アナログ表示'),
        ),
      ],
    );
  }
}

/// デジタル表示（ストップウォッチ、またはタイマーのデジタル版）。
class _DigitalRow extends StatelessWidget {
  const _DigitalRow({
    required this.controller,
    required this.resource,
    required this.clock,
    required this.caption,
    required this.captionStyle,
    required this.showAvatar,
  });

  final StudyTimerController controller;
  final Resource? resource;
  final String clock;
  final String caption;
  final TextStyle captionStyle;
  final bool showAvatar;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final countdown = c.mode == TimerMode.countdown;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          if (showAvatar) ...[
            resource == null
                ? Container(
                    width: 72,
                    height: 96,
                    decoration: BoxDecoration(
                      color: AppColors.grid,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.menu_book_outlined,
                        color: AppColors.subtle, size: 32),
                  )
                : ResourceAvatar(resource: resource!, width: 72, height: 96),
            const SizedBox(width: 16),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: showAvatar
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.center,
              children: [
                Semantics(
                  liveRegion: c.isFinished,
                  label: countdown ? '残り時間 $clock' : '経過時間 $clock',
                  excludeSemantics: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      clock,
                      style: TextStyle(
                        fontSize: showAvatar ? 44 : 56,
                        fontWeight: FontWeight.w500,
                        color:
                            c.isFinished ? AppColors.primary : AppColors.navy,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(caption,
                    textAlign: showAvatar ? TextAlign.end : TextAlign.center,
                    style: captionStyle),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
