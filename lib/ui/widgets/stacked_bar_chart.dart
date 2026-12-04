import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../logic/aggregation.dart';
import '../theme.dart';

/// 教材・活動ごとに色分けした積み上げ棒グラフ。
/// 棒をタップすると [onSelect] で期間の番号を通知する（同じ棒なら null）。
class StackedBarChart extends StatelessWidget {
  const StackedBarChart({
    super.key,
    required this.result,
    required this.selectedIndex,
    required this.onSelect,
    this.height = 280,
  });

  final TrendResult result;
  final int? selectedIndex;
  final ValueChanged<int?> onSelect;
  final double height;

  void _toggle(int index) => onSelect(index == selectedIndex ? null : index);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: LayoutBuilder(builder: (context, constraints) {
        final size = Size(constraints.maxWidth, height);
        final layout = ChartLayout(size, result.window.length);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final i = layout.indexAt(d.localPosition);
            if (i != null) _toggle(i);
          },
          child: CustomPaint(
            size: size,
            painter: _ChartPainter(
              result: result,
              layout: layout,
              selectedIndex: selectedIndex,
              onTapIndex: _toggle,
            ),
          ),
        );
      }),
    );
  }
}

/// グラフ内の配置計算。
class ChartLayout {
  ChartLayout(this.size, this.count);

  final Size size;
  final int count;

  static const double left = 50;
  static const double right = 6;
  static const double top = 38;
  static const double bottom = 40;

  Rect get plot =>
      Rect.fromLTRB(left, top, size.width - right, size.height - bottom);
  double get slotWidth => plot.width / count;
  double get barWidth => math.min(slotWidth * 0.56, 48);

  Rect slot(int i) =>
      Rect.fromLTWH(plot.left + slotWidth * i, 0, slotWidth, size.height);

  int? indexAt(Offset p) {
    if (p.dx < plot.left || p.dx > plot.right) return null;
    return ((p.dx - plot.left) / slotWidth).floor().clamp(0, count - 1);
  }
}

/// 縦軸の目盛り（分単位）。
class ChartScale {
  ChartScale._(this.step, this.top);

  factory ChartScale.forMax(int maxMinutes) {
    if (maxMinutes <= 0) return ChartScale._(15, 60);
    const steps = [
      15,
      30,
      60,
      120,
      180,
      240,
      300,
      600,
      1200,
      1800,
      3000,
      6000,
      12000,
      30000,
      60000,
    ];
    for (final s in steps) {
      final ticks = (maxMinutes / s).ceil();
      if (ticks <= 5) return ChartScale._(s, s * ticks);
    }
    final s = steps.last;
    return ChartScale._(s, s * (maxMinutes / s).ceil());
  }

  final int step;
  final int top;

  List<int> get ticks => [for (var v = 0; v <= top; v += step) v];

  static String label(int minutes) {
    if (minutes == 0) return '0';
    if (minutes % 60 == 0) return '${minutes ~/ 60}時間';
    return formatMinutes(minutes);
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.result,
    required this.layout,
    required this.selectedIndex,
    required this.onTapIndex,
  });

  final TrendResult result;
  final ChartLayout layout;
  final int? selectedIndex;
  final ValueChanged<int> onTapIndex;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = layout.plot;
    final maxTotal = result.periodTotals.fold(0, math.max);
    final scale = ChartScale.forMax(maxTotal);
    double yFor(int minutes) => plot.bottom - plot.height * minutes / scale.top;

    // 選択中の期間の背景
    if (selectedIndex != null) {
      final s = layout.slot(selectedIndex!);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(s.left + 2, plot.top - 30, s.right - 2, size.height),
          const Radius.circular(8),
        ),
        Paint()..color = AppColors.highlight,
      );
    }

    // 目盛り線と縦軸ラベル
    final gridPaint = Paint()
      ..color = AppColors.grid
      ..strokeWidth = 1;
    for (final v in scale.ticks) {
      final y = yFor(v);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
      _drawText(
        canvas,
        ChartScale.label(v),
        Offset(plot.left - 6, y),
        const TextStyle(fontSize: 10, color: AppColors.subtle),
        align: _Align.rightCenter,
        maxWidth: ChartLayout.left - 6,
      );
    }

    // 棒（合計の多い教材を下から積み上げる）
    final separator = Paint()
      ..color = Colors.white
      ..strokeWidth = 1;
    for (var i = 0; i < result.window.length; i++) {
      final total = result.periodTotals[i];
      final cx = layout.slot(i).center.dx;
      final half = layout.barWidth / 2;
      if (total > 0) {
        final barRect =
            Rect.fromLTRB(cx - half, yFor(total), cx + half, plot.bottom);
        canvas.save();
        canvas.clipRRect(RRect.fromRectAndCorners(
          barRect,
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ));
        var acc = 0;
        for (final row in result.rows) {
          final m = row.minutes[i];
          if (m == 0) continue;
          final top = yFor(acc + m);
          final bottom = yFor(acc);
          canvas.drawRect(Rect.fromLTRB(cx - half, top, cx + half, bottom),
              Paint()..color = Color(row.resource.color));
          if (acc > 0) {
            canvas.drawLine(Offset(cx - half, bottom),
                Offset(cx + half, bottom), separator);
          }
          acc += m;
        }
        canvas.restore();

        // 合計ラベル（例: 4時間 / 38分）
        _drawText(
          canvas,
          formatMinutes(total).replaceFirst('時間', '時間\n'),
          Offset(cx, barRect.top - 3),
          TextStyle(
            fontSize: 10.5,
            height: 1.15,
            color: AppColors.navy,
            fontWeight: i == selectedIndex ? FontWeight.w700 : FontWeight.w500,
          ),
          align: _Align.bottomCenter,
          maxWidth: math.max(layout.slotWidth, 44),
        );
      }

      // 横軸ラベル
      _drawText(
        canvas,
        result.window.axisLabel(i),
        Offset(cx, plot.bottom + 6),
        TextStyle(
          fontSize: 10,
          height: 1.25,
          color: i == selectedIndex ? AppColors.primary : AppColors.muted,
          fontWeight: i == selectedIndex ? FontWeight.w700 : FontWeight.w400,
        ),
        align: _Align.topCenter,
        maxWidth: layout.slotWidth + 8,
      );
    }
  }

  void _drawText(Canvas canvas, String text, Offset anchor, TextStyle style,
      {required _Align align, required double maxWidth}) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    final Offset offset;
    switch (align) {
      case _Align.rightCenter:
        offset = Offset(anchor.dx - tp.width, anchor.dy - tp.height / 2);
      case _Align.bottomCenter:
        offset = Offset(anchor.dx - tp.width / 2, anchor.dy - tp.height);
      case _Align.topCenter:
        offset = Offset(anchor.dx - tp.width / 2, anchor.dy);
    }
    tp.paint(canvas, offset);
  }

  /// 各棒を読み上げ可能・タップ可能なノードとして公開する。
  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
        return [
          for (var i = 0; i < result.window.length; i++)
            CustomPainterSemantics(
              rect: layout.slot(i),
              properties: SemanticsProperties(
                label: _spokenSummary(i),
                button: true,
                selected: i == selectedIndex,
                textDirection: TextDirection.ltr,
                onTap: () => onTapIndex(i),
              ),
            ),
        ];
      };

  String _spokenSummary(int i) {
    final parts = <String>[
      result.window.spokenLabel(i),
      '合計${formatMinutes(result.periodTotals[i])}',
      for (final row in result.rows)
        if (row.minutes[i] > 0)
          '${row.resource.name} ${formatMinutes(row.minutes[i])}',
    ];
    return parts.join('、');
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.result != result ||
      old.selectedIndex != selectedIndex ||
      old.layout.size != layout.size;

  @override
  bool shouldRebuildSemantics(_ChartPainter old) => shouldRepaint(old);
}

enum _Align { rightCenter, bottomCenter, topCenter }
