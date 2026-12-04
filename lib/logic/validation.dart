import 'date_utils.dart';

const int minDurationMinutes = 1;
const int maxDurationMinutes = 1440;
const int maxNameLength = 50;
const int maxNoteLength = 500;

class RecordInputErrors {
  const RecordInputErrors({this.date, this.minutes});

  final String? date;
  final String? minutes;

  bool get isValid => date == null && minutes == null;
}

/// 学習記録の入力を検証する。教材・活動は任意（未選択なら「教材なし」で記録する）。
RecordInputErrors validateRecordInput({
  required DateTime? date,
  required String minutesText,
  required DateTime today,
}) {
  String? dateError;
  if (date == null) {
    dateError = '日付を選択してください';
  } else if (dateOnly(date).isAfter(dateOnly(today))) {
    dateError = '未来の日付は登録できません';
  }

  return RecordInputErrors(
    date: dateError,
    minutes: validateMinutes(minutesText),
  );
}

String? validateMinutes(String text) {
  final t = text.trim();
  if (t.isEmpty) return '学習時間（分）を入力してください';
  final v = int.tryParse(t);
  if (v == null) return '分数は整数で入力してください';
  if (v < minDurationMinutes || v > maxDurationMinutes) {
    return '1〜1,440分の範囲で入力してください';
  }
  return null;
}

/// 教材・活動名や目標名の検証。
String? validateName(String text, {String label = '名前'}) {
  final t = text.trim();
  if (t.isEmpty) return '$labelを入力してください';
  if (t.length > maxNameLength) return '$labelは$maxNameLength文字以内で入力してください';
  return null;
}
