import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/scam_alert.dart';

/// Service for communicating with the Ceylon Shield API backend.
///
/// Default [baseUrl] is `'http://localhost:3000'` which works with
/// `adb reverse tcp:3000 tcp:3000` during development.
/// Change it to a LAN IP (e.g. `'http://192.168.1.42:3000'`) for real-device testing.
class ApiService {
  String baseUrl;
  final http.Client _client;

  ApiService({
    this.baseUrl = 'http://localhost:3000',
    http.Client? client,
  }) : _client = client ?? http.Client();

  // ── POST /api/analyze-text ─────────────────────────────────────────────────
  /// Sends `{ "text": redactedText, "sender": sender }` and returns a [ScamAlert].
  ///
  /// Backend response shape:
  /// ```json
  /// {
  ///   "url_forensics": { "found_urls": [], "resolved_urls": [], "flags": [] },
  ///   "gemini_analysis": { ... } | null,
  ///   "gemini_error": "..." | undefined
  /// }
  /// ```
  Future<ScamAlert> analyzeText(String text, String sender) async {
    final uri = Uri.parse('$baseUrl/api/analyze-text');
    final response = await _client.post(
      uri,
      headers: {'Content-Type': 'application/json; charset=utf-8'},
      body: jsonEncode({'text': text, 'sender': sender}),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final data = _decodeBody(response);
      if (data is Map<String, dynamic>) {
        return ScamAlert.fromJson(data, sender: sender, originalText: text);
      }
      throw Exception('Unexpected response from analyzeText: ${response.body}');
    }
    throw Exception(
        'analyzeText failed (${response.statusCode}): ${response.body}');
  }

  // ── POST /api/analyze-image ────────────────────────────────────────────────
  /// Sends a multipart POST with field `'image'` and returns a [ScamAlert].
  ///
  /// Backend response shape (image has no url_forensics):
  /// ```json
  /// { "gemini_analysis": { ... } | null, "gemini_error"?: "..." }
  /// ```
  Future<ScamAlert> analyzeImage(File imageFile) async {
    final uri = Uri.parse('$baseUrl/api/analyze-image');
    final request = http.MultipartRequest('POST', uri)
      ..files.add(await http.MultipartFile.fromPath('image', imageFile.path));

    final streamed = await _client.send(request);
    final response = await http.Response.fromStream(streamed);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final data = _decodeBody(response);
      if (data is Map<String, dynamic>) {
        return ScamAlert.fromJson(
          data,
          sender: 'Screenshot Analysis',
          originalText: imageFile.path,
        );
      }
      throw Exception('Unexpected response from analyzeImage: ${response.body}');
    }
    throw Exception(
        'analyzeImage failed (${response.statusCode}): ${response.body}');
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  dynamic _decodeBody(http.Response response) =>
      jsonDecode(utf8.decode(response.bodyBytes));

  void dispose() => _client.close();
}
