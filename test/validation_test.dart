import 'package:flutter_test/flutter_test.dart';
import 'package:study_log/logic/validation.dart';

void main() {
  final today = DateTime.utc(2024, 12, 4);

  test('正しい入力', () {
    final e = validateRecordInput(date: today, minutesText: '45', today: today);
    expect(e.isValid, isTrue);
  });

  test('未来日は登録できない', () {
    final e = validateRecordInput(
      date: DateTime.utc(2024, 12, 5),
      minutesText: '45',
      today: today,
    );
    expect(e.date, isNotNull);
    expect(e.isValid, isFalse);
  });

  test('分数は1〜1440の整数', () {
    expect(validateMinutes(''), isNotNull);
    expect(validateMinutes('0'), isNotNull);
    expect(validateMinutes('1'), isNull);
    expect(validateMinutes('1440'), isNull);
    expect(validateMinutes('1441'), isNotNull);
    expect(validateMinutes('1.5'), isNotNull);
    expect(validateMinutes('abc'), isNotNull);
    expect(validateMinutes(' 30 '), isNull);
  });

  test('教材・活動は任意（未選択でも入力エラーにならない）', () {
    final e = validateRecordInput(date: today, minutesText: '10', today: today);
    expect(e.isValid, isTrue);
  });

  test('名前の検証', () {
    expect(validateName('  '), isNotNull);
    expect(validateName('個人開発'), isNull);
    expect(validateName('a' * 51), isNotNull);
  });
}
