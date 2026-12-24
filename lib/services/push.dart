import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../state/app_state.dart';

const _channelId = 'ayoma_alerts';
const _channelName = 'Taarifa za AyomaMax';
const _channelDescription = 'Vifurushi, mechi na taarifa muhimu';
const _accentColor = Color(0xFFA8EF3A);

AndroidNotificationDetails _androidNotificationDetails(String? body) {
  return AndroidNotificationDetails(
    _channelId,
    _channelName,
    channelDescription: _channelDescription,
    importance: Importance.max,
    priority: Priority.max,
    icon: 'ic_stat_ayoma',
    color: _accentColor,
    playSound: true,
    enableVibration: true,
    enableLights: true,
    visibility: NotificationVisibility.public,
    styleInformation: body != null && body.isNotEmpty
        ? BigTextStyleInformation(body)
        : null,
  );
}

int _notificationId(RemoteMessage message) {
  final raw = message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch;
  return raw & 0x7FFFFFFF;
}

/// Top-level background/terminated FCM handler.
///
/// Android automatically displays notification-payload messages when the app is
/// in the background or killed (using `ayoma_alerts`), so this only renders a
/// local alert when a data-only alert arrives with title/body fields.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
    // If Android already has a `notification` block, the OS displays it directly.
    if (message.notification != null) return;
    if (message.data['type'] == 'refresh') return;

    final title = (message.data['title'] ?? '').toString().trim();
    final body = (message.data['body'] ?? '').toString().trim();
    if (title.isEmpty && body.isEmpty) return;

    final local = FlutterLocalNotificationsPlugin();
    await local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_ayoma'),
      ),
    );
    await local
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            _channelId,
            _channelName,
            description: _channelDescription,
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
            enableLights: true,
            showBadge: true,
          ),
        );
    await local.show(
      id: _notificationId(message),
      title: title.isEmpty ? 'AyomaMax' : title,
      body: body,
      notificationDetails: NotificationDetails(
        android: _androidNotificationDetails(body),
      ),
    );
  } catch (e) {
    debugPrint('AyomaMax background push error: $e');
  }
}

/// Firebase Cloud Messaging for admin notifications, renewal reminders and
/// "refresh apps".
///
/// Firebase (project `ayoma-9a5bc`) is configured natively from
/// `android/app/google-services.json`, so Android delivers high-priority pushes
/// immediately even when the app is backgrounded, closed, or in Doze mode.
class PushService {
  PushService._(this._state);

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool _backgroundHandlerRegistered = false;

  /// Must be called early in `main()` before `runApp()` so background/killed
  /// messages always wake a valid Dart handler.
  static void registerBackgroundHandler() {
    if (!supported || _backgroundHandlerRegistered) return;
    _backgroundHandlerRegistered = true;
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }

  final AppState _state;
  final _local = FlutterLocalNotificationsPlugin();
  AppLifecycleListener? _lifecycle;
  Timer? _retryTimer;
  int _retryAttempt = 0;

  bool? _registeredFor;
  String? _savedToken;
  DateTime _savedAt = DateTime.fromMillisecondsSinceEpoch(0);
  Future<void> _queue = Future.value();

  /// Starts push when the app is connected to the server.
  static Future<PushService?> start(AppState state) async {
    if (!supported || state.api == null) return null;
    try {
      registerBackgroundHandler();
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      final service = PushService._(state);
      await service._init();
      return service;
    } catch (e) {
      debugPrint('AyomaMax push disabled: $e');
      return null;
    }
  }

  Future<void> _init() async {
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_ayoma'),
      ),
      onDidReceiveNotificationResponse: (_) => _state.sync(force: true),
    );

    final androidLocal = _local
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidLocal?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDescription,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        enableLights: true,
        showBadge: true,
      ),
    );

    final messaging = FirebaseMessaging.instance;
    await messaging.setAutoInitEnabled(true);
    await messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    FirebaseMessaging.onMessage.listen(_onForeground);
    FirebaseMessaging.onMessageOpenedApp.listen(_onData);
    final initial = await messaging.getInitialMessage();
    if (initial != null) _onData(initial);

    messaging.onTokenRefresh.listen((newToken) {
      if (!_state.notifications) return;
      _saveExplicitToken(newToken);
    });

    _state.addListener(_sync);
    _lifecycle = AppLifecycleListener(onResume: _refreshIfNeeded);
    await _sync();
  }

  /// Re-registers the token if it failed previously or is older than 6 hours,
  /// so the server never keeps a stale token for phones idle in the background.
  void _refreshIfNeeded() {
    final stale = DateTime.now().difference(_savedAt) >= const Duration(hours: 6);
    if (_registeredFor == null || (_state.notifications && (_savedToken == null || _savedToken!.isEmpty)) || stale) {
      _registeredFor = null;
      _sync();
    }
  }

  /// Android only draws notifications automatically while backgrounded/killed,
  /// so display high-priority heads-up notifications here when open.
  void _onForeground(RemoteMessage message) {
    final type = message.data['type'];
    if (_state.notifications && type != 'refresh') {
      final title = message.notification?.title ?? message.data['title']?.toString();
      final body = message.notification?.body ?? message.data['body']?.toString();
      if ((title != null && title.isNotEmpty) || (body != null && body.isNotEmpty)) {
        _local.show(
          id: _notificationId(message),
          title: (title == null || title.isEmpty) ? 'AyomaMax' : title,
          body: body ?? '',
          notificationDetails: NotificationDetails(
            android: _androidNotificationDetails(body),
          ),
        );
      }
    }
    _onData(message);
  }

  void _onData(RemoteMessage message) {
    if (message.data['type'] == 'refresh') {
      _state.sync(force: true).whenComplete(_state.requestRestart);
    } else {
      _state.sync(force: true);
    }
  }

  /// Runs one sync at a time; Android rejects overlapping permission requests.
  Future<void> _sync() => _queue = _queue.then((_) => _syncNow());

  Future<void> _saveExplicitToken(String token) =>
      _queue = _queue.then((_) => _pushTokenToServer(token, wanted: true));

  /// Sends the token while notifications are on, and clears it when off.
  Future<void> _syncNow() async {
    final wanted = _state.notifications;
    if (_registeredFor == wanted && (!wanted || (_savedToken != null && _savedToken!.isNotEmpty))) {
      return;
    }
    _retryTimer?.cancel();
    try {
      String token = '';
      if (wanted) {
        final settings = await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        await _local
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
        if (settings.authorizationStatus != AuthorizationStatus.denied) {
          token = (await FirebaseMessaging.instance.getToken()) ?? '';
          if (token.isEmpty) {
            throw StateError('FCM returned an empty token');
          }
        }
      }
      await _pushTokenToServer(token, wanted: wanted);
    } catch (e) {
      _registeredFor = null;
      debugPrint('AyomaMax push token not saved: $e');
      _scheduleRetry();
    }
  }

  Future<void> _pushTokenToServer(String token, {required bool wanted}) async {
    try {
      await _state.api!.savePushToken(token);
      _registeredFor = wanted;
      _savedToken = token;
      _savedAt = DateTime.now();
      _retryAttempt = 0;
      _retryTimer?.cancel();
    } catch (e) {
      _registeredFor = null;
      debugPrint('AyomaMax push token sync failed: $e');
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    if (_retryAttempt >= 4) return;
    const delays = [5, 15, 45, 120];
    final seconds = delays[_retryAttempt.clamp(0, delays.length - 1)];
    _retryAttempt++;
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(seconds: seconds), () {
      _registeredFor = null;
      _sync();
    });
  }

  void dispose() {
    _retryTimer?.cancel();
    _lifecycle?.dispose();
    _state.removeListener(_sync);
  }
}
