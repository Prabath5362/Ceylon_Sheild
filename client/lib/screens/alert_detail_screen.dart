import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/scam_alert.dart';

/// Risk score colour thresholds.
Color riskColor(int score) {
  if (score >= 60) return const Color(0xFFE53935); // red
  if (score >= 30) return const Color(0xFFFFB300); // amber
  return const Color(0xFF43A047); // green
}

class AlertDetailScreen extends StatefulWidget {
  final ScamAlert alert;
  const AlertDetailScreen({super.key, required this.alert});

  @override
  State<AlertDetailScreen> createState() => _AlertDetailScreenState();
}

class _AlertDetailScreenState extends State<AlertDetailScreen> {
  bool _showSinhala = false;
  bool _forensicsExpanded = false;
  bool _isSpeaking = false;
  bool _isReporting = false;

  final FlutterTts _tts = FlutterTts();

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }

  // ── TTS ──────────────────────────────────────────────────────────────────
  Future<void> _readAloud() async {
    if (_isSpeaking) {
      await _tts.stop();
      setState(() => _isSpeaking = false);
      return;
    }

    final alert = widget.alert;
    String textToSpeak;

    if (_showSinhala) {
      final available = await _tts.isLanguageAvailable('si-LK');
      if (available == true) {
        await _tts.setLanguage('si-LK');
        textToSpeak =
            '${alert.scamType}. ${alert.reasonsSi.join('. ')}. ${alert.suggestedActionSi}';
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Sinhala TTS not available on this device. Reading in English.',
              ),
            ),
          );
        }
        await _tts.setLanguage('en-US');
        textToSpeak =
            '${alert.scamType}. ${alert.reasonsEn.join('. ')}. ${alert.suggestedActionEn}';
      }
    } else {
      await _tts.setLanguage('en-US');
      textToSpeak =
          '${alert.scamType}. ${alert.reasonsEn.join('. ')}. ${alert.suggestedActionEn}';
    }

    await _tts.setSpeechRate(0.45);
    await _tts.setPitch(1.0);
    setState(() => _isSpeaking = true);
    await _tts.speak(textToSpeak);
    _tts.setCompletionHandler(() {
      if (mounted) setState(() => _isSpeaking = false);
    });
  }

  // ── Report to SLCERT ─────────────────────────────────────────────────────
  /// Builds the report email locally and opens mailto — no API call needed.
  Future<void> _reportToSlcert() async {
    setState(() => _isReporting = true);

    try {
      final alert = widget.alert;
      final forensics = alert.urlForensics;

      // Build flagged URL lines
      final flagLines = forensics.flags.map((f) {
        final reasons = f.reasons.join(', ');
        return '  - ${f.url}  (${reasons.isEmpty ? 'suspicious' : reasons})';
      }).join('\n');

      final foundUrlLine = forensics.foundUrls.isNotEmpty
          ? 'Found URLs: ${forensics.foundUrls.join(', ')}'
          : '';

      final bodyText = [
        '=== Ceylon Shield Scam Report ===',
        '',
        'Scam Type  : ${alert.scamType}',
        'Sender     : ${alert.sender}',
        'Risk Score : ${alert.riskScore}/100',
        'Time       : ${alert.timestamp.toLocal()}',
        '',
        'Reasons (EN):',
        ...alert.reasonsEn.map((r) => '  - $r'),
        '',
        'Suggested Action: ${alert.suggestedActionEn}',
        '',
        if (foundUrlLine.isNotEmpty) foundUrlLine,
        if (flagLines.isNotEmpty) ...[
          'Flagged URLs:',
          flagLines,
        ],
        '',
        'Redacted Message:',
        alert.originalText,
        '',
        '--- Sent by Ceylon Shield (privacy-first scam protection) ---',
      ].join('\n');

      final subject = Uri.encodeComponent(
        '[Ceylon Shield] Scam Report: ${alert.scamType} from ${alert.sender}',
      );
      final body = Uri.encodeComponent(bodyText);
      final uri =
          Uri.parse('mailto:report@cert.gov.lk?subject=$subject&body=$body');

      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open email client.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isReporting = false);
    }
  }

  // ── Warn family on WhatsApp ───────────────────────────────────────────────
  Future<void> _warnFamily() async {
    final msg = Uri.encodeComponent(
      '⚠️ SCAM ALERT ⚠️\n'
      'Please be careful! A "${widget.alert.scamType}" scam is circulating.\n'
      '${widget.alert.reasonsEn.isNotEmpty ? widget.alert.reasonsEn.first : ''}\n'
      'Action: ${widget.alert.suggestedActionEn}\n'
      '(Detected by Ceylon Shield)',
    );
    final uri = Uri.parse('https://wa.me/?text=$msg');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('WhatsApp is not installed.')),
      );
    }
  }

  // ── Bank hotlines bottom sheet ────────────────────────────────────────────
  void _showBankHotlines() {
    final banks = [
      _BankEntry('Bank of Ceylon', '1975'),
      _BankEntry('Commercial Bank', '+94112353353'),
      _BankEntry('Sampath Bank', '+94112303050'),
      _BankEntry('HNB', '+94112462462'),
      _BankEntry("People's Bank", '1961'),
    ];

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                '🏦 SL Bank Emergency Hotlines',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0A1628),
                    ),
              ),
              const SizedBox(height: 8),
              ...banks.map((b) => ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFF0D2137),
                      child: Icon(Icons.phone, color: Colors.white, size: 18),
                    ),
                    title: Text(b.name),
                    subtitle: Text(b.number),
                    trailing: ElevatedButton.icon(
                      onPressed: () async {
                        final uri = Uri(scheme: 'tel', path: b.number);
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(uri);
                        }
                      },
                      icon: const Icon(Icons.call, size: 16),
                      label: const Text('Call'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0D2137),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                    ),
                  )),
            ],
          ),
        ),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final alert = widget.alert;
    final score = alert.riskScore;
    final color = riskColor(score);
    final reasons = _showSinhala ? alert.reasonsSi : alert.reasonsEn;
    final action =
        _showSinhala ? alert.suggestedActionSi : alert.suggestedActionEn;

    return Scaffold(
      backgroundColor: const Color(0xFF0A1628),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D2137),
        foregroundColor: Colors.white,
        title: const Text(
          'Alert Details',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(
              _isSpeaking ? Icons.stop_circle_outlined : Icons.volume_up_rounded,
              color: Colors.white70,
            ),
            tooltip: 'Read Aloud',
            onPressed: _readAloud,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Risk Score Gauge ─────────────────────────────────────────
            _RiskGauge(score: score, color: color),
            const SizedBox(height: 16),

            // ── Scam Type ────────────────────────────────────────────────
            _SectionCard(
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: color, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      alert.scamType.isEmpty ? 'Unknown Scam' : alert.scamType,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // ── Language Toggle ───────────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const Text('English',
                    style: TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(width: 6),
                Switch(
                  value: _showSinhala,
                  onChanged: (v) => setState(() => _showSinhala = v),
                  activeThumbColor: const Color(0xFF4FC3F7),
                  thumbColor: WidgetStateProperty.all(Colors.white),
                ),
                const SizedBox(width: 6),
                const Text('සිංහල',
                    style: TextStyle(color: Colors.white70, fontSize: 13)),
              ],
            ),
            const SizedBox(height: 8),

            // ── Reasons ───────────────────────────────────────────────────
            _SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _showSinhala ? 'හේතු' : 'Why this is suspicious',
                    style: const TextStyle(
                      color: Color(0xFF4FC3F7),
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (reasons.isEmpty)
                    const Text('No details available.',
                        style: TextStyle(color: Colors.white60))
                  else
                    ...reasons.map(
                      (r) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('• ',
                                style: TextStyle(
                                    color: Color(0xFFE53935), fontSize: 16)),
                            Expanded(
                              child: Text(r,
                                  style: const TextStyle(
                                      color: Colors.white70, fontSize: 14)),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // ── Suggested Action ──────────────────────────────────────────
            _SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _showSinhala ? 'නිර්දේශිත ක්‍රියාව' : 'Suggested Action',
                    style: const TextStyle(
                      color: Color(0xFF4FC3F7),
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    action.isEmpty ? 'No action details.' : action,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // ── Read Aloud button ─────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _readAloud,
                icon: Icon(
                  _isSpeaking ? Icons.stop : Icons.volume_up,
                  color: const Color(0xFF4FC3F7),
                ),
                label: Text(
                  _isSpeaking ? 'Stop Reading' : 'Read Aloud',
                  style: const TextStyle(color: Color(0xFF4FC3F7)),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF4FC3F7)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // ── Technical URL Forensics (collapsible) ─────────────────────
            if (alert.urlForensics.foundUrls.isNotEmpty ||
                alert.urlForensics.flags.isNotEmpty) ...[
              GestureDetector(
                onTap: () =>
                    setState(() => _forensicsExpanded = !_forensicsExpanded),
                child: _SectionCard(
                  child: Row(
                    children: [
                      const Icon(Icons.link, color: Color(0xFF4FC3F7), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Technical URL Forensics'
                          '${alert.urlForensics.flags.isNotEmpty ? "  🚩 ${alert.urlForensics.flags.length}" : ""}',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 14),
                        ),
                      ),
                      Icon(
                        _forensicsExpanded
                            ? Icons.expand_less
                            : Icons.expand_more,
                        color: Colors.white54,
                      ),
                    ],
                  ),
                ),
              ),
              if (_forensicsExpanded)
                _SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Found URLs
                      if (alert.urlForensics.foundUrls.isNotEmpty) ...[
                        const Text(
                          'Found URLs',
                          style: TextStyle(
                            color: Color(0xFF4FC3F7),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ...alert.urlForensics.foundUrls.map(
                          (u) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              u,
                              style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                  fontFamily: 'monospace'),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      // Resolved redirects
                      if (alert.urlForensics.resolvedUrls
                          .any((r) => r.changed)) ...[
                        const Text(
                          'Resolved Redirects',
                          style: TextStyle(
                            color: Color(0xFF4FC3F7),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ...alert.urlForensics.resolvedUrls
                            .where((r) => r.changed)
                            .map(
                              (r) => Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '↳ ${r.original}',
                                      style: const TextStyle(
                                          color: Colors.white54,
                                          fontSize: 11,
                                          fontFamily: 'monospace'),
                                    ),
                                    Text(
                                      '  → ${r.finalUrl}',
                                      style: const TextStyle(
                                          color: Color(0xFFFFB300),
                                          fontSize: 11,
                                          fontFamily: 'monospace'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        const SizedBox(height: 10),
                      ],
                      // Flags
                      if (alert.urlForensics.flags.isNotEmpty) ...[
                        const Text(
                          'Flagged URLs',
                          style: TextStyle(
                            color: Color(0xFFE53935),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ...alert.urlForensics.flags.map(
                          (f) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  f.url,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w600),
                                ),
                                ...f.reasons.map(
                                  (r) => Padding(
                                    padding: const EdgeInsets.only(left: 8, top: 2),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          '• ',
                                          style: TextStyle(
                                              color: Color(0xFFE53935),
                                              fontSize: 12),
                                        ),
                                        Expanded(
                                          child: Text(
                                            r,
                                            style: const TextStyle(
                                                color: Colors.white60,
                                                fontSize: 11),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 20),
            ],

            // ── Emergency Actions ─────────────────────────────────────────
            const Text(
              'Emergency Actions',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 12),

            _EmergencyButton(
              icon: Icons.security,
              label: 'Report to SLCERT',
              subtitle: 'report@cert.gov.lk',
              color: const Color(0xFFE53935),
              isLoading: _isReporting,
              onTap: _reportToSlcert,
            ),
            const SizedBox(height: 10),

            _EmergencyButton(
              icon: Icons.people,
              label: 'Warn Family on WhatsApp',
              subtitle: 'Share alert with contacts',
              color: const Color(0xFF25D366),
              onTap: _warnFamily,
            ),
            const SizedBox(height: 10),

            _EmergencyButton(
              icon: Icons.account_balance,
              label: 'SL Bank Emergency Hotlines',
              subtitle: 'BOC · Commercial · Sampath · HNB · People\'s',
              color: const Color(0xFFFFB300),
              onTap: _showBankHotlines,
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

// ── Supporting widgets ────────────────────────────────────────────────────────

class _BankEntry {
  final String name;
  final String number;
  const _BankEntry(this.name, this.number);
}

class _SectionCard extends StatelessWidget {
  final Widget child;
  const _SectionCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0D2137),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: child,
    );
  }
}

class _EmergencyButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;
  final VoidCallback? onTap;
  final bool isLoading;

  const _EmergencyButton({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.color,
    this.onTap,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF0D2137),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: isLoading ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withAlpha(80)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withAlpha(30),
                  shape: BoxShape.circle,
                ),
                child: isLoading
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: color),
                      )
                    : Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 14)),
                    Text(subtitle,
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 11)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: color.withAlpha(180)),
            ],
          ),
        ),
      ),
    );
  }
}

class _RiskGauge extends StatelessWidget {
  final int score;
  final Color color;
  const _RiskGauge({required this.score, required this.color});

  @override
  Widget build(BuildContext context) {
    final label = score >= 60
        ? 'HIGH RISK'
        : score >= 30
            ? 'MEDIUM RISK'
            : 'LOW RISK';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF0D2137),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withAlpha(80), width: 1.5),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 12),
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 120,
                height: 120,
                child: CircularProgressIndicator(
                  value: score / 100,
                  strokeWidth: 10,
                  backgroundColor: Colors.white12,
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
              Column(
                children: [
                  Text(
                    '$score',
                    style: TextStyle(
                      color: color,
                      fontSize: 36,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Text(
                    '/100',
                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
