import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'entry.dart';
import 'schedule.dart';

class Reminders {
  final plugin = FlutterLocalNotificationsPlugin();
  bool ready = false;
  Future<void> _initialize() async {
    if (!ready) {
      tzdata.initializeTimeZones();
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

  bool denied = false;
  Future<bool> preview(String label) async {
    await _initialize();
    if (!await _allowed(true)) return false;
    await plugin.show(
      id: 2147483646,
      title: 'LifeHub',
      body: label,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'lifehub_reminders',
          'LifeHub',
          channelDescription: 'LifeHub reminders',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
    return true;
  }

  Future<bool> restore(List<Entry> entries, {bool request = false}) async {
    denied = false;
    final now = DateTime.now();
    final plan = planAlerts(entries, now);
    await _initialize();
    final pending = await plugin.pendingNotificationRequests();
    final wanted = {for (final alert in plan.take(240)) alertKey(alert): alert};
    final used = <int>{};
    for (final old in pending) {
      final match = wanted[old.payload];
      if (match != null && old.body == body(match)) {
        used.add(old.id);
        wanted.remove(old.payload);
      } else {
        await plugin.cancel(id: old.id);
      }
    }
    if (plan.isEmpty) return true;
    if (!await _allowed(request)) {
      denied = true;
      return false;
    }
    final exact = await _exact();
    var id = 1;
    for (final alert in wanted.values) {
      while (used.contains(id)) {
        id++;
      }
      if (alert.at.isAfter(DateTime.now())) {
        await _schedule(id++, alert, exact: exact);
      }
    }
    return plan.length <= 240;
  }

  String body(Alert alert) {
    final d = alert.due;
    String two(int value) => value.toString().padLeft(2, '0');
    return alert.at.isBefore(d)
        ? '${alert.entry.title} · ${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}'
        : alert.entry.title;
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

  /// True when Android lets the app fire alarms at the exact minute.
  Future<bool> _exact() async {
    try {
      final android = plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _schedule(int id, Alert alert, {bool exact = false}) async {
    await plugin.zonedSchedule(
      id: id,
      payload: alertKey(alert),
      scheduledDate: tz.TZDateTime.from(alert.at, tz.UTC),
      title: 'LifeHub',
      body: body(alert),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'lifehub_reminders',
          'LifeHub',
          channelDescription: 'LifeHub reminders',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }
}
