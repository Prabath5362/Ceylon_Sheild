import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:notification_listener_service/notification_event.dart';
import 'package:notification_listener_service/notification_listener_service.dart';

import '../models/scam_alert.dart';
import 'api_service.dart';
import 'privacy_filter.dart';

/// Singleton service responsible for monitoring incoming notifications,
/// filtering/redacting sensitive PII, performing cloud scam analysis,
/// and raising local high-priority alert notifications.
class ScamMonitorService {
  static const String alertChannelId = 'ceylon_shield_alerts';
  static const String alertChannelName = 'Ceylon Shield Alerts';
  static const String alertChannelDescription =
      'High-priority notifications for detected scam messages and threats';

  static ScamMonitorService? _customInstance;
  static final ScamMonitorService _defaultInstance = ScamMonitorService._internal();

  /// Returns the singleton instance of [ScamMonitorService].
  factory ScamMonitorService() => _customInstance ?? _defaultInstance;

  /// Visible for testing to inject mock dependencies.
  @visibleForTesting
  static void setInstanceForTesting(ScamMonitorService? instance) {
    _customInstance = instance;
  }

  ApiService apiService;
  final FlutterLocalNotificationsPlugin localNotifications;

  /// Package name of the Ceylon Shield application to ignore self-notifications.
  String selfPackageName = 'com.example.client';

  /// Reactive list of detected scam alerts.
  final ValueNotifier<List<ScamAlert>> alertsNotifier = ValueNotifier<List<ScamAlert>>([]);

  final Map<String, DateTime> _recentDeduplicationMap = {};
  StreamSubscription<ServiceNotificationEvent>? _subscription;
  bool _isInitialized = false;
  bool _isListening = false;

  ScamMonitorService._internal({
    ApiService? apiService,
    FlutterLocalNotificationsPlugin? localNotifications,
  })  : apiService = apiService ?? ApiService(),
        localNotifications = localNotifications ?? FlutterLocalNotificationsPlugin();

  /// Factory constructor for unit tests.
  @visibleForTesting
  factory ScamMonitorService.testable({
    ApiService? apiService,
    FlutterLocalNotificationsPlugin? localNotifications,
  }) {
    return ScamMonitorService._internal(
      apiService: apiService,
      localNotifications: localNotifications,
    );
  }

  /// Convenience getter for current scam alerts.
  List<ScamAlert> get alerts => alertsNotifier.value;

  /// Whether the notification listener stream is currently active.
  bool get isListening => _isListening;

  /// Initializes the local notifications plugin and the high-priority Android channel.
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidSettings);

      await localNotifications.initialize(settings: initSettings);

      const channel = AndroidNotificationChannel(
        alertChannelId,
        alertChannelName,
        description: alertChannelDescription,
        importance: Importance.high,
      );

      await localNotifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(channel);
    } catch (e) {
      debugPrint('ScamMonitorService initialize error: $e');
    }

    _isInitialized = true;
  }

  /// Checks whether notification listener permission is granted.
  Future<bool> isPermissionGranted() async {
    try {
      return await NotificationListenerService.isPermissionGranted();
    } catch (_) {
      return false;
    }
  }

  /// Requests Android POST_NOTIFICATIONS and Notification Listener permissions.
  Future<bool> requestNotificationPermission() async {
    try {
      await localNotifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      return await NotificationListenerService.requestPermission();
    } catch (_) {
      return false;
    }
  }

  /// Starts listening for incoming Android system notifications.
  Future<void> startListening() async {
    if (_isListening) return;
    await initialize();

    _subscription = NotificationListenerService.notificationsStream.listen(
      (event) async {
        await processNotificationEvent(event);
      },
      onError: (error) {
        debugPrint('NotificationListenerService error: $error');
      },
    );

    _isListening = true;
  }

  /// Stops listening to incoming notification events.
  void stopListening() {
    _subscription?.cancel();
    _subscription = null;
    _isListening = false;
  }

  /// Processes an incoming [ServiceNotificationEvent] with filtering and deduplication.
  Future<ScamAlert?> processNotificationEvent(ServiceNotificationEvent event) async {
    // 1. Ignore removed notifications
    if (event.hasRemoved) {
      return null;
    }

    // 2. Ignore self-app notifications
    if (event.packageName == selfPackageName) {
      return null;
    }

    // 3. Extract text and ignore empty content
    final text = event.content.trim();
    if (text.isEmpty) {
      return null;
    }

    // Determine sender
    final sender = event.title.trim().isNotEmpty
        ? event.title.trim()
        : (event.packageName.isNotEmpty ? event.packageName : 'Unknown');

    // 4. Ignore duplicate sender + text within 15 seconds
    final now = DateTime.now();
    _recentDeduplicationMap.removeWhere(
      (_, time) => now.difference(time).inSeconds > 30,
    );

    final cacheKey = '$sender::$text';
    final lastSeen = _recentDeduplicationMap[cacheKey];
    if (lastSeen != null && now.difference(lastSeen).inSeconds < 15) {
      return null;
    }
    _recentDeduplicationMap[cacheKey] = now;

    // Process through the cloud analysis pipeline
    return await processIncomingMessage(
      text: text,
      sender: sender,
    );
  }

  /// Full analysis pipeline: checks keywords -> redacts PII -> analyzes text -> updates alerts -> notifies.
  Future<ScamAlert?> processIncomingMessage({
    required String text,
    required String sender,
  }) async {
    // Check if cloud analysis is necessary based on scam indicators/URLs
    if (!PrivacyFilter.needsCloudAnalysis(text)) {
      return null;
    }

    // Redact sensitive PII before sending outside the device
    final redactedText = PrivacyFilter.redactPII(text);

    // Call backend API for analysis
    final alert = await apiService.analyzeText(redactedText, sender);

    // Update alerts list notifier
    final updatedList = List<ScamAlert>.from(alertsNotifier.value);
    updatedList.insert(0, alert);
    alertsNotifier.value = updatedList;

    // Fire high-priority notification if risk_score >= 60
    if (alert.riskScore >= 60) {
      await showScamAlertNotification(alert);
    }

    return alert;
  }

  /// Fires a high-priority local notification on the `ceylon_shield_alerts` channel.
  Future<void> showScamAlertNotification(ScamAlert alert) async {
    try {
      const androidDetails = AndroidNotificationDetails(
        alertChannelId,
        alertChannelName,
        channelDescription: alertChannelDescription,
        importance: Importance.max,
        priority: Priority.high,
        ticker: 'Scam Detected',
      );

      const notificationDetails = NotificationDetails(android: androidDetails);

      final title = '🚨 SCAM ALERT: ${alert.scamType}';
      final body = alert.reasonsEn.isNotEmpty
          ? alert.reasonsEn.first
          : 'High-risk message detected from ${alert.sender} (Risk Score: ${alert.riskScore})';

      await localNotifications.show(
        id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
        title: title,
        body: body,
        notificationDetails: notificationDetails,
      );
    } catch (e) {
      debugPrint('Could not display local notification: $e');
    }
  }

  /// Feeds a simulated scam SMS through the complete analysis pipeline.
  Future<ScamAlert?> simulateScamSms({
    String text =
        'SL Post: Your parcel is held at customs. Pay Rs.250 with OTP 482910 at http://slpost-track.xyz',
    String sender = 'SL-POST',
  }) async {
    return await processIncomingMessage(
      text: text,
      sender: sender,
    );
  }

  /// Clears stored alerts from memory.
  void clearAlerts() {
    alertsNotifier.value = [];
  }
}
