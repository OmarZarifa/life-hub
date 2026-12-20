import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'entry.dart';

class Reminders {
  final plugin = FlutterLocalNotificationsPlugin();
  bool ready = false;
  Future<void> _initialize() async {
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
  }

  static List<Entry> missing(
    Iterable<Entry> entries,
    Set<int> scheduled,
    DateTime now,
  ) {
    return entries
        .where(
          (e) =>
              !scheduled.contains(e.id) &&
              (e.reminderAt?.isAfter(now) ?? false),
        )
        .toList();
  }

  Future<bool> restore(List<Entry> entries, {bool request = false}) async {
    final now = DateTime.now();
    if (missing(entries, {}, now).isEmpty) return true;
    await _initialize();
    if (!await _allowed(request)) return false;
    final scheduled = (await plugin.pendingNotificationRequests())
        .map((n) => n.id)
        .toSet();
    for (final item in missing(entries, scheduled, now)) {
      await _schedule(item, item.reminderAt!);
    }
    return true;
  }

  Future<bool> _allowed(bool request) async {
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final ios = plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return (request
              ? await android.requestNotificationsPermission()
              : await android.areNotificationsEnabled()) ==
          true;
    }
    if (ios != null) {
      return request
          ? await ios.requestPermissions(alert: true, sound: true) == true
          : (await ios.checkPermissions())?.isEnabled == true;
    }
    return false;
  }

  Future<bool> sync(Entry item, {bool deleted = false}) async {
    await _initialize();
    await plugin.cancel(id: item.id);
    final due = item.reminderAt;
    if (deleted || item.done || due == null || !due.isAfter(DateTime.now())) {
      return true;
    }
    if (!await _allowed(true)) return false;
    await _schedule(item, due);
    return true;
  }

  Future<void> _schedule(Entry item, DateTime due) async {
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
  }
}
