import '../models/models.dart';

/// よく使う教材・活動を上位 [count] 件返す（記録の追加画面の候補用）。
///
/// アーカイブ済みは除き、記録件数の多い順、同数なら最後に使った日が新しい順に並べる。
/// 記録のある教材が足りなければ、新しく登録した教材から補う。
List<Resource> rankResources({
  required Iterable<Resource> resources,
  required Iterable<StudyRecord> records,
  int count = 3,
}) {
  final active = resources.where((r) => !r.isArchived).toList();
  final uses = <int, int>{};
  final lastUsed = <int, DateTime>{};
  for (final r in records) {
    final id = r.resourceId;
    if (id == null) continue; // 教材なしの記録は数えない
    uses[id] = (uses[id] ?? 0) + 1;
    final last = lastUsed[id];
    if (last == null || r.studyDate.isAfter(last)) {
      lastUsed[id] = r.studyDate;
    }
  }

  active.sort((a, b) {
    final c = (uses[b.id] ?? 0).compareTo(uses[a.id] ?? 0);
    if (c != 0) return c;
    final la = lastUsed[a.id];
    final lb = lastUsed[b.id];
    if (la != null && lb != null && la != lb) return lb.compareTo(la);
    if (la != null && lb == null) return -1;
    if (la == null && lb != null) return 1;
    return (b.id ?? 0).compareTo(a.id ?? 0); // 新しく登録した順
  });
  return active.take(count).toList();
}
