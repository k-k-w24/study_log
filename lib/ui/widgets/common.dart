import 'dart:io';

import 'package:flutter/material.dart';

import '../../logic/aggregation.dart';
import '../../logic/date_utils.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';

/// 教材・活動の色を示す縦線。
class ColorBar extends StatelessWidget {
  const ColorBar({super.key, required this.color, this.height = 32});

  final int color;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
        width: 5,
        height: height,
        decoration: BoxDecoration(
          color: Color(color),
          borderRadius: BorderRadius.circular(3),
        ),
      );
}

/// 教材・活動の画像。画像がなければ教材の色に頭文字を重ねて表示する。
class ResourceAvatar extends StatelessWidget {
  const ResourceAvatar({
    super.key,
    required this.resource,
    this.width = 40,
    this.height = 52,
    this.previewPath,
  });

  final Resource resource;
  final double width;
  final double height;

  /// 保存前のプレビュー用（端末上の画像ファイルの絶対パス）。
  final String? previewPath;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).images;
    final name = resource.imagePath;
    final file = previewPath != null
        ? File(previewPath!)
        : (store != null && name != null ? store.fileFor(name) : null);

    final fallback = Container(
      color: Color(resource.color),
      alignment: Alignment.center,
      child: Text(
        resource.name.isEmpty ? '?' : resource.name.characters.first,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: width * 0.42,
        ),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        width: width,
        height: height,
        child: file == null
            ? fallback
            : Image.file(
                file,
                fit: BoxFit.cover,
                cacheWidth: (width * 3).round(),
                errorBuilder: (_, __, ___) => fallback,
              ),
      ),
    );
  }
}

class ColorDot extends StatelessWidget {
  const ColorDot({super.key, required this.color, this.size = 12});

  final int color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: Color(color), shape: BoxShape.circle),
      );
}

class SmallTag extends StatelessWidget {
  const SmallTag(this.text, {super.key, this.color = AppColors.muted});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          border: Border.all(color: color.withOpacity(0.5)),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(text, style: TextStyle(fontSize: 11, color: color)),
      );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                ),
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      );
}

/// 空状態の案内。
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(
          children: [
            Icon(icon, size: 40, color: AppColors.subtle),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, height: 1.5),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 16),
              FilledButton.tonal(
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 読み込み中・読み込みエラーの表示。正常時は [builder] を表示する。
class LoadGate extends StatelessWidget {
  const LoadGate({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.loadError != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: EmptyState(
            icon: Icons.error_outline,
            message: '記録を読み込めませんでした。\n${state.loadError}',
            actionLabel: '再読み込み',
            onAction: state.load,
          ),
        ),
      );
    }
    return builder(context);
  }
}

/// 学習記録の1行。
class RecordTile extends StatelessWidget {
  const RecordTile({
    super.key,
    required this.record,
    required this.onTap,
    this.showDate = true,
  });

  final StudyRecord record;
  final VoidCallback onTap;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // 教材なしの記録は「教材なし」として表示する。
    final resource = record.resourceId == null
        ? noResource
        : state.resourceById[record.resourceId];
    final goal = record.goalId == null ? null : state.goalById[record.goalId];
    final subtitleParts = <String>[
      if (showDate) formatDateShort(record.studyDate),
      if (goal != null) '目標: ${goal.title}',
    ];

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            ColorBar(color: resource?.color ?? 0xFF9E9E9E, height: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        resource?.name ?? '（不明な教材）',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppColors.navy,
                        ),
                      ),
                      if (resource?.isArchived ?? false)
                        const SmallTag('アーカイブ済み'),
                    ],
                  ),
                  if (subtitleParts.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitleParts.join('・'),
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.muted),
                      ),
                    ),
                  if (record.note != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        record.note!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.subtle),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatMinutes(record.durationMinutes),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.navy,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'キャンセル',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(cancelLabel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: destructive
              ? TextButton.styleFrom(foregroundColor: AppColors.danger)
              : null,
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

const String saveErrorMessage = '保存できませんでした。もう一度お試しください。';
