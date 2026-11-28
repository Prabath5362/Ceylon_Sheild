import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/scam_alert.dart';

/// Service for communicating with the Ceylon Shield API backend.
class ApiService {
  /// Configurable base URL of the API server. Defaults to 'http://localhost:3000'.
  String baseUrl;
  final http.Client _client;

  ApiService({
    this.baseUrl = 'http://localhost:3000',
    http.Client? client,
  }) : _client = client ?? http.Client();

  /// Analyzes raw/redacted text and sender for scam indicators.
  Future<ScamAlert> analyzeText(String text, String sender) async {
    final uri = Uri.parse('$baseUrl/api/analyze-text');
    final response = await _client.post(
      uri,
      headers: {'Content-Type': 'application/json; charset=utf-8'},
      body: jsonEncode({
        'text': text,
        'sender': sender,
      }),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final responseBody = utf8.decode(response.bodyBytes);
      final data = jsonDecode(responseBody);
      if (data is Map<String, dynamic>) {
        // Handle full ScamAlert JSON response
        if (data.containsKey('is_scam') || data.containsKey('risk_score')) {
          final alertMap = Map<String, dynamic>.from(data);
          alertMap['originalText'] ??= text;
          alertMap['sender'] ??= sender;
          return ScamAlert.fromJson(alertMap);
        }

        // Handle response with url_forensics
        List<dynamic> forensicsList;
        if (data['url_forensics'] is List) {
          forensicsList = data['url_forensics'] as List<dynamic>;
        } else if (data['url_forensics'] is Map) {
          forensicsList = [data['url_forensics']];
        } else {
          forensicsList = [];
        }

        final hasFlags = forensicsList.any((f) {
          if (f is Map && f['flags'] != null && f['flags'] is List) {
            return (f['flags'] as List).isNotEmpty;
          }
          return false;
        });

        return ScamAlert(
          isScam: (data['is_scam'] as bool?) ?? hasFlags,
          riskScore: (data['risk_score'] as num?)?.toInt() ?? (hasFlags ? 80 : 0),
          scamType: (data['scam_type'] as String?) ?? (hasFlags ? 'Phishing URL' : 'Safe'),
          reasonsEn: (data['reasons_en'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
              (hasFlags ? ['Suspicious link detected in message'] : []),
          reasonsSi: (data['reasons_si'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
              (hasFlags ? ['සැක සහිත සබැඳියක් හඳුනාගෙන ඇත'] : []),
          suggestedActionEn: (data['suggested_action_en'] as String?) ??
              (hasFlags ? 'Do not click on any links in this message.' : 'No action needed.'),
          suggestedActionSi: (data['suggested_action_si'] as String?) ??
              (hasFlags ? 'මෙම පණිවිඩයේ ඇති කිසිදු සබැඳියක් මත ක්ලික් නොකරන්න.' : 'කිසිදු ක්‍රියාමාර්ගයක් අවශ්‍ය නොවේ.'),
          urlForensics: forensicsList,
          sender: sender,
          originalText: text,
          timestamp: DateTime.now(),
        );
      }
      throw Exception('Unexpected response payload from analyzeText: ${response.body}');
    } else {
      throw Exception('Failed to analyze text (${response.statusCode}): ${response.body}');
    }
  }

  /// Uploads and analyzes a screenshot image for scam indicators.
  Future<ScamAlert> analyzeImage(File imageFile) async {
    final uri = Uri.parse('$baseUrl/api/analyze-image');
    final request = http.MultipartRequest('POST', uri);

    request.files.add(
      await http.MultipartFile.fromPath(
        'image',
        imageFile.path,
      ),
    );

    final streamedResponse = await _client.send(request);
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final responseBody = utf8.decode(response.bodyBytes);
      final data = jsonDecode(responseBody);
      if (data is Map<String, dynamic>) {
        final alertMap = Map<String, dynamic>.from(data);
        alertMap['originalText'] ??= imageFile.path;
        alertMap['sender'] ??= 'Screenshot Analysis';
        return ScamAlert.fromJson(alertMap);
      }
      throw Exception('Unexpected response payload from analyzeImage: ${response.body}');
    } else {
      throw Exception('Failed to analyze image (${response.statusCode}): ${response.body}');
    }
  }

  /// Sends scam details to generate a formal incident report.
  Future<Map<String, dynamic>> generateReport({
    required String scamType,
    required String sender,
    required String redactedText,
    required List<dynamic> urlForensics,
  }) async {
    final uri = Uri.parse('$baseUrl/api/generate-report');
    final response = await _client.post(
      uri,
      headers: {'Content-Type': 'application/json; charset=utf-8'},
      body: jsonEncode({
        'scamType': scamType,
        'scam_type': scamType,
        'sender': sender,
        'redactedText': redactedText,
        'redacted_text': redactedText,
        'urlForensics': urlForensics,
        'url_forensics': urlForensics,
      }),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final responseBody = utf8.decode(response.bodyBytes);
      final decoded = jsonDecode(responseBody);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return {'status': 'success', 'data': decoded};
    } else {
      throw Exception('Failed to generate report (${response.statusCode}): ${response.body}');
    }
  }

  /// Closes the underlying HTTP client.
  void dispose() {
    _client.close();
  }
}
