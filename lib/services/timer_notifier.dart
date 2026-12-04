import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// タイマー終了時の端末の通知。アプリを閉じていても時刻どおりに出す。
abstract class TimerNotifier {
  /// [after] 後に通知を予約する（予約済みなら置き換える）。
  Future<void> scheduleTimerEnd(Duration after, {required String body});

  /// 予約を取り消す（一時停止・リセット・画面を閉じたときなど）。
  Future<void> cancelTimerEnd();
}

/// 何もしない実装（テストや、通知を使えない環境向け）。
class NoopTimerNotifier implements TimerNotifier {
  const NoopTimerNotifier();

  @override
  Future<void> scheduleTimerEnd(Duration after, {required String body}) async {}

  @override
  Future<void> cancelTimerEnd() async {}
}

/// アプリ全体で使う通知。main で [LocalTimerNotifier] に差し替える。
TimerNotifier timerNotifier = const NoopTimerNotifier();

/// flutter_local_notifications を使う実装。
class LocalTimerNotifier implements TimerNotifier {
  LocalTimerNotifier._(this._plugin);

  static const _timerId = 1001;
  final FlutterLocalNotificationsPlugin _plugin;

  static Future<LocalTimerNotifier> create() async {
    tzdata.initializeTimeZones();
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ));
    return LocalTimerNotifier._(plugin);
  }

  /// 通知の許可を求める（Android 13 以降・iOS）。初めてタイマーを使うときに呼ぶ。
  Future<void> _requestPermission() async {
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, sound: true);
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'study_timer',
      'タイマー',
      channelDescription: '学習タイマーが終わったときのお知らせ',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(presentSound: true),
  );

  @override
  Future<void> scheduleTimerEnd(Duration after, {required String body}) async {
    await _requestPermission();
    final when = tz.TZDateTime.now(tz.UTC).add(after);
    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
          _timerId,
          '時間になりました',
          body,
          when,
          _details,
          androidScheduleMode: mode,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } on PlatformException {
      // 正確なアラームが許可されていない端末では、多少ずれる通知で代用する
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  @override
  Future<void> cancelTimerEnd() => _plugin.cancel(_timerId);
}
