import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../logic/aggregation.dart';
import '../../logic/date_utils.dart';
import '../../logic/study_timer.dart';
import '../../logic/validation.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../navigation.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/edit_dialogs.dart';
import '../../services/timer_draft_store.dart';
import '../../services/timer_notifier.dart';
import '../widgets/study_timer_panel.dart';

/// 学習記録の追加・編集画面。
///
/// 画面全体をスクロールできるため、ソフトキーボード表示中も保存ボタンまで届く。
/// 保存エラー時は入力内容をそのまま残す。
class RecordEditScreen extends StatefulWidget {
  const RecordEditScreen({
    super.key,
    this.record,
    this.initialGoalId,
    this.initialDate,
  });

  final StudyRecord? record;
  final int? initialGoalId;

  /// 新規作成時の日付（カレンダーで選んだ日など）。省略時は今日。
  final DateTime? initialDate;

  @override
  State<RecordEditScreen> createState() => _RecordEditScreenState();
}

class _RecordEditScreenState extends State<RecordEditScreen>
    with WidgetsBindingObserver {
  late DateTime _date;
  late final TextEditingController _minutes;
  late final TextEditingController _note;
  int? _resourceId;
  int? _goalId;
  RecordInputErrors _errors = const RecordInputErrors();
  String? _saveError;
  bool _saving = false;
  bool _initialized = false;

  /// 前回、計測したまま閉じた記録（新規追加のときだけ引き継ぐ）。
  late final TimerDraft? _draft =
      widget.record == null ? timerDraftStore.current : null;

  /// ストップウォッチ・タイマー（新規追加時のみ表示）。
  late final StudyTimerController _timer = _createTimer();

  StudyTimerController _createTimer() {
    final d = _draft;
    if (d == null) {
      return StudyTimerController(
        // 学習時間の入力は、既定でタイマー（アナログ文字盤）にする。
        initialMode: TimerMode.countdown,
        onFinished: _onTimerFinished,
      );
    }
    return StudyTimerController(
      initialMode: d.mode,
      onFinished: _onTimerFinished,
      restoredTimer: StudyTimer.restore(
        target: Duration(minutes: d.targetMinutes),
        accumulated: d.accumulated,
        runningSince: d.runningSince,
      ),
      finished: d.finished,
      analogDial: d.analogDial,
    );
  }

  bool get _isEditing => widget.record != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 計測した時間を分に丸めて学習時間へ反映する。
    _timer.addListener(() {
      final m = _timer.recordMinutes;
      if (m > 0 && _minutes.text != '$m') _minutes.text = '$m';
      _syncTimerNotification();
      _saveDraftIfTimerChanged();
    });
    final r = widget.record;
    final d = _draft;
    final restoredMinutes = _timer.recordMinutes;
    _minutes = TextEditingController(
        text: r?.durationMinutes.toString() ??
            (restoredMinutes > 0 ? '$restoredMinutes' : ''));
    _note = TextEditingController(text: r?.note ?? d?.note ?? '');
    _resourceId = r?.resourceId ?? d?.resourceId;
    _goalId = r?.goalId ?? d?.goalId ?? widget.initialGoalId;
    // 入力に合わせて換算表示を更新し、分数のエラーを消す。
    _minutes.addListener(() => setState(() {
          if (_errors.minutes != null) {
            _errors = RecordInputErrors(date: _errors.date);
          }
        }));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final state = AppScope.read(context);
    _date = widget.record?.studyDate ??
        _draft?.studyDate ??
        widget.initialDate ??
        state.today;
    // 新規作成で教材が1つだけなら最初から選んでおく。
    if (_draft == null &&
        _resourceId == null &&
        state.activeResources.length == 1) {
      _resourceId = state.activeResources.first.id;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // 画面を閉じたら（保存・破棄とも）計測中の記録とタイマー終了の予約通知は取り消す
    if (!_isEditing) timerDraftStore.clear();
    if (_notificationScheduled) timerNotifier.cancelTimerEnd();
    _timer.dispose();
    _minutes.dispose();
    _note.dispose();
    super.dispose();
  }

  /// タイマー（カウントダウン）が動いている間だけ、終了時刻に端末の通知を予約する。
  /// アプリを閉じていても、時間になったらお知らせが届く。
  bool _notificationScheduled = false;

  void _syncTimerNotification() {
    final shouldSchedule =
        _timer.mode == TimerMode.countdown && _timer.isRunning;
    if (shouldSchedule && !_notificationScheduled) {
      _notificationScheduled = true;
      timerNotifier.scheduleTimerEnd(
        _timer.display,
        body:
            '${formatMinutes(_timer.timer.target.inMinutes)}のタイマーが終わりました。記録しましょう！',
      );
    } else if (!shouldSchedule && _notificationScheduled) {
      _notificationScheduled = false;
      if (!_timer.isFinished) timerNotifier.cancelTimerEnd();
    }
  }

  /// アプリがバックグラウンドに回るときは、入力途中の内容も含めて保存する
  /// （そのまま OS に終了されても、次に開いたとき計測を続けられるように）。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _saveDraft();
    }
  }

  /// 最後に保存したタイマーの状態（毎秒の表示更新では書き込まないため）。
  String? _savedTimerKey;

  String get _timerKey => [
        _timer.mode.name,
        _timer.timer.target.inMinutes,
        _timer.timer.accumulated.inMilliseconds,
        _timer.timer.runningSince?.millisecondsSinceEpoch,
        _timer.isFinished,
        _timer.analogDial,
      ].join('|');

  void _saveDraftIfTimerChanged() {
    if (_timerKey != _savedTimerKey) _saveDraft();
  }

  /// 計測中（一度でも動かした）なら保存し、そうでなければ消す。
  void _saveDraft() {
    if (_isEditing || _saving) return;
    _savedTimerKey = _timerKey;
    if (!_timer.hasStarted) {
      if (timerDraftStore.current != null) timerDraftStore.clear();
      return;
    }
    timerDraftStore.save(TimerDraft(
      mode: _timer.mode,
      targetMinutes: _timer.timer.target.inMinutes,
      accumulated: _timer.timer.accumulated,
      runningSince: _timer.timer.runningSince,
      finished: _timer.isFinished,
      analogDial: _timer.analogDial,
      studyDate: _initialized ? _date : null,
      resourceId: _resourceId,
      goalId: _goalId,
      note: _note.text,
    ));
  }

  void _onTimerFinished() {
    HapticFeedback.heavyImpact();
    SystemSound.play(SystemSoundType.alert);
  }

  /// 計測した時間がある状態で閉じるときは確認する。
  Future<bool> _confirmLeave() async {
    if (_saving || !_timer.hasStarted) return true;
    return confirmDialog(
      context,
      title: '計測を終了しますか？',
      message: '計測した時間は保存されません。記録する場合は「保存」を押してください。',
      confirmLabel: '保存せずに閉じる',
      destructive: true,
    );
  }

  Future<void> _pickDate() async {
    final today = AppScope.read(context).today;
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(today) ? today : _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(today.year, today.month, today.day),
      helpText: '学習日を選択',
    );
    if (picked != null) {
      setState(() {
        _date = dateOnly(picked);
        _errors = RecordInputErrors(minutes: _errors.minutes);
      });
    }
  }

  Future<void> _addResource() async {
    final saved = await showResourceDialog(context);
    if (saved != null && mounted) setState(() => _resourceId = saved.id);
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    // 計測中なら止めて、その時点の時間で保存する。
    if (_timer.isRunning) _timer.pause();
    final state = AppScope.read(context);
    final errors = validateRecordInput(
      date: _date,
      minutesText: _minutes.text,
      today: state.today,
    );
    setState(() {
      _errors = errors;
      _saveError = null;
    });
    if (!errors.isValid) return;

    // 教材を選んでいなければ、「教材なし」で記録してよいか確認する。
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

    setState(() => _saving = true);
    try {
      await state.saveRecord(
        original: widget.record,
        studyDate: _date,
        durationMinutes: int.parse(_minutes.text.trim()),
        resourceId: _resourceId,
        goalId: _goalId,
        note: _note.text,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(content: Text(_isEditing ? '記録を更新しました' : '記録を保存しました')),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = '保存できませんでした。入力内容はそのまま残っています。もう一度お試しください。';
        });
      }
    }
  }

  Future<void> _delete() async {
    final ok = await confirmDialog(
      context,
      title: 'この記録を削除しますか？',
      message: '削除した記録は元に戻せません。',
      confirmLabel: '削除',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final state = AppScope.read(context);
    setState(() => _saving = true);
    try {
      await state.deleteRecord(widget.record!.id!);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(const SnackBar(content: Text('記録を削除しました')));
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = '削除できませんでした。もう一度お試しください。';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);

    // 新規ではアーカイブ済みを選択肢から外す。既存記録の編集では元の項目を残す。
    final resourceOptions = [
      ...state.activeResources,
      ...state.archivedResources
          .where((r) => r.id == widget.record?.resourceId),
    ];
    if (_resourceId != null &&
        !resourceOptions.any((r) => r.id == _resourceId)) {
      _resourceId = null;
    }

    // 進行中の目標＋（編集時は）元の目標。
    final keepGoalIds = {widget.record?.goalId, widget.initialGoalId};
    final goalOptions = [
      ...state.goals.where((g) => !g.isAchieved || keepGoalIds.contains(g.id)),
    ];
    if (_goalId != null && !goalOptions.any((g) => g.id == _goalId)) {
      _goalId = null;
    }

    final minutesValue = int.tryParse(_minutes.text.trim());

    return WillPopScope(
      onWillPop: _confirmLeave,
      child: _buildScaffold(
          context, state, resourceOptions, goalOptions, minutesValue),
    );
  }

  Widget _buildScaffold(
    BuildContext context,
    AppState state,
    List<Resource> resourceOptions,
    List<Goal> goalOptions,
    int? minutesValue,
  ) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        // 右上のボタンが増えたので、狭い画面では文字を縮めて1行に収める
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(_isEditing ? '学習記録を編集' : '学習記録を追加'),
        ),
        actions: [
          IconButton(
            tooltip: '教材・活動を追加',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add),
            onPressed: _addResource,
          ),
          IconButton(
            tooltip: '教材・活動の管理',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.menu_book_outlined),
            onPressed: () => openResources(context),
          ),
          // タイトルの横の「記録」ボタン（下の「保存」と同じ動作）
          Padding(
            padding: const EdgeInsets.only(right: 12, left: 4),
            child: FilledButton(
              key: const ValueKey('appbar-record'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(72, 40),
                padding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              onPressed: _saving ? null : _save,
              child: const Text('記録'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        // キーボードを開いたままスクロールして保存ボタンへ届くようにする。
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_isEditing) ...[
                const SizedBox(height: 8),
                StudyTimerPanel(
                  controller: _timer,
                  resource: state.resourceById[_resourceId],
                ),
              ],
              _label('日付'),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _pickDate,
                child: InputDecorator(
                  decoration: InputDecoration(
                    suffixIcon: const Icon(Icons.calendar_today_outlined),
                    errorText: _errors.date,
                  ),
                  child: Text(formatDateShort(_date),
                      style: const TextStyle(fontSize: 16)),
                ),
              ),
              _label('教材・活動'),
              if (resourceOptions.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '教材・活動がまだありません。\n参考書、技術文書、コーディング、個人開発など、自由な名前で追加できます。'
                          '追加しなくても「教材なし」で記録できます。',
                          style: TextStyle(color: AppColors.muted, height: 1.5),
                        ),
                        const SizedBox(height: 8),
                        FilledButton.tonalIcon(
                          onPressed: _addResource,
                          icon: const Icon(Icons.add),
                          label: const Text('教材・活動を追加'),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                if (!_isEditing) ...[
                  _TopResourcePicker(
                    resources: state.topResources(),
                    selectedId: _resourceId,
                    // 選択中のカードをもう一度押すと解除（教材なし）
                    onSelect: (id) => setState(
                        () => _resourceId = id == _resourceId ? null : id),
                  ),
                  const SizedBox(height: 10),
                ],
                DropdownButtonFormField<int?>(
                  value: _resourceId,
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('教材なし',
                          style: TextStyle(color: AppColors.muted)),
                    ),
                    for (final r in resourceOptions)
                      DropdownMenuItem(
                        value: r.id,
                        child: Row(
                          children: [
                            ColorDot(color: r.color),
                            const SizedBox(width: 10),
                            Flexible(
                              child:
                                  Text(r.name, overflow: TextOverflow.ellipsis),
                            ),
                            if (r.isArchived) ...[
                              const SizedBox(width: 6),
                              const SmallTag('アーカイブ済み'),
                            ],
                          ],
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _resourceId = v),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _addResource,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('新しい教材・活動を追加'),
                  ),
                ),
              ],
              _label('学習時間（分）'),
              TextField(
                controller: _minutes,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  hintText: '例: 45',
                  suffixText: '分',
                  errorText: _errors.minutes,
                  helperText: minutesValue != null &&
                          minutesValue >= minDurationMinutes &&
                          minutesValue <= maxDurationMinutes
                      ? '= ${formatMinutes(minutesValue)}'
                      : '1〜1,440分',
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final m in const [15, 30, 45, 60, 90, 120])
                    ActionChip(
                      label: Text(formatMinutes(m)),
                      onPressed: () {
                        _minutes.text = '$m';
                        setState(() =>
                            _errors = RecordInputErrors(date: _errors.date));
                      },
                    ),
                ],
              ),
              _label('関連する目標（任意）'),
              DropdownButtonFormField<int?>(
                value: _goalId,
                isExpanded: true,
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('なし')),
                  for (final g in goalOptions)
                    DropdownMenuItem<int?>(
                      value: g.id,
                      child: Text(
                        g.isAchieved ? '${g.title}（達成）' : g.title,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _goalId = v),
              ),
              _label('メモ（任意）'),
              TextField(
                controller: _note,
                minLines: 3,
                maxLines: 6,
                maxLength: maxNoteLength,
                decoration: const InputDecoration(
                  hintText: '学んだこと、気づき、次にやること',
                ),
              ),
              if (_saveError != null)
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: AppColors.danger),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(_saveError!,
                            style: const TextStyle(color: AppColors.danger)),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const Text('保存'),
              ),
              if (_isEditing) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _saving ? null : _delete,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('この記録を削除'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6, left: 4),
        child: Text(
          text,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: AppColors.navy,
          ),
        ),
      );
}

/// よく使う教材・活動（上位3件）を画像付きのカードで並べ、タップで選べるようにする。
class _TopResourcePicker extends StatelessWidget {
  const _TopResourcePicker({
    required this.resources,
    required this.selectedId,
    required this.onSelect,
  });

  final List<Resource> resources;
  final int? selectedId;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    if (resources.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 6),
          child: Text('よく使う教材・活動',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ),
        Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: i < resources.length
                    ? _ResourceCard(
                        key: ValueKey('top-resource-${resources[i].id}'),
                        resource: resources[i],
                        selected: resources[i].id == selectedId,
                        onTap: () => onSelect(resources[i].id!),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _ResourceCard extends StatelessWidget {
  const _ResourceCard({
    super.key,
    required this.resource,
    required this.selected,
    required this.onTap,
  });

  final Resource resource;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${resource.name}を選択',
      excludeSemantics: true,
      child: Material(
        color: selected ? AppColors.highlight : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? AppColors.primary : AppColors.grid,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
            child: Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ResourceAvatar(resource: resource, width: 56, height: 74),
                    if (selected)
                      const Positioned(
                        right: -8,
                        top: -8,
                        child: CircleAvatar(
                          radius: 11,
                          backgroundColor: AppColors.primary,
                          child:
                              Icon(Icons.check, size: 14, color: Colors.white),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 34,
                  child: Text(
                    resource.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      color: AppColors.navy,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
