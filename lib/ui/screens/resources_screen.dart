import 'package:flutter/material.dart';

import '../../logic/aggregation.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/edit_dialogs.dart';

/// 教材・活動の登録・編集・アーカイブ。
class ResourcesScreen extends StatelessWidget {
  const ResourcesScreen({super.key});

  Future<void> _setArchived(
      BuildContext context, Resource resource, bool archived) async {
    try {
      await AppScope.read(context).setResourceArchived(resource, archived);
      if (context.mounted) {
        showMessage(
          context,
          archived
              ? '「${resource.name}」をアーカイブしました。過去の記録は集計に残ります。'
              : '「${resource.name}」を戻しました',
        );
      }
    } catch (_) {
      if (context.mounted) showMessage(context, saveErrorMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final active = state.activeResources;
    final archived = state.archivedResources;

    return Scaffold(
      appBar: AppBar(title: const Text('教材・活動')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'resource-add',
        onPressed: () => showResourceDialog(context),
        icon: const Icon(Icons.add),
        label: const Text('追加'),
      ),
      body: LoadGate(
        builder: (context) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Text(
                '参考書、技術文書、コーディング、個人開発など、学習に使うものを自由な名前で登録します。',
                style: TextStyle(color: AppColors.muted, height: 1.5),
              ),
            ),
            const SectionHeader('使用中'),
            if (active.isEmpty)
              EmptyState(
                icon: Icons.menu_book_outlined,
                message: '教材・活動がありません。\n例: Dart公式ドキュメント、Flutter UI実装、個人開発',
                actionLabel: '教材・活動を追加',
                onAction: () => showResourceDialog(context),
              )
            else
              _ResourceList(
                resources: active,
                onToggleArchive: (r) => _setArchived(context, r, true),
              ),
            if (archived.isNotEmpty) ...[
              const SectionHeader('アーカイブ済み'),
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
                child: Text(
                  '新しい記録の選択肢には表示されませんが、過去の記録・グラフ・表には残ります。',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ),
              _ResourceList(
                resources: archived,
                onToggleArchive: (r) => _setArchived(context, r, false),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ResourceList extends StatelessWidget {
  const _ResourceList({required this.resources, required this.onToggleArchive});

  final List<Resource> resources;
  final ValueChanged<Resource> onToggleArchive;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < resources.length; i++) ...[
            if (i > 0) const Divider(indent: 16, endIndent: 16),
            ListTile(
              leading: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ColorBar(color: resources[i].color, height: 44),
                  const SizedBox(width: 8),
                  ResourceAvatar(resource: resources[i], width: 34, height: 44),
                ],
              ),
              title: Text(
                resources[i].name,
                style: TextStyle(
                  color: resources[i].isArchived
                      ? AppColors.muted
                      : AppColors.navy,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '累計 ${formatMinutes(state.totalMinutesForResource(resources[i].id!))}',
              ),
              onTap: () => showResourceDialog(context, resource: resources[i]),
              trailing: PopupMenuButton<String>(
                tooltip: 'メニュー',
                onSelected: (v) {
                  if (v == 'edit') {
                    showResourceDialog(context, resource: resources[i]);
                  } else {
                    onToggleArchive(resources[i]);
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('編集')),
                  PopupMenuItem(
                    value: 'archive',
                    child:
                        Text(resources[i].isArchived ? 'アーカイブから戻す' : 'アーカイブ'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
