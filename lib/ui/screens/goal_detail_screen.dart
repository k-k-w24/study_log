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
import '../widgets/goal_widgets.dart';
import '../widgets/quick_record_sheet.dart';
import '../widgets/study_heatmap.dart';
import 'goals_screen.dart';

/// 目標の詳細（達成リング中心のデザイン）。
///
/// 上から 目標名とラベル → 達成リング（今週・今日）→ 累計／連続／最長 →
/// 連続記録バッジ → 学習カレンダー → 教材別内訳 → 達成／再開 → 関連する記録。
class GoalDetailScreen extends StatelessWidget {
  const GoalDetailScreen({
    super.key,
    required this.goalId,
    this.embedded = false,
  });

  final int goalId;

  /// 目標タブの中に表示するか（メインの目標）。true なら戻るボタンの代わりに
  /// 「他の目標」ボタンを出し、削除しても画面を閉じない。
  final bool embedded;

  Future<void> _setMain(BuildContext context, Goal goal) async {
    try {
      await AppScope.read(context).setMainGoal(goal);
      if (context.mounted) {
        showMessage(context, '「${goal.title}」をメインの目標にしました');
      }
    } catch (_) {
      if (context.mounted) showMessage(context, saveErrorMessage);
    }
  }

  Future<void> _toggleStatus(
    BuildContext context,
    Goal goal, {
    required String total,
    required int studyDays,
    required int best,
  }) async {
    final next = goal.isAchieved ? GoalStatus.active : GoalStatus.achieved;
    final state = AppScope.read(context);
    try {
      await state.setGoalStatus(goal, next);
      if (context.mounted) {
        if (next == GoalStatus.achieved) {
          // 達成したらお祝いのダイアログ
          await showGoalCelebration(context,
              title: goal.title,
              total: total,
              studyDays: studyDays,
              best: best);
        } else {
          showMessage(context, '目標を再開しました');
        }
      }
    } catch (_) {
      if (context.mounted) showMessage(context, saveErrorMessage);
    }
  }

  Future<void> _delete(BuildContext context, Goal goal) async {
    final state = AppScope.read(context);
    final ok = await confirmDialog(
      context,
      title: '目標を削除しますか？',
      message: '「${goal.title}」を削除します。関連する学習記録は削除されず、目標との関連だけが外れます。',
      confirmLabel: '削除',
      destructive: true,
    );
    if (!ok) return;
    try {
      await state.deleteGoal(goal.id!);
      if (!embedded && context.mounted) Navigator.pop(context);
    } catch (_) {
      if (context.mounted) showMessage(context, '削除できませんでした。もう一度お試しください。');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final goal = state.goalById[goalId];
    if (goal == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('この目標は削除されました')),
      );
    }
    final records = state.recordsForGoal(goalId);
    final total = state.totalMinutesForGoal(goalId);
    final daily = dailyMinutes(records);
    final studyDays = daily.values.where((m) => m > 0).length;
    // 1日の目標時間があれば、それに届いた日で達成・連続を数える
    final target = goal.dailyTargetMinutes;
    final streak = currentStreak(daily, state.today, target: target);
    final best = longestStreak(daily, target: target);
    final todayMinutes = daily[state.today] ?? 0;
    final todayMet = metTarget(todayMinutes, target);
    final weekGoal = goal.daysPerWeek ?? 7;
    final weekDone = weekAchievedDays(daily, state.today, target: target);
    final weekRatio = weekDone / weekGoal;
    final todayRatio =
        target == null ? (todayMinutes > 0 ? 1.0 : 0.0) : todayMinutes / target;

    // 教材・活動ごとの内訳
    final byResource = <int?, int>{}; // null は教材なし
    for (final r in records) {
      byResource[r.resourceId] =
          (byResource[r.resourceId] ?? 0) + r.durationMinutes;
    }
    final breakdown = byResource.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      appBar: AppBar(
        title: const Text('目標'),
        actions: [
          if (!embedded)
            IconButton(
              tooltip: goal.isMain ? 'メインの目標' : 'メインの目標にする',
              color: goal.isMain ? const Color(0xFFE0A100) : null,
              icon: Icon(goal.isMain ? Icons.star : Icons.star_border),
              onPressed: () {
                if (!goal.isMain) _setMain(context, goal);
              },
            ),
          IconButton(
            tooltip: '編集',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => showGoalDialog(context, goal: goal),
          ),
          IconButton(
            tooltip: '削除',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(context, goal),
          ),
        ],
      ),
      // 右下はどのタブでも「記録を追加」。進行中の目標なら、その目標を選んだ状態で開く
      floatingActionButton: goal.isAchieved && !embedded
          ? null
          : FloatingActionButton.extended(
              heroTag: embedded ? 'goals-record-add' : 'goal-record-add',
              onPressed: () => openRecordEditor(context,
                  initialGoalId: goal.isAchieved ? null : goal.id),
              icon: const Icon(Icons.add),
              label: const Text('記録を追加'),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        children: [
          // 「他の目標」は右上の編集（鉛筆）マークの下に置く
          if (embedded)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => openGoalList(context),
                icon: const Icon(Icons.format_list_bulleted, size: 20),
                label: const Text('他の目標'),
              ),
            ),
          _Title(goal: goal, today: state.today),
          const SizedBox(height: 16),

          // 達成リング
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
              child: Column(
                children: [
                  AchievementRing(
                    week: weekRatio,
                    today: todayRatio,
                    center: _RingCenter(
                      percent: (weekRatio.clamp(0.0, 1.0) * 100).round(),
                      weekText: '今週 $weekDone/$weekGoal日',
                      todayText: target == null
                          ? (todayMet ? '今日 ✓ 学習済み' : '今日はまだ')
                          : (todayMet
                              ? '今日 ✓ ${formatMinutes(todayMinutes)}'
                              : '今日 ${formatMinutes(todayMinutes)}/${formatMinutes(target)}'),
                      todayMet: todayMet,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _legend(AchievementRing.weekColor,
                          goal.daysPerWeek == null ? '今週の学習日' : '今週の達成日'),
                      const SizedBox(width: 16),
                      _legend(AchievementRing.todayColor,
                          target == null ? '今日' : '今日の時間'),
                    ],
                  ),
                  if (weekDone >= weekGoal) ...[
                    const SizedBox(height: 12),
                    const _Banner(
                      icon: Icons.celebration,
                      text: '今週の目標を達成しました！',
                    ),
                  ] else if (target != null && todayMet) ...[
                    const SizedBox(height: 12),
                    const _Banner(
                      icon: Icons.check_circle,
                      text: '今日の目標クリア！',
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 累計／連続／最長
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: IntrinsicHeight(
                child: Row(
                  children: [
                    _Stat(label: '累計', value: formatMinutes(total)),
                    const VerticalDivider(width: 1),
                    _Stat(
                      label: '連続',
                      value: '$streak日',
                      icon: Icons.local_fire_department,
                      iconColor: streak > 0
                          ? const Color(0xFFF76B15)
                          : AppColors.subtle,
                    ),
                    const VerticalDivider(width: 1),
                    _Stat(label: '最長', value: '$best日'),
                  ],
                ),
              ),
            ),
          ),

          const SectionHeader('連続記録バッジ'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 14),
              child: StreakBadges(best: best, current: streak),
            ),
          ),

          const SectionHeader('学習カレンダー'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
              child: StudyHeatmap(
                daily: daily,
                today: state.today,
                target: target,
                // 日付をタップすると、その日の学習内容（本の画像・名前・時間）を出す
                dayDetailBuilder: (day) => _DayRecords(
                  day: day,
                  goal: goal,
                  records: [
                    for (final r in records)
                      if (isSameDay(r.studyDate, day)) r
                  ],
                ),
              ),
            ),
          ),

          if (breakdown.isNotEmpty) ...[
            const SectionHeader('教材・活動の内訳'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    for (final e in breakdown)
                      _BreakdownRow(
                        resource: e.key == null
                            ? noResource
                            : state.resourceById[e.key] ??
                                Resource(
                                    id: e.key,
                                    name: '（不明な教材）',
                                    color: 0xFF9E9E9E),
                        minutes: e.value,
                        total: total,
                      ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: goal.isAchieved
                ? OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48)),
                    onPressed: () => _toggleStatus(context, goal,
                        total: formatMinutes(total),
                        studyDays: studyDays,
                        best: best),
                    icon: const Icon(Icons.replay),
                    label: const Text('再開する'),
                  )
                : FilledButton.icon(
                    onPressed: () => _toggleStatus(context, goal,
                        total: formatMinutes(total),
                        studyDays: studyDays,
                        best: best),
                    icon: const Icon(Icons.emoji_events_outlined),
                    label: const Text('達成にする'),
                  ),
          ),
          const SectionHeader('関連する記録'),
          if (records.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'この目標に関連づけた記録はまだありません。記録の入力画面で目標を選ぶと、ここに表示されます。',
                  style: TextStyle(color: AppColors.muted, height: 1.5),
                ),
              ),
            )
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < records.length; i++) ...[
                    if (i > 0) const Divider(indent: 16, endIndent: 16),
                    RecordTile(
                      record: records[i],
                      onTap: () =>
                          openRecordEditor(context, record: records[i]),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _legend(Color color, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(label,
              style: const TextStyle(fontSize: 11, color: AppColors.muted)),
        ],
      );
}

/// 目標名と、メイン・習慣・期限・状態のラベル。
class _Title extends StatelessWidget {
  const _Title({required this.goal, required this.today});

  final Goal goal;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final habit = habitLabel(goal);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                goal.title,
                style: const TextStyle(
                  fontSize: 24,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ),
            if (goal.isAchieved)
              const Padding(
                padding: EdgeInsets.only(left: 8, top: 2),
                child: Icon(Icons.emoji_events,
                    color: Color(0xFFE0A100), size: 30),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (goal.isMain)
              const _Chip(
                  icon: Icons.star,
                  text: 'メイン',
                  color: Color(0xFFB77F00),
                  background: Color(0xFFFFF3D1)),
            if (goal.isAchieved)
              _Chip(
                  icon: Icons.emoji_events,
                  text: '達成',
                  color: heatColors[4],
                  background: const Color(0xFFDDF3EA)),
            if (habit != null)
              _Chip(
                  icon: Icons.repeat,
                  text: habit,
                  color: AppColors.primary,
                  background: AppColors.highlight),
            if (goal.dueDate != null)
              _Chip(
                  icon: Icons.event,
                  text: dueLabel(goal, today),
                  color: AppColors.muted,
                  background: AppColors.surface),
          ],
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.icon,
    required this.text,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// リング中央の表示（今週の達成率と、今週・今日の状況）。
class _RingCenter extends StatelessWidget {
  const _RingCenter({
    required this.percent,
    required this.weekText,
    required this.todayText,
    required this.todayMet,
  });

  final int percent;
  final String weekText;
  final String todayText;
  final bool todayMet;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$percent%',
          style: const TextStyle(
            fontSize: 36,
            height: 1.1,
            fontWeight: FontWeight.w800,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(height: 2),
        Text(weekText,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AchievementRing.weekDoneColor)),
        const SizedBox(height: 2),
        Text(todayText,
            style: TextStyle(
                fontSize: 12,
                fontWeight: todayMet ? FontWeight.w700 : FontWeight.w500,
                color:
                    todayMet ? AchievementRing.todayColor : AppColors.muted)),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFDDF3EA),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: heatColors[4], size: 20),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: heatColors[4],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    this.icon,
    this.iconColor,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: iconColor),
                const SizedBox(width: 2),
              ],
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(label,
              style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
      ),
    );
  }
}

/// 教材・活動ごとの時間と割合（横棒）。
class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.resource,
    required this.minutes,
    required this.total,
  });

  final Resource resource;
  final int minutes;
  final int total;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : minutes / total;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          ResourceAvatar(resource: resource, width: 28, height: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(resource.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.navy)),
                    ),
                    Text(
                      '${formatMinutes(minutes)}（${(ratio * 100).round()}%）',
                      style:
                          const TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 6,
                    backgroundColor: AppColors.grid,
                    color: Color(resource.color),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// カレンダーで選んだ日の学習内容（本の画像・名前・時間の一覧）。
/// 記録がなければ、同じデザインで「記録を追加」ボタンを出す。
class _DayRecords extends StatelessWidget {
  const _DayRecords({
    required this.day,
    required this.goal,
    required this.records,
  });

  final DateTime day;
  final Goal goal;
  final List<StudyRecord> records;

  /// ハーフモーダルで、教材と時間だけをかんたんに入れて記録する。
  void _add(BuildContext context) => showQuickRecordSheet(
        context,
        date: day,
        goalId: goal.isAchieved ? null : goal.id,
      );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final total = records.fold(0, (s, r) => s + r.durationMinutes);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${formatDateShort(day)} の学習',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
              ),
              if (records.isNotEmpty)
                Text(
                  '合計 ${formatMinutes(total)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: heatColors[4],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (records.isEmpty)
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 52,
                    decoration: BoxDecoration(
                      color: AppColors.grid,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(Icons.menu_book_outlined,
                        color: AppColors.subtle),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      '記録はありません',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    key: const ValueKey('day-record-add'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () => _add(context),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('記録を追加'),
                  ),
                ],
              ),
            )
          else ...[
            for (final r in records)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Material(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => openRecordEditor(context, record: r),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          ResourceAvatar(
                            resource: r.resourceId == null
                                ? noResource
                                : state.resourceById[r.resourceId] ??
                                    noResource,
                            width: 40,
                            height: 52,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.resourceId == null
                                      ? noResource.name
                                      : state.resourceById[r.resourceId]
                                              ?.name ??
                                          '（不明な教材）',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.navy,
                                  ),
                                ),
                                if (r.note != null)
                                  Text(
                                    r.note!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 12, color: AppColors.muted),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            formatMinutes(r.durationMinutes),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _add(context),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('この日に追加'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
