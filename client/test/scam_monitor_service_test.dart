import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notification_listener_service/notification_event.dart';

import 'package:client/models/scam_alert.dart';
import 'package:client/services/api_service.dart';
import 'package:client/services/scam_monitor_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ScamMonitorService Tests', () {
    test('singleton instance exists and alertsNotifier initializes empty', () {
      final service1 = ScamMonitorService();
      final service2 = ScamMonitorService();
      expect(identical(service1, service2), isTrue);
      expect(service1.alertsNotifier.value, isEmpty);
    });

    test('simulateScamSms feeds default scam SMS through the full pipeline', () async {
      String? sentText;
      String? sentSender;

      final mockClient = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        sentText = body['text'] as String?;
        sentSender = body['sender'] as String?;

        final payload = jsonEncode({
          'gemini_analysis': {
            'is_scam': true,
            'risk_score': 95,
            'scam_type': 'Customs Phishing',
            'reasons_en': ['Fake parcel notification', 'Demands OTP'],
            'reasons_si': ['ව්‍යාජ පාර්සල් දැනුම්දීමක්'],
            'suggested_action_en': 'Do not pay',
            'suggested_action_si': 'ගෙවීම් නොකරන්න',
          },
          'url_forensics': {
            'found_urls': ['http://slpost-track.xyz'],
            'resolved_urls': [],
            'flags': [
              {'url': 'http://slpost-track.xyz', 'reasons': ['suspicious_domain']},
            ],
          },
        });

        return http.Response.bytes(
          utf8.encode(payload),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final testService = ScamMonitorService.testable(
        apiService: ApiService(client: mockClient),
      );

      final alert = await testService.simulateScamSms();

      expect(alert, isNotNull);
      expect(alert!.isScam, isTrue);
      expect(alert.riskScore, 95);
      expect(alert.scamType, 'Customs Phishing');
      expect(testService.alertsNotifier.value.length, 1);
      expect(testService.alertsNotifier.value.first.scamType, 'Customs Phishing');

      // Verify that PII in the text was redacted before reaching ApiService
      // Original OTP "482910" must be "[OTP_REDACTED]"
      expect(sentText, contains('[OTP_REDACTED]'));
      expect(sentText, isNot(contains('482910')));
      expect(sentSender, 'SL-POST');
    });

    test('processNotificationEvent ignores removed notifications', () async {
      int apiCallCount = 0;
      final mockClient = MockClient((request) async {
        apiCallCount++;
        return http.Response('{}', 200);
      });

      final testService = ScamMonitorService.testable(
        apiService: ApiService(client: mockClient),
      );

      final removedEvent = ServiceNotificationEvent.fromMap({
        'id': 1,
        'title': 'SL Post',
        'content': 'Your parcel customs OTP 123456 http://track.xyz',
        'packageName': 'com.android.mms',
        'hasRemoved': true,
        'haveExtraPicture': false,
      });

      final result = await testService.processNotificationEvent(removedEvent);
      expect(result, isNull);
      expect(apiCallCount, 0);
    });

    test('processNotificationEvent ignores empty content', () async {
      int apiCallCount = 0;
      final mockClient = MockClient((request) async {
        apiCallCount++;
        return http.Response('{}', 200);
      });

      final testService = ScamMonitorService.testable(
        apiService: ApiService(client: mockClient),
      );

      final emptyEvent = ServiceNotificationEvent.fromMap({
        'id': 2,
        'title': 'SL Post',
        'content': '   ',
        'packageName': 'com.android.mms',
        'hasRemoved': false,
        'haveExtraPicture': false,
      });

      final result = await testService.processNotificationEvent(emptyEvent);
      expect(result, isNull);
      expect(apiCallCount, 0);
    });

    test('processNotificationEvent ignores self-app notifications', () async {
      int apiCallCount = 0;
      final mockClient = MockClient((request) async {
        apiCallCount++;
        return http.Response('{}', 200);
      });

      final testService = ScamMonitorService.testable(
        apiService: ApiService(client: mockClient),
      );

      final selfEvent = ServiceNotificationEvent.fromMap({
        'id': 3,
        'title': 'Ceylon Shield Alert',
        'content': 'Scam detected with OTP 123456 http://scam.lk',
        'packageName': 'com.example.client',
        'hasRemoved': false,
        'haveExtraPicture': false,
      });

      final result = await testService.processNotificationEvent(selfEvent);
      expect(result, isNull);
      expect(apiCallCount, 0);
    });

    test('processNotificationEvent ignores duplicate sender + text within 15 seconds', () async {
      int apiCallCount = 0;
      final mockClient = MockClient((request) async {
        apiCallCount++;
        final payload = jsonEncode({
          'gemini_analysis': {
            'is_scam': true,
            'risk_score': 75,
            'scam_type': 'Urgent Alert',
            'reasons_en': ['Test'],
            'reasons_si': ['පරීක්ෂණ'],
            'suggested_action_en': 'Ignore',
            'suggested_action_si': 'නොසලකා හරින්න',
          },
          'url_forensics': {
            'found_urls': [],
            'resolved_urls': [],
            'flags': [],
          },
        });
        return http.Response.bytes(
          utf8.encode(payload),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final testService = ScamMonitorService.testable(
        apiService: ApiService(client: mockClient),
      );

      final event = ServiceNotificationEvent.fromMap({
        'id': 4,
        'title': 'Bank Alert',
        'content': 'Your account is blocked. Verify at http://bank.lk',
        'packageName': 'com.android.mms',
        'hasRemoved': false,
        'haveExtraPicture': false,
      });

      // First call processes
      final result1 = await testService.processNotificationEvent(event);
      expect(result1, isNotNull);
      expect(apiCallCount, 1);

      // Immediate duplicate within 15 seconds is ignored
      final result2 = await testService.processNotificationEvent(event);
      expect(result2, isNull);
      expect(apiCallCount, 1);
    });

    test('processNotificationEvent skips non-scam benign messages without calling cloud API', () async {
      int apiCallCount = 0;
      final mockClient = MockClient((request) async {
        apiCallCount++;
        return http.Response('{}', 200);
      });

      final testService = ScamMonitorService.testable(
        apiService: ApiService(client: mockClient),
      );

      final benignEvent = ServiceNotificationEvent.fromMap({
        'id': 5,
        'title': 'Amila',
        'content': 'Are we meeting at the cafeteria for lunch today?',
        'packageName': 'com.whatsapp',
        'hasRemoved': false,
        'haveExtraPicture': false,
      });

      final result = await testService.processNotificationEvent(benignEvent);
      expect(result, isNull);
      expect(apiCallCount, 0);
    });
  });
}
