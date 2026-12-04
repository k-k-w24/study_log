import 'package:flutter/material.dart';

import '../../logic/aggregation.dart';
import '../../state/app_state.dart';
import '../navigation.dart';
import '../theme.dart';
import '../widgets/common.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onOpenTrends});

  final VoidCallback onOpenTrends;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('学習記録'),
        actions: [
          IconButton(
            tooltip: '教材・活動',
            icon: const Icon(Icons.menu_book_outlined),
            onPressed: () => openResources(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'home-add',
        onPressed: () => openRecordEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('記録を追加'),
      ),
      body: LoadGate(builder: (context) => _HomeBody(onOpenTrends)),
    );
  }
}

class _HomeBody extends StatelessWidget {
  const _HomeBody(this.onOpenTrends);

  final VoidCallback onOpenTrends;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final records = state.records;
    final recent = records.take(5).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      children: [
        _WeekSummaryCard(onOpenTrends: onOpenTrends),
        SectionHeader(
          '直近の記録',
          trailing: records.isEmpty
              ? null
              : TextButton(
                  onPressed: () => openHistory(context),
                  child: const Text('すべての履歴'),
                ),
        ),
        if (records.isEmpty)
          state.resources.isEmpty
              ? EmptyState(
                  icon: Icons.menu_book_outlined,
                  message: 'まずは教材・活動を登録して、\n学習した時間を記録しましょう。',
                  actionLabel: '最初の記録を追加',
                  onAction: () => openRecordEditor(context),
                )
              : EmptyState(
                  icon: Icons.edit_note,
                  message: 'まだ学習記録がありません。',
                  actionLabel: '最初の記録を追加',
                  onAction: () => openRecordEditor(context),
                )
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < recent.length; i++) ...[
                  if (i > 0) const Divider(indent: 16, endIndent: 16),
                  RecordTile(
                    record: recent[i],
                    onTap: () => openRecordEditor(context, record: recent[i]),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _WeekSummaryCard extends StatelessWidget {
  const _WeekSummaryCard({required this.onOpenTrends});

  final VoidCallback onOpenTrends;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final window = PeriodWindow.forAnchor(Granularity.day, state.today);
    final result = aggregate(
      records: state.records,
      resources: state.resourceById,
      window: window,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '今週の学習時間（${window.start.month}/${window.start.day}〜'
              '${window.end.month}/${window.end.day}）',
              style: const TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 6),
            Text(
              formatMinutes(result.total),
              style: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
            if (result.total > 0) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 10,
                  child: Row(
                    children: [
                      for (final row in result.rows)
                        Expanded(
                          flex: row.total,
                          child: Container(color: Color(row.resource.color)),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              for (final row in result.rows.take(4))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      ColorDot(color: row.resource.color),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          row.resource.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.navy),
                        ),
                      ),
                      Text(formatMinutes(row.total),
                          style: const TextStyle(color: AppColors.navy)),
                    ],
                  ),
                ),
              if (result.rows.length > 4)
                Text('ほか${result.rows.length - 4}件',
                    style:
                        const TextStyle(color: AppColors.muted, fontSize: 12)),
            ] else
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('今週はまだ記録がありません',
                    style: TextStyle(color: AppColors.muted)),
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onOpenTrends,
                icon: const Icon(Icons.bar_chart, size: 18),
                label: const Text('学習推移を見る'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
