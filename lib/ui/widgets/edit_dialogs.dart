import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../logic/aggregation.dart';
import '../../logic/date_utils.dart';
import '../../logic/validation.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import 'common.dart';

/// 教材・活動の追加・編集ダイアログ。保存に成功したら保存後の値を返す。
Future<Resource?> showResourceDialog(BuildContext context,
    {Resource? resource}) {
  return showDialog<Resource>(
    context: context,
    builder: (_) => _ResourceDialog(resource: resource),
  );
}

class _ResourceDialog extends StatefulWidget {
  const _ResourceDialog({this.resource});

  final Resource? resource;

  @override
  State<_ResourceDialog> createState() => _ResourceDialogState();
}

class _ResourceDialogState extends State<_ResourceDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.resource?.name ?? '');
  late int _color =
      widget.resource?.color ?? AppScope.read(context).nextResourceColor();
  String? _error;
  String? _saveError;
  bool _saving = false;

  /// 新しく選んだ画像（保存前）。
  String? _pickedPath;
  bool _removeImage = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// [source] がカメラなら撮影、ギャラリーなら端末の写真から選ぶ。
  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 600,
        imageQuality: 85,
      );
      if (picked != null && mounted) {
        setState(() {
          _pickedPath = picked.path;
          _removeImage = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saveError = 'カメラまたは写真を開けませんでした。端末の設定でアクセスを許可してください。');
      }
    }
  }

  bool get _hasImage =>
      _pickedPath != null ||
      (!_removeImage && widget.resource?.imagePath != null);

  Future<void> _save() async {
    final error = validateName(_name.text, label: '名前');
    setState(() {
      _error = error;
      _saveError = null;
    });
    if (error != null) return;

    setState(() => _saving = true);
    final state = AppScope.read(context);
    final base = widget.resource;
    final value = base == null
        ? Resource(name: _name.text.trim(), color: _color)
        : base.copyWith(name: _name.text.trim(), color: _color);
    try {
      final saved = await state.saveResourceWithImage(
        value,
        newImageSource: _pickedPath,
        removeImage: _removeImage,
      );
      if (mounted) Navigator.pop(context, saved);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = saveErrorMessage;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.resource == null ? '教材・活動を追加' : '教材・活動を編集'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _name,
            autofocus: widget.resource == null,
            maxLength: maxNameLength,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: '名前',
              hintText: '例: Dart公式ドキュメント、個人開発',
              errorText: _error,
            ),
          ),
          if (AppScope.of(context).images != null) ...[
            const Text('画像（任意）', style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 8),
            Row(
              children: [
                ResourceAvatar(
                  resource: Resource(
                    name: _name.text.isEmpty ? '?' : _name.text,
                    color: _color,
                    imagePath: _removeImage ? null : widget.resource?.imagePath,
                  ),
                  previewPath: _pickedPath,
                  width: 48,
                  height: 64,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Wrap(
                    spacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: _saving
                            ? null
                            : () => _pickImage(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: const Text('撮影'),
                      ),
                      TextButton.icon(
                        onPressed: _saving
                            ? null
                            : () => _pickImage(ImageSource.gallery),
                        icon:
                            const Icon(Icons.photo_library_outlined, size: 18),
                        label: const Text('写真から選ぶ'),
                      ),
                      if (_hasImage)
                        TextButton(
                          onPressed: _saving
                              ? null
                              : () => setState(() {
                                    _pickedPath = null;
                                    _removeImage = true;
                                  }),
                          child: const Text('外す'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ] else
            const SizedBox(height: 8),
          const Text('色', style: TextStyle(color: AppColors.muted)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final c in resourcePalette)
                Semantics(
                  label: '色${resourcePalette.indexOf(c) + 1}',
                  selected: c == _color,
                  button: true,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _color = c),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color:
                              c == _color ? AppColors.navy : Colors.transparent,
                          width: 3,
                        ),
                      ),
                      child: c == _color
                          ? const Icon(Icons.check,
                              color: Colors.white, size: 18)
                          : null,
                    ),
                  ),
                ),
            ],
          ),
          if (_saveError != null) ...[
            const SizedBox(height: 12),
            Text(_saveError!, style: const TextStyle(color: AppColors.danger)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('キャンセル'),
        ),
        TextButton(
          onPressed: _saving ? null : _save,
          child: const Text('保存'),
        ),
      ],
    );
  }
}

/// 目標の追加・編集ダイアログ。保存に成功したら保存後の値を返す。
Future<Goal?> showGoalDialog(BuildContext context, {Goal? goal}) {
  return showDialog<Goal>(
    context: context,
    builder: (_) => _GoalDialog(goal: goal),
  );
}

class _GoalDialog extends StatefulWidget {
  const _GoalDialog({this.goal});

  final Goal? goal;

  @override
  State<_GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends State<_GoalDialog> {
  late final TextEditingController _title =
      TextEditingController(text: widget.goal?.title ?? '');
  late DateTime? _dueDate = widget.goal?.dueDate;
  late int? _daysPerWeek = widget.goal?.daysPerWeek;
  late int? _dailyTarget = widget.goal?.dailyTargetMinutes;
  String? _error;
  String? _saveError;
  bool _saving = false;

  /// 頻度の選択肢（null は設定なし）。
  static const _frequencies = <int?, String>{
    null: 'なし',
    7: '毎日',
    5: '週5日',
    3: '週3日',
    1: '週1日',
  };

  /// 1日の時間の選択肢（分）。
  static const _targets = [15, 30, 60, 120];

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _adjustTarget(int delta) => setState(() {
        final next = (_dailyTarget ?? 0) + delta;
        _dailyTarget = next <= 0 ? null : next.clamp(5, 1440);
      });

  Future<void> _pickDueDate() async {
    final today = AppScope.read(context).today;
    final initial = _dueDate ?? today;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _dueDate = dateOnly(picked));
  }

  Future<void> _save() async {
    final error = validateName(_title.text, label: '目標');
    setState(() {
      _error = error;
      _saveError = null;
    });
    if (error != null) return;

    setState(() => _saving = true);
    final state = AppScope.read(context);
    final base = widget.goal;
    final value = base == null
        ? Goal(
            title: _title.text.trim(),
            dueDate: _dueDate,
            daysPerWeek: _daysPerWeek,
            dailyTargetMinutes: _dailyTarget,
          )
        : base.copyWith(
            title: _title.text.trim(),
            dueDate: _dueDate,
            clearDueDate: _dueDate == null,
            daysPerWeek: _daysPerWeek,
            clearDaysPerWeek: _daysPerWeek == null,
            dailyTargetMinutes: _dailyTarget,
            clearDailyTarget: _dailyTarget == null,
          );
    try {
      final saved = await state.saveGoal(value);
      if (mounted) Navigator.pop(context, saved);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = saveErrorMessage;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.goal == null ? '目標を追加' : '目標を編集'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _title,
            autofocus: widget.goal == null,
            maxLength: maxNameLength,
            decoration: InputDecoration(
              labelText: '目標',
              hintText: '例: ポートフォリオ完成、基本情報技術者試験合格',
              errorText: _error,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.event, color: AppColors.muted, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _dueDate == null
                      ? '期限なし'
                      : '期限: ${formatDateShort(_dueDate!)}',
                ),
              ),
              TextButton(
                onPressed: _pickDueDate,
                child: Text(_dueDate == null ? '期限を設定' : '変更'),
              ),
              if (_dueDate != null)
                IconButton(
                  tooltip: '期限を外す',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _dueDate = null),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const Text('習慣の目標（任意）',
              style: TextStyle(
                  fontWeight: FontWeight.w700, color: AppColors.navy)),
          const SizedBox(height: 8),
          const Text('頻度',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final e in _frequencies.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: _daysPerWeek == e.key,
                  onSelected: (_) => setState(() => _daysPerWeek = e.key),
                ),
            ],
          ),
          const SizedBox(height: 10),
          const Text('1日の時間',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              ChoiceChip(
                label: const Text('なし'),
                selected: _dailyTarget == null,
                onSelected: (_) => setState(() => _dailyTarget = null),
              ),
              for (final m in _targets)
                ChoiceChip(
                  label: Text(formatMinutes(m)),
                  selected: _dailyTarget == m,
                  onSelected: (_) => setState(() => _dailyTarget = m),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              IconButton(
                tooltip: '5分減らす',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.remove_circle_outline),
                onPressed:
                    _dailyTarget == null ? null : () => _adjustTarget(-5),
              ),
              Expanded(
                child: Text(
                  _dailyTarget == null
                      ? '1日の時間なし'
                      : '1日 ${formatMinutes(_dailyTarget!)}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, color: AppColors.navy),
                ),
              ),
              IconButton(
                tooltip: '5分増やす',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.add_circle_outline),
                onPressed: () => _adjustTarget(5),
              ),
            ],
          ),
          if (_daysPerWeek != null || _dailyTarget != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.highlight,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '目標: ${habitLabel(Goal(title: '', daysPerWeek: _daysPerWeek, dailyTargetMinutes: _dailyTarget))}',
                style: const TextStyle(
                    fontWeight: FontWeight.w700, color: AppColors.primary),
              ),
            ),
          if (_saveError != null) ...[
            const SizedBox(height: 12),
            Text(_saveError!, style: const TextStyle(color: AppColors.danger)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('キャンセル'),
        ),
        TextButton(
          onPressed: _saving ? null : _save,
          child: const Text('保存'),
        ),
      ],
    );
  }
}
