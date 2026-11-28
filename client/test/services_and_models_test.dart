import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:client/models/scam_alert.dart';
import 'package:client/services/privacy_filter.dart';
import 'package:client/services/api_service.dart';

void main() {
  group('ScamAlert Model Tests', () {
    test('fromJson parses nested gemini_analysis + url_forensics correctly', () {
      final jsonInput = {
        'gemini_analysis': {
          'is_scam': true,
          'risk_score': 95,
          'scam_type': 'Phishing SMS',
          'reasons_en': ['Fake bank domain', 'Urgent call to action'],
          'reasons_si': ['ව්‍යාජ බැංකු සබැඳියක්', 'හදිසි ක්‍රියාමාර්ගයක් ඉල්ලීම'],
          'suggested_action_en': 'Do not click the link.',
          'suggested_action_si': 'සබැඳිය මත ක්ලික් නොකරන්න.',
        },
        'url_forensics': {
          'found_urls': ['http://scam-bank.lk'],
          'resolved_urls': [
            {'original': 'http://scam-bank.lk', 'final': 'http://phish.lk', 'changed': true},
          ],
          'flags': [
            {'url': 'http://scam-bank.lk', 'reasons': ['suspicious_domain', 'no_ssl']},
          ],
        },
        'sender': 'BOC-ALERT',
        'originalText': 'Your account is blocked. Verify at http://scam-bank.lk',
        'timestamp': '2026-11-28T12:00:00.000Z',
      };

      final alert = ScamAlert.fromJson(jsonInput, sender: 'BOC-ALERT');

      expect(alert.isScam, isTrue);
      expect(alert.is_scam, isTrue);
      expect(alert.riskScore, 95);
      expect(alert.risk_score, 95);
      expect(alert.scamType, 'Phishing SMS');
      expect(alert.scam_type, 'Phishing SMS');
      expect(alert.reasonsEn, ['Fake bank domain', 'Urgent call to action']);
      expect(alert.reasons_en, ['Fake bank domain', 'Urgent call to action']);
      expect(alert.reasonsSi, ['ව්‍යාජ බැංකු සබැඳියක්', 'හදිසි ක්‍රියාමාර්ගයක් ඉල්ලීම']);
      expect(alert.suggestedActionEn, 'Do not click the link.');
      expect(alert.suggestedActionSi, 'සබැඳිය මත ක්ලික් නොකරන්න.');
      expect(alert.urlForensics.foundUrls, ['http://scam-bank.lk']);
      expect(alert.urlForensics.flags.length, 1);
      expect(alert.urlForensics.flags.first.reasons, ['suspicious_domain', 'no_ssl']);
      expect(alert.urlForensics.resolvedUrls.first.changed, isTrue);
      expect(alert.sender, 'BOC-ALERT');
      expect(alert.originalText, 'Your account is blocked. Verify at http://scam-bank.lk');
      expect(alert.timestamp.isUtc, isTrue);
    });

    test('fromJson graceful degradation: null gemini_analysis + flags => suspicious_link', () {
      final jsonInput = {
        'gemini_analysis': null,
        'url_forensics': {
          'found_urls': ['http://evil.lk'],
          'resolved_urls': [],
          'flags': [
            {'url': 'http://evil.lk', 'reasons': ['new_domain']},
          ],
        },
      };

      final alert = ScamAlert.fromJson(jsonInput);

      expect(alert.isScam, isTrue);
      expect(alert.riskScore, 75);
      expect(alert.scamType, 'suspicious_link');
      expect(alert.reasonsEn.isNotEmpty, isTrue);
    });

    test('fromJson graceful degradation: null gemini_analysis + no flags => safe', () {
      final jsonInput = {
        'gemini_analysis': null,
        'url_forensics': {
          'found_urls': [],
          'resolved_urls': [],
          'flags': [],
        },
      };

      final alert = ScamAlert.fromJson(jsonInput);

      expect(alert.isScam, isFalse);
      expect(alert.riskScore, 0);
      expect(alert.scamType, 'safe');
    });

    test('toJson roundtrip preserves all fields', () {
      final jsonInput = {
        'gemini_analysis': {
          'is_scam': true,
          'risk_score': 95,
          'scam_type': 'Phishing SMS',
          'reasons_en': ['Fake bank domain'],
          'reasons_si': ['ව්‍යාජ බැංකු සබැඳියක්'],
          'suggested_action_en': 'Do not click the link.',
          'suggested_action_si': 'සබැඳිය මත ක්ලික් නොකරන්න.',
        },
        'url_forensics': {
          'found_urls': ['http://scam-bank.lk'],
          'resolved_urls': [],
          'flags': [
            {'url': 'http://scam-bank.lk', 'reasons': ['suspicious']},
          ],
        },
        'sender': 'BOC-ALERT',
        'originalText': 'Your account is blocked. Verify at http://scam-bank.lk',
        'timestamp': '2026-11-28T12:00:00.000Z',
      };

      final alert = ScamAlert.fromJson(jsonInput);
      final serialized = alert.toJson();

      expect(serialized['is_scam'], isTrue);
      expect(serialized['risk_score'], 95);
      expect(serialized['scam_type'], 'Phishing SMS');
      expect(serialized['reasons_en'], ['Fake bank domain']);
      expect(serialized['reasons_si'], ['ව්‍යාජ බැංකු සබැඳියක්']);
      expect(serialized['suggested_action_en'], 'Do not click the link.');
      expect(serialized['suggested_action_si'], 'සබැඳිය මත ක්ලික් නොකරන්න.');
      expect((serialized['url_forensics'] as Map)['found_urls'], ['http://scam-bank.lk']);
      expect(serialized['sender'], 'BOC-ALERT');
      expect(serialized['originalText'], 'Your account is blocked. Verify at http://scam-bank.lk');
      expect(serialized['timestamp'], isNotEmpty);
    });
  });

  group('PrivacyFilter Tests', () {
    test('needsCloudAnalysis detects URLs and all specified keywords case-insensitively', () {
      // URL triggers
      expect(PrivacyFilter.needsCloudAnalysis('Visit http://example.com'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('Check HTTPS://secure.com'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('Go to www.google.com'), isTrue);

      // English keywords
      expect(PrivacyFilter.needsCloudAnalysis('Your OTP is ready'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('Please VERIFY now'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('Account is blocked'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('Your parcel arrived'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('Held at customs clearance'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('Claim your prize'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('You have WON money'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('This is urgent'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('From Commercial Bank'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('Check your account balance'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('Never share your PIN'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('Online job offer'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('Deposit Rs. 5000'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('Transfer 2000 lkr'), isTrue);

      // Sinhala keywords
      expect(PrivacyFilter.needsCloudAnalysis('ඔබගේ පාර්සලය ලැබී ඇත'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('ඔබේ ගිණුම අත්හිටුවා ඇත'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('විශේෂ තෑගි දිනුමක්'), isTrue);
      expect(PrivacyFilter.needsCloudAnalysis('මෙම ලින්ක් එක ඔබන්න'), isTrue);

      // Non-matching safe text
      expect(PrivacyFilter.needsCloudAnalysis('Good morning friend, how are you?'), isFalse);
      expect(PrivacyFilter.needsCloudAnalysis('සුබ උදෑසනක් මිත්‍රයා'), isFalse);
      expect(PrivacyFilter.needsCloudAnalysis(''), isFalse);
    });

    test('redactPII redacts sensitive data in the exact specified order', () {
      // 1. Sri Lankan NICs
      expect(
        PrivacyFilter.redactPII('NIC is 987654321v for testing'),
        'NIC is [NIC_REDACTED] for testing',
      );
      expect(
        PrivacyFilter.redactPII('Old NIC 987654321X and new NIC 199912345678'),
        'Old NIC [NIC_REDACTED] and new NIC [NIC_REDACTED]',
      );

      // 2. Mobile numbers
      expect(
        PrivacyFilter.redactPII('Call 0712345678 or +94771234567 today'),
        'Call [PHONE_REDACTED] or [PHONE_REDACTED] today',
      );

      // 3. 8-16 digit account/card numbers
      expect(
        PrivacyFilter.redactPII('Account: 1234567890123456 to transfer'),
        'Account: [ACCOUNT_REDACTED] to transfer',
      );

      // 4. 4-6 digit OTPs
      expect(
        PrivacyFilter.redactPII('Your code is 458921 do not share'),
        'Your code is [OTP_REDACTED] do not share',
      );
      expect(
        PrivacyFilter.redactPII('PIN is 1234'),
        'PIN is [OTP_REDACTED]',
      );

      // Order check: 12-digit NIC must become [NIC_REDACTED], not [ACCOUNT_REDACTED]
      expect(
        PrivacyFilter.redactPII('NIC 200112345678'),
        'NIC [NIC_REDACTED]',
      );

      // Order check: 10-digit mobile 0712345678 must become [PHONE_REDACTED], not [ACCOUNT_REDACTED]
      expect(
        PrivacyFilter.redactPII('Mobile 0771234567'),
        'Mobile [PHONE_REDACTED]',
      );
    });
  });

  group('ApiService Tests', () {
    test('default baseUrl is http://localhost:3000 and configurable', () {
      final defaultService = ApiService();
      expect(defaultService.baseUrl, 'http://localhost:3000');

      final customService = ApiService(baseUrl: 'https://api.ceylonshield.lk');
      expect(customService.baseUrl, 'https://api.ceylonshield.lk');
    });

    test('analyzeText calls /api/analyze-text with text and sender', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.path, '/api/analyze-text');
        expect(request.method, 'POST');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['text'], 'Suspicious text');
        expect(body['sender'], 'ALERT');

        // Backend response uses nested gemini_analysis
        final payload = jsonEncode({
          'gemini_analysis': {
            'is_scam': true,
            'risk_score': 90,
            'scam_type': 'Urgent Banking Scam',
            'reasons_en': ['Fake alert'],
            'reasons_si': ['ව්‍යාජ දැනුම්දීමක්'],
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

      final api = ApiService(client: mockClient);
      final result = await api.analyzeText('Suspicious text', 'ALERT');
      expect(result.isScam, isTrue);
      expect(result.riskScore, 90);
      expect(result.scamType, 'Urgent Banking Scam');
      expect(result.sender, 'ALERT');
      expect(result.originalText, 'Suspicious text');
    });

    test('analyzeImage uploads image file with multipart field "image"', () async {
      // Create a temporary file
      final tempDir = Directory.systemTemp.createTempSync();
      final testFile = File('${tempDir.path}/test_screenshot.png');
      testFile.writeAsStringSync('fake-image-bytes');

      final mockClient = MockClient((request) async {
        expect(request.url.path, '/api/analyze-image');
        expect(request.method, 'POST');
        expect(request.headers['content-type'], contains('multipart/form-data'));

        // Image responses only return gemini_analysis — no url_forensics
        final payload = jsonEncode({
          'gemini_analysis': {
            'is_scam': true,
            'risk_score': 85,
            'scam_type': 'Lottery Scam',
            'reasons_en': ['Fake lottery certificate'],
            'reasons_si': ['ව්‍යාජ ලොතරැයි සහතිකය'],
            'suggested_action_en': 'Do not contact',
            'suggested_action_si': 'සම්බන්ධ නොවන්න',
          },
        });

        return http.Response.bytes(
          utf8.encode(payload),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final api = ApiService(client: mockClient);
      final result = await api.analyzeImage(testFile);
      expect(result.isScam, isTrue);
      expect(result.riskScore, 85);
      expect(result.scamType, 'Lottery Scam');
      // Image responses have no url_forensics — should degrade to empty
      expect(result.urlForensics.foundUrls, isEmpty);

      // Cleanup
      testFile.deleteSync();
      tempDir.deleteSync();
    });
  });
}
