import '../logic/date_utils.dart';

/// 教材・活動（参考書、技術文書、コーディング、個人開発など）。
class Resource {
  const Resource({
    this.id,
    required this.name,
    required this.color,
    this.archivedAt,
    this.imagePath,
  });

  final int? id;
  final String name;

  /// ARGB の色値。棒グラフと内訳表で共通に使う。
  final int color;
  final DateTime? archivedAt;

  /// 表紙などの画像（アプリ内の画像フォルダからの相対ファイル名）。任意。
  final String? imagePath;

  bool get isArchived => archivedAt != null;

  Resource copyWith({
    int? id,
    String? name,
    int? color,
    DateTime? archivedAt,
    bool clearArchivedAt = false,
    String? imagePath,
    bool clearImagePath = false,
  }) {
    return Resource(
      id: id ?? this.id,
      name: name ?? this.name,
      color: color ?? this.color,
      archivedAt: clearArchivedAt ? null : (archivedAt ?? this.archivedAt),
      imagePath: clearImagePath ? null : (imagePath ?? this.imagePath),
    );
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'color': color,
        'archived_at': archivedAt?.toIso8601String(),
        'image_path': imagePath,
      };

  factory Resource.fromMap(Map<String, Object?> map) => Resource(
        id: map['id'] as int,
        name: map['name'] as String,
        color: map['color'] as int,
        archivedAt: map['archived_at'] == null
            ? null
            : DateTime.parse(map['archived_at'] as String),
        imagePath: map['image_path'] as String?,
      );
}

enum GoalStatus {
  active('active', '進行中'),
  achieved('achieved', '達成');

  const GoalStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static GoalStatus fromDb(String value) => GoalStatus.values
      .firstWhere((s) => s.dbValue == value, orElse: () => GoalStatus.active);
}

/// 個人目標。将来の共通目標（カタログ）とは [goalTemplateId] で関連づける。
class Goal {
  const Goal({
    this.id,
    required this.title,
    this.dueDate,
    this.status = GoalStatus.active,
    this.goalTemplateId,
    this.daysPerWeek,
    this.dailyTargetMinutes,
    this.isMain = false,
  });

  final int? id;
  final String title;
  final DateTime? dueDate;
  final GoalStatus status;
  final String? goalTemplateId;

  /// 習慣の頻度（週に何日取り組むか、1〜7。7なら毎日）。任意。
  final int? daysPerWeek;

  /// 1日の目標時間（分）。任意。設定するとこの時間に届いた日を「達成した日」とする。
  final int? dailyTargetMinutes;

  /// 目標タブで最初に表示するメインの目標か（1件だけ）。
  final bool isMain;

  bool get isAchieved => status == GoalStatus.achieved;

  bool get hasHabit => daysPerWeek != null || dailyTargetMinutes != null;

  Goal copyWith({
    int? id,
    String? title,
    DateTime? dueDate,
    bool clearDueDate = false,
    GoalStatus? status,
    int? daysPerWeek,
    bool clearDaysPerWeek = false,
    int? dailyTargetMinutes,
    bool clearDailyTarget = false,
    bool? isMain,
  }) {
    return Goal(
      id: id ?? this.id,
      title: title ?? this.title,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      status: status ?? this.status,
      goalTemplateId: goalTemplateId,
      daysPerWeek: clearDaysPerWeek ? null : (daysPerWeek ?? this.daysPerWeek),
      dailyTargetMinutes: clearDailyTarget
          ? null
          : (dailyTargetMinutes ?? this.dailyTargetMinutes),
      isMain: isMain ?? this.isMain,
    );
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'title': title,
        'due_date': dueDate == null ? null : toYmd(dueDate!),
        'status': status.dbValue,
        'goal_template_id': goalTemplateId,
        'days_per_week': daysPerWeek,
        'daily_target_minutes': dailyTargetMinutes,
        'is_main': isMain ? 1 : 0,
      };

  factory Goal.fromMap(Map<String, Object?> map) => Goal(
        id: map['id'] as int,
        title: map['title'] as String,
        dueDate: map['due_date'] == null
            ? null
            : parseYmd(map['due_date'] as String),
        status: GoalStatus.fromDb(map['status'] as String),
        goalTemplateId: map['goal_template_id'] as String?,
        daysPerWeek: map['days_per_week'] as int?,
        dailyTargetMinutes: map['daily_target_minutes'] as int?,
        isMain: (map['is_main'] as int? ?? 0) == 1,
      );
}

/// 習慣の目標の表示（例: 「毎日 15分」「週3日 30分」「毎日」）。設定がなければ null。
String? habitLabel(Goal goal) {
  if (!goal.hasHabit) return null;
  final d = goal.daysPerWeek;
  final m = goal.dailyTargetMinutes;
  final freq = d == null ? '' : (d >= 7 ? '毎日' : '週$d日');
  final time = m == null ? '' : _minutesText(m);
  if (freq.isEmpty) return '1日$time';
  return time.isEmpty ? freq : '$freq $time';
}

String _minutesText(int m) {
  final h = m ~/ 60;
  final r = m % 60;
  if (h == 0) return '$r分';
  return r == 0 ? '$h時間' : '$h時間$r分';
}

/// 学習記録。[studyDate] はローカル暦の日付（時刻なし）。
class StudyRecord {
  const StudyRecord({
    this.id,
    required this.studyDate,
    required this.durationMinutes,
    this.resourceId,
    this.goalId,
    this.note,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final DateTime studyDate;
  final int durationMinutes;

  /// 教材・活動。null なら「教材なし」の記録。
  final int? resourceId;
  final int? goalId;
  final String? note;
  final DateTime createdAt;
  final DateTime updatedAt;

  StudyRecord withId(int id) => StudyRecord(
        id: id,
        studyDate: studyDate,
        durationMinutes: durationMinutes,
        resourceId: resourceId,
        goalId: goalId,
        note: note,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

  StudyRecord withoutGoal() => StudyRecord(
        id: id,
        studyDate: studyDate,
        durationMinutes: durationMinutes,
        resourceId: resourceId,
        goalId: null,
        note: note,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'study_date': toYmd(studyDate),
        'duration_minutes': durationMinutes,
        'resource_id': resourceId,
        'goal_id': goalId,
        'note': note,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  factory StudyRecord.fromMap(Map<String, Object?> map) => StudyRecord(
        id: map['id'] as int,
        studyDate: parseYmd(map['study_date'] as String),
        durationMinutes: map['duration_minutes'] as int,
        resourceId: map['resource_id'] as int?,
        goalId: map['goal_id'] as int?,
        note: map['note'] as String?,
        createdAt: DateTime.parse(map['created_at'] as String),
        updatedAt: DateTime.parse(map['updated_at'] as String),
      );
}

/// 教材・活動に割り当てる色の候補。
const List<int> resourcePalette = [
  0xFFE5484D, // red
  0xFFF5B700, // yellow
  0xFF12A594, // teal
  0xFF3E63DD, // blue
  0xFF8E4EC6, // purple
  0xFFF76B15, // orange
  0xFF46A758, // green
  0xFFD6409F, // pink
  0xFF0090FF, // sky
  0xFF8D6E63, // brown
];

/// 期限の近い順（期限なしは後ろ、同じなら作成順）。
int compareGoalsByDueDate(Goal a, Goal b) {
  if (a.dueDate == null && b.dueDate == null) {
    return (a.id ?? 0).compareTo(b.id ?? 0);
  }
  if (a.dueDate == null) return 1;
  if (b.dueDate == null) return -1;
  return a.dueDate!.compareTo(b.dueDate!);
}

/// タイムラインの投稿の種類。
enum PostKind {
  /// 自由なつぶやき
  text('text'),

  /// 学習の記録（記録すると自動で投稿）
  study('study'),

  /// 連続日数の節目（3日・1週間など）
  streak('streak');

  const PostKind(this.dbValue);
  final String dbValue;

  static PostKind fromDb(String v) =>
      PostKind.values.firstWhere((k) => k.dbValue == v, orElse: () => text);
}

/// タイムラインの投稿。学習の投稿は、記録時点の教材名・目標名を写して持つ。
///
/// いまは端末内に保存する。将来サーバーと同期するときは [remoteId] で対応づける。
class Post {
  const Post({
    this.id,
    required this.kind,
    required this.authorName,
    this.body,
    this.recordId,
    this.minutes,
    this.resourceId,
    this.resourceName,
    this.goalTitle,
    this.streakDays,
    required this.createdAt,
    this.likeCount = 0,
    this.liked = false,
    this.remoteId,
  });

  final int? id;
  final PostKind kind;
  final String authorName;
  final String? body;
  final int? recordId;
  final int? minutes;
  final int? resourceId;
  final String? resourceName;
  final String? goalTitle;
  final int? streakDays;
  final DateTime createdAt;
  final int likeCount;
  final bool liked;
  final String? remoteId;

  Post copyWith({
    int? id,
    int? minutes,
    int? resourceId,
    bool clearResource = false,
    String? resourceName,
    String? goalTitle,
    bool clearGoal = false,
    String? body,
    bool clearBody = false,
    int? likeCount,
    bool? liked,
  }) {
    return Post(
      id: id ?? this.id,
      kind: kind,
      authorName: authorName,
      body: clearBody ? null : (body ?? this.body),
      recordId: recordId,
      minutes: minutes ?? this.minutes,
      resourceId: clearResource ? null : (resourceId ?? this.resourceId),
      resourceName: clearResource ? null : (resourceName ?? this.resourceName),
      goalTitle: clearGoal ? null : (goalTitle ?? this.goalTitle),
      streakDays: streakDays,
      createdAt: createdAt,
      likeCount: likeCount ?? this.likeCount,
      liked: liked ?? this.liked,
      remoteId: remoteId,
    );
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'kind': kind.dbValue,
        'author_name': authorName,
        'body': body,
        'record_id': recordId,
        'minutes': minutes,
        'resource_id': resourceId,
        'resource_name': resourceName,
        'goal_title': goalTitle,
        'streak_days': streakDays,
        'created_at': createdAt.toIso8601String(),
        'like_count': likeCount,
        'liked': liked ? 1 : 0,
        'remote_id': remoteId,
      };

  factory Post.fromMap(Map<String, Object?> m) => Post(
        id: m['id'] as int,
        kind: PostKind.fromDb(m['kind'] as String),
        authorName: m['author_name'] as String,
        body: m['body'] as String?,
        recordId: m['record_id'] as int?,
        minutes: m['minutes'] as int?,
        resourceId: m['resource_id'] as int?,
        resourceName: m['resource_name'] as String?,
        goalTitle: m['goal_title'] as String?,
        streakDays: m['streak_days'] as int?,
        createdAt: DateTime.parse(m['created_at'] as String),
        likeCount: m['like_count'] as int? ?? 0,
        liked: (m['liked'] as int? ?? 0) == 1,
        remoteId: m['remote_id'] as String?,
      );
}
