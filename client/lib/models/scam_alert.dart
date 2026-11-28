import 'dart:convert';

// ── URL Forensics typed model ─────────────────────────────────────────────────

/// A single resolved-URL entry from `url_forensics.resolved_urls`.
class ResolvedUrl {
  final String original;
  final String finalUrl;
  final bool changed;

  const ResolvedUrl({
    required this.original,
    required this.finalUrl,
    required this.changed,
  });

  factory ResolvedUrl.fromJson(Map<String, dynamic> j) => ResolvedUrl(
        original: (j['original'] as String?) ?? '',
        finalUrl: (j['final'] as String?) ?? '',
        changed: (j['changed'] as bool?) ?? false,
      );
}

/// A single flag entry from `url_forensics.flags`.
class UrlFlag {
  final String url;
  final List<String> reasons;

  const UrlFlag({required this.url, required this.reasons});

  factory UrlFlag.fromJson(Map<String, dynamic> j) => UrlFlag(
        url: (j['url'] as String?) ?? '',
        reasons: (j['reasons'] as List<dynamic>?)
                ?.map((r) => r.toString())
                .toList() ??
            [],
      );
}

/// Typed wrapper for the backend's `url_forensics` object.
/// Shape: `{ found_urls, resolved_urls, flags }`.
class UrlForensics {
  final List<String> foundUrls;
  final List<ResolvedUrl> resolvedUrls;
  final List<UrlFlag> flags;

  const UrlForensics({
    required this.foundUrls,
    required this.resolvedUrls,
    required this.flags,
  });

  bool get hasFlags => flags.isNotEmpty;

  factory UrlForensics.fromJson(Map<String, dynamic> j) => UrlForensics(
        foundUrls: (j['found_urls'] as List<dynamic>?)
                ?.map((u) => u.toString())
                .toList() ??
            [],
        resolvedUrls: (j['resolved_urls'] as List<dynamic>?)
                ?.whereType<Map<String, dynamic>>()
                .map(ResolvedUrl.fromJson)
                .toList() ??
            [],
        flags: (j['flags'] as List<dynamic>?)
                ?.whereType<Map<String, dynamic>>()
                .map(UrlFlag.fromJson)
                .toList() ??
            [],
      );

  Map<String, dynamic> toJson() => {
        'found_urls': foundUrls,
        'resolved_urls': resolvedUrls
            .map((r) => {
                  'original': r.original,
                  'final': r.finalUrl,
                  'changed': r.changed,
                })
            .toList(),
        'flags': flags
            .map((f) => {'url': f.url, 'reasons': f.reasons})
            .toList(),
      };

  static UrlForensics get empty =>
      const UrlForensics(foundUrls: [], resolvedUrls: [], flags: []);
}

// ── ScamAlert ────────────────────────────────────────────────────────────────

/// Dart model representing a scam analysis alert returned by the backend.
///
/// Backend response shape for `/api/analyze-text`:
/// ```json
/// {
///   "url_forensics": { "found_urls": [], "resolved_urls": [], "flags": [] },
///   "gemini_analysis": {
///     "is_scam": true,
///     "risk_score": 92,
///     "scam_type": "...",
///     "reasons_en": [...],
///     "reasons_si": [...],
///     "suggested_action_en": "...",
///     "suggested_action_si": "..."
///   }
/// }
/// ```
/// `gemini_analysis` may be `null` when Gemini is unavailable; in that case
/// [fromJson] falls back to `url_forensics.flags`.
class ScamAlert {
  final bool isScam;
  final int riskScore;
  final String scamType;
  final List<String> reasonsEn;
  final List<String> reasonsSi;
  final String suggestedActionEn;
  final String suggestedActionSi;

  /// Typed URL forensics object (may be [UrlForensics.empty] for image scans).
  final UrlForensics urlForensics;

  final String sender;
  final String originalText;
  final DateTime timestamp;

  const ScamAlert({
    required this.isScam,
    required this.riskScore,
    required this.scamType,
    required this.reasonsEn,
    required this.reasonsSi,
    required this.suggestedActionEn,
    required this.suggestedActionSi,
    required this.urlForensics,
    required this.sender,
    required this.originalText,
    required this.timestamp,
  });

  // snake_case getter aliases kept for backward-compatible usage in existing code
  // ignore: non_constant_identifier_names
  bool get is_scam => isScam;
  // ignore: non_constant_identifier_names
  int get risk_score => riskScore;
  // ignore: non_constant_identifier_names
  String get scam_type => scamType;
  // ignore: non_constant_identifier_names
  List<String> get reasons_en => reasonsEn;
  // ignore: non_constant_identifier_names
  List<String> get reasons_si => reasonsSi;
  // ignore: non_constant_identifier_names
  String get suggested_action_en => suggestedActionEn;
  // ignore: non_constant_identifier_names
  String get suggested_action_si => suggestedActionSi;
  // ignore: non_constant_identifier_names
  String get original_text => originalText;

  /// Creates a [ScamAlert] from the backend JSON response.
  ///
  /// Handles:
  /// * Full response  `{ url_forensics: {...}, gemini_analysis: {...} }`
  /// * Image response `{ gemini_analysis: {...} }`  (no url_forensics)
  /// * Degraded       `{ url_forensics: {...}, gemini_analysis: null }`
  factory ScamAlert.fromJson(
    Map<String, dynamic> json, {
    String sender = '',
    String originalText = '',
  }) {
    // ── Parse url_forensics ───────────────────────────────────────────────
    final UrlForensics forensics;
    final rawForensics = json['url_forensics'];
    if (rawForensics is Map<String, dynamic>) {
      forensics = UrlForensics.fromJson(rawForensics);
    } else {
      forensics = UrlForensics.empty;
    }

    // ── Parse gemini_analysis ─────────────────────────────────────────────
    final rawGemini = json['gemini_analysis'];
    final Map<String, dynamic>? gemini =
        rawGemini is Map<String, dynamic> ? rawGemini : null;

    if (gemini != null) {
      // Happy path: Gemini returned a full analysis
      return ScamAlert(
        isScam: (gemini['is_scam'] as bool?) ?? false,
        riskScore: ((gemini['risk_score'] as num?) ?? 0).toInt(),
        scamType: (gemini['scam_type'] as String?) ?? '',
        reasonsEn: _toStringList(gemini['reasons_en']),
        reasonsSi: _toStringList(gemini['reasons_si']),
        suggestedActionEn:
            (gemini['suggested_action_en'] as String?) ?? '',
        suggestedActionSi:
            (gemini['suggested_action_si'] as String?) ?? '',
        urlForensics: forensics,
        sender: (json['sender'] as String?) ?? sender,
        originalText: (json['originalText'] as String?) ??
            (json['original_text'] as String?) ??
            originalText,
        timestamp: _parseTimestamp(json['timestamp']),
      );
    }

    // ── Graceful degradation: Gemini unavailable ──────────────────────────
    if (forensics.hasFlags) {
      // Flags found — treat as suspicious
      final flagReasons = forensics.flags
          .expand((f) => f.reasons.map((r) => '${f.url}: $r'))
          .toList();

      return ScamAlert(
        isScam: true,
        riskScore: 75,
        scamType: 'suspicious_link',
        reasonsEn: flagReasons.isNotEmpty
            ? flagReasons
            : ['Suspicious link detected'],
        reasonsSi: ['සැකසහිත සබැඳියක් හඳුනාගෙන ඇත'],
        suggestedActionEn: 'Do not click on any links in this message.',
        suggestedActionSi:
            'මෙම පණිවිඩයේ ඇති කිසිදු සබැඳියක් මත ක්ලික් නොකරන්න.',
        urlForensics: forensics,
        sender: (json['sender'] as String?) ?? sender,
        originalText: (json['originalText'] as String?) ??
            (json['original_text'] as String?) ??
            originalText,
        timestamp: _parseTimestamp(json['timestamp']),
      );
    }

    // No Gemini, no flags — mark as safe
    return ScamAlert(
      isScam: false,
      riskScore: 0,
      scamType: 'safe',
      reasonsEn: [],
      reasonsSi: [],
      suggestedActionEn: 'No threats detected.',
      suggestedActionSi: 'කිසිදු තර්ජනයක් හඳුනාගෙන නැත.',
      urlForensics: forensics,
      sender: (json['sender'] as String?) ?? sender,
      originalText: (json['originalText'] as String?) ??
          (json['original_text'] as String?) ??
          originalText,
      timestamp: _parseTimestamp(json['timestamp']),
    );
  }

  // ── Serialisation ──────────────────────────────────────────────────────────
  Map<String, dynamic> toJson() => {
        'is_scam': isScam,
        'risk_score': riskScore,
        'scam_type': scamType,
        'reasons_en': reasonsEn,
        'reasons_si': reasonsSi,
        'suggested_action_en': suggestedActionEn,
        'suggested_action_si': suggestedActionSi,
        'url_forensics': urlForensics.toJson(),
        'sender': sender,
        'originalText': originalText,
        'timestamp': timestamp.toIso8601String(),
      };

  ScamAlert copyWith({
    bool? isScam,
    int? riskScore,
    String? scamType,
    List<String>? reasonsEn,
    List<String>? reasonsSi,
    String? suggestedActionEn,
    String? suggestedActionSi,
    UrlForensics? urlForensics,
    String? sender,
    String? originalText,
    DateTime? timestamp,
  }) =>
      ScamAlert(
        isScam: isScam ?? this.isScam,
        riskScore: riskScore ?? this.riskScore,
        scamType: scamType ?? this.scamType,
        reasonsEn: reasonsEn ?? this.reasonsEn,
        reasonsSi: reasonsSi ?? this.reasonsSi,
        suggestedActionEn: suggestedActionEn ?? this.suggestedActionEn,
        suggestedActionSi: suggestedActionSi ?? this.suggestedActionSi,
        urlForensics: urlForensics ?? this.urlForensics,
        sender: sender ?? this.sender,
        originalText: originalText ?? this.originalText,
        timestamp: timestamp ?? this.timestamp,
      );

  @override
  String toString() => jsonEncode(toJson());

  // ── Helpers ────────────────────────────────────────────────────────────────
  static List<String> _toStringList(dynamic raw) =>
      (raw as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];

  static DateTime _parseTimestamp(dynamic raw) {
    if (raw == null) return DateTime.now();
    if (raw is DateTime) return raw;
    return DateTime.tryParse(raw.toString()) ?? DateTime.now();
  }
}
