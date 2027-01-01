import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/services/notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('startup continues without reminders when notification setup fails', () async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('flutter_timezone'), (_) async => 'Etc/UTC');
    String? icon;
    messenger.setMockMethodCallHandler(const MethodChannel('dexterous.com/flutter/local_notifications'), (call) async {
      if (call.method == 'initialize') icon = (call.arguments as Map)['defaultIcon'] as String?;
      throw PlatformException(code: 'invalid_icon');
    });

    final n = NotificationService.instance;
    await n.init();
    expect(await n.launchResponse(), isNull);
    expect(await n.enabled(), isFalse);

    // Only Dart names this icon, so the release resource shrinker removes it
    // unless keep.xml lists it. Android then rejects it at startup.
    const res = 'android/app/src/main/res';
    expect(icon, isNotNull);
    expect(File('$res/drawable/$icon.xml').existsSync(), isTrue, reason: 'missing drawable $icon');
    expect(File('$res/raw/keep.xml').readAsStringSync(), contains('@drawable/$icon'));
  });
}
