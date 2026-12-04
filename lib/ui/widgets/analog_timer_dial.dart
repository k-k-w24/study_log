import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../../logic/aggregation.dart';
import '../../logic/study_timer.dart';
import '../theme.dart';

/// 機械式キッチンタイマー風の文字盤（60分で1周）。
///
/// 残り時間を赤い扇形で表し、時間が減るにつれて扇形が縮む。
/// [onSetMinutes] があるときは、文字盤をドラッグして時間を合わせられる。
class AnalogTimerDial extends StatelessWidget {
  const AnalogTimerDial({
    super.key,
    required this.remaining,
    required this.target,
    this.onSetMinutes,
    this.size = 260,
  });

  final Duration remaining;
  final Duration target;
  final ValueChanged<int>? onSetMinutes;
  final double size;

  static const bezel = Color(0xFFA9D9C6);
  static const bezelDark = Color(0xFF86C2AB);
  static const sector = Color(0xFFD7263D);

  void _handle(Offset local) {
    final cb = onSetMinutes;
    if (cb == null) return;
    final c = Offset(size / 2, size / 2);
    final v = local - c;
    if (v.distance < size * 0.08) return; // 中心付近は無視
    final angle = math.atan2(v.dx, -v.dy); // 真上0・時計回り
    cb(dialMinutesFromAngle(angle < 0 ? angle + 2 * math.pi : angle,
        current: target.inMinutes));
  }

  @override
  Widget build(BuildContext context) {
    final editable = onSetMinutes != null;
    final remainingText = '残り${_spoken(remaining)}';

    Widget dial = CustomPaint(
      size: Size.square(size),
      painter: _DialPainter(remaining: remaining),
    );
    if (editable) {
      dial = GestureDetector(
        onPanStart: (d) => _handle(d.localPosition),
        onPanUpdate: (d) => _handle(d.localPosition),
        onTapUp: (d) => _handle(d.localPosition),
        child: dial,
      );
    }

    return Semantics(
      label: 'タイマー',
      value: editable ? '設定 ${formatMinutes(target.inMinutes)}' : remainingText,
      increasedValue: editable
          ? '設定 ${formatMinutes(math.min(target.inMinutes + 1, 1440))}'
          : null,
      decreasedValue: editable
          ? '設定 ${formatMinutes(math.max(target.inMinutes - 1, 1))}'
          : null,
      onIncrease: editable ? () => onSetMinutes!(target.inMinutes + 1) : null,
      onDecrease: editable ? () => onSetMinutes!(target.inMinutes - 1) : null,
      excludeSemantics: true,
      child: SizedBox.square(dimension: size, child: dial),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({required this.remaining});

  final Duration remaining;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);

    // 外枠（ミント色のベゼル）と影
    final bezelPath = Path()
      ..addOval(Rect.fromCircle(center: c, radius: r * 0.98));
    canvas.drawShadow(bezelPath, Colors.black, 6, false);
    canvas.drawCircle(
      c,
      r * 0.98,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFFC6E8DA), AnalogTimerDial.bezel],
          stops: [0.6, 1],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    canvas.drawCircle(
      c,
      r * 0.90,
      Paint()
        ..color = AnalogTimerDial.bezelDark.withOpacity(0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.02,
    );

    // 金属のリムと白い文字盤
    canvas.drawCircle(
      c,
      r * 0.82,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF4F6F8), Color(0xFFB9C0C8), Color(0xFFEFF2F5)],
        ).createShader(Rect.fromCircle(center: c, radius: r * 0.82)),
    );
    canvas.drawCircle(c, r * 0.77, Paint()..color = Colors.white);

    // 残り時間の扇形（60分を超える分は満円）
    final fraction =
        (remaining.inMilliseconds / const Duration(minutes: 60).inMilliseconds)
            .clamp(0.0, 1.0);
    final sweep = fraction * 2 * math.pi;
    final sectorPath = Path();
    if (sweep >= 2 * math.pi) {
      sectorPath.addOval(Rect.fromCircle(center: c, radius: r * 0.68));
    } else if (sweep > 0) {
      sectorPath
        ..moveTo(c.dx, c.dy)
        ..arcTo(Rect.fromCircle(center: c, radius: r * 0.68), -math.pi / 2,
            sweep, false)
        ..close();
    }
    canvas.drawPath(sectorPath, Paint()..color = AnalogTimerDial.sector);

    // 目盛りと数字を紺で描き、扇形に重なる部分だけ白で描き直す
    // （境界をまたぐ数字も半分ずつ正しく塗り分けられる）。
    _drawMarks(canvas, c, r, AppColors.navy);
    if (sweep > 0) {
      canvas.save();
      canvas.clipPath(sectorPath);
      _drawMarks(canvas, c, r, Colors.white);
      canvas.restore();
    }

    // 中央のつまみ
    canvas.drawCircle(
      c,
      r * 0.17,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.3),
          colors: [Color(0xFFD5EFE4), AnalogTimerDial.bezel],
        ).createShader(Rect.fromCircle(center: c, radius: r * 0.17)),
    );
    canvas.drawCircle(
      c,
      r * 0.17,
      Paint()
        ..color = AnalogTimerDial.bezelDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.015,
    );
    canvas.drawCircle(c, r * 0.07, Paint()..color = AnalogTimerDial.bezelDark);
  }

  /// 目盛り（1分ごと、5分ごとに長く）と数字（0〜55）。
  void _drawMarks(Canvas canvas, Offset c, double r, Color color) {
    for (var i = 0; i < 60; i++) {
      final major = i % 5 == 0;
      final a = i / 60 * 2 * math.pi - math.pi / 2;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        c + dir * r * (major ? 0.64 : 0.68),
        c + dir * r * 0.74,
        Paint()
          ..color = color
          ..strokeWidth = major ? r * 0.018 : r * 0.008
          ..strokeCap = StrokeCap.round,
      );
    }
    for (var i = 0; i < 12; i++) {
      final minutes = i * 5;
      final a = minutes / 60 * 2 * math.pi - math.pi / 2;
      final p = c + Offset(math.cos(a), math.sin(a)) * r * 0.49;
      final tp = TextPainter(
        text: TextSpan(
          text: '$minutes',
          style: TextStyle(
            fontSize: r * 0.115,
            height: 1,
            fontWeight: FontWeight.w700,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_DialPainter old) => old.remaining != remaining;
}

/// 読み上げ用の「1時間2分3秒」。
String _spoken(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  final s = d.inSeconds % 60;
  return [
    if (h > 0) "$h時間",
    if (m > 0) "$m分",
    if (s > 0 || (h == 0 && m == 0)) "$s秒",
  ].join();
}
