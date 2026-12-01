import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'package:endurain/core/di/service_locator.dart';
import 'package:endurain/core/services/api_client.dart';
import 'package:endurain/core/services/local_notification_service.dart';
import 'package:endurain/core/services/secure_storage_service.dart';

/// Firebase Cloud Messaging приём push-уведомлений сервера.
class PushNotificationService {
  PushNotificationService._();

  static final PushNotificationService instance = PushNotificationService._();

  ApiClient get _apiClient => serviceLocator<ApiClient>();
  final SecureStorageService _storage = SecureStorageService();

  void Function(Map<String, dynamic> data)? onNotificationTap;
  Map<String, dynamic>? _pendingOpenData;
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      await Firebase.initializeApp();

      final permission = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      final granted = permission.authorizationStatus == AuthorizationStatus.authorized ||
          permission.authorizationStatus == AuthorizationStatus.provisional;

      if (granted) {
        final token = await FirebaseMessaging.instance.getToken();
        if (token != null) await _register(token);
        FirebaseMessaging.instance.onTokenRefresh.listen(_register);
      }

      FirebaseMessaging.onMessage.listen(_onForegroundMessage);
      FirebaseMessaging.onMessageOpenedApp.listen(_onOpened);
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) {
        _pendingOpenData = initial.data;
      }
    } catch (e) {
      debugPrint('Push init failed: $e');
    }
  }

  /// Вызывается после того, как навигатор приложения готов.
  void consumePendingOpen() {
    final data = _pendingOpenData;
    if (data == null) return;
    _pendingOpenData = null;
    onNotificationTap?.call(data);
  }

  Future<void> _register(String token) async {
    try {
      if (!await _storage.isAuthenticated()) return;
      final response = await _apiClient.post(
        '/api/v1/profile/push/token',
        body: <String, dynamic>{'token': token, 'platform': 'android'},
      );
      debugPrint('Push token registered: ${response.statusCode}');
    } catch (e) {
      debugPrint('Push token register failed: $e');
    }
  }

  void _onForegroundMessage(RemoteMessage message) {
    final data = message.data;
    final title = message.notification?.title ?? 'ZAPFIT';
    final body = message.notification?.body ?? 'Новое уведомление';
    final id = int.tryParse(data['notificationId']?.toString() ?? '') ??
        DateTime.now().millisecondsSinceEpoch;
    unawaited(
      LocalNotificationService.instance.showServerNotification(
        id: id,
        title: title,
        body: body,
      ),
    );
  }

  void _onOpened(RemoteMessage message) {
    onNotificationTap?.call(message.data);
  }
}
