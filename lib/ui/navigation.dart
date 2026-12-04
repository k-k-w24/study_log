import 'package:flutter/material.dart';

import '../models/models.dart';
import 'screens/goals_screen.dart';
import 'screens/history_screen.dart';
import 'screens/record_edit_screen.dart';
import 'screens/resources_screen.dart';

Future<void> openRecordEditor(
  BuildContext context, {
  StudyRecord? record,
  int? initialGoalId,
  DateTime? initialDate,
}) {
  // 記録の入力は全画面で開く（下部ナビゲーションを隠して入力欄を広く使う）。
  // それ以外の画面はタブの中で開き、下部ナビゲーションを残す。
  return Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
    builder: (_) => RecordEditScreen(
        record: record, initialGoalId: initialGoalId, initialDate: initialDate),
  ));
}

Future<void> openResources(BuildContext context) {
  return Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const ResourcesScreen()));
}

Future<void> openHistory(BuildContext context) {
  return Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const HistoryScreen()));
}

Future<void> openGoalList(BuildContext context) {
  return Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const GoalListScreen()));
}
