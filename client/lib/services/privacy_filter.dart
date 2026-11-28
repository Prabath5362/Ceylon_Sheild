/// Privacy filtering utility for on-device detection and redaction.
class PrivacyFilter {
  PrivacyFilter._();

  static const List<String> _triggerKeywords = [
    'http://',
    'https://',
    'www.',
    'otp',
    'verify',
    'blocked',
    'parcel',
    'customs',
    'prize',
    'won',
    'urgent',
    'bank',
    'account',
    'pin',
    'job',
    'rs.',
    'lkr',
    'පාර්සලය',
    'ගිණුම',
    'තෑගි',
    'ලින්ක්',
  ];

  /// Returns `true` ONLY if the text contains a URL (`http://`, `https://`, `www.`)
  /// or English/Sinhala scam keywords (`otp`, `verify`, `blocked`, `parcel`, `customs`,
  /// `prize`, `won`, `urgent`, `bank`, `account`, `pin`, `job`, `rs.`, `lkr`,
  /// `පාර්සලය`, `ගිණුම`, `තෑගි`, `ලින්ක්`).
  ///
  /// Uses case-insensitive `.contains()` so Sinhala characters match reliably.
  static bool needsCloudAnalysis(String text) {
    if (text.isEmpty) return false;
    final lower = text.toLowerCase();
    for (final keyword in _triggerKeywords) {
      if (lower.contains(keyword.toLowerCase())) {
        return true;
      }
    }
    return false;
  }

  /// Redacts sensitive PII from incoming message texts.
  ///
  /// Runs regex replacements in this exact order:
  /// 1. Sri Lankan NICs (`\b(?:\d{9}[vVxX]|\d{12})\b`) -> `[NIC_REDACTED]`
  /// 2. Sri Lankan mobile numbers (`\b(?:07\d{8}|\+947\d{8})\b`) -> `[PHONE_REDACTED]`
  /// 3. 8–16 digit account/card numbers (`\b\d{8,16}\b`) -> `[ACCOUNT_REDACTED]`
  /// 4. 4–6 digit OTPs (`\b\d{4,6}\b`) -> `[OTP_REDACTED]`
  static String redactPII(String text) {
    if (text.isEmpty) return text;
    var result = text;

    // 1. Sri Lankan NICs (9 digits + v/V/x/X or 12 digits)
    result = result.replaceAll(
      RegExp(r'\b(?:\d{9}[vVxX]|\d{12})\b'),
      '[NIC_REDACTED]',
    );

    // 2. Sri Lankan mobile numbers (07XXXXXXXX or +947XXXXXXXX)
    // Matches both standard \b boundary and + prefixed numbers cleanly
    result = result.replaceAll(
      RegExp(r'(?:\+947\d{8}\b|\b07\d{8}\b|\b(?:\+947\d{8}|07\d{8})\b)'),
      '[PHONE_REDACTED]',
    );

    // 3. 8–16 digit account/card numbers
    result = result.replaceAll(
      RegExp(r'\b\d{8,16}\b'),
      '[ACCOUNT_REDACTED]',
    );

    // 4. 4–6 digit OTPs
    result = result.replaceAll(
      RegExp(r'\b\d{4,6}\b'),
      '[OTP_REDACTED]',
    );

    return result;
  }
}
