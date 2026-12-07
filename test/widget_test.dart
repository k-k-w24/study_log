import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_log/data/repository.dart';
import 'package:study_log/main.dart';
import 'package:study_log/models/models.dart';
import 'package:study_log/state/app_state.dart';
import 'package:study_log/ui/screens/trends_screen.dart';
import 'package:study_log/ui/widgets/analog_timer_dial.dart';
import 'package:study_log/ui/widgets/common.dart';
import 'package:study_log/ui/widgets/goal_widgets.dart';
import 'package:study_log/ui/widgets/study_heatmap.dart';
import 'package:study_log/logic/study_timer.dart';
import 'package:study_log/services/timer_draft_store.dart';

/// テスト用のメモリ上リポジトリ。
class MemoryRepository implements StudyRepository {
  final resources = <Resource>[];
  final goals = <Goal>[];
  final records = <StudyRecord>[];
  bool failSaves = false;
  int _nextId = 1;

  @override
  Future<List<Resource>> loadResources() async => [...resources];
  @override
  Future<List<Goal>> loadGoals() async => [...goals];
  @override
  Future<List<StudyRecord>> loadRecords() async => [...records];

  @override
  Future<Resource> saveResource(Resource r) async {
    final saved = r.id == null ? r.copyWith(id: _nextId++) : r;
    resources.removeWhere((x) => x.id == saved.id);
    resources.add(saved);
    return saved;
  }

  @override
  Future<Goal> saveGoal(Goal g) async {
    final saved = g.id == null ? g.copyWith(id: _nextId++) : g;
    goals.removeWhere((x) => x.id == saved.id);
    goals.add(saved);
    return saved;
  }

  @override
  Future<StudyRecord> saveRecord(StudyRecord r) async {
    if (failSaves) throw Exception('disk full');
    final saved = r.id == null ? r.withId(_nextId++) : r;
    records.removeWhere((x) => x.id == saved.id);
    records.add(saved);
    return saved;
  }

  @override
  Future<void> deleteRecord(int id) async =>
      records.removeWhere((x) => x.id == id);

  @override
  Future<void> deleteGoal(int id) async => goals.removeWhere((x) => x.id == id);

  @override
  Future<void> setMainGoal(int id) async {
    final updated = [for (final g in goals) g.copyWith(isMain: g.id == id)];
    goals
      ..clear()
      ..addAll(updated);
  }
}

Future<(AppState, MemoryRepository)> pumpApp(WidgetTester tester,
    {void Function(MemoryRepository repo)? seed,
    SocialRepository? social}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final repo = MemoryRepository();
  seed?.call(repo);
  final state =
      AppState(repo, clock: () => DateTime(2024, 12, 4, 9), social: social);
  await state.load();
  await tester.pumpWidget(StudyLogApp(state: state));
  await tester.pumpAndSettle();
  return (state, repo);
}

class MemorySocialRepository implements SocialRepository {
  final posts = <int, Post>{};
  final settings = <String, String>{};
  int _nextId = 1;

  @override
  Future<List<Post>> loadPosts() async => posts.values.toList();

  @override
  Future<Post> savePost(Post post) async {
    final saved = post.id == null ? post.copyWith(id: _nextId++) : post;
    posts[saved.id!] = saved;
    return saved;
  }

  @override
  Future<void> deletePost(int id) async => posts.remove(id);

  @override
  Future<String?> loadSetting(String key) async => settings[key];

  @override
  Future<void> saveSetting(String key, String value) async =>
      settings[key] = value;
}

void main() {
  testWidgets('タイムラインから投稿、いいね、削除ができる', (tester) async {
    final social = MemorySocialRepository();
    await pumpApp(tester, social: social);
    await tester.tap(find.text('タイムライン').last);
    await tester.pumpAndSettle();
    // 右下の丸いボタンで全画面の投稿画面を開く
    await tester.tap(find.byTooltip('投稿する'));
    await tester.pumpAndSettle();
    // 空のときは投稿できない
    final postButton = find.byKey(const ValueKey('post-button'));
    expect(tester.widget<FilledButton>(postButton).onPressed, isNull);
    await tester.enterText(
        find.byKey(const ValueKey('composer')), '  Dartを勉強した  ');
    await tester.pump();
    expect(find.bySemanticsLabel('残り131文字'), findsOneWidget);
    await tester.tap(postButton);
    await tester.pumpAndSettle();
    // 投稿画面が閉じ、「すべて」と「つぶやき」に出る
    expect(find.text('いまどうしてる？'), findsNothing);
    expect(find.text('Dartを勉強した'), findsOneWidget);
    await tester.tap(find.text('学習記録'));
    await tester.pumpAndSettle();
    expect(find.text('Dartを勉強した'), findsNothing);
    await tester.tap(find.text('つぶやき'));
    await tester.pumpAndSettle();
    expect(find.text('Dartを勉強した'), findsOneWidget);
    await tester.tap(find.text('すべて'));
    await tester.pumpAndSettle();
    expect(social.posts.values.single.body, 'Dartを勉強した');
    await tester.tap(find.byIcon(Icons.favorite_border));
    await tester.pumpAndSettle();
    expect(social.posts.values.single.liked, isTrue);
    await tester.tap(find.byIcon(Icons.favorite));
    await tester.pumpAndSettle();
    expect(social.posts.values.single.likeCount, 0);
    // メニュー → 削除 → 確認で削除
    await tester.tap(find.byTooltip('メニュー'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('削除'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '削除'));
    await tester.pumpAndSettle();
    expect(social.posts, isEmpty);
    expect(find.text('Dartを勉強した'), findsNothing);
  });

  testWidgets('初回: 記録画面から教材を追加し、記録を保存するとホームに反映される', (tester) async {
    final (state, _) = await pumpApp(tester);

    expect(find.text('今週の学習時間（12/2〜12/8）'), findsOneWidget);
    expect(find.text('0分'), findsOneWidget);

    await tester.tap(find.text('記録を追加'));
    await tester.pumpAndSettle();
    expect(find.text('学習記録を追加'), findsOneWidget);

    // 教材・活動を記録画面から追加（タイマーの下にあるのでスクロールして表示）
    await tester.ensureVisible(find.text('教材・活動を追加'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('教材・活動を追加'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Dart公式ドキュメント');
    await tester.tap(find.text('保存').last);
    await tester.pumpAndSettle();
    expect(state.resources.single.name, 'Dart公式ドキュメント');

    // 分数を入力して保存
    await tester.enterText(find.widgetWithText(TextField, '例: 45'), '278');
    await tester.pump();
    expect(find.text('= 4時間38分'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();

    expect(state.records.single.durationMinutes, 278);
    expect(find.text('学習記録'), findsOneWidget); // ホームに戻った
    expect(find.text('4時間38分'), findsWidgets);
  });

  testWidgets('入力エラーと保存エラーでは入力内容を保持する', (tester) async {
    final (state, repo) = await pumpApp(tester, seed: (repo) {
      repo.resources
          .add(const Resource(id: 100, name: '個人開発', color: 0xFF12A594));
    });

    await tester.tap(find.text('記録を追加'));
    await tester.pumpAndSettle();

    // 未入力で保存（キーボード表示を想定しスクロールして保存ボタンへ届く）
    await tester.ensureVisible(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(find.text('学習時間（分）を入力してください'), findsOneWidget);

    // 保存エラー
    repo.failSaves = true;
    await tester.enterText(find.widgetWithText(TextField, '例: 45'), '30');
    await tester.enterText(
        find.widgetWithText(TextField, '学んだこと、気づき、次にやること'), 'メモ');
    await tester.ensureVisible(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(find.textContaining('保存できませんでした'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
    expect(find.text('メモ'), findsOneWidget);
    expect(state.records, isEmpty);
  });

  testWidgets('学習推移に総学習時間が出て、数字が増えたあと「すごいね」が出る', (tester) async {
    final now = DateTime(2024, 12, 1);
    StudyRecord r(int id, int day, int min) => StudyRecord(
        id: id,
        studyDate: DateTime.utc(2024, 11, day),
        durationMinutes: min,
        createdAt: now,
        updatedAt: now);
    await pumpApp(tester, seed: (repo) {
      repo.records.addAll([r(1, 3, 600), r(2, 10, 300), r(3, 18, 120)]);
    });
    await tester.tap(find.text('学習推移'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // アニメーションの途中は、まだ最終値まで届いていない
    expect(find.text('17時間'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(TotalStudyCard), findsOneWidget);
    expect(find.text('17時間'), findsOneWidget); // 600+300+120=1020分
    expect(find.text('3日・3件の記録'), findsOneWidget);
    expect(find.text('すごいね！'), findsOneWidget);
    expect(praiseFor(30), 'いいスタート！');
    expect(praiseFor(6000), '圧倒的！');
  });

  testWidgets('学習推移: 月単位の集計・棒の選択・絞り込みと解除', (tester) async {
    final now = DateTime(2024, 12, 1);
    StudyRecord r(int id, DateTime date, int min, int res) => StudyRecord(
        id: id,
        studyDate: date,
        durationMinutes: min,
        resourceId: res,
        createdAt: now,
        updatedAt: now);

    await pumpApp(tester, seed: (repo) {
      repo.resources.addAll(const [
        Resource(id: 1, name: 'Dart公式ドキュメント', color: 0xFFE5484D),
        Resource(id: 2, name: 'Flutter UI実装', color: 0xFFF5B700),
        Resource(id: 3, name: '個人開発', color: 0xFF12A594),
      ]);
      repo.records.addAll([
        r(10, DateTime.utc(2024, 11, 3), 217, 1),
        r(11, DateTime.utc(2024, 11, 18), 45, 2),
        r(12, DateTime.utc(2024, 11, 30), 16, 3),
      ]);
    });

    await tester.tap(find.text('学習推移'));
    await tester.pumpAndSettle();

    // 今週は記録なし
    expect(find.text('この期間の記録はありません。'), findsOneWidget);

    await tester.tap(find.text('月'));
    await tester.pumpAndSettle();
    expect(find.text('2024年06月01日〜2024年12月31日'), findsOneWidget);
    expect(find.text('4時間38分'), findsWidgets); // 期間合計・表の合計
    expect(find.text('3時間37分'), findsOneWidget);
    expect(find.text('45分'), findsOneWidget);
    expect(find.text('16分'), findsOneWidget);

    // 列見出しをタップすると、その期間の内訳カードが出る（表は横スクロール）
    await tester.ensureVisible(find.text('2024/11'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2024/11'));
    await tester.pumpAndSettle();
    expect(find.text('2024年11月'), findsOneWidget);
    expect(find.text('合計 4時間38分'), findsOneWidget);

    // 該当しない目標の組み合わせは無いので、教材で絞り込む（上へスクロールして表示）
    await tester.scrollUntilVisible(find.text('すべての教材'), -300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('すべての教材'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Flutter UI実装'));
    await tester.tap(find.text('適用'));
    await tester.pumpAndSettle();
    expect(find.text('Flutter UI実装'), findsWidgets);
    expect(find.text('3時間37分'), findsNothing);

    // 前の期間（記録なし・絞り込み中）→ 解除ボタン
    await tester.tap(find.byTooltip('前の期間'));
    await tester.pumpAndSettle();
    expect(find.text('絞り込みを解除'), findsWidgets);
    await tester.ensureVisible(find.widgetWithText(FilledButton, '絞り込みを解除'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '絞り込みを解除'));
    await tester.pumpAndSettle();
    expect(find.text('すべての教材'), findsOneWidget);
  });

  testWidgets('追加画面によく使う教材の上位3件が出て、タップで選べる', (tester) async {
    final now = DateTime(2024, 12, 1);
    StudyRecord r(int id, int res) => StudyRecord(
        id: id,
        studyDate: DateTime.utc(2024, 12, 1),
        durationMinutes: 30,
        resourceId: res,
        createdAt: now,
        updatedAt: now);

    final (state, _) = await pumpApp(tester, seed: (repo) {
      repo.resources.addAll(const [
        Resource(id: 1, name: '公式TOEIC問題集 6', color: 0xFFE5484D),
        Resource(id: 2, name: '公式TOEIC問題集 8', color: 0xFFF5B700),
        Resource(id: 3, name: '英単語マスタリー', color: 0xFF12A594),
        Resource(id: 4, name: 'ほとんど使わない教材', color: 0xFF3E63DD),
      ]);
      repo.records.addAll([
        r(10, 3), r(11, 3), r(12, 3), // 3件
        r(13, 1), r(14, 1), // 2件
        r(15, 2), // 1件
      ]);
    });

    await tester.tap(find.text('記録を追加'));
    await tester.pumpAndSettle();

    expect(find.text('よく使う教材・活動'), findsOneWidget);
    expect(find.byKey(const ValueKey('top-resource-3')), findsOneWidget);
    expect(find.byKey(const ValueKey('top-resource-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('top-resource-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('top-resource-4')), findsNothing);

    // 並び順: 件数の多い順
    final x3 =
        tester.getCenter(find.byKey(const ValueKey('top-resource-3'))).dx;
    final x1 =
        tester.getCenter(find.byKey(const ValueKey('top-resource-1'))).dx;
    final x2 =
        tester.getCenter(find.byKey(const ValueKey('top-resource-2'))).dx;
    expect(x3 < x1 && x1 < x2, isTrue);

    await tester.ensureVisible(find.byKey(const ValueKey('top-resource-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('top-resource-1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '例: 45'), '20');
    await tester.ensureVisible(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();

    final added = state.records.firstWhere((x) => x.durationMinutes == 20);
    expect(added.resourceId, 1);
  });

  testWidgets('教材なしで記録するときは確認が出て、OKなら教材なしで保存される', (tester) async {
    final (state, _) = await pumpApp(tester, seed: (repo) {
      repo.resources.addAll(const [
        Resource(id: 1, name: '技術書', color: 0xFFE5484D),
        Resource(id: 2, name: '個人開発', color: 0xFF12A594),
      ]);
    });
    await tester.tap(find.text('記録を追加'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, '例: 45'), '20');
    final record = find.byKey(const ValueKey('appbar-record'));

    // 「教材を選ぶ」で戻ると保存されない
    await tester.tap(record);
    await tester.pumpAndSettle();
    expect(find.text('教材・活動が選ばれていません'), findsOneWidget);
    await tester.tap(find.text('教材を選ぶ'));
    await tester.pumpAndSettle();
    expect(state.records, isEmpty);
    expect(find.text('学習記録を追加'), findsOneWidget);

    // 「教材なしで記録」で保存される
    await tester.tap(record);
    await tester.pumpAndSettle();
    await tester.tap(find.text('教材なしで記録'));
    await tester.pumpAndSettle();
    expect(state.records.single.resourceId, isNull);
    expect(state.records.single.durationMinutes, 20);

    // ホームの直近の記録に「教材なし」と表示される
    expect(find.text('教材なし'), findsWidgets);
  });

  testWidgets('入力画面右上の＋で教材を追加すると、その教材が選ばれる', (tester) async {
    final (state, _) = await pumpApp(tester, seed: (repo) {
      repo.resources.add(const Resource(id: 1, name: '技術書', color: 0xFFE5484D));
    });
    await tester.tap(find.text('記録を追加'));
    await tester.pumpAndSettle();

    // 右上に＋（追加）と本（管理）がある
    expect(find.byTooltip('教材・活動を追加'), findsOneWidget);
    expect(find.byTooltip('教材・活動の管理'), findsOneWidget);

    await tester.tap(find.byTooltip('教材・活動を追加'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '公式問題集');
    await tester.tap(find.text('保存').last);
    await tester.pumpAndSettle();
    final added = state.resources.firstWhere((r) => r.name == '公式問題集');

    await tester.enterText(find.widgetWithText(TextField, '例: 45'), '30');
    await tester.tap(find.byKey(const ValueKey('appbar-record')));
    await tester.pumpAndSettle();
    expect(find.text('教材・活動が選ばれていません'), findsNothing);
    expect(state.records.single.resourceId, added.id);
  });

  testWidgets('教材を選んでいれば確認は出ない', (tester) async {
    final (state, _) = await pumpApp(tester, seed: (repo) {
      repo.resources.add(const Resource(id: 1, name: '技術書', color: 0xFFE5484D));
    });
    await tester.tap(find.text('記録を追加'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '例: 45'), '20');
    await tester.tap(find.byKey(const ValueKey('appbar-record')));
    await tester.pumpAndSettle();
    expect(find.text('教材・活動が選ばれていません'), findsNothing);
    expect(state.records.single.resourceId, 1);
  });

  group('ストップウォッチ・タイマー', () {
    void seedOne(MemoryRepository repo) => repo.resources
        .add(const Resource(id: 1, name: 'Dart公式ドキュメント', color: 0xFFE5484D));
    testWidgets('計測中にアプリを閉じても、開き直すと続きから計測できる', (tester) async {
      timerDraftStore = MemoryTimerDraftStore();
      addTearDown(() => timerDraftStore = MemoryTimerDraftStore());
      await pumpApp(tester, seed: seedOne);
      await tester.tap(find.text('記録を追加'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ストップウォッチ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('スタート'));
      await tester.pump(const Duration(seconds: 2));
      final draft = timerDraftStore.current;
      expect(draft, isNotNull);
      expect(draft!.mode, TimerMode.stopwatch);
      expect(draft.runningSince, isNotNull);

      // アプリを閉じた（プロセスが終了した）ことにして、起動し直す
      await tester.pumpWidget(const SizedBox());
      timerDraftStore = MemoryTimerDraftStore(draft);
      await pumpApp(tester, seed: seedOne);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('学習記録を追加'), findsOneWidget);
      expect(find.text('一時停止'), findsOneWidget);
    });


    testWidgets('ストップウォッチで計った時間が分数に入り、そのまま保存できる', (tester) async {
      final (state, _) = await pumpApp(tester, seed: seedOne);
      await tester.tap(find.text('記録を追加'));
      await tester.pumpAndSettle();

      // 日付の前にモード切替がある
      final modeY = tester.getCenter(find.text('ストップウォッチ')).dy;
      final dateY = tester.getCenter(find.text('日付')).dy;
      expect(modeY < dateY, isTrue);

      await tester.tap(find.text('ストップウォッチ'));
      await tester.pumpAndSettle();
      expect(find.text('00:00:00'), findsOneWidget);

      await tester.tap(find.text('スタート'));
      await tester.pump(const Duration(minutes: 3, seconds: 10));
      expect(find.text('00:03:10'), findsOneWidget);
      expect(find.text('3'), findsOneWidget); // 学習時間（分）

      await tester.tap(find.text('一時停止'));
      await tester.pump(const Duration(minutes: 5));
      expect(find.text('00:03:10'), findsOneWidget); // 停止中は進まない
      expect(find.text('再開'), findsOneWidget);

      await tester.ensureVisible(find.widgetWithText(FilledButton, '保存'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '保存'));
      await tester.pumpAndSettle();
      expect(state.records.single.durationMinutes, 3);
    });

    testWidgets('タイマーは設定時間で終わり、その分数が入る', (tester) async {
      await pumpApp(tester, seed: seedOne);
      await tester.tap(find.text('記録を追加'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('タイマー'));
      await tester.pumpAndSettle();
      expect(find.text('00:25:00'), findsOneWidget);

      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text('−5分'));
      }
      await tester.tap(find.text('+1分'));
      await tester.pump();
      expect(find.text('00:06:00'), findsOneWidget);

      await tester.tap(find.text('スタート'));
      await tester.pump(const Duration(minutes: 2));
      expect(find.text('00:04:00'), findsOneWidget);
      expect(find.text('−5分'), findsNothing); // 計測中は設定を変えられない

      await tester.pump(const Duration(minutes: 4, seconds: 2));
      expect(find.text('00:00:00'), findsOneWidget);
      expect(find.text('時間になりました。お疲れさまでした！'), findsOneWidget);
      expect(find.text('6'), findsOneWidget);
    });

    testWidgets('入力画面はタイマーが既定で、右上の「記録」で保存できる', (tester) async {
      final (state, _) = await pumpApp(tester, seed: seedOne);
      await tester.tap(find.text('記録を追加'));
      await tester.pumpAndSettle();

      // 開いた時点でタイマー（アナログ文字盤）が選ばれている
      expect(find.byType(AnalogTimerDial), findsOneWidget);
      expect(find.text('00:25:00'), findsOneWidget);

      // 右上の「記録」はタイトルの横にある
      final record = find.byKey(const ValueKey('appbar-record'));
      expect(record, findsOneWidget);
      expect(
        (tester.getCenter(record).dy -
                tester.getCenter(find.text('学習記録を追加')).dy)
            .abs(),
        lessThan(10),
      );

      // 未計測のまま押すと分数のエラー
      await tester.tap(record);
      await tester.pumpAndSettle();
      expect(find.text('学習時間（分）を入力してください'), findsOneWidget);
      expect(state.records, isEmpty);

      // タイマーを2分動かして一時停止し、右上の「記録」で保存
      await tester.tap(find.text('スタート'));
      await tester.pump(const Duration(minutes: 2));
      await tester.tap(find.text('一時停止'));
      await tester.pump();
      await tester.tap(record);
      await tester.pumpAndSettle();
      expect(state.records.single.durationMinutes, 2);
      expect(find.text('学習記録'), findsOneWidget); // ホームに戻った
    });

    testWidgets('タイマーはアナログ文字盤が既定で、デジタルに切り替えられる', (tester) async {
      await pumpApp(tester, seed: seedOne);
      await tester.tap(find.text('記録を追加'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('タイマー'));
      await tester.pumpAndSettle();

      expect(find.byType(AnalogTimerDial), findsOneWidget);
      expect(find.text('デジタル表示'), findsOneWidget);

      // 文字盤の3時の位置をタップすると15分に合う
      final dial = find.byType(AnalogTimerDial);
      final rect = tester.getRect(dial);
      await tester.tapAt(Offset(rect.right - rect.width * 0.2, rect.center.dy));
      await tester.pump();
      expect(find.text('00:15:00'), findsOneWidget);

      await tester.tap(find.text('デジタル表示'));
      await tester.pump();
      expect(find.byType(AnalogTimerDial), findsNothing);
      expect(find.text('00:15:00'), findsOneWidget);
      expect(find.text('アナログ表示'), findsOneWidget);

      await tester.tap(find.text('アナログ表示'));
      await tester.pump();
      expect(find.byType(AnalogTimerDial), findsOneWidget);

      // 計測中は文字盤で設定を変えられない
      await tester.tap(find.text('スタート'));
      await tester.pump(const Duration(minutes: 1));
      await tester.tapAt(rect.center + Offset(0, rect.height * 0.3)); // 6時=30分
      await tester.pump();
      expect(find.text('00:14:00'), findsOneWidget);
      await tester.tap(find.text('一時停止'));
      await tester.pump();
    });

    testWidgets('計測中に戻ろうとすると確認が出る', (tester) async {
      await pumpApp(tester, seed: seedOne);
      await tester.tap(find.text('記録を追加'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ストップウォッチ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('スタート'));
      await tester.pump(const Duration(seconds: 5));

      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('計測を終了しますか？'), findsOneWidget);
      await tester.tap(find.text('キャンセル'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('学習記録を追加'), findsOneWidget);

      // 止めてから破棄して閉じる
      await tester.tap(find.text('一時停止'));
      await tester.pump();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存せずに閉じる'));
      await tester.pumpAndSettle();
      expect(find.text('学習記録'), findsOneWidget);
    });
  });

  testWidgets('学習推移と目標の画面にも右下に「記録を追加」がある', (tester) async {
    await pumpApp(tester);
    for (final tab in ['学習推移', '目標']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      final fab = find.widgetWithText(FloatingActionButton, '記録を追加');
      expect(fab, findsOneWidget);
      // 右下にある
      final size = tester.getSize(find.byType(MaterialApp));
      final c = tester.getCenter(fab);
      expect(c.dx > size.width / 2 && c.dy > size.height / 2, isTrue);

      await tester.tap(fab);
      await tester.pumpAndSettle();
      expect(find.text('学習記録を追加'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
    }
    // 目標の追加は右上へ移動
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('目標を追加')),
      findsOneWidget,
    );
  });

  testWidgets('目標の詳細に統計と学習カレンダーが出て、マスで日ごとの時間を確認できる', (tester) async {
    final now = DateTime(2024, 12, 1);
    StudyRecord r(int id, int day, int min) => StudyRecord(
        id: id,
        studyDate: DateTime.utc(2024, 12, day),
        durationMinutes: min,
        resourceId: 1,
        goalId: 50,
        createdAt: now,
        updatedAt: now);
    await pumpApp(tester, seed: (repo) {
      repo.resources.add(const Resource(id: 1, name: '技術書', color: 0xFFE5484D));
      repo.goals.add(const Goal(id: 50, title: 'ポートフォリオ完成'));
      repo.records.addAll([r(10, 2, 30), r(11, 3, 45), r(12, 4, 90)]);
    });

    // 目標タブを開くと、メインの目標（唯一の目標）の詳細がそのまま出る
    await tester.tap(find.text('目標').last);
    await tester.pumpAndSettle();
    expect(find.text('他の目標'), findsOneWidget);
    expect(find.text('2時間45分'), findsWidgets); // 累計
    expect(find.text('3日'), findsWidgets); // 連続・最長
    // 達成リング（今週3日学習 → 3/7）と「3日」バッジ獲得
    expect(find.byType(AchievementRing), findsOneWidget);
    expect(find.text('今週 3/7日'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('あと4日連続で「1週間」バッジ'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('3日連続バッジ 獲得済み'), findsOneWidget);
    expect(find.bySemanticsLabel('1週間連続バッジ 未獲得'), findsOneWidget);

    await tester.scrollUntilVisible(find.byType(StudyHeatmap), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.byType(StudyHeatmap), findsOneWidget);
    expect(find.text('達成 3日'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('2024年12月3日 45分'));
    await tester.pump();
    expect(find.text('2024/12/3(火) の学習'), findsOneWidget);

    // その日の学習内容（本の画像・名前・時間）の一覧
    await tester.scrollUntilVisible(find.text('2024/12/3(火) の学習'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    final dayList = find.ancestor(
        of: find.text('2024/12/3(火) の学習'), matching: find.byType(Container));
    expect(find.descendant(of: dayList.first, matching: find.text('技術書')),
        findsOneWidget);
    expect(
        find.descendant(
            of: dayList.first, matching: find.byType(ResourceAvatar)),
        findsOneWidget);
    expect(find.text('合計 45分'), findsOneWidget);

    // 記録のない日（12/1）は同じデザインで「記録を追加」
    await tester.ensureVisible(find.bySemanticsLabel('2024年12月1日 0分'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('2024年12月1日 0分'));
    await tester.pump();
    await tester.scrollUntilVisible(find.text('記録はありません'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('day-record-add')));
    await tester.pumpAndSettle();
    // その日付・この目標でハーフモーダルが開く（ここでは閉じる）
    expect(find.text('学習を記録'), findsOneWidget);
    expect(find.text('2024/12/1(日)'), findsOneWidget);
    expect(find.text('目標: ポートフォリオ完成'), findsOneWidget);
    await tester.tapAt(const Offset(20, 60)); // シートの外をタップして閉じる
    await tester.pumpAndSettle();
    expect(find.text('学習を記録'), findsNothing);

    // 12/3 を選び直す（以降の確認用）
    await tester.scrollUntilVisible(
        find.bySemanticsLabel('2024年12月3日 45分'), -200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('2024年12月3日 45分'));
    await tester.pump();

    // 1か月分だけ表示し、前の月へ切り替えられる（今月より先には進めない）
    expect(find.text('2024年12月'), findsOneWidget);
    expect(find.text('合計 2時間45分'), findsOneWidget);
    expect(find.bySemanticsLabel('2024年11月30日 0分'), findsNothing);
    final next = find.ancestor(
        of: find.byTooltip('次の月'), matching: find.byType(IconButton));
    expect(tester.widget<IconButton>(next).onPressed, isNull);
    await tester.ensureVisible(find.byTooltip('前の月'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('前の月'));
    await tester.pump();
    expect(find.text('2024年11月'), findsOneWidget);
    expect(find.text('合計 0分'), findsOneWidget);
    expect(find.bySemanticsLabel('2024年11月30日 0分'), findsOneWidget);

    // 「他の目標」で一覧へ（上へスクロールして表示）。一覧カードに3日連続と今週の丸
    await tester.scrollUntilVisible(find.text('他の目標'), -300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('他の目標'));
    await tester.pumpAndSettle();
    expect(find.text('目標の一覧'), findsOneWidget);
    expect(find.text('3日連続'), findsOneWidget);
    expect(find.byType(WeekDots), findsOneWidget);
  });

  testWidgets('「毎日 15分」の習慣の目標をタップだけで設定し、進み具合が出る', (tester) async {
    final now = DateTime(2024, 12, 1);
    StudyRecord r(int id, int day, int min) => StudyRecord(
        id: id,
        studyDate: DateTime.utc(2024, 12, day),
        durationMinutes: min,
        goalId: 1,
        createdAt: now,
        updatedAt: now);
    final (state, repo) = await pumpApp(tester, seed: (repo) {
      repo.goals.add(const Goal(id: 1, title: '英単語'));
      // 今日は 2024/12/4(水)。月 20分、火 10分（未達）、水 15分
      repo.records.addAll([r(10, 2, 20), r(11, 3, 10), r(12, 4, 15)]);
    });

    await tester.tap(find.text('目標').last);
    await tester.pumpAndSettle();

    // 編集ダイアログで「毎日」と「15分」を選ぶだけ
    await tester.tap(find.byTooltip('編集'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '毎日'));
    await tester.tap(find.widgetWithText(ChoiceChip, '15分'));
    await tester.pump();
    expect(find.text('目標: 毎日 15分'), findsOneWidget);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final g = state.goals.single;
    expect(g.daysPerWeek, 7);
    expect(g.dailyTargetMinutes, 15);

    // 詳細: 今日 達成、今週 2/7日（火は10分で未達）、連続は1日
    expect(find.text('毎日 15分'), findsWidgets);
    expect(find.text('今日 ✓ 15分'), findsOneWidget);
    expect(find.text('今週 2/7日'), findsOneWidget);
    expect(find.text('今日の目標クリア！'), findsOneWidget);
    expect(find.text('1日'), findsWidgets);

    // 一覧（「他の目標」から）: 「今週 2/7日」
    await tester.tap(find.text('他の目標'));
    await tester.pumpAndSettle();
    expect(find.text('今週 2/7日'), findsOneWidget);
    expect(repo.goals.single.dailyTargetMinutes, 15);
  });

  testWidgets('カレンダーの日付から、ハーフモーダルで教材と時間をかんたんに記録できる', (tester) async {
    final (state, _) = await pumpApp(tester, seed: (repo) {
      repo.resources.addAll(const [
        Resource(id: 1, name: '技術書', color: 0xFFE5484D),
        Resource(id: 2, name: '個人開発', color: 0xFF12A594),
      ]);
      repo.goals.add(const Goal(id: 50, title: 'ポートフォリオ完成'));
    });
    await tester.tap(find.text('目標').last);
    await tester.pumpAndSettle();

    // 12/2 を選ぶ → 記録なし → 「記録を追加」でシート
    await tester.scrollUntilVisible(find.bySemanticsLabel('2024年12月2日 0分'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('2024年12月2日 0分'));
    await tester.pump();
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('day-record-add')), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('day-record-add')));
    await tester.pumpAndSettle();
    expect(find.text('学習を記録'), findsOneWidget);
    expect(find.text('30分'), findsWidgets); // 初期値

    // 教材カードと時間（45分 → +5分）をタップで選んで記録
    await tester.tap(find.byKey(const ValueKey('quick-resource-2')));
    await tester.tap(find.widgetWithText(ChoiceChip, '45分'));
    await tester.pump();
    await tester.tap(find.byTooltip('5分増やす'));
    await tester.pump();
    expect(find.text('50分'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('quick-record-save')));
    await tester.pumpAndSettle();

    final r = state.records.single;
    expect(r.studyDate, DateTime.utc(2024, 12, 2));
    expect(r.durationMinutes, 50);
    expect(r.resourceId, 2);
    expect(r.goalId, 50);
    expect(find.text('学習を記録'), findsNothing);
    // 選んだ日の一覧に反映される
    expect(find.text('合計 50分'), findsWidgets);
  });

  testWidgets('ハーフモーダルで教材を選ばずに記録すると確認が出る', (tester) async {
    final (state, _) = await pumpApp(tester, seed: (repo) {
      repo.goals.add(const Goal(id: 50, title: 'ポートフォリオ完成'));
    });
    await tester.tap(find.text('目標').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.bySemanticsLabel('2024年12月3日 0分'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('2024年12月3日 0分'));
    await tester.pump();
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('day-record-add')), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('day-record-add')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('quick-record-save')));
    await tester.pumpAndSettle();
    expect(find.text('教材・活動が選ばれていません'), findsOneWidget);
    await tester.tap(find.text('教材なしで記録'));
    await tester.pumpAndSettle();
    expect(state.records.single.resourceId, isNull);
    expect(state.records.single.durationMinutes, 30);
  });

  testWidgets('目標タブはメインの目標を表示し、一覧の☆でメインを切り替えられる', (tester) async {
    final (state, _) = await pumpApp(tester, seed: (repo) {
      repo.goals.addAll([
        Goal(id: 1, title: '基本情報合格', dueDate: DateTime.utc(2025, 4, 20)),
        Goal(id: 2, title: 'ポートフォリオ完成', dueDate: DateTime.utc(2025, 1, 31)),
        const Goal(id: 3, title: '英語', status: GoalStatus.achieved),
      ]);
    });
    await tester.tap(find.text('目標').last);
    await tester.pumpAndSettle();

    // 未設定なら、進行中のうち期限が近い目標
    expect(state.mainGoal!.id, 2);
    expect(find.text('ポートフォリオ完成'), findsOneWidget);
    expect(find.text('基本情報合格'), findsNothing);

    // 他の目標 → 一覧で「基本情報合格」の☆を押す
    await tester.tap(find.text('他の目標'));
    await tester.pumpAndSettle();
    final card =
        find.ancestor(of: find.text('基本情報合格'), matching: find.byType(Card));
    await tester
        .tap(find.descendant(of: card, matching: find.byTooltip('メインの目標にする')));
    await tester.pumpAndSettle();
    expect(state.goals.firstWhere((g) => g.id == 1).isMain, isTrue);
    expect(state.goals.where((g) => g.isMain).length, 1);

    // 一覧を開いても下部ナビゲーションは残る
    expect(find.byType(NavigationBar), findsOneWidget);

    // 戻ると目標タブには新しいメインの目標
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('基本情報合格'), findsOneWidget);
    expect(find.text('ポートフォリオ完成'), findsNothing);

    // 一覧から別の目標の詳細を開ける（戻るボタンあり）
    await tester.tap(find.text('他の目標'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('英語'));
    await tester.pumpAndSettle();
    expect(find.byType(BackButton), findsOneWidget);
    expect(find.byTooltip('メインの目標にする'), findsOneWidget);
  });

  testWidgets('目標を追加し、達成・再開を切り替える', (tester) async {
    final (state, _) = await pumpApp(tester);
    await tester.tap(find.text('目標').last);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, '目標を追加'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'ポートフォリオ完成');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(state.goals.single.title, 'ポートフォリオ完成');

    // 目標タブにはメインの目標（追加した目標）の詳細がそのまま出る
    expect(find.text('他の目標'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('達成にする'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('達成にする'));
    await tester.pumpAndSettle();
    expect(state.goals.single.isAchieved, isTrue);
    // お祝いのダイアログ
    expect(find.text('目標達成おめでとう！'), findsOneWidget);
    await tester.tap(find.text('閉じる'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('再開する'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('再開する'));
    await tester.pumpAndSettle();
    expect(state.goals.single.isAchieved, isFalse);
  });
}
