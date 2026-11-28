import 'package:flutter/material.dart';

import '../models/scam_alert.dart';
import '../services/scam_monitor_service.dart';
import 'alert_detail_screen.dart';

/// Cybersecurity-themed Home Screen.
/// Tab 0 of the bottom nav — Shield Home.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final ScamMonitorService _monitor = ScamMonitorService();

  bool _permissionGranted = false;
  bool _isListening = false;
  bool _isSimulating = false;
  bool _isCheckingPermission = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshPermissionStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshPermissionStatus();
    }
  }

  Future<void> _refreshPermissionStatus() async {
    if (!mounted) return;
    setState(() => _isCheckingPermission = true);
    final granted = await _monitor.isPermissionGranted();
    if (granted && !_monitor.isListening) {
      await _monitor.startListening();
    }
    if (mounted) {
      setState(() {
        _permissionGranted = granted;
        _isListening = _monitor.isListening;
        _isCheckingPermission = false;
      });
    }
  }

  Future<void> _enablePermission() async {
    await _monitor.requestNotificationPermission();
    await _refreshPermissionStatus();
    if (!mounted) return;

    if (_permissionGranted && _isListening) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF1B5E20),
          content: Text('Notification Listener active! Ceylon Shield is monitoring.'),
          duration: Duration(seconds: 3),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFB71C1C),
          content: const Text(
            'Notification access not enabled. Tap "Grant Permission" anytime to open settings.',
          ),
          action: SnackBarAction(
            label: 'Open Settings',
            textColor: Colors.white,
            onPressed: () => _monitor.requestNotificationPermission(),
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  Future<void> _simulateScam() async {
    setState(() => _isSimulating = true);
    try {
      final alert = await _monitor.simulateScamSms();
      if (mounted && alert != null) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AlertDetailScreen(alert: alert),
          ),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Server unavailable — using demo alert.'),
          ),
        );
        // Show a placeholder demo alert
        final demo = ScamAlert(
          isScam: true,
          riskScore: 92,
          scamType: 'Customs Phishing (Demo)',
          reasonsEn: [
            'Fake SL Post parcel notification',
            'Requests OTP payment via suspicious URL',
          ],
          reasonsSi: [
            'ව්‍යාජ ශ්‍රී ලංකා තැපෑල් දැනුම්දීමක්',
            'සැකසහිත URL හරහා OTP ගෙවීමක් ඉල්ලයි',
          ],
          suggestedActionEn: 'Do not click links or pay. Contact SL Post directly.',
          suggestedActionSi:
              'සබැඳි ක්ලික් නොකරන්න හෝ ගෙවීම් නොකරන්න. ශ්‍රී ලංකා තැපෑල ත් සෘජුව සම්බන්ධ වන්න.',
          urlForensics: UrlForensics(
            foundUrls: ['http://slpost-track.xyz'],
            resolvedUrls: [],
            flags: [
              UrlFlag(
                url: 'http://slpost-track.xyz',
                reasons: ['domain_registered_today', 'no_ssl'],
              ),
            ],
          ),
          sender: 'SL-POST',
          originalText:
              'SL Post: Your parcel is held at customs. Pay Rs.250 with OTP 482910 at http://slpost-track.xyz',
          timestamp: DateTime.now(),
        );
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => AlertDetailScreen(alert: demo)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Simulation error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSimulating = false);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A1628),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D2137),
        elevation: 0,
        title: Row(
          children: [
            Image.asset(
              'assets/shield_logo.png',
              width: 28,
              height: 28,
              errorBuilder: (context, error, stackTrace) => const Icon(
                Icons.shield,
                color: Color(0xFF4FC3F7),
                size: 28,
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'Ceylon Shield',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white70),
            onPressed: _refreshPermissionStatus,
            tooltip: 'Refresh status',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshPermissionStatus,
        color: const Color(0xFF4FC3F7),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ── Protection Status card ────────────────────────────────────
            _ProtectionStatusCard(
              permissionGranted: _permissionGranted,
              isListening: _isListening,
              isCheckingPermission: _isCheckingPermission,
              onEnable: _enablePermission,
            ),
            const SizedBox(height: 20),

            // ── Simulate Scam SMS ─────────────────────────────────────────
            _SimulateButton(
              isLoading: _isSimulating,
              onTap: _simulateScam,
            ),
            const SizedBox(height: 24),

            // ── Recent Alerts list ────────────────────────────────────────
            const Text(
              'Recent Alerts',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
            const SizedBox(height: 10),
            ValueListenableBuilder<List<ScamAlert>>(
              valueListenable: _monitor.alertsNotifier,
              builder: (context, alerts, _) {
                if (alerts.isEmpty) {
                  return _EmptyAlertState();
                }
                return Column(
                  children: alerts
                      .map((a) => _AlertTile(
                            alert: a,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => AlertDetailScreen(alert: a),
                              ),
                            ),
                          ))
                      .toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ── Supporting widgets ────────────────────────────────────────────────────────

class _ProtectionStatusCard extends StatelessWidget {
  final bool permissionGranted;
  final bool isListening;
  final bool isCheckingPermission;
  final VoidCallback onEnable;

  const _ProtectionStatusCard({
    required this.permissionGranted,
    required this.isListening,
    required this.isCheckingPermission,
    required this.onEnable,
  });

  @override
  Widget build(BuildContext context) {
    final active = permissionGranted && isListening;
    final statusColor = active ? const Color(0xFF43A047) : const Color(0xFFE53935);
    final statusText = active
        ? 'Protection Active'
        : (permissionGranted ? 'Permission Granted' : 'Protection Disabled');

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: active
              ? [const Color(0xFF0D2137), const Color(0xFF1B5E20)]
              : [const Color(0xFF0D2137), const Color(0xFF4A0000)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: statusColor.withAlpha(80), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                active ? Icons.shield : Icons.shield_outlined,
                color: statusColor,
                size: 32,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isCheckingPermission)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF4FC3F7),
                        ),
                      )
                    else
                      Text(
                        statusText,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    const SizedBox(height: 2),
                    Text(
                      active
                          ? 'Monitoring all incoming messages'
                          : 'Tap below to enable scam protection',
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: statusColor.withAlpha(120),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onEnable,
              icon: Icon(
                active ? Icons.check_circle : Icons.notifications_active,
                size: 18,
              ),
              label: Text(
                active
                    ? 'Permission Granted (Tap to Re-configure)'
                    : 'Grant Notification Listener Permission',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    active ? const Color(0xFF1B5E20) : const Color(0xFF4FC3F7),
                foregroundColor:
                    active ? Colors.white : const Color(0xFF0A1628),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: active
                      ? const BorderSide(color: Color(0xFF43A047), width: 1.2)
                      : BorderSide.none,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SimulateButton extends StatelessWidget {
  final bool isLoading;
  final VoidCallback onTap;

  const _SimulateButton({required this.isLoading, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF0D2137),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: isLoading ? null : onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF4FC3F7).withAlpha(80)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF4FC3F7).withAlpha(30),
                  shape: BoxShape.circle,
                ),
                child: isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF4FC3F7),
                        ),
                      )
                    : const Icon(Icons.science, color: Color(0xFF4FC3F7), size: 22),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Simulate Scam SMS',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      'Test the full detection pipeline',
                      style: TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.play_arrow_rounded,
                  color: Color(0xFF4FC3F7), size: 28),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlertTile extends StatelessWidget {
  final ScamAlert alert;
  final VoidCallback onTap;

  const _AlertTile({required this.alert, required this.onTap});

  Color get _color {
    final s = alert.riskScore;
    if (s >= 60) return const Color(0xFFE53935);
    if (s >= 30) return const Color(0xFFFFB300);
    return const Color(0xFF43A047);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: const Color(0xFF0D2137),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _color.withAlpha(60)),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: _color.withAlpha(25),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: Text(
                      '${alert.riskScore}',
                      style: TextStyle(
                        color: _color,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        alert.scamType.isEmpty ? 'Unknown' : alert.scamType,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'From: ${alert.sender}',
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: Colors.white38),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyAlertState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF0D2137),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Column(
        children: [
          Icon(Icons.check_circle_outline, color: Color(0xFF43A047), size: 48),
          SizedBox(height: 12),
          Text(
            'No alerts yet',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'All clear — no scams detected',
            style: TextStyle(color: Colors.white54, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
