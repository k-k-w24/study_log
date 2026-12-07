import 'package:flutter/material.dart';

import '../../services/timer_draft_store.dart';
import '../../state/app_state.dart';
import '../navigation.dart';
import 'goals_screen.dart';
import 'home_screen.dart';
import 'timeline_screen.dart';
import 'trends_screen.dart';

/// 下部ナビゲーション（ホーム・学習推移・目標）。
///
/// タブごとに画面の履歴（Navigator）を持つので、タブの中で開いた画面
/// （目標の一覧、教材・活動、学習履歴など）でも下部ナビゲーションが残る。
/// 記録の入力画面だけは全画面で開く（openRecordEditor を参照）。
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  final _navigators = List.generate(4, (_) => GlobalKey<NavigatorState>());

  @override
  void initState() {
    super.initState();
    // 計測中のまま閉じていたら、記録の入力画面を開いて続きから計測する。
    if (timerDraftStore.current != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) openRecordEditor(context);
      });
    }
  }

  void _select(int i) {
    if (i == _index) {
      // 表示中のタブをもう一度押したら、そのタブの最初の画面に戻る
      _navigators[i].currentState?.popUntil((r) => r.isFirst);
      return;
    }
    setState(() => _index = i);
  }

  /// 戻る操作では、まず表示中のタブの中の画面を1つ戻す。
  Future<bool> _onWillPop() async {
    final nav = _navigators[_index].currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
      return false;
    }
    return true;
  }

  // 表示中のタブ以外はアニメーションを止める（裏のタブで動き続けないように。
  // 学習推移の「すごいね」はタブを開いたときに始まる）
  Widget _tab(int i, Widget root) => TickerMode(
        enabled: i == _index,
        child: Navigator(
          key: _navigators[i],
          onGenerateRoute: (settings) =>
              MaterialPageRoute(settings: settings, builder: (_) => root),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final hasTimeline = AppScope.of(context).hasTimeline;
    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        body: IndexedStack(
          index: _index,
          children: [
            _tab(0, HomeScreen(onOpenTrends: () => _select(1))),
            _tab(1, const TrendsScreen()),
            _tab(2, const GoalsScreen()),
            if (hasTimeline) _tab(3, const TimelineScreen()),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _select,
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'ホーム',
            ),
            const NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart),
              label: '学習推移',
            ),
            const NavigationDestination(
              icon: Icon(Icons.flag_outlined),
              selectedIcon: Icon(Icons.flag),
              label: '目標',
            ),
            if (hasTimeline)
              const NavigationDestination(
                icon: Icon(Icons.forum_outlined),
                selectedIcon: Icon(Icons.forum),
                label: 'タイムライン',
              ),
          ],
        ),
      ),
    );
  }
}
