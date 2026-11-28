import 'dart:convert';

/// Dart model representing a scam analysis alert.
class ScamAlert {
  final bool isScam;
  final int riskScore;
  final String scamType;
  final List<String> reasonsEn;
  final List<String> reasonsSi;
  final String suggestedActionEn;
  final String suggestedActionSi;
  final List<dynamic> urlForensics;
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

  // Getter aliases for snake_case JSON field compatibility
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
  List<dynamic> get url_forensics => urlForensics;
  // ignore: non_constant_identifier_names
  String get original_text => originalText;

  /// Creates a [ScamAlert] instance from JSON.
  factory ScamAlert.fromJson(Map<String, dynamic> json) {
    return ScamAlert(
      isScam: (json['is_scam'] ?? json['isScam'] ?? false) as bool,
      riskScore: ((json['risk_score'] ?? json['riskScore'] ?? 0) as num).toInt(),
      scamType: (json['scam_type'] ?? json['scamType'] ?? '') as String,
      reasonsEn: (json['reasons_en'] as List<dynamic>?)?.map((e) => e.toString()).toList()
          ?? (json['reasonsEn'] as List<dynamic>?)?.map((e) => e.toString()).toList()
          ?? <String>[],
      reasonsSi: (json['reasons_si'] as List<dynamic>?)?.map((e) => e.toString()).toList()
          ?? (json['reasonsSi'] as List<dynamic>?)?.map((e) => e.toString()).toList()
          ?? <String>[],
      suggestedActionEn: (json['suggested_action_en'] ?? json['suggestedActionEn'] ?? '') as String,
      suggestedActionSi: (json['suggested_action_si'] ?? json['suggestedActionSi'] ?? '') as String,
      urlForensics: (json['url_forensics'] as List<dynamic>?)
          ?? (json['urlForensics'] as List<dynamic>?)
          ?? <dynamic>[],
      sender: (json['sender'] ?? '') as String,
      originalText: (json['originalText'] ?? json['original_text'] ?? '') as String,
      timestamp: json['timestamp'] != null
          ? (json['timestamp'] is DateTime
              ? json['timestamp'] as DateTime
              : DateTime.tryParse(json['timestamp'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }

  /// Converts this [ScamAlert] into a JSON-compatible map.
  Map<String, dynamic> toJson() {
    return {
      'is_scam': isScam,
      'risk_score': riskScore,
      'scam_type': scamType,
      'reasons_en': reasonsEn,
      'reasons_si': reasonsSi,
      'suggested_action_en': suggestedActionEn,
      'suggested_action_si': suggestedActionSi,
      'url_forensics': urlForensics,
      'sender': sender,
      'originalText': originalText,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  /// Creates a copy of this [ScamAlert] with replaced fields.
  ScamAlert copyWith({
    bool? isScam,
    int? riskScore,
    String? scamType,
    List<String>? reasonsEn,
    List<String>? reasonsSi,
    String? suggestedActionEn,
    String? suggestedActionSi,
    List<dynamic>? urlForensics,
    String? sender,
    String? originalText,
    DateTime? timestamp,
  }) {
    return ScamAlert(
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
  }

  @override
  String toString() => jsonEncode(toJson());
}
