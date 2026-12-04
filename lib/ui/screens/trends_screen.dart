import 'package:flutter/material.dart';

import '../../logic/aggregation.dart';
import '../../state/app_state.dart';
import '../navigation.dart';
import '../theme.dart';
import '../widgets/breakdown_table.dart';
import '../widgets/common.dart';
import '../widgets/stacked_bar_chart.dart';
import '../widgets/trend_filter_sheet.dart';

/// 学習推移。
///
/// 縦画面では 見出し → 期間合計 → 日・週・月の切替 → 前後移動 → 絞り込み
/// → 積み上げ棒グラフ → 内訳表 の順に表示する。グラフ・表・合計は同じ集計結果を使う。
class TrendsScreen extends StatefulWidget {
  const TrendsScreen({super.key});

  @override
  State<TrendsScreen> createState() => _TrendsScreenState();
}

class _TrendsScreenState extends State<TrendsScreen> {
  PeriodWindow? _window;
  TrendFilter _filter = TrendFilter.none;
  int? _selected;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 初期表示は今日を含む日単位の画面。
    _window ??=
        PeriodWindow.forAnchor(Granularity.day, AppScope.read(context).today);
  }

  void _setWindow(PeriodWindow w) => setState(() {
        _window = w;
        _selected = null;
      });

  void _setFilter(TrendFilter f) => setState(() {
        _filter = f;
        _selected = null;
      });

  Future<void> _openFilter() async {
    final state = AppScope.read(context);
    final result = await showTrendFilterSheet(
      context,
      current: _filter,
      resources: [...state.activeResources, ...state.archivedResources],
      goals: state.goals,
    );
    if (result != null) _setFilter(result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('学習推移')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'trends-record-add',
        onPressed: () => openRecordEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('記録を追加'),
      ),
      body: LoadGate(builder: _buildBody),
    );
  }

  Widget _buildBody(BuildContext context) {
    final state = AppScope.of(context);
    final today = state.today;
    final window = _window!;
    final result = aggregate(
      records: state.records,
      resources: state.resourceById,
      window: window,
      filter: _filter,
    );
    final selected = _selected;

    return ListView(
      // 右下の「記録を追加」ボタンで内訳表が隠れないよう下に余白を取る
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      children: [
        // これまでの総学習時間（数字が増えていくアニメーションと「すごいね！」）
        if (state.records.isNotEmpty) ...[
          TotalStudyCard(
            totalMinutes:
                state.records.fold(0, (s, r) => s + r.durationMinutes),
            recordCount: state.records.length,
            studyDays: state.records.map((r) => r.studyDate).toSet().length,
          ),
          const SizedBox(height: 16),
        ],
        // 期間合計
        Semantics(
          container: true,
          label: '期間合計 ${formatMinutes(result.total)}',
          excludeSemantics: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text('期間合計',
                  style: TextStyle(color: AppColors.muted, fontSize: 13)),
              const SizedBox(width: 10),
              Text(
                formatMinutes(result.total),
                style: const TextStyle(
                  fontSize: 28,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              const Spacer(),
              Text('${result.recordCount}件',
                  style: const TextStyle(color: AppColors.muted)),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 日・週・月の切替
        SegmentedButton<Granularity>(
          showSelectedIcon: false,
          style: ButtonStyle(
            backgroundColor: MaterialStateProperty.resolveWith((s) =>
                s.contains(MaterialState.selected)
                    ? AppColors.surface
                    : AppColors.grid.withOpacity(0.6)),
            foregroundColor: MaterialStateProperty.resolveWith((s) =>
                s.contains(MaterialState.selected)
                    ? AppColors.navy
                    : AppColors.muted),
          ),
          segments: [
            for (final g in Granularity.values)
              ButtonSegment(value: g, label: Text(g.label)),
          ],
          selected: {window.granularity},
          onSelectionChanged: (s) =>
              _setWindow(window.switchTo(s.first, today)),
        ),
        const SizedBox(height: 8),

        // 前後移動
        Row(
          children: [
            IconButton(
              tooltip: '前の期間',
              color: AppColors.primary,
              icon: const Icon(Icons.chevron_left, size: 32),
              onPressed: () => _setWindow(window.shift(-1)),
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  window.rangeLabel,
                  style: const TextStyle(
                    fontSize: 15,
                    color: AppColors.navy,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: '次の期間',
              color: AppColors.primary,
              icon: const Icon(Icons.chevron_right, size: 32),
              onPressed: window.canGoNext(today)
                  ? () => _setWindow(window.shift(1))
                  : null,
            ),
          ],
        ),
        if (!window.contains(today))
          Center(
            child: TextButton.icon(
              onPressed: () =>
                  _setWindow(PeriodWindow.forAnchor(window.granularity, today)),
              icon: const Icon(Icons.today, size: 18),
              label: const Text('今日を含む期間へ'),
            ),
          ),
        const SizedBox(height: 4),

        // 絞り込み
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  foregroundColor:
                      _filter.isActive ? AppColors.primary : AppColors.navy,
                  side: BorderSide(
                    color:
                        _filter.isActive ? AppColors.primary : AppColors.grid,
                  ),
                ),
                onPressed: _openFilter,
                icon: Icon(_filter.isActive
                    ? Icons.filter_alt
                    : Icons.arrow_drop_down),
                label: Text(
                  filterLabel(_filter, state.resourceById, state.goalById),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (_filter.isActive)
              IconButton(
                tooltip: '絞り込みを解除',
                icon: const Icon(Icons.close),
                onPressed: () => _setFilter(TrendFilter.none),
              ),
          ],
        ),
        const SizedBox(height: 12),

        // 積み上げ棒グラフ
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 12, 8),
            child: StackedBarChart(
              result: result,
              selectedIndex: selected,
              onSelect: (i) => setState(() => _selected = i),
            ),
          ),
        ),

        // タップした期間の内訳
        if (selected != null) ...[
          const SizedBox(height: 12),
          _SelectedPeriodCard(result: result, index: selected),
        ],
        const SizedBox(height: 12),

        // 内訳表 または 空状態
        if (state.records.isEmpty)
          EmptyState(
            icon: Icons.edit_note,
            message: '学習記録がまだありません。',
            actionLabel: '最初の記録を追加',
            onAction: () => openRecordEditor(context),
          )
        else if (result.isEmpty && _filter.isActive)
          EmptyState(
            icon: Icons.filter_alt_off_outlined,
            message: 'この期間に、選択した条件に該当する記録はありません。',
            actionLabel: '絞り込みを解除',
            onAction: () => _setFilter(TrendFilter.none),
          )
        else if (result.isEmpty)
          EmptyState(
            icon: Icons.event_busy_outlined,
            message: 'この期間の記録はありません。',
            actionLabel: '記録を追加',
            onAction: () => openRecordEditor(context),
          )
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: BreakdownTable(
                result: result,
                selectedIndex: selected,
                focusIndex: window.indexOf(today),
                onSelect: (i) => setState(() => _selected = i),
              ),
            ),
          ),
      ],
    );
  }
}

class _SelectedPeriodCard extends StatelessWidget {
  const _SelectedPeriodCard({required this.result, required this.index});

  final TrendResult result;
  final int index;

  @override
  Widget build(BuildContext context) {
    final rows = result.rows.where((r) => r.minutes[index] > 0).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    result.window.spokenLabel(index),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, color: AppColors.navy),
                  ),
                ),
                Text(
                  '合計 ${formatMinutes(result.periodTotals[index])}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: AppColors.navy),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (rows.isEmpty)
              const Text('記録はありません', style: TextStyle(color: AppColors.muted))
            else
              for (final row in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      ColorDot(color: row.resource.color),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(row.resource.name,
                            overflow: TextOverflow.ellipsis),
                      ),
                      Text(formatMinutes(row.minutes[index])),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// 総学習時間に応じたほめ言葉。
String praiseFor(int totalMinutes) {
  if (totalMinutes < 60) return 'いいスタート！';
  if (totalMinutes < 600) return 'その調子！';
  if (totalMinutes < 3000) return 'すごいね！';
  if (totalMinutes < 6000) return 'とてもすごい！';
  return '圧倒的！';
}

/// これまでの総学習時間。表示時に数字が 0 から増えていき、
/// 最後に「すごいね！」などのほめ言葉がフェードインする。
class TotalStudyCard extends StatefulWidget {
  const TotalStudyCard({
    super.key,
    required this.totalMinutes,
    required this.recordCount,
    required this.studyDays,
  });

  final int totalMinutes;
  final int recordCount;
  final int studyDays;

  @override
  State<TotalStudyCard> createState() => _TotalStudyCardState();
}

class _TotalStudyCardState extends State<TotalStudyCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  /// タブが表示されたときに最初からアニメーションする（裏で作られたときは待つ）。
  bool _wasVisible = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.of(context);
    if (visible && !_wasVisible) _c.forward(from: 0);
    _wasVisible = visible;
  }

  // 数字は前半〜中盤で増え、ほめ言葉は最後にフェードインする
  late final Animation<double> _count = CurvedAnimation(
      parent: _c, curve: const Interval(0, 0.7, curve: Curves.easeOutCubic));
  late final Animation<double> _badge = CurvedAnimation(
      parent: _c, curve: const Interval(0.7, 1, curve: Curves.easeOut));

  @override
  void didUpdateWidget(TotalStudyCard old) {
    super.didUpdateWidget(old);
    // 記録が増えたら、もう一度お祝いする
    if (widget.totalMinutes > old.totalMinutes) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final praise = praiseFor(widget.totalMinutes);
    return Semantics(
      container: true,
      label: 'これまでの総学習時間 ${formatMinutes(widget.totalMinutes)}、$praise',
      excludeSemantics: true,
      // 他のカードと同じ白地。グラデーションやトロフィーは使わず、
      // 数字そのものを主役にする。
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final shown = (widget.totalMinutes * _count.value).round();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('これまでの総学習時間',
                            style: TextStyle(
                                fontSize: 13, color: AppColors.muted)),
                      ),
                      // ほめ言葉は数字が止まったあと、そっと出る
                      Opacity(
                        opacity: _badge.value,
                        child: Text(
                          praise,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formatMinutes(shown),
                      style: const TextStyle(
                        fontSize: 30,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${widget.studyDays}日・${widget.recordCount}件の記録',
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.subtle),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
