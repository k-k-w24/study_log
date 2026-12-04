import 'package:sqflite/sqflite.dart';

import '../models/models.dart';

/// 学習記録・教材・目標の読み書き。UI と集計ロジックはこのインターフェースだけに依存する。
abstract class StudyRepository {
  Future<List<Resource>> loadResources();
  Future<List<Goal>> loadGoals();
  Future<List<StudyRecord>> loadRecords();

  /// id が null なら追加、あれば更新。保存後の値（id 付き）を返す。
  Future<Resource> saveResource(Resource resource);
  Future<Goal> saveGoal(Goal goal);
  Future<StudyRecord> saveRecord(StudyRecord record);

  Future<void> deleteRecord(int id);

  /// 目標を削除する。関連する記録は残し、目標との関連だけを外す。
  Future<void> deleteGoal(int id);

  /// メインの目標を [id] の1件だけにする。
  Future<void> setMainGoal(int id);
}

class SqliteStudyRepository implements StudyRepository, SocialRepository {
  /// [opener] は初回アクセス時に呼ばれる。開けなかった場合は次回アクセス時に再試行する。
  SqliteStudyRepository(this._opener);

  final Future<Database> Function() _opener;
  Future<Database>? _db;

  Future<Database> get _database {
    final current = _db ??= _opener();
    return current.catchError((Object e) {
      _db = null;
      throw e;
    });
  }

  Future<void> close() async {
    final db = _db;
    _db = null;
    if (db != null) await (await db).close();
  }

  @override
  Future<List<Resource>> loadResources() async {
    final db = await _database;
    final rows = await db.query('resources', orderBy: 'id');
    return rows.map(Resource.fromMap).toList();
  }

  @override
  Future<List<Goal>> loadGoals() async {
    final db = await _database;
    final rows = await db.query('goals', orderBy: 'id');
    return rows.map(Goal.fromMap).toList();
  }

  @override
  Future<List<StudyRecord>> loadRecords() async {
    final db = await _database;
    final rows = await db.query('study_records',
        orderBy: 'study_date DESC, created_at DESC');
    return rows.map(StudyRecord.fromMap).toList();
  }

  @override
  Future<Resource> saveResource(Resource resource) async {
    final db = await _database;
    if (resource.id == null) {
      final id = await db.insert('resources', resource.toMap());
      return resource.copyWith(id: id);
    }
    await _updateOne(db, 'resources', resource.toMap(), resource.id!);
    return resource;
  }

  @override
  Future<Goal> saveGoal(Goal goal) async {
    final db = await _database;
    if (goal.id == null) {
      final id = await db.insert('goals', goal.toMap());
      return goal.copyWith(id: id);
    }
    await _updateOne(db, 'goals', goal.toMap(), goal.id!);
    return goal;
  }

  @override
  Future<StudyRecord> saveRecord(StudyRecord record) async {
    final db = await _database;
    if (record.id == null) {
      final id = await db.insert('study_records', record.toMap());
      return record.withId(id);
    }
    await _updateOne(db, 'study_records', record.toMap(), record.id!);
    return record;
  }

  @override
  Future<void> deleteRecord(int id) async {
    final db = await _database;
    await db.delete('study_records', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> setMainGoal(int id) async {
    final db = await _database;
    await db.transaction((txn) async {
      await txn.update('goals', {'is_main': 0});
      final n = await txn.update('goals', {'is_main': 1},
          where: 'id = ?', whereArgs: [id]);
      if (n != 1) throw StateError('goals id=$id was not found');
    });
  }

  @override
  Future<void> deleteGoal(int id) async {
    final db = await _database;
    await db.transaction((txn) async {
      await txn.update('study_records', {'goal_id': null},
          where: 'goal_id = ?', whereArgs: [id]);
      await txn.delete('goals', where: 'id = ?', whereArgs: [id]);
    });
  }

  // ---- タイムライン（SocialRepository） ----

  @override
  Future<List<Post>> loadPosts() async {
    final db = await _database;
    final rows = await db.query('posts', orderBy: 'created_at DESC, id DESC');
    return rows.map(Post.fromMap).toList();
  }

  @override
  Future<Post> savePost(Post post) async {
    final db = await _database;
    if (post.id == null) {
      final id = await db.insert('posts', post.toMap());
      return post.copyWith(id: id);
    }
    await _updateOne(db, 'posts', post.toMap(), post.id!);
    return post;
  }

  @override
  Future<void> deletePost(int id) async {
    final db = await _database;
    await db.delete('posts', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<String?> loadSetting(String key) async {
    final db = await _database;
    final rows = await db.query('settings',
        columns: ['value'], where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.single['value'] as String?;
  }

  @override
  Future<void> saveSetting(String key, String value) async {
    final db = await _database;
    await db.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> _updateOne(
      Database db, String table, Map<String, Object?> values, int id) async {
    final count =
        await db.update(table, values, where: 'id = ?', whereArgs: [id]);
    if (count != 1) {
      throw StateError('$table id=$id was not found');
    }
  }
}

/// タイムライン（投稿）と設定の読み書き。
///
/// いまは端末内の SQLite で動かす。他の人と共有するときは、サーバー（例: Firebase）を使う
/// 実装に差し替える（UI と AppState はこのインターフェースだけに依存する）。
abstract class SocialRepository {
  /// 新しい順。
  Future<List<Post>> loadPosts();

  /// id が null なら追加、あれば更新。
  Future<Post> savePost(Post post);
  Future<void> deletePost(int id);

  Future<String?> loadSetting(String key);
  Future<void> saveSetting(String key, String value);
}
