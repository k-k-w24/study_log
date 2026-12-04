import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../logic/aggregation.dart';
import '../theme.dart';
import 'common.dart';

/// 教材・活動 × 期間の内訳表。
///
/// 教材名の列は固定し、期間の列は狭い画面では横スクロールする。
/// 画面が広い（タブレットなど）場合は列幅を広げて画面幅に収める。
class BreakdownTable extends StatefulWidget {
  const BreakdownTable({
    super.key,
    required this.result,
    required this.selectedIndex,
    required this.onSelect,
    this.focusIndex,
  });

  final TrendResult result;
  final int? selectedIndex;
  final ValueChanged<int?> onSelect;

  /// 未選択時に表示しておく列（今日を含む期間など）。
  final int? focusIndex;

  @override
  State<BreakdownTable> createState() => _BreakdownTableState();
}

class _BreakdownTableState extends State<BreakdownTable> {
  static const double headerHeight = 44;
  static const double rowHeight = 64;
  static const double totalHeight = 48;
  static const double minColumnWidth = 78;

  final _scroll = ScrollController();
  double _columnWidth = minColumnWidth;
  double _viewportWidth = 0;

  @override
  void initState() {
    super.initState();
    _scheduleScroll(animate: false);
  }

  @override
  void didUpdateWidget(BreakdownTable old) {
    super.didUpdateWidget(old);
    final windowChanged =
        old.result.window.start != widget.result.window.start ||
            old.result.window.granularity != widget.result.window.granularity;
    if (windowChanged) {
      _scheduleScroll(animate: false);
    } else if (widget.selectedIndex != null &&
        widget.selectedIndex != old.selectedIndex) {
      _scheduleScroll(animate: true);
    }
  }

  /// 選択中の列（なければ [BreakdownTable.focusIndex]）が見えるように横スクロールする。
  void _scheduleScroll({required bool animate}) {
    final index = widget.selectedIndex ?? widget.focusIndex;
    if (index == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final target =
          (index * _columnWidth - (_viewportWidth - _columnWidth) / 2)
              .clamp(0.0, _scroll.position.maxScrollExtent);
      if (animate) {
        _scroll.animateTo(target,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      } else {
        _scroll.jumpTo(target);
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final window = result.window;
    final n = window.length;

    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final nameWidth = math.min(150.0, width * 0.34);
      _viewportWidth = width - nameWidth;
      _columnWidth = math.max(minColumnWidth, _viewportWidth / n);

      const headerStyle = TextStyle(
          fontSize: 12, color: AppColors.muted, fontWeight: FontWeight.w600);

      Widget nameColumn = Column(
        children: [
          Container(
            height: headerHeight,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.only(left: 12),
            child: const Text('教材・活動', style: headerStyle),
          ),
          for (final row in result.rows)
            Container(
              height: rowHeight,
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.grid)),
              ),
              padding: const EdgeInsets.only(left: 8, right: 6),
              child: Row(
                children: [
                  ColorBar(color: row.resource.color, height: 40),
                  const SizedBox(width: 6),
                  ResourceAvatar(resource: row.resource, width: 28, height: 38),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.resource.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.25,
                            color: AppColors.navy,
                          ),
                        ),
                        if (row.resource.isArchived)
                          const Text('アーカイブ済み',
                              style: TextStyle(
                                  fontSize: 10, color: AppColors.subtle)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          Container(
            height: totalHeight,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.only(left: 12),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.navy, width: 1)),
            ),
            child: const Text('合計',
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: AppColors.navy)),
          ),
        ],
      );

      Widget cell(String text, String spoken,
          {bool bold = false, required int index}) {
        final zero = text == '0分';
        return Semantics(
          label: spoken,
          excludeSemantics: true,
          child: SizedBox(
            width: _columnWidth,
            child: Center(
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: zero ? AppColors.subtle : AppColors.navy,
                  fontWeight: bold || index == widget.selectedIndex
                      ? FontWeight.w700
                      : FontWeight.w500,
                ),
              ),
            ),
          ),
        );
      }

      final valueColumns = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: headerHeight,
            child: Row(
              children: [
                for (var i = 0; i < n; i++)
                  Semantics(
                    button: true,
                    selected: i == widget.selectedIndex,
                    label: '${window.spokenLabel(i)}の列',
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: () =>
                          widget.onSelect(i == widget.selectedIndex ? null : i),
                      child: SizedBox(
                        width: _columnWidth,
                        height: headerHeight,
                        child: Center(
                          child: Text(
                            window.columnLabel(i),
                            style: headerStyle.copyWith(
                              color: i == widget.selectedIndex
                                  ? AppColors.primary
                                  : AppColors.muted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          for (final row in result.rows)
            Container(
              height: rowHeight,
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.grid)),
              ),
              child: Row(
                children: [
                  for (var i = 0; i < n; i++)
                    cell(
                      formatMinutes(row.minutes[i]),
                      '${window.spokenLabel(i)}、${row.resource.name}、'
                      '${formatMinutes(row.minutes[i])}',
                      index: i,
                    ),
                ],
              ),
            ),
          Container(
            height: totalHeight,
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.navy, width: 1)),
            ),
            child: Row(
              children: [
                for (var i = 0; i < n; i++)
                  cell(
                    formatMinutes(result.periodTotals[i]),
                    '${window.spokenLabel(i)}、合計、'
                    '${formatMinutes(result.periodTotals[i])}',
                    bold: true,
                    index: i,
                  ),
              ],
            ),
          ),
        ],
      );

      final highlighted = Stack(
        children: [
          valueColumns,
          if (widget.selectedIndex != null)
            Positioned(
              left: widget.selectedIndex! * _columnWidth + 1,
              top: 0,
              bottom: 0,
              width: _columnWidth - 2,
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.primary, width: 2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
        ],
      );

      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: nameWidth, child: nameColumn),
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              child: SizedBox(width: _columnWidth * n, child: highlighted),
            ),
          ),
        ],
      );
    });
  }
}
