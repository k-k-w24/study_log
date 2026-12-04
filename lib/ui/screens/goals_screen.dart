import 'package:flutter/material.dart';

import '../../logic/aggregation.dart';
import '../../logic/date_utils.dart';
import '../../logic/goal_stats.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../navigation.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/edit_dialogs.dart';
import '../widgets/study_heatmap.dart';
import 'goal_detail_screen.dart';

/// 目標タブ。メインの目標の詳細を常に表示し、「他の目標」から一覧へ移動する。
/// 目標がまだなければ、追加を案内する。
class GoalsScreen extends StatelessWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final main =
        state.isLoading || state.loadError != null ? null : state.mainGoal;
    if (main != null) {
      return GoalDetailScreen(
        key: ValueKey('main-goal-${main.id}'),
        goalId: main.id!,
        embedded: true,
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('目標'),
        actions: [_addGoalButton(context)],
      ),
      // 右下はどのタブでも「記録を追加」にそろえる
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'goals-record-add',
        onPressed: () => openRecordEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('記録を追加'),
      ),
      body: LoadGate(
        builder: (context) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EmptyState(
              icon: Icons.flag_outlined,
              message: '目標はまだありません。\n「ポートフォリオ完成」など、名前と任意の期限を設定して、'
                  '学習記録と関連づけられます。',
              actionLabel: '目標を追加',
              onAction: () => showGoalDialog(context),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _addGoalButton(BuildContext context) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: TextButton.icon(
        onPressed: () => showGoalDialog(context),
        icon: const Icon(Icons.flag_outlined),
        label: const Text('目標を追加'),
      ),
    );

/// 目標の一覧（進行中・達成）。目標タブの「他の目標」から開く。
class GoalListScreen extends StatelessWidget {
  const GoalListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('目標の一覧'),
        actions: [_addGoalButton(context)],
      ),
      body: LoadGate(builder: (context) {
        final state = AppScope.of(context);
        final active = state.goals.where((g) => !g.isAchieved).toList()
          ..sort(compareGoalsByDueDate);
        final achieved = state.goals.where((g) => g.isAchieved).toList();

        if (state.goals.isEmpty) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              EmptyState(
                icon: Icons.flag_outlined,
                message: '目標はまだありません。',
                actionLabel: '目標を追加',
                onAction: () => showGoalDialog(context),
              ),
            ],
          );
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Text(
                '☆ を押した目標が、目標タブに最初に表示されます。',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ),
            const SectionHeader('進行中'),
            if (active.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('進行中の目標はありません',
                      style: TextStyle(color: AppColors.muted)),
                ),
              )
            else
              _GoalList(goals: active),
            if (achieved.isNotEmpty) ...[
              const SectionHeader('達成'),
              _GoalList(goals: achieved),
            ],
          ],
        );
      }),
    );
  }
}

class _GoalList extends StatelessWidget {
  const _GoalList({required this.goals});

  final List<Goal> goals;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < goals.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _GoalCard(goal: goals[i]),
        ],
      ],
    );
  }
}

/// 目標1件のカード。今週の学習日を丸で示す（参考デザインの習慣トラッカー風）。
class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.goal});

  final Goal goal;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final records = state.recordsForGoal(goal.id!);
    final daily = dailyMinutes(records);
    final target = goal.dailyTargetMinutes;
    final streak = currentStreak(daily, state.today, target: target);
    final weekDone = weekAchievedDays(daily, state.today, target: target);
    final habit = habitLabel(goal);
    final achieved = goal.isAchieved;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => GoalDetailScreen(goalId: goal.id!),
        )),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    achieved ? Icons.emoji_events : Icons.flag_outlined,
                    color:
                        achieved ? const Color(0xFFE0A100) : AppColors.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      goal.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: goal.isMain ? 'メインの目標' : 'メインの目標にする',
                    visualDensity: VisualDensity.compact,
                    color: goal.isMain
                        ? const Color(0xFFE0A100)
                        : AppColors.subtle,
                    icon: Icon(goal.isMain ? Icons.star : Icons.star_border),
                    onPressed: goal.isMain
                        ? () {}
                        : () async {
                            try {
                              await state.setMainGoal(goal);
                              if (context.mounted) {
                                showMessage(
                                    context, '「${goal.title}」をメインの目標にしました');
                              }
                            } catch (_) {
                              if (context.mounted) {
                                showMessage(context, saveErrorMessage);
                              }
                            }
                          },
                  ),
                  const Icon(Icons.chevron_right, color: AppColors.subtle),
                ],
              ),
              if (habit != null) ...[
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(left: 30, right: 8),
                  child: _HabitProgress(
                    label: habit,
                    done: weekDone,
                    goalDays: goal.daysPerWeek,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 30, right: 8),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 2,
                  children: [
                    _meta(Icons.schedule,
                        '累計 ${formatMinutes(state.totalMinutesForGoal(goal.id!))}'),
                    if (streak > 0)
                      _meta(Icons.local_fire_department_outlined, '$streak日連続'),
                    if (goal.dueDate != null)
                      _meta(Icons.event, dueLabel(goal, state.today)),
                  ],
                ),
              ),
              if (!achieved) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: WeekDots(
                      daily: daily, today: state.today, target: target),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // 狭い画面で長い期限表示などがはみ出さないよう、文字は折り返せるようにする
  Widget _meta(IconData icon, String text) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.muted),
          const SizedBox(width: 3),
          Flexible(
            child: Text(text,
                style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ),
        ],
      );
}

/// 「期限 2025/3/31(月)（あと12日）」
String dueLabel(Goal goal, DateTime today) {
  final due = goal.dueDate!;
  final base = '期限 ${formatDateShort(due)}';
  if (goal.isAchieved) return base;
  final days = daysBetween(today, due);
  if (days > 0) return '$base（あと$days日）';
  if (days == 0) return '$base（今日まで）';
  return '$base（${-days}日超過）';
}

/// 習慣の目標（例: 毎日 15分）と今週の達成日数。
class _HabitProgress extends StatelessWidget {
  const _HabitProgress({
    required this.label,
    required this.done,
    required this.goalDays,
  });

  final String label;
  final int done;
  final int? goalDays;

  @override
  Widget build(BuildContext context) {
    final days = goalDays;
    final reached = days != null && done >= days;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.highlight,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.repeat, size: 13, color: AppColors.primary),
              const SizedBox(width: 3),
              Text(label,
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary)),
            ],
          ),
        ),
        if (days != null) ...[
          const SizedBox(width: 10),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (done / days).clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: AppColors.grid,
                color: heatColors[3],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            reached ? '今週 達成！' : '今週 $done/$days日',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: reached ? heatColors[4] : AppColors.muted,
            ),
          ),
        ],
      ],
    );
  }
}
