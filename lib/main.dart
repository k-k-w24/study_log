import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'data/database.dart';
import 'data/image_store.dart';
import 'data/repository.dart';
import 'services/timer_draft_store.dart';
import 'services/timer_notifier.dart';
import 'state/app_state.dart';
import 'ui/screens/home_shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = SqliteStudyRepository(() async {
    final dir = await getDatabasesPath();
    return openStudyDatabase(databaseFactory, p.join(dir, 'study_log.db'));
  });
  final docs = await getApplicationDocumentsDirectory();
  final images =
      ResourceImageStore(Directory(p.join(docs.path, 'resource_images')));
  // 計測中のタイマー（アプリを閉じても続きから計測できるように保存しておく）
  try {
    timerDraftStore = await FileTimerDraftStore.open(
        File(p.join(docs.path, 'timer_draft.json')));
  } catch (_) {}
  // タイマー終了の通知（初期化に失敗しても、アプリは通知なしで動かす）
  try {
    timerNotifier = await LocalTimerNotifier.create();
  } catch (_) {}
  final state = AppState(repository, images: images, social: repository)
    ..load();
  runApp(StudyLogApp(state: state));
}

class StudyLogApp extends StatelessWidget {
  const StudyLogApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: MaterialApp(
        title: '学習記録',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        locale: const Locale('ja'),
        supportedLocales: const [Locale('ja')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const HomeShell(),
      ),
    );
  }
}
