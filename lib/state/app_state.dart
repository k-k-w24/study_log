import 'package:flutter/widgets.dart';

import '../data/image_store.dart';
import '../data/repository.dart';
import '../logic/date_utils.dart';
import '../logic/goal_stats.dart';
import '../logic/ranking.dart';
import '../models/models.dart';

/// アプリ全体の状態。保存に成功してから画面用のデータを更新する。
/// 保存に失敗した場合は例外をそのまま投げ、呼び出し側（入力画面）は入力内容を保持する。
class AppState extends ChangeNotifier {
  AppState(
    this._repo, {
    DateTime Function()? clock,
    this.images,
    SocialRepository? social,
  })  : _clock = clock ?? DateTime.now,
        _social = social;

  final StudyRepository _repo;
  final DateTime Function() _clock;

  /// タイムライン（投稿）。null ならタイムライン機能を使わない（一部のテストなど）。
  final SocialRepository? _social;

  bool get hasTimeline => _social != null;
  List<Post> _posts = [];
  String? _displayName;
  bool _autoPost = true;

  /// 新しい順。
  List<Post> get posts => List.unmodifiable(_posts);

  /// タイムラインの表示名（未設定なら null）。
  String? get displayName => _displayName;
  String get authorName => _displayName ?? 'わたし';

  /// 学習を記録したら自動でタイムラインに投稿するか。
  bool get autoPost => _autoPost;

  /// 教材・活動の画像の保存先。null なら画像を扱わない（テストなど）。
  final ResourceImageStore? images;

  List<Resource> _resources = [];
  List<Goal> _goals = [];
  List<StudyRecord> _records = [];
  bool _loading = true;
  Object? _loadError;

  bool get isLoading => _loading;
  Object? get loadError => _loadError;

  List<Resource> get resources => List.unmodifiable(_resources);
  List<Goal> get goals => List.unmodifiable(_goals);

  /// 学習日の新しい順（同日は作成の新しい順）。
  List<StudyRecord> get records => List.unmodifiable(_records);

  DateTime get today => todayFrom(_clock());

  Map<int, Resource> get resourceById => {for (final r in _resources) r.id!: r};
  Map<int, Goal> get goalById => {for (final g in _goals) g.id!: g};

  List<Resource> get activeResources =>
      _resources.where((r) => !r.isArchived).toList();
  List<Resource> get archivedResources =>
      _resources.where((r) => r.isArchived).toList();

  Future<void> load() async {
    _loading = true;
    _loadError = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        _repo.loadResources(),
        _repo.loadGoals(),
        _repo.loadRecords(),
      ]);
      _resources = results[0] as List<Resource>;
      _goals = results[1] as List<Goal>;
      _records = results[2] as List<StudyRecord>;
      final social = _social;
      if (social != null) {
        _posts = await social.loadPosts();
        _displayName = await social.loadSetting(_kDisplayName);
        _autoPost = (await social.loadSetting(_kAutoPost)) != '0';
      }
    } catch (e) {
      _loadError = e;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  // ---- 教材・活動 ----

  int nextResourceColor() {
    final used = _resources.where((r) => !r.isArchived).map((r) => r.color);
    for (final c in resourcePalette) {
      if (!used.contains(c)) return c;
    }
    return resourcePalette[_resources.length % resourcePalette.length];
  }

  Future<Resource> saveResource(Resource resource) async {
    final saved = await _repo.saveResource(resource);
    final i = _resources.indexWhere((r) => r.id == saved.id);
    if (i >= 0) {
      _resources[i] = saved;
    } else {
      _resources.add(saved);
    }
    notifyListeners();
    return saved;
  }

  /// 画像の変更を含めて教材・活動を保存する。
  ///
  /// [newImageSource] があればアプリ内にコピーしてから保存し、[removeImage] なら画像を外す。
  /// 保存に成功したら古い画像を消し、失敗したらコピーした画像を消して例外を投げ直す。
  Future<Resource> saveResourceWithImage(
    Resource resource, {
    String? newImageSource,
    bool removeImage = false,
  }) async {
    final store = images;
    final oldImage =
        resource.id == null ? null : resourceById[resource.id]?.imagePath;
    String? copied;
    var value = resource;
    if (newImageSource != null && store != null) {
      copied = await store.save(newImageSource);
      value = value.copyWith(imagePath: copied);
    } else if (removeImage) {
      value = value.copyWith(clearImagePath: true);
    }

    final Resource saved;
    try {
      saved = await saveResource(value);
    } catch (_) {
      if (copied != null) await store!.delete(copied);
      rethrow;
    }
    if (store != null && oldImage != null && oldImage != saved.imagePath) {
      await store.delete(oldImage);
    }
    return saved;
  }

  /// 記録の追加画面に出す、よく使う教材・活動。
  List<Resource> topResources([int count = 3]) =>
      rankResources(resources: _resources, records: _records, count: count);

  Future<Resource> setResourceArchived(Resource resource, bool archived) {
    return saveResource(archived
        ? resource.copyWith(archivedAt: _clock())
        : resource.copyWith(clearArchivedAt: true));
  }

  // ---- 目標 ----

  Future<Goal> saveGoal(Goal goal) async {
    final saved = await _repo.saveGoal(goal);
    final i = _goals.indexWhere((g) => g.id == saved.id);
    if (i >= 0) {
      _goals[i] = saved;
    } else {
      _goals.add(saved);
    }
    notifyListeners();
    return saved;
  }

  Future<Goal> setGoalStatus(Goal goal, GoalStatus status) =>
      saveGoal(goal.copyWith(status: status));

  Future<void> deleteGoal(int id) async {
    await _repo.deleteGoal(id);
    _goals.removeWhere((g) => g.id == id);
    _records = [
      for (final r in _records) r.goalId == id ? r.withoutGoal() : r,
    ];
    notifyListeners();
  }

  /// [goal] をメインの目標にする（目標タブで最初に表示する）。
  Future<void> setMainGoal(Goal goal) async {
    await _repo.setMainGoal(goal.id!);
    _goals = [for (final g in _goals) g.copyWith(isMain: g.id == goal.id)];
    notifyListeners();
  }

  /// 目標タブで表示するメインの目標。選んだ目標がなければ、進行中の目標のうち
  /// 期限が近いもの（期限がなければ最初に作ったもの）、それもなければ達成済みの最初の目標。
  Goal? get mainGoal {
    for (final g in _goals) {
      if (g.isMain) return g;
    }
    final active = _goals.where((g) => !g.isAchieved).toList()
      ..sort(compareGoalsByDueDate);
    if (active.isNotEmpty) return active.first;
    return _goals.isEmpty ? null : _goals.first;
  }

  // ---- 学習記録 ----

  /// 新規なら作成日時を、既存なら更新日時を設定して保存する。
  Future<StudyRecord> saveRecord({
    StudyRecord? original,
    required DateTime studyDate,
    required int durationMinutes,
    int? resourceId,
    int? goalId,
    String? note,
  }) async {
    final now = _clock();
    final trimmedNote = note?.trim();
    final record = StudyRecord(
      id: original?.id,
      studyDate: dateOnly(studyDate),
      durationMinutes: durationMinutes,
      resourceId: resourceId,
      goalId: goalId,
      note: (trimmedNote == null || trimmedNote.isEmpty) ? null : trimmedNote,
      createdAt: original?.createdAt ?? now,
      updatedAt: now,
    );
    final saved = await _repo.saveRecord(record);
    _records.removeWhere((r) => r.id == saved.id);
    _records.add(saved);
    _sortRecords();
    notifyListeners();
    // タイムラインへの投稿は、失敗しても記録の保存は成功扱いにする
    try {
      await _postForRecord(saved, isNew: original == null);
    } catch (_) {}
    return saved;
  }

  Future<void> deleteRecord(int id) async {
    await _repo.deleteRecord(id);
    _records.removeWhere((r) => r.id == id);
    // 記録に紐づく投稿も消す（DB では外部キーで連動して消える）
    final social = _social;
    if (social != null) {
      for (final p in _posts.where((p) => p.recordId == id).toList()) {
        await social.deletePost(p.id!);
      }
      _posts.removeWhere((p) => p.recordId == id);
    }
    notifyListeners();
  }

  // ---- タイムライン ----

  static const _kDisplayName = 'display_name';
  static const _kAutoPost = 'auto_post';

  Future<void> setDisplayName(String name) async {
    final social = _social;
    if (social == null) return;
    await social.saveSetting(_kDisplayName, name);
    _displayName = name;
    notifyListeners();
  }

  Future<void> setAutoPost(bool on) async {
    final social = _social;
    if (social == null) return;
    await social.saveSetting(_kAutoPost, on ? '1' : '0');
    _autoPost = on;
    notifyListeners();
  }

  /// つぶやきを投稿する。
  Future<Post> addTextPost(String text) => _addPost(Post(
        kind: PostKind.text,
        authorName: authorName,
        body: text.trim(),
        createdAt: _clock(),
      ));

  Future<void> toggleLike(Post post) async {
    final social = _social;
    if (social == null) return;
    final updated = post.copyWith(
      liked: !post.liked,
      likeCount: post.likeCount + (post.liked ? -1 : 1),
    );
    await social.savePost(updated);
    _replacePost(updated);
  }

  Future<void> deletePost(Post post) async {
    final social = _social;
    if (social == null) return;
    await social.deletePost(post.id!);
    _posts.removeWhere((p) => p.id == post.id);
    notifyListeners();
  }

  Future<Post> _addPost(Post post) async {
    final saved = await _social!.savePost(post);
    _posts.insert(0, saved);
    notifyListeners();
    return saved;
  }

  void _replacePost(Post post) {
    final i = _posts.indexWhere((p) => p.id == post.id);
    if (i >= 0) _posts[i] = post;
    notifyListeners();
  }

  /// 記録を保存したときの投稿。新規なら学習の投稿（と連続日数の節目の投稿）、
  /// 編集なら既存の学習の投稿の内容を更新する。
  Future<void> _postForRecord(StudyRecord r, {required bool isNew}) async {
    final social = _social;
    if (social == null) return;
    final resource = r.resourceId == null ? null : resourceById[r.resourceId];
    final goal = r.goalId == null ? null : goalById[r.goalId];

    if (!isNew) {
      final existing =
          _posts.where((p) => p.recordId == r.id && p.kind == PostKind.study);
      for (final p in existing.toList()) {
        final updated = p.copyWith(
          minutes: r.durationMinutes,
          resourceId: resource?.id,
          resourceName: resource?.name,
          clearResource: resource == null,
          goalTitle: goal?.title,
          clearGoal: goal == null,
          body: r.note,
          clearBody: r.note == null,
        );
        await social.savePost(updated);
        _replacePost(updated);
      }
      return;
    }
    if (!_autoPost) return;

    await _addPost(Post(
      kind: PostKind.study,
      authorName: authorName,
      body: r.note,
      recordId: r.id,
      minutes: r.durationMinutes,
      resourceId: resource?.id,
      resourceName: resource?.name,
      goalTitle: goal?.title,
      createdAt: _clock(),
    ));

    // 今日の記録で連続日数が節目（3日・1週間…）に届いたら、お祝いの投稿
    if (!isSameDay(r.studyDate, today)) return;
    final streak = currentStreak(dailyMinutes(_records), today);
    if (!streakMilestones.containsKey(streak)) return;
    final already = _posts.any((p) =>
        p.kind == PostKind.streak &&
        p.streakDays == streak &&
        isSameDay(dateOnly(p.createdAt), today));
    if (already) return;
    await _addPost(Post(
      kind: PostKind.streak,
      authorName: authorName,
      streakDays: streak,
      createdAt: _clock(),
    ));
  }

  void _sortRecords() {
    _records.sort((a, b) {
      final c = b.studyDate.compareTo(a.studyDate);
      return c != 0 ? c : b.createdAt.compareTo(a.createdAt);
    });
  }

  // ---- 集計の補助 ----

  int totalMinutesBetween(DateTime start, DateTime end) => _records
      .where((r) => !r.studyDate.isBefore(start) && !r.studyDate.isAfter(end))
      .fold(0, (sum, r) => sum + r.durationMinutes);

  List<StudyRecord> recordsForGoal(int goalId) =>
      _records.where((r) => r.goalId == goalId).toList();

  int totalMinutesForGoal(int goalId) =>
      recordsForGoal(goalId).fold(0, (sum, r) => sum + r.durationMinutes);

  int totalMinutesForResource(int resourceId) => _records
      .where((r) => r.resourceId == resourceId)
      .fold(0, (sum, r) => sum + r.durationMinutes);
}

/// ウィジェットツリーに [AppState] を提供する。
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found');
    return scope!.notifier!;
  }

  /// 再ビルドを登録せずに参照する（ボタンの処理内など）。
  static AppState read(BuildContext context) {
    final scope = context.getElementForInheritedWidgetOfExactType<AppScope>();
    return (scope!.widget as AppScope).notifier!;
  }
}
