import 'package:flutter_test/flutter_test.dart';
import 'package:study_log/logic/ranking.dart';
import 'package:study_log/models/models.dart';

Resource res(int id, {bool archived = false}) => Resource(
      id: id,
      name: 'R$id',
      color: 0,
      archivedAt: archived ? DateTime(2024) : null,
    );

StudyRecord rec(int resourceId, DateTime date) => StudyRecord(
      studyDate: date,
      durationMinutes: 10,
      resourceId: resourceId,
      createdAt: date,
      updatedAt: date,
    );

void main() {
  test('記録件数の多い順に上位3件', () {
    final top = rankResources(
      resources: [res(1), res(2), res(3), res(4)],
      records: [
        rec(2, DateTime.utc(2024, 5, 1)),
        rec(2, DateTime.utc(2024, 5, 2)),
        rec(2, DateTime.utc(2024, 5, 3)),
        rec(4, DateTime.utc(2024, 5, 1)),
        rec(4, DateTime.utc(2024, 5, 2)),
        rec(1, DateTime.utc(2024, 5, 1)),
      ],
    );
    expect(top.map((r) => r.id), [2, 4, 1]);
  });

  test('同数なら最後に使った日が新しい順', () {
    final top = rankResources(
      resources: [res(1), res(2), res(3)],
      records: [
        rec(1, DateTime.utc(2024, 5, 1)),
        rec(2, DateTime.utc(2024, 5, 9)),
        rec(3, DateTime.utc(2024, 5, 5)),
      ],
    );
    expect(top.map((r) => r.id), [2, 3, 1]);
  });

  test('アーカイブ済みは除き、記録がなければ新しく登録した順で補う', () {
    final top = rankResources(
      resources: [res(1), res(2, archived: true), res(3), res(4)],
      records: [
        rec(2, DateTime.utc(2024, 5, 1)),
        rec(2, DateTime.utc(2024, 5, 2)),
        rec(1, DateTime.utc(2024, 5, 1)),
      ],
    );
    expect(top.map((r) => r.id), [1, 4, 3]);
  });

  test('教材が3つ未満ならある分だけ', () {
    expect(rankResources(resources: [res(1)], records: []).length, 1);
    expect(rankResources(resources: [], records: []), isEmpty);
  });
}
