import 'package:flutter/material.dart';

import '../../logic/aggregation.dart';
import '../../logic/date_utils.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../navigation.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// 学習記録の履歴。タップで編集・削除できる。
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final records = state.records;

    // 学習日ごとにまとめる（records は日付の新しい順）。
    final groups = <DateTime, List<StudyRecord>>{};
    for (final r in records) {
      groups.putIfAbsent(r.studyDate, () => []).add(r);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('学習履歴')),
      floatingActionButton: FloatingActionButton(
        heroTag: 'history-add',
        tooltip: '記録を追加',
        onPressed: () => openRecordEditor(context),
        child: const Icon(Icons.add),
      ),
      body: records.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: EmptyState(
                icon: Icons.edit_note,
                message: 'まだ学習記録がありません。',
                actionLabel: '最初の記録を追加',
                onAction: () => openRecordEditor(context),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
              children: [
                for (final entry in groups.entries) ...[
                  SectionHeader(
                    formatDateShort(entry.key),
                    trailing: Text(
                      formatMinutes(
                          entry.value.fold(0, (s, r) => s + r.durationMinutes)),
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < entry.value.length; i++) ...[
                          if (i > 0) const Divider(indent: 16, endIndent: 16),
                          RecordTile(
                            record: entry.value[i],
                            showDate: false,
                            onTap: () => openRecordEditor(context,
                                record: entry.value[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
