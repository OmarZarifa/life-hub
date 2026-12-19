import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'entry.dart';

class Reminders {
  final plugin = FlutterLocalNotificationsPlugin();
  bool ready = false;
  Future<bool> sync(Entry item, {bool deleted = false}) async {
    if (!ready) {
      await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      ready = true;
    }
    await plugin.cancel(id: item.id);
    final due = item.reminderAt;
    if (deleted || item.done || due == null || !due.isAfter(DateTime.now())) {
      return true;
    }
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final ios = plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (android != null &&
        await android.requestNotificationsPermission() != true) {
      return false;
    }
    if (ios != null &&
        await ios.requestPermissions(alert: true, sound: true) != true) {
      return false;
    }
    await plugin.zonedSchedule(
      id: item.id,
      scheduledDate: tz.TZDateTime.from(due, tz.UTC),
      title: 'LifeHub',
      body: item.title,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'lifehub_reminders',
          'LifeHub',
          importance: Importance.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
    return true;
  }
}
