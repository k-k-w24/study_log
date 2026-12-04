import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_log/data/database.dart';
import 'package:study_log/data/image_store.dart';
import 'package:study_log/data/repository.dart';
import 'package:study_log/logic/aggregation.dart';
import 'package:study_log/models/models.dart';
import 'package:study_log/state/app_state.dart';

void main() {
  sqfliteFfiInit();
  late Directory tempDir;
  late String dbPath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('study_log_test');
    dbPath = p.join(tempDir.path, 'study_log.db');
  });

  tearDown(() async {
    await tempDir.delete(recursive: true);
  });

  SqliteStudyRepository openRepo() => SqliteStudyRepository(
      () => openStudyDatabase(databaseFactoryFfi, dbPath));

  AppState newState(SqliteStudyRepository repo) =>
      AppState(repo, clock: () => DateTime(2024, 5, 31, 21));

  test('記録・教材・目標を保存し、DBを開き直しても残る（再起動相当）', () async {
    final repo = openRepo();
    final state = newState(repo);
    await state.load();

    final dart = await state
        .saveResource(const Resource(name: 'Dart公式ドキュメント', color: 0xFFE5484D));
    final ui = await state
        .saveResource(const Resource(name: 'Flutter UI実装', color: 0xFFF5B700));
    final dev = await state
        .saveResource(const Resource(name: '個人開発', color: 0xFF12A594));
    final goal = await state.saveGoal(const Goal(title: 'ポートフォリオ完成'));

    await state.saveRecord(
        studyDate: DateTime.utc(2024, 5, 3),
        durationMinutes: 217,
        resourceId: dart.id!,
        goalId: goal.id,
        note: '  Widgetの基本  ');
    await state.saveRecord(
        studyDate: DateTime.utc(2024, 5, 18),
        durationMinutes: 45,
        resourceId: ui.id!);
    await state.saveRecord(
        studyDate: DateTime.utc(2024, 5, 31),
        durationMinutes: 16,
        resourceId: dev.id!);
    await repo.close();

    // 開き直す
    final repo2 = openRepo();
    final state2 = newState(repo2);
    await state2.load();
    expect(state2.loadError, isNull);
    expect(state2.resources.length, 3);
    expect(state2.goals.single.title, 'ポートフォリオ完成');
    expect(state2.records.length, 3);
    expect(state2.records.first.studyDate, DateTime.utc(2024, 5, 31));
    expect(state2.records.last.note, 'Widgetの基本');
    expect(state2.totalMinutesForGoal(goal.id!), 217);

    final result = aggregate(
      records: state2.records,
      resources: state2.resourceById,
      window: PeriodWindow.forAnchor(Granularity.month, state2.today),
    );
    expect(result.total, 278);
    expect(formatMinutes(result.total), '4時間38分');
    await repo2.close();
  });

  test('編集・削除・アーカイブ・目標の達成と削除', () async {
    final repo = openRepo();
    final state = newState(repo);
    await state.load();

    final r = await state
        .saveResource(const Resource(name: '技術書', color: 0xFF3E63DD));
    final goal = await state.saveGoal(const Goal(title: '基本情報技術者試験合格'));
    final rec = await state.saveRecord(
        studyDate: DateTime.utc(2024, 5, 30),
        durationMinutes: 30,
        resourceId: r.id!,
        goalId: goal.id);

    // 編集
    final edited = await state.saveRecord(
        original: rec,
        studyDate: rec.studyDate,
        durationMinutes: 50,
        resourceId: r.id!,
        goalId: goal.id);
    expect(edited.id, rec.id);
    expect(edited.createdAt, rec.createdAt);
    expect(state.records.single.durationMinutes, 50);

    // アーカイブしても記録は残る
    await state.setResourceArchived(r, true);
    expect(state.activeResources, isEmpty);
    expect(state.archivedResources.single.id, r.id);
    expect(state.records.length, 1);

    // 達成・再開
    await state.setGoalStatus(goal, GoalStatus.achieved);
    expect(state.goals.single.isAchieved, isTrue);
    await state.setGoalStatus(state.goals.single, GoalStatus.active);
    expect(state.goals.single.isAchieved, isFalse);

    // 目標を削除しても記録は残り、関連だけ外れる
    await state.deleteGoal(goal.id!);
    expect(state.goals, isEmpty);
    expect(state.records.single.goalId, isNull);

    // 削除
    await state.deleteRecord(rec.id!);
    expect(state.records, isEmpty);
    await repo.close();

    final repo2 = openRepo();
    final state2 = newState(repo2);
    await state2.load();
    expect(state2.records, isEmpty);
    expect(state2.resources.single.isArchived, isTrue);
    await repo2.close();
  });

  test('DB制約: 分数の範囲外は保存エラーになり、画面用データは変わらない', () async {
    final repo = openRepo();
    final state = newState(repo);
    await state.load();
    final r = await state
        .saveResource(const Resource(name: '技術書', color: 0xFF3E63DD));

    await expectLater(
      state.saveRecord(
          studyDate: DateTime.utc(2024, 5, 1),
          durationMinutes: 2000,
          resourceId: r.id!),
      throwsA(anything),
    );
    expect(state.records, isEmpty);
    await repo.close();
  });

  test('マイグレーション: 古いバージョンのDBを開くと既存データを保持して更新される', () async {
    // v1 で作成してデータを入れる
    final db1 = await openStudyDatabase(databaseFactoryFfi, dbPath, version: 1);
    await db1.insert('resources', {'name': '技術書', 'color': 1});
    expect(await db1.getVersion(), 1);
    await db1.close();

    // 最新バージョンで開くと v2（画像の列）が追加され、既存データは保持される
    final db2 = await openStudyDatabase(databaseFactoryFfi, dbPath);
    expect(await db2.getVersion(), schemaVersion);
    final rows = await db2.query('resources');
    expect(rows.single['name'], '技術書');
    expect(rows.single.containsKey('image_path'), isTrue);
    expect(rows.single['image_path'], isNull);
    await db2.close();
  });

  test('記録すると学習の投稿が自動で流れ、編集・削除に連動し、再起動後も残る（v5→v6 の移行込み）', () async {
    // v5 の DB に記録を入れておく
    final db5 = await openStudyDatabase(databaseFactoryFfi, dbPath, version: 5);
    final rid = await db5.insert('resources', {'name': '技術書', 'color': 1});
    await db5.close();

    final repo = openRepo();
    final state =
        AppState(repo, clock: () => DateTime(2024, 5, 31, 21), social: repo);
    await state.load();
    expect(state.posts, isEmpty);
    expect(state.autoPost, isTrue);

    final rec = await state.saveRecord(
        studyDate: DateTime.utc(2024, 5, 31),
        durationMinutes: 45,
        resourceId: rid,
        note: 'Widget を学んだ');
    final post = state.posts.single;
    expect(post.kind, PostKind.study);
    expect(post.resourceName, '技術書');
    expect(post.minutes, 45);
    expect(post.body, 'Widget を学んだ');

    // 編集すると投稿の内容も更新
    await state.saveRecord(
        original: rec,
        studyDate: rec.studyDate,
        durationMinutes: 60,
        resourceId: rid);
    expect(state.posts.single.minutes, 60);
    expect(state.posts.single.body, isNull);

    // つぶやき・いいね・表示名
    await state.setDisplayName('たろう');
    final text = await state.addTextPost('  がんばる  ');
    expect(text.body, 'がんばる');
    expect(text.authorName, 'たろう');
    await state.toggleLike(text);
    expect(state.posts.first.liked, isTrue);
    expect(state.posts.first.likeCount, 1);
    await repo.close();

    final repo2 = openRepo();
    final state2 =
        AppState(repo2, clock: () => DateTime(2024, 5, 31, 21), social: repo2);
    await state2.load();
    expect(state2.displayName, 'たろう');
    expect(state2.posts.length, 2);
    expect(state2.posts.first.liked, isTrue);

    // 記録を消すと学習の投稿も消える（つぶやきは残る）
    await state2.deleteRecord(rec.id!);
    expect(state2.posts.single.kind, PostKind.text);
    expect((await repo2.loadPosts()).single.kind, PostKind.text);
    await repo2.close();
  });

  test('連続日数が節目（3日）に届くと、お祝いの投稿が1回だけ出る／自動投稿はオフにできる', () async {
    final repo = openRepo();
    final state =
        AppState(repo, clock: () => DateTime(2024, 5, 31, 21), social: repo);
    await state.load();
    for (final day in [29, 30]) {
      await state.saveRecord(
          studyDate: DateTime.utc(2024, 5, day), durationMinutes: 10);
    }
    expect(state.posts.where((p) => p.kind == PostKind.streak), isEmpty);

    await state.saveRecord(
        studyDate: DateTime.utc(2024, 5, 31), durationMinutes: 10);
    final streaks = state.posts.where((p) => p.kind == PostKind.streak);
    expect(streaks.single.streakDays, 3);

    // 同じ日にもう一度記録しても、お祝いは重ならない
    await state.saveRecord(
        studyDate: DateTime.utc(2024, 5, 31), durationMinutes: 5);
    expect(state.posts.where((p) => p.kind == PostKind.streak).length, 1);

    // 自動投稿をオフにすると、記録しても投稿されない
    final before = state.posts.length;
    await state.setAutoPost(false);
    await state.saveRecord(
        studyDate: DateTime.utc(2024, 5, 31), durationMinutes: 5);
    expect(state.posts.length, before);
    await repo.close();
  });

  test('メインの目標は1件だけで、再起動後も残る（v4→v5 の移行込み）', () async {
    final db4 = await openStudyDatabase(databaseFactoryFfi, dbPath, version: 4);
    await db4.insert('goals', {'title': 'A', 'status': 'active'});
    await db4.insert('goals', {'title': 'B', 'status': 'active'});
    await db4.close();

    final repo = openRepo();
    final state = newState(repo);
    await state.load();
    expect(state.goals.every((g) => !g.isMain), isTrue);
    final b = state.goals.firstWhere((g) => g.title == 'B');
    await state.setMainGoal(b);
    await state.setMainGoal(state.goals.firstWhere((g) => g.title == 'A'));
    await state.setMainGoal(b);
    await repo.close();

    final repo2 = openRepo();
    final state2 = newState(repo2);
    await state2.load();
    expect(state2.goals.where((g) => g.isMain).map((g) => g.title), ['B']);
    expect(state2.mainGoal!.title, 'B');
    await repo2.close();
  });

  test('マイグレーション v3→v4: 既存の目標を保持し、習慣の目標を保存できる', () async {
    final db3 = await openStudyDatabase(databaseFactoryFfi, dbPath, version: 3);
    await db3.insert('goals', {'title': '基本情報合格', 'status': 'active'});
    await db3.close();

    final repo = openRepo();
    final state = newState(repo);
    await state.load();
    final g = state.goals.single;
    expect(g.title, '基本情報合格');
    expect(g.hasHabit, isFalse);

    await state.saveGoal(g.copyWith(daysPerWeek: 7, dailyTargetMinutes: 15));
    await repo.close();

    final repo2 = openRepo();
    final state2 = newState(repo2);
    await state2.load();
    expect(habitLabel(state2.goals.single), '毎日 15分');

    // 解除もできる
    await state2.saveGoal(state2.goals.single
        .copyWith(clearDaysPerWeek: true, clearDailyTarget: true));
    expect((await repo2.loadGoals()).single.hasHabit, isFalse);
    await repo2.close();
  });

  test('マイグレーション v2→v3: 既存の記録を保持し、教材なしの記録を保存できる', () async {
    final db2 = await openStudyDatabase(databaseFactoryFfi, dbPath, version: 2);
    final rid = await db2.insert('resources', {'name': '技術書', 'color': 1});
    await db2.insert('study_records', {
      'study_date': '2024-05-01',
      'duration_minutes': 45,
      'resource_id': rid,
      'created_at': '2024-05-01T10:00:00.000',
      'updated_at': '2024-05-01T10:00:00.000',
    });
    // v2 では教材なしは保存できない
    await expectLater(
      db2.insert('study_records', {
        'study_date': '2024-05-02',
        'duration_minutes': 10,
        'resource_id': null,
        'created_at': '2024-05-02T10:00:00.000',
        'updated_at': '2024-05-02T10:00:00.000',
      }),
      throwsA(anything),
    );
    await db2.close();

    final repo = openRepo();
    final state = newState(repo);
    await state.load();
    expect(state.records.single.durationMinutes, 45);
    expect(state.records.single.resourceId, rid);

    final saved = await state.saveRecord(
        studyDate: DateTime.utc(2024, 5, 31), durationMinutes: 20);
    expect(saved.resourceId, isNull);
    await repo.close();

    final repo2 = openRepo();
    final state2 = newState(repo2);
    await state2.load();
    expect(state2.records.length, 2);
    expect(state2.records.first.resourceId, isNull);
    await repo2.close();
  });

  test('教材の画像パスを保存・変更・解除できる', () async {
    final repo = openRepo();
    final state = newState(repo);
    await state.load();
    final r = await state.saveResource(const Resource(
        name: '公式問題集', color: 0xFFE5484D, imagePath: 'res_1.jpg'));
    await state.saveResource(r.copyWith(imagePath: 'res_2.jpg'));
    await repo.close();

    final repo2 = openRepo();
    final state2 = newState(repo2);
    await state2.load();
    expect(state2.resources.single.imagePath, 'res_2.jpg');
    await state2
        .saveResource(state2.resources.single.copyWith(clearImagePath: true));
    expect((await repo2.loadResources()).single.imagePath, isNull);
    await repo2.close();
  });

  test('画像ファイルはアプリ内にコピーされ、差し替え時に古い画像は消える', () async {
    final store = ResourceImageStore(Directory(p.join(tempDir.path, 'img')));
    final src1 = File(p.join(tempDir.path, 'cover1.png'))
      ..writeAsBytesSync([1, 2, 3]);
    final src2 = File(p.join(tempDir.path, 'cover2.png'))
      ..writeAsBytesSync([4, 5, 6]);

    final repo = openRepo();
    final state =
        AppState(repo, clock: () => DateTime(2024, 5, 31), images: store);
    await state.load();

    final r = await state.saveResourceWithImage(
        const Resource(name: '技術書', color: 1),
        newImageSource: src1.path);
    final first = r.imagePath!;
    expect(store.fileFor(first).readAsBytesSync(), [1, 2, 3]);

    final r2 = await state.saveResourceWithImage(r, newImageSource: src2.path);
    expect(store.fileFor(r2.imagePath!).readAsBytesSync(), [4, 5, 6]);
    expect(store.fileFor(first).existsSync(), isFalse);

    final r3 = await state.saveResourceWithImage(r2, removeImage: true);
    expect(r3.imagePath, isNull);
    expect(store.fileFor(r2.imagePath!).existsSync(), isFalse);
    await repo.close();
  });
}
