import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

typedef NotificationAlertCallback = Future<void> Function(
  int id,
  String title,
  String body,
  int? taskId,
);

/// Displays OS-level notifications with default notification sound and vibration.
class NotificationAlertService {
  static const _channelId = 'tve_task_alerts';
  static const _channelName = 'TVE Task Alerts';
  static const _channelDesc = 'Alerts when tasks are assigned, updated, or completed.';

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final NotificationAlertCallback? testCallback;
  bool _initialized = false;
  void Function(int? taskId)? onNotificationTapped;

  NotificationAlertService({this.testCallback});

  Future<void> init() async {
    if (_initialized || testCallback != null) return;
    _initialized = true;

    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      final linuxInit = LinuxInitializationSettings(
        defaultActionName: 'Open task',
        defaultIcon: AssetsLinuxIcon('assets/images/tve_logo.png'),
      );
      final settings = InitializationSettings(
        android: androidInit,
        linux: linuxInit,
      );

      await _plugin.initialize(
        settings,
        onDidReceiveNotificationResponse: (response) {
          final taskId = int.tryParse(response.payload ?? '');
          onNotificationTapped?.call(taskId);
        },
      );

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.createNotificationChannel(
          const AndroidNotificationChannel(
            _channelId,
            _channelName,
            description: _channelDesc,
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
          ),
        );
        await androidPlugin?.requestNotificationsPermission();
      }
    } catch (_) {
      // Ignore in headless tests or unsupported runtimes.
    }
  }

  Future<void> show({
    required int id,
    required String title,
    required String body,
    int? taskId,
  }) async {
    if (testCallback != null) {
      await testCallback!(id, title, body, taskId);
      return;
    }

    await init();

    try {
      const androidDetails = AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDesc,
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
      );
      const linuxDetails = LinuxNotificationDetails(
        urgency: LinuxNotificationUrgency.critical,
      );
      const details = NotificationDetails(
        android: androidDetails,
        linux: linuxDetails,
      );

      await _plugin.show(
        id,
        title,
        body,
        details,
        payload: taskId?.toString(),
      );
      if (defaultTargetPlatform == TargetPlatform.linux) {
        await SystemSound.play(SystemSoundType.alert);
      }
    } catch (_) {
      // Fallback chime if platform notification service is unavailable.
      try {
        await SystemSound.play(SystemSoundType.alert);
      } catch (_) {}
    }
  }
}
