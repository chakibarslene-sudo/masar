import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../core/models.dart';

/// Local notifications work without internet and without paid Firebase plans:
/// reminders for confirmed appointments (1 h before) and alerts for the barber.
class Notifs {
  Notifs._();
  static final i = Notifs._();
  final _p = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  static const _d = NotificationDetails(
    android: AndroidNotificationDetails('dourak', 'Dourak', importance: Importance.high, priority: Priority.high),
  );

  Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Africa/Algiers')); // UTC+1, no DST
      await _p.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
      await _p
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (_) {}
  }

  int _id(String s) => s.hashCode & 0x7fffffff;

  Future<void> show(String title, String body) async {
    if (!_ready) return;
    await _p.show(DateTime.now().millisecondsSinceEpoch & 0x7fffffff, title, body, _d);
  }

  /// Idempotent: schedules a reminder for every confirmed future appointment, cancels the rest.
  Future<void> syncReminders(List<Appointment> all, String title, String Function(Appointment) body) async {
    if (!_ready) return;
    for (final a in all) {
      final when = a.startAt.subtract(const Duration(hours: 1));
      if (a.status == 'confirmed' && when.isAfter(DateTime.now())) {
        await _p.zonedSchedule(
          _id(a.id),
          title,
          body(a),
          tz.TZDateTime.from(when, tz.local),
          _d,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        );
      } else {
        await _p.cancel(_id(a.id));
      }
    }
  }
}
