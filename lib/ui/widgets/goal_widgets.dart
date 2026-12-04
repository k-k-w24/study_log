import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../logic/goal_stats.dart';
import '../theme.dart';
import 'study_heatmap.dart';

/// 二重の達成リング。外側=今週の達成日数、内側=今日の進み具合（0〜1）。
/// 表示時と値が変わったときに、輪が伸びるアニメーションをする。
class AchievementRing extends StatelessWidget {
  const AchievementRing({
    super.key,
    required this.week,
    required this.today,
    required this.center,
    this.size = 210,
  });

  final double week;
  final double today;
  final Widget center;
  final double size;

  static const Color weekColor = Color(0xFF3FB68B);
  static const Color weekDoneColor = Color(0xFF1F8A63);
  static const Color todayColor = Color(0xFF4F86C0);

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: week.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, w, _) => TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: today.clamp(0.0, 1.0)),
          duration: const Duration(milliseconds: 1100),
          curve: Curves.easeOutCubic,
          builder: (context, t, child) => CustomPaint(
            painter: _RingPainter(week: w, today: t, weekDone: week >= 1),
            child: child,
          ),
          child: Center(child: center),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(
      {required this.week, required this.today, required this.weekDone});

  final double week;
  final double today;
  final bool weekDone;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    const outerW = 18.0;
    const innerW = 13.0;
    final outerR = r - outerW / 2;
    final innerR = outerR - outerW / 2 - 6 - innerW / 2;

    void ring(double radius, double width, double value, Color color) {
      final rect = Rect.fromCircle(center: c, radius: radius);
      canvas.drawCircle(
        c,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = color.withOpacity(0.14),
      );
      if (value <= 0) return;
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * value,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    }

    ring(outerR, outerW, week,
        weekDone ? AchievementRing.weekDoneColor : AchievementRing.weekColor);
    ring(innerR, innerW, today, AchievementRing.todayColor);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.week != week || old.today != today || old.weekDone != weekDone;
}

/// 連続記録バッジ（3日・1週間・2週間・30日・100日）。最長の連続日数 [best] で獲得を判定する。
class StreakBadges extends StatelessWidget {
  const StreakBadges({super.key, required this.best, required this.current});

  final int best;
  final int current;

  @override
  Widget build(BuildContext context) {
    final next = nextMilestone(best);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (final e in streakMilestones.entries)
              Expanded(child: _badge(e.key, e.value, best >= e.key)),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          next == null
              ? 'すべてのバッジを獲得しました！'
              : 'あと${next - current}日連続で「${streakMilestones[next]}」バッジ',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: next == null ? heatColors[4] : AppColors.muted,
          ),
        ),
      ],
    );
  }

  Widget _badge(int days, String label, bool unlocked) {
    return Semantics(
      // バッジは1つずつ読み上げる
      container: true,
      label: '$label連続バッジ ${unlocked ? '獲得済み' : '未獲得'}',
      excludeSemantics: true,
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: unlocked
                  ? const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFFC24B), Color(0xFFF76B15)],
                    )
                  : null,
              color: unlocked ? null : AppColors.grid,
              boxShadow: unlocked
                  ? [
                      BoxShadow(
                        color: const Color(0xFFF76B15).withOpacity(0.35),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              unlocked ? Icons.local_fire_department : Icons.lock_outline,
              color: unlocked ? Colors.white : AppColors.subtle,
              size: unlocked ? 26 : 20,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: unlocked ? FontWeight.w800 : FontWeight.w500,
              color: unlocked ? AppColors.navy : AppColors.subtle,
            ),
          ),
        ],
      ),
    );
  }
}

/// 目標を達成したときのお祝いダイアログ。
Future<void> showGoalCelebration(
  BuildContext context, {
  required String title,
  required String total,
  required int studyDays,
  required int best,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 8),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFFD66B), Color(0xFFE0A100)],
              ),
            ),
            child:
                const Icon(Icons.emoji_events, color: Colors.white, size: 52),
          ),
          const SizedBox(height: 16),
          const Text(
            '目標達成おめでとう！',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '「$title」',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _stat('累計', total),
              _stat('学習日数', '$studyDays日'),
              _stat('最長連続', '$best日'),
            ],
          ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(140, 44)),
          onPressed: () => Navigator.pop(context),
          child: const Text('閉じる'),
        ),
      ],
    ),
  );
}

Widget _stat(String label, String value) => Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value,
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy)),
          ),
          Text(label,
              style: const TextStyle(fontSize: 11, color: AppColors.muted)),
        ],
      ),
    );
