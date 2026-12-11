/// Screen time (Android only): how long apps were open today, read through
/// Android's Usage access permission.
///
/// Limits and bedtime are left to the phone's own Digital Wellbeing (App
/// timers, Bedtime mode). An earlier version paused apps itself through an
/// Accessibility service, but banking apps refuse to run while a sideloaded
/// Accessibility service is switched on.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// One app's time in front and times opened today.
class AppUsage {
  final String package, name;
  final Duration time;
  final int opens;
  final Uint8List? icon;
  const AppUsage(this.package, this.name, this.time, this.opens, [this.icon]);
}

/// What [ScreenTime.openAppTimers] could open.
enum TimersOpened { wellbeing, settings }

/// "25 min", "1 h 5 min".
String fmtUsage(Duration d) {
  final m = d.inMinutes;
  return m < 60 ? '$m min' : '${m ~/ 60} h${m % 60 == 0 ? '' : ' ${m % 60} min'}';
}

abstract class ScreenTime {
  /// Replaced in tests.
  static ScreenTime instance = ChannelScreenTime();

  bool get supported;

  /// Usage access is granted in Android settings.
  Future<bool> hasAccess();
  Future<void> openUsageAccessSettings();

  /// Opens Digital Wellbeing (Google or Samsung), or Settings without it.
  Future<TimersOpened> openAppTimers();

  /// Most used apps today, most first. Empty without Usage access.
  Future<List<AppUsage>> today({int limit = 10});
}

class ChannelScreenTime implements ScreenTime {
  static const _ch = MethodChannel('daily_discipline/screen_time');

  @override
  bool get supported => !kIsWeb && Platform.isAndroid;

  @override
  Future<bool> hasAccess() async => supported && (await _ch.invokeMethod<bool>('hasAccess') ?? false);

  @override
  Future<void> openUsageAccessSettings() => _ch.invokeMethod('openUsageAccess');

  @override
  Future<TimersOpened> openAppTimers() async =>
      await _ch.invokeMethod<String>('openWellbeing') == 'wellbeing' ? TimersOpened.wellbeing : TimersOpened.settings;

  @override
  Future<List<AppUsage>> today({int limit = 10}) async {
    if (!supported) return const [];
    return [
      for (final a in await _ch.invokeListMethod<Map>('today', limit) ?? const <Map>[])
        AppUsage(
          a['package'] as String,
          a['name'] as String,
          Duration(milliseconds: (a['ms'] as num).toInt()),
          (a['opens'] as num?)?.toInt() ?? 0,
          a['icon'] as Uint8List?,
        ),
    ];
  }
}
