// getToken/onTokenRefresh are marked deprecated, but the server (functions/push) sends to these tokens.
// ignore_for_file: deprecated_member_use
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'api.dart';

/// False until google-services.json is added; the app then simply works without notifications.
bool _ready = false;

final _local = FlutterLocalNotificationsPlugin();

// The same channel is named in AndroidManifest.xml, so alerts look the same whether TeamUp is open or closed.
const _channel = AndroidNotificationChannel(
  'alerts',
  'Alerts',
  description: 'Requests, replies, messages and new people',
  importance: Importance.high,
);

/// Call once when the app starts.
Future<void> initPush() async {
  try {
    await Firebase.initializeApp();
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        // Permission is asked for in enablePush.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    await _local
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);
    // iPhone shows alerts itself while the app is open.
    await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(alert: true, sound: true);
    _ready = true;
  } catch (error) {
    debugPrint('Push notifications are off: $error');
    return;
  }
  FirebaseMessaging.onMessage.listen(_showWhileOpen);
  FirebaseMessaging.instance.onTokenRefresh.listen(_save);
}

/// Android does not show a push while the app is open, so TeamUp shows it itself.
Future<void> _showWhileOpen(RemoteMessage message) async {
  loadUnreadNotices();
  final notification = message.notification;
  if (notification == null || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await _local.show(
      id: DateTime.now().millisecondsSinceEpoch.remainder(1 << 31),
      title: notification.title,
      body: notification.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  } catch (error) {
    debugPrint('Could not show notification: $error');
  }
}

/// True when the phone lets TeamUp show notifications (or push is not set up at all).
Future<bool> pushAllowed() async {
  if (!_ready) return true;
  try {
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    return settings.authorizationStatus == AuthorizationStatus.authorized;
  } catch (_) {
    return true;
  }
}

/// Call when a logged-in user has a profile.
Future<void> enablePush() async {
  if (!_ready) return;
  try {
    await FirebaseMessaging.instance.requestPermission();
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null) await _save(token);
  } catch (error) {
    debugPrint('Could not enable push: $error');
  }
}

/// Call before logging out, so this phone stops getting that person's notifications.
Future<void> disablePush() async {
  if (!_ready) return;
  try {
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null) await supabase.from('push_tokens').delete().eq('token', token);
  } catch (error) {
    debugPrint('Could not disable push: $error');
  }
}

Future<void> _save(String token) async {
  if (myProfile.value == null) return;
  try {
    await supabase.rpc('register_push_token', params: {'new_token': token});
  } catch (error) {
    debugPrint('Could not save push token: $error');
  }
}
