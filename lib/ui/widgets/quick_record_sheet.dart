import 'package:flutter/material.dart';

import '../../logic/aggregation.dart';
import '../../logic/date_utils.dart';
import '../../logic/ranking.dart';
import '../../logic/validation.dart';
import '../../state/app_state.dart';
import '../navigation.dart';
import '../theme.dart';
import 'common.dart';
import 'edit_dialogs.dart';

/// 教材と時間だけをタップで入れて記録するハーフモーダル。
/// 日付と目標は呼び出し元（カレンダーで選んだ日など）から受け取る。
Future<void> showQuickRecordSheet(
  BuildContext context, {
  required DateTime date,
  int? goalId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (_) => _QuickRecordSheet(date: dateOnly(date), goalId: goalId),
  );
}

class _QuickRecordSheet extends StatefulWidget {
  const _QuickRecordSheet({required this.date, this.goalId});

  final DateTime date;
  final int? goalId;

  @override
  State<_QuickRecordSheet> createState() => _QuickRecordSheetState();
}

class _QuickRecordSheetState extends State<_QuickRecordSheet> {
  static const _presets = [15, 30, 45, 60, 90, 120];

  int? _resourceId;
  int _minutes = 30;
  bool _saving = false;
  String? _error;

  void _setMinutes(int m) => setState(
      () => _minutes = m.clamp(minDurationMinutes, maxDurationMinutes));

  Future<void> _addResource() async {
    final saved = await showResourceDialog(context);
    if (saved != null && mounted) setState(() => _resourceId = saved.id);
  }

  void _openFullEditor() {
    final nav = Navigator.of(context);
    nav.pop();
    openRecordEditor(nav.context,
        initialDate: widget.date, initialGoalId: widget.goalId);
  }

  Future<void> _save() async {
    final state = AppScope.read(context);
    if (_resourceId == null) {
      final ok = await confirmDialog(
        context,
        title: '教材・活動が選ばれていません',
        message: '教材を選ばずに「教材なし」として記録します。よろしいですか？\n'
            '（あとから記録を編集して教材を設定できます）',
        confirmLabel: '教材なしで記録',
        cancelLabel: '教材を選ぶ',
      );
      if (!ok || !mounted) return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await state.saveRecord(
        studyDate: widget.date,
        durationMinutes: _minutes,
        resourceId: _resourceId,
        goalId: widget.goalId,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(SnackBar(
        content: Text(
            '${formatDateShort(widget.date)} に ${formatMinutes(_minutes)} 記録しました'),
      ));
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '保存できませんでした。もう一度お試しください。';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final goal = widget.goalId == null ? null : state.goalById[widget.goalId];
    // よく使う順に全部並べる
    final resources = rankResources(
      resources: state.resources,
      records: state.records,
      count: state.resources.length,
    );

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 見出し: 日付と目標
            Row(
              children: [
                const Text(
                  '学習を記録',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  formatDateShort(widget.date),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: AppColors.primary),
                ),
              ],
            ),
            if (goal != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    const Icon(Icons.flag_outlined,
                        size: 16, color: AppColors.muted),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text('目標: ${goal.title}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.muted)),
                    ),
                  ],
                ),
              ),

            const SizedBox(height: 18),
            const Text('教材・活動',
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: AppColors.navy)),
            const SizedBox(height: 8),
            SizedBox(
              height: 118,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _AddCard(onTap: _addResource),
                  for (final r in resources)
                    _ResourceChoice(
                      key: ValueKey('quick-resource-${r.id}'),
                      selected: r.id == _resourceId,
                      onTap: () => setState(() =>
                          _resourceId = r.id == _resourceId ? null : r.id),
                      label: r.name,
                      child: ResourceAvatar(resource: r, width: 48, height: 64),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 14),
            const Text('学習時間',
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: AppColors.navy)),
            const SizedBox(height: 4),
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: '5分減らす',
                  onPressed: () => _setMinutes(_minutes - 5),
                  icon: const Icon(Icons.remove),
                ),
                Expanded(
                  child: Text(
                    formatMinutes(_minutes),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: '5分増やす',
                  onPressed: () => _setMinutes(_minutes + 5),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                for (final m in _presets)
                  ChoiceChip(
                    label: Text(formatMinutes(m)),
                    selected: _minutes == m,
                    onSelected: (_) => _setMinutes(m),
                  ),
              ],
            ),

            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.danger)),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              key: const ValueKey('quick-record-save'),
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check),
              label: const Text('記録する'),
            ),
            TextButton(
              onPressed: _saving ? null : _openFullEditor,
              child: const Text('詳しく入力（タイマー・メモ）'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResourceChoice extends StatelessWidget {
  const _ResourceChoice({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
    required this.label,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        selected: selected,
        label: '$labelを選択',
        excludeSemantics: true,
        child: Material(
          color: selected ? AppColors.highlight : AppColors.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: selected ? AppColors.primary : Colors.transparent,
              width: 2,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 84,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
                child: Column(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        child,
                        if (selected)
                          const Positioned(
                            right: -8,
                            top: -6,
                            child: CircleAvatar(
                              radius: 10,
                              backgroundColor: AppColors.primary,
                              child: Icon(Icons.check,
                                  size: 13, color: Colors.white),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.25,
                        color: AppColors.navy,
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddCard extends StatelessWidget {
  const _AddCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: const SizedBox(
            width: 72,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_circle_outline,
                    color: AppColors.primary, size: 30),
                SizedBox(height: 6),
                Text('教材を追加',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: AppColors.primary)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
