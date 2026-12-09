import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'theme.dart';

/// A napi leolvasási emlékeztető (helyi értesítés, csak Androidon).
///
/// A következő napokra egy-egy értesítést tart ütemezve a beállított
/// időpontra. Ha aznap már van leolvasás, az első értesítés holnap jön:
/// ezért minden leolvasás-mentés és beállítás-változás után újra kell
/// ütemezni ([sync]).
class ReminderService {
  ReminderService._();

  static final instance = ReminderService._();

  static const _id = 1;

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// Az értesítésre koppintáskor hívódik (amikor az app már fut).
  VoidCallback? onOpen;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  Future<void> init() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Europe/Budapest'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_flame')),
      onDidReceiveNotificationResponse: (_) => onOpen?.call(),
    );
    _ready = true;
  }

  /// Igaz, ha az appot az emlékeztetőre koppintva indították el.
  Future<bool> launchedFromNotification() async {
    if (!_ready) return false;
    final details = await _plugin.getNotificationAppLaunchDetails();
    return details?.didNotificationLaunchApp ?? false;
  }

  /// Engedélyt kér az értesítésekhez (Android 13-tól); igaz, ha megkaptuk.
  Future<bool> requestPermission() async {
    if (!_ready) return false;
    return await _android?.requestNotificationsPermission() ?? false;
  }

  Future<void> _pending = Future.value();

  /// Újraütemezi az emlékeztetőt. `lastReading`: a legutóbbi leolvasás napja;
  /// ha ez a mai nap (vagy a mai időpont már elmúlt), holnap kezdődik.
  ///
  /// Nem ismétlődő (`matchDateTimeComponents`) értesítést használunk, mert a
  /// plugin azt mindig a legközelebbi ilyen időpontra teszi, a megadott dátumtól
  /// függetlenül (így aznap is jött, ha már volt leolvasás). Helyette a
  /// következő [_days] napra egyenként ütemezünk; minden app-megnyitáskor és
  /// mentéskor újraszámoljuk.
  Future<void> sync({required bool enabled, required int minutes, DateTime? lastReading}) {
    // Egymás után fussanak, hogy két párhuzamos hívás ne keveredjen össze.
    return _pending = _pending.then((_) => _sync(enabled: enabled, minutes: minutes, lastReading: lastReading)).catchError((Object e) {
      debugPrint('Emlékeztető ütemezése sikertelen: $e');
    });
  }

  static const _days = 30;

  Future<void> _sync({required bool enabled, required int minutes, DateTime? lastReading}) async {
    if (!_ready) return;
    await _plugin.cancelAll();
    if (!enabled) return;
    final now = tz.TZDateTime.now(tz.local);
    final doneToday = lastReading != null &&
        lastReading.year == now.year &&
        lastReading.month == now.month &&
        lastReading.day == now.day;
    final exact = await _android?.canScheduleExactNotifications() ?? false;
    for (var d = doneToday ? 1 : 0; d < _days; d++) {
      final at = tz.TZDateTime(tz.local, now.year, now.month, now.day + d, minutes ~/ 60, minutes % 60);
      if (!at.isAfter(now)) continue;
      await _schedule(_id + d, at, exact);
    }
  }

  Future<void> _schedule(int id, tz.TZDateTime at, bool exact) {
    return _plugin.zonedSchedule(
      id: id,
      scheduledDate: at,
      title: 'Olvasd le a gázórát',
      body: 'Rögzítsd a mai nap végi óraállást.',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'daily_reading',
          'Napi leolvasás',
          channelDescription: 'Esti emlékeztető a gázóra leolvasására',
          importance: Importance.high,
          priority: Priority.high,
          color: AppColors.accent,
        ),
      ),
      androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }
}
