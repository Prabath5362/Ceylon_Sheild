import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/api_service.dart';
import '../services/privacy_filter.dart';
import '../services/scam_monitor_service.dart';
import 'alert_detail_screen.dart';

/// Manual Scan Screen — Tab 1 of bottom nav.
/// Allows pasting text for analysis or uploading a screenshot.
class ManualScanScreen extends StatefulWidget {
  const ManualScanScreen({super.key});

  @override
  State<ManualScanScreen> createState() => _ManualScanScreenState();
}

class _ManualScanScreenState extends State<ManualScanScreen> {
  final TextEditingController _textController = TextEditingController();
  final ApiService _api = ApiService();
  final ImagePicker _picker = ImagePicker();

  bool _isScanningText = false;
  bool _isScanningImage = false;
  String? _errorMessage;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  // ── Scan text ─────────────────────────────────────────────────────────────
  Future<void> _scanText() async {
    final text = _textController.text.trim();
    if (text.isEmpty) {
      setState(() => _errorMessage = 'Please enter a message to scan.');
      return;
    }

    setState(() {
      _isScanningText = true;
      _errorMessage = null;
    });

    try {
      // Run through the full pipeline via ScamMonitorService
      final monitor = ScamMonitorService();
      final alert = await monitor.processIncomingMessage(
        text: text,
        sender: 'Manual Scan',
      );

      if (!mounted) return;

      if (alert == null) {
        // Not suspicious — build a low-risk alert for display
        final redacted = PrivacyFilter.redactPII(text);
        final safe = await _api.analyzeText(redacted, 'Manual Scan');
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => AlertDetailScreen(alert: safe)),
        );
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => AlertDetailScreen(alert: alert)),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Scan failed: $e');
      }
    } finally {
      if (mounted) setState(() => _isScanningText = false);
    }
  }

  // ── Upload screenshot ─────────────────────────────────────────────────────
  Future<void> _uploadScreenshot() async {
    setState(() => _errorMessage = null);

    XFile? picked;
    try {
      picked = await _picker.pickImage(source: ImageSource.gallery);
    } catch (e) {
      if (mounted) setState(() => _errorMessage = 'Could not open gallery: $e');
      return;
    }

    if (picked == null) return; // user cancelled

    setState(() => _isScanningImage = true);
    try {
      final file = File(picked.path);
      final alert = await _api.analyzeImage(file);
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => AlertDetailScreen(alert: alert)),
      );
    } catch (e) {
      if (mounted) setState(() => _errorMessage = 'Image analysis failed: $e');
    } finally {
      if (mounted) setState(() => _isScanningImage = false);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final isLoading = _isScanningText || _isScanningImage;

    return Scaffold(
      backgroundColor: const Color(0xFF0A1628),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D2137),
        elevation: 0,
        title: const Text(
          'Manual Scan',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ────────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF0D2137),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: const Row(
                children: [
                  Icon(Icons.search, color: Color(0xFF4FC3F7), size: 28),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Paste a suspicious message',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          'Or upload a screenshot from gallery',
                          style: TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── Text input ────────────────────────────────────────────────
            const Text(
              'Suspicious Message',
              style: TextStyle(
                color: Color(0xFF4FC3F7),
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _textController,
              maxLines: 6,
              enabled: !isLoading,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
                hintText:
                    'Paste SMS, WhatsApp or email message here…',
                hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                filled: true,
                fillColor: const Color(0xFF0D2137),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Colors.white24),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Colors.white24),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide:
                      const BorderSide(color: Color(0xFF4FC3F7), width: 1.5),
                ),
                contentPadding: const EdgeInsets.all(14),
              ),
            ),
            const SizedBox(height: 12),

            // ── Error message ─────────────────────────────────────────────
            if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(color: Color(0xFFE53935), fontSize: 13),
                ),
              ),

            // ── Scan Text button ──────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: isLoading ? null : _scanText,
                icon: _isScanningText
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF0A1628),
                        ),
                      )
                    : const Icon(Icons.search, size: 20),
                label: Text(
                  _isScanningText ? 'Analysing…' : 'Scan Text',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4FC3F7),
                  foregroundColor: const Color(0xFF0A1628),
                  disabledBackgroundColor: const Color(0xFF4FC3F7).withAlpha(100),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // ── Divider ───────────────────────────────────────────────────
            Row(
              children: [
                const Expanded(child: Divider(color: Colors.white12)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'OR',
                    style: TextStyle(
                      color: Colors.white.withAlpha(100),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Expanded(child: Divider(color: Colors.white12)),
              ],
            ),
            const SizedBox(height: 20),

            // ── Upload Screenshot button ───────────────────────────────────
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: isLoading ? null : _uploadScreenshot,
                icon: _isScanningImage
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF4FC3F7),
                        ),
                      )
                    : const Icon(Icons.upload_file, size: 22,
                        color: Color(0xFF4FC3F7)),
                label: Text(
                  _isScanningImage ? 'Analysing image…' : 'Upload Screenshot',
                  style: const TextStyle(
                    color: Color(0xFF4FC3F7),
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF4FC3F7), width: 1.5),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // ── Tips card ─────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF0D2137),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white12),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.lightbulb_outline,
                          color: Color(0xFFFFB300), size: 18),
                      SizedBox(width: 8),
                      Text(
                        'Tips',
                        style: TextStyle(
                          color: Color(0xFFFFB300),
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  Text(
                    '• Paste the full message including links\n'
                    '• Screenshots of messages work too\n'
                    '• PII is redacted before sending to the cloud\n'
                    '• Safe messages show a low risk score',
                    style: TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
