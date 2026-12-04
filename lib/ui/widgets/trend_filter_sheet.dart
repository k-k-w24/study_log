import 'package:flutter/material.dart';

import '../../logic/aggregation.dart';
import '../../models/models.dart';
import '../theme.dart';
import 'common.dart';

/// 教材・目標の絞り込みを選ぶボトムシート。適用時は新しい条件を返す。
Future<TrendFilter?> showTrendFilterSheet(
  BuildContext context, {
  required TrendFilter current,
  required List<Resource> resources,
  required List<Goal> goals,
}) {
  return showModalBottomSheet<TrendFilter>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (_) => _TrendFilterSheet(
      current: current,
      resources: resources,
      goals: goals,
    ),
  );
}

class _TrendFilterSheet extends StatefulWidget {
  const _TrendFilterSheet({
    required this.current,
    required this.resources,
    required this.goals,
  });

  final TrendFilter current;
  final List<Resource> resources;
  final List<Goal> goals;

  @override
  State<_TrendFilterSheet> createState() => _TrendFilterSheetState();
}

class _TrendFilterSheetState extends State<_TrendFilterSheet> {
  late final Set<int> _resourceIds = {...widget.current.resourceIds};
  late int? _goalId = widget.current.goalId;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, controller) => Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('絞り込み',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy)),
            ),
          ),
          Expanded(
            child: ListView(
              controller: controller,
              children: [
                _header('教材・活動', '未選択ならすべて'),
                if (widget.resources.isEmpty)
                  const ListTile(title: Text('教材・活動がありません')),
                for (final r in widget.resources)
                  CheckboxListTile(
                    value: _resourceIds.contains(r.id),
                    onChanged: (v) => setState(() {
                      v == true
                          ? _resourceIds.add(r.id!)
                          : _resourceIds.remove(r.id);
                    }),
                    secondary: ColorDot(color: r.color, size: 14),
                    title: Text(r.name),
                    subtitle: r.isArchived ? const Text('アーカイブ済み') : null,
                    controlAffinity: ListTileControlAffinity.trailing,
                  ),
                _header('目標', null),
                RadioListTile<int?>(
                  value: null,
                  groupValue: _goalId,
                  onChanged: (v) => setState(() => _goalId = v),
                  title: const Text('すべて'),
                ),
                for (final g in widget.goals)
                  RadioListTile<int?>(
                    value: g.id,
                    groupValue: _goalId,
                    onChanged: (v) => setState(() => _goalId = v),
                    title: Text(g.title),
                    subtitle: g.isAchieved ? const Text('達成') : null,
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52)),
                      onPressed: () => Navigator.pop(context, TrendFilter.none),
                      child: const Text('解除'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(
                        context,
                        TrendFilter(resourceIds: _resourceIds, goalId: _goalId),
                      ),
                      child: const Text('適用'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(String title, String? note) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
        child: Row(
          children: [
            Text(title,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, color: AppColors.navy)),
            if (note != null) ...[
              const SizedBox(width: 8),
              Text(note,
                  style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ],
          ],
        ),
      );
}

/// 絞り込みボタンに表示する、適用中の条件。
String filterLabel(
    TrendFilter filter, Map<int, Resource> resources, Map<int, Goal> goals) {
  final parts = <String>[];
  if (filter.resourceIds.isEmpty) {
    parts.add('すべての教材');
  } else if (filter.resourceIds.length == 1) {
    parts.add(resources[filter.resourceIds.first]?.name ?? '教材1件');
  } else {
    parts.add('教材${filter.resourceIds.length}件');
  }
  if (filter.goalId != null) {
    parts.add('目標: ${goals[filter.goalId]?.title ?? '削除済み'}');
  }
  return parts.join('・');
}
