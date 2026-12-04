import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../logic/aggregation.dart';
import '../../logic/validation.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// タイムライン（SNS でおなじみのレイアウト）。
///
/// 投稿を区切り線で並べ、上部のタブで「すべて／学習記録／つぶやき」を切り替える。
/// 右下の丸いボタンから全画面の投稿画面を開く。
/// いまは端末内だけで動く（自分の投稿のみ）。他の人と共有するには、
/// SocialRepository をサーバー（例: Firebase）を使う実装に差し替える。
class TimelineScreen extends StatelessWidget {
  const TimelineScreen({super.key});

  static const int maxLength = 140;
  static const Color line = Color(0xFFE6EAEE);
  static const Color sub = Color(0xFF6B7785);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          centerTitle: true,
          leading: Padding(
            padding: const EdgeInsets.all(10),
            child: GestureDetector(
              onTap: () => showTimelineSettings(context),
              child: Semantics(
                button: true,
                label: 'プロフィールと設定',
                excludeSemantics: true,
                child: _Avatar(name: state.authorName, radius: 16),
              ),
            ),
          ),
          title: const Text(
            'タイムライン',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              tooltip: 'タイムラインの設定',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => showTimelineSettings(context),
            ),
          ],
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(49),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: line)),
              ),
              child: TabBar(
                labelColor: AppColors.navy,
                unselectedLabelColor: sub,
                labelStyle: TextStyle(fontWeight: FontWeight.w800),
                unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w500),
                indicatorColor: AppColors.primary,
                indicatorWeight: 4,
                indicatorSize: TabBarIndicatorSize.label,
                dividerColor: Colors.transparent,
                tabs: [
                  Tab(text: 'すべて'),
                  Tab(text: '学習記録'),
                  Tab(text: 'つぶやき'),
                ],
              ),
            ),
          ),
        ),
        // 右下の丸いボタンで、全画面の投稿画面を開く
        floatingActionButton: FloatingActionButton(
          heroTag: 'timeline-compose',
          tooltip: '投稿する',
          shape: const CircleBorder(),
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          onPressed: () => openComposer(context),
          child: const Icon(Icons.add, size: 30),
        ),
        body: LoadGate(builder: (context) {
          final posts = AppScope.of(context).posts;
          return TabBarView(
            children: [
              _PostList(posts: posts),
              _PostList(
                  posts: posts.where((p) => p.kind != PostKind.text).toList(),
                  emptyMessage: '学習を記録すると、ここに流れます。'),
              _PostList(
                  posts: posts.where((p) => p.kind == PostKind.text).toList(),
                  emptyMessage: '右下の ＋ から、いまの気持ちをつぶやいてみましょう。'),
            ],
          );
        }),
      ),
    );
  }
}

class _PostList extends StatelessWidget {
  const _PostList({
    required this.posts,
    this.emptyMessage = 'まだ投稿がありません。\n学習を記録するか、右下の ＋ からつぶやいてみましょう。',
  });

  final List<Post> posts;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        if (state.displayName == null)
          Material(
            color: AppColors.highlight,
            child: ListTile(
              leading:
                  const Icon(Icons.badge_outlined, color: AppColors.primary),
              title: const Text('表示名を設定しましょう'),
              subtitle: const Text('投稿に表示される名前です'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showTimelineSettings(context),
            ),
          ),
        if (posts.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 56, 32, 0),
            child: Column(
              children: [
                const Icon(Icons.forum_outlined,
                    size: 44, color: AppColors.subtle),
                const SizedBox(height: 12),
                Text(
                  emptyMessage,
                  textAlign: TextAlign.center,
                  style:
                      const TextStyle(color: TimelineScreen.sub, height: 1.6),
                ),
              ],
            ),
          )
        else
          for (final p in posts)
            PostCard(key: ValueKey('post-${p.id}'), post: p),
        if (posts.isNotEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(
              'いまは自分の投稿だけが表示されます。仲間との共有は、アカウント機能の追加後に使えるようになります。',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: AppColors.subtle),
            ),
          ),
      ],
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, this.radius = 21});

  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: radius,
        backgroundColor: AppColors.primary,
        child: Text(
          name.isEmpty ? '?' : name.characters.first,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: radius * 0.85,
          ),
        ),
      );
}

/// 投稿1件（区切り線で並べる行）。
class PostCard extends StatelessWidget {
  const PostCard({super.key, required this.post});

  final Post post;

  String get _shareText {
    switch (post.kind) {
      case PostKind.text:
        return post.body ?? '';
      case PostKind.study:
        return '${post.resourceName ?? noResource.name} を ${formatMinutes(post.minutes ?? 0)} 勉強しました'
            '${post.body == null ? '' : '\n${post.body}'}';
      case PostKind.streak:
        return '${post.streakDays}日連続で学習しました！';
    }
  }

  Future<void> _delete(BuildContext context, AppState state) async {
    final ok = await confirmDialog(
      context,
      title: 'この投稿を削除しますか？',
      message: post.kind == PostKind.study
          ? '投稿だけを削除します。学習の記録は残ります。'
          : '削除した投稿は元に戻せません。',
      confirmLabel: '削除',
      destructive: true,
    );
    if (ok) await state.deletePost(post);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: TimelineScreen.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Avatar(name: post.authorName),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 名前 · 時刻 … メニュー
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          post.authorName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                      ),
                      Text(
                        ' · ${timeAgo(post.createdAt, DateTime.now())}',
                        style: const TextStyle(
                            fontSize: 14, color: TimelineScreen.sub),
                      ),
                      const Spacer(),
                      SizedBox(
                        width: 32,
                        height: 28,
                        child: PopupMenuButton<String>(
                          tooltip: 'メニュー',
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.more_horiz,
                              size: 18, color: TimelineScreen.sub),
                          onSelected: (_) => _delete(context, state),
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'delete', child: Text('削除')),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  _content(state),
                  // アクション: いいね・共有
                  Row(
                    children: [
                      _LikeButton(post: post),
                      const SizedBox(width: 28),
                      IconButton(
                        tooltip: '共有（コピー）',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.ios_share,
                            size: 18, color: TimelineScreen.sub),
                        onPressed: () async {
                          await Clipboard.setData(
                              ClipboardData(text: _shareText));
                          if (context.mounted) {
                            showMessage(context, '投稿の内容をコピーしました');
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(AppState state) {
    const bodyStyle =
        TextStyle(fontSize: 15, height: 1.45, color: AppColors.navy);
    switch (post.kind) {
      case PostKind.text:
        return Text(post.body ?? '', style: bodyStyle);
      case PostKind.study:
        final resource = post.resourceId == null
            ? null
            : state.resourceById[post.resourceId];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              post.body ??
                  '${post.resourceName ?? noResource.name} を ${formatMinutes(post.minutes ?? 0)} 勉強しました',
              style: bodyStyle,
            ),
            const SizedBox(height: 8),
            // リンクカードのような枠付きのカード
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: TimelineScreen.line),
              ),
              clipBehavior: Clip.antiAlias,
              child: Row(
                children: [
                  Container(
                    color: AppColors.background,
                    padding: const EdgeInsets.all(10),
                    child: ResourceAvatar(
                      resource: resource ??
                          Resource(
                            name: post.resourceName ?? noResource.name,
                            color: noResource.color,
                          ),
                      width: 44,
                      height: 58,
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            post.resourceName ?? noResource.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.navy),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${formatMinutes(post.minutes ?? 0)} 勉強しました',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF1F8A63),
                            ),
                          ),
                          if (post.goalTitle != null)
                            Text('目標: ${post.goalTitle}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 12, color: TimelineScreen.sub)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      case PostKind.streak:
        return Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(
                colors: [Color(0xFFFFC24B), Color(0xFFF76B15)],
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.local_fire_department,
                    color: Colors.white, size: 28),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${post.streakDays}日連続で学習しました！',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
    }
  }
}

/// いいねボタン。押すとハートがはずむ。
class _LikeButton extends StatelessWidget {
  const _LikeButton({required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    final liked = post.liked;
    const likeColor = Color(0xFFE5484D);
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => AppScope.read(context).toggleLike(post),
      child: Semantics(
        button: true,
        label: liked ? 'いいねを取り消す' : 'いいね',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                key: ValueKey(liked),
                tween: Tween(begin: liked ? 0.5 : 1, end: 1),
                duration: const Duration(milliseconds: 400),
                curve: Curves.elasticOut,
                builder: (context, s, child) =>
                    Transform.scale(scale: s, child: child),
                child: Icon(
                  liked ? Icons.favorite : Icons.favorite_border,
                  color: liked ? likeColor : TimelineScreen.sub,
                  size: 18,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                post.likeCount > 0 ? '${post.likeCount}' : '',
                style: TextStyle(
                  fontSize: 13,
                  color: liked ? likeColor : TimelineScreen.sub,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 「3分前」「2時間前」「昨日」「12/4」。
String timeAgo(DateTime t, DateTime now) {
  final d = now.difference(t);
  if (d.inMinutes < 1) return 'たった今';
  if (d.inMinutes < 60) return '${d.inMinutes}分前';
  if (d.inHours < 24) return '${d.inHours}時間前';
  if (d.inDays < 2) return '昨日';
  return '${t.month}/${t.day}';
}

/// 全画面の投稿画面を開く。
Future<void> openComposer(BuildContext context) {
  return Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => const ComposeScreen(),
  ));
}

/// 投稿画面（左上にキャンセル、右上に丸い「投稿する」ボタン）。
class ComposeScreen extends StatefulWidget {
  const ComposeScreen({super.key});

  @override
  State<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends State<ComposeScreen> {
  final _text = TextEditingController();
  bool _posting = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final text = _text.text.trim();
    if (text.isEmpty || text.length > TimelineScreen.maxLength) return;
    setState(() => _posting = true);
    try {
      await AppScope.read(context).addTextPost(text);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => _posting = false);
        showMessage(context, '投稿できませんでした。もう一度お試しください。');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final length = _text.text.trim().length;
    final canPost =
        length > 0 && length <= TimelineScreen.maxLength && !_posting;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        leadingWidth: 100,
        leading: TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('キャンセル',
              style: TextStyle(color: AppColors.navy, fontSize: 15)),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              key: const ValueKey('post-button'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(72, 36),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              onPressed: canPost ? _post : null,
              child: const Text('投稿する'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Avatar(name: state.authorName),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('composer'),
                        controller: _text,
                        autofocus: true,
                        maxLines: null,
                        minLines: 4,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(fontSize: 18, height: 1.4),
                        decoration: const InputDecoration(
                          hintText: 'いまどうしてる？',
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // 文字数の円（残りが少なくなると色が変わる）
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _CharCounter(length: length),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CharCounter extends StatelessWidget {
  const _CharCounter({required this.length});

  final int length;

  @override
  Widget build(BuildContext context) {
    const max = TimelineScreen.maxLength;
    final remaining = max - length;
    final color = remaining < 0
        ? AppColors.danger
        : (remaining <= 20 ? const Color(0xFFF5B700) : AppColors.primary);
    return Semantics(
      container: true,
      label: '残り$remaining文字',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (remaining <= 20)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text('$remaining',
                  style: TextStyle(color: color, fontWeight: FontWeight.w700)),
            ),
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              value: (length / max).clamp(0.0, 1.0),
              strokeWidth: 2.5,
              color: color,
              backgroundColor: TimelineScreen.line,
            ),
          ),
        ],
      ),
    );
  }
}

/// 表示名と自動投稿の設定。
Future<void> showTimelineSettings(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (_) => const _SettingsSheet(),
  );
}

class _SettingsSheet extends StatefulWidget {
  const _SettingsSheet();

  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
  late final TextEditingController _name =
      TextEditingController(text: AppScope.read(context).displayName ?? '');
  late bool _autoPost = AppScope.read(context).autoPost;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final error = validateName(_name.text, label: '表示名');
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final state = AppScope.read(context);
    try {
      await state.setDisplayName(_name.text.trim());
      await state.setAutoPost(_autoPost);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => _error = saveErrorMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('タイムラインの設定',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy)),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('display-name'),
              controller: _name,
              maxLength: maxNameLength,
              decoration: InputDecoration(
                labelText: '表示名',
                hintText: '例: たろう',
                errorText: _error,
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('学習を記録したら自動で投稿する'),
              subtitle: const Text('連続日数の節目（3日・1週間など）も投稿します'),
              value: _autoPost,
              onChanged: (v) => setState(() => _autoPost = v),
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: _save, child: const Text('保存')),
          ],
        ),
      ),
    );
  }
}
