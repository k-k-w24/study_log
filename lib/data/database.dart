import 'package:sqflite/sqflite.dart';

/// 現在のスキーマバージョン。スキーマを変えるときは値を上げ、
/// [schemaMigrations] に新しいバージョンの変更文を追加する（既存データは保持される）。
const int schemaVersion = 6;

/// バージョンごとのスキーマ変更。新規作成時は 1 から順にすべて実行し、
/// 更新時は旧バージョンの次から新バージョンまでを実行する。
const Map<int, List<String>> schemaMigrations = {
  1: [
    '''
    CREATE TABLE resources (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      color INTEGER NOT NULL,
      archived_at TEXT
    )
    ''',
    '''
    CREATE TABLE goals (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT NOT NULL,
      due_date TEXT,
      status TEXT NOT NULL DEFAULT 'active',
      goal_template_id TEXT
    )
    ''',
    '''
    CREATE TABLE study_records (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      study_date TEXT NOT NULL,
      duration_minutes INTEGER NOT NULL
        CHECK (duration_minutes BETWEEN 1 AND 1440),
      resource_id INTEGER NOT NULL REFERENCES resources(id),
      goal_id INTEGER REFERENCES goals(id) ON DELETE SET NULL,
      note TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
    'CREATE INDEX idx_study_records_date ON study_records(study_date)',
  ],
  // v2: 教材・活動に任意の画像（表紙など）を追加
  2: [
    'ALTER TABLE resources ADD COLUMN image_path TEXT',
  ],
  // v3: 教材なしの記録を許可する（resource_id を NULL 可に）。
  // SQLite は列の制約を変更できないため、表を作り直して既存の記録を移す。
  3: [
    '''
    CREATE TABLE study_records_v3 (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      study_date TEXT NOT NULL,
      duration_minutes INTEGER NOT NULL
        CHECK (duration_minutes BETWEEN 1 AND 1440),
      resource_id INTEGER REFERENCES resources(id),
      goal_id INTEGER REFERENCES goals(id) ON DELETE SET NULL,
      note TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
    '''
    INSERT INTO study_records_v3
      (id, study_date, duration_minutes, resource_id, goal_id, note,
       created_at, updated_at)
    SELECT id, study_date, duration_minutes, resource_id, goal_id, note,
       created_at, updated_at
    FROM study_records
    ''',
    'DROP TABLE study_records',
    'ALTER TABLE study_records_v3 RENAME TO study_records',
    'CREATE INDEX idx_study_records_date ON study_records(study_date)',
  ],
  // v4: 目標に習慣のルール（週に何日・1日の目標時間）を追加
  4: [
    'ALTER TABLE goals ADD COLUMN days_per_week INTEGER',
    'ALTER TABLE goals ADD COLUMN daily_target_minutes INTEGER',
  ],
  // v5: 目標タブで最初に表示するメインの目標
  5: [
    'ALTER TABLE goals ADD COLUMN is_main INTEGER NOT NULL DEFAULT 0',
  ],
  // v6: タイムライン（投稿）と、表示名などの設定
  6: [
    '''
    CREATE TABLE posts (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      kind TEXT NOT NULL,
      author_name TEXT NOT NULL,
      body TEXT,
      record_id INTEGER REFERENCES study_records(id) ON DELETE CASCADE,
      minutes INTEGER,
      resource_id INTEGER,
      resource_name TEXT,
      goal_title TEXT,
      streak_days INTEGER,
      created_at TEXT NOT NULL,
      like_count INTEGER NOT NULL DEFAULT 0,
      liked INTEGER NOT NULL DEFAULT 0,
      remote_id TEXT
    )
    ''',
    'CREATE INDEX idx_posts_created ON posts(created_at)',
    'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT)',
  ],
};

Future<void> runMigrations(DatabaseExecutor db, int from, int to) async {
  for (var v = from + 1; v <= to; v++) {
    final statements = schemaMigrations[v];
    if (statements == null) {
      throw StateError('Missing migration for schema version $v');
    }
    for (final sql in statements) {
      await db.execute(sql);
    }
  }
}

/// 学習記録DBを開く。テストでは FFI のファクトリやメモリDBを渡せる。
Future<Database> openStudyDatabase(
  DatabaseFactory factory,
  String path, {
  int version = schemaVersion,
}) {
  return factory.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: version,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, v) => runMigrations(db, 0, v),
      onUpgrade: (db, oldV, newV) => runMigrations(db, oldV, newV),
    ),
  );
}
