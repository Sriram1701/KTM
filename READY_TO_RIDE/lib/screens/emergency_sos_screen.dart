import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/ktm_theme.dart';
import '../widgets/ktm_card.dart';

class EmergencySosScreen extends StatefulWidget {
  const EmergencySosScreen({super.key});

  @override
  State<EmergencySosScreen> createState() => _EmergencySosScreenState();
}

class _EmergencySosScreenState extends State<EmergencySosScreen> with SingleTickerProviderStateMixin {
  bool _shareLocationEnabled = true;
  String _emergencyContact = '+91 98765 43210';
  bool _isCountdownActive = false;
  int _countdown = 10;
  Timer? _countdownTimer;

  void _triggerSos() {
    setState(() {
      _isCountdownActive = true;
      _countdown = 10;
    });

    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdown > 1) {
        setState(() => _countdown--);
      } else {
        timer.cancel();
        setState(() => _isCountdownActive = false);
        _dispatchEmergencyCall();
      }
    });
  }

  void _cancelSos() {
    _countdownTimer?.cancel();
    setState(() {
      _isCountdownActive = false;
      _countdown = 10;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: KtmTheme.card,
        content: Text('SOS Alert cancelled by rider', style: TextStyle(color: Colors.white)),
      ),
    );
  }

  Future<void> _dispatchEmergencyCall() async {
    final uri = Uri.parse('tel:${_emergencyContact.replaceAll(' ', '')}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  void _showEditContactDialog() {
    final ctrl = TextEditingController(text: _emergencyContact);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141416),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Emergency Contact', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.phone,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          decoration: InputDecoration(
            hintText: 'e.g. +91 98765 43210',
            filled: true,
            fillColor: const Color(0xFF0D0E13),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              setState(() => _emergencyContact = ctrl.text.trim());
              Navigator.pop(ctx);
            },
            child: const Text('Save Contact'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('EMERGENCY SOS'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          children: [
            const SizedBox(height: 10),

            // Big Glowing Red SOS Ring Button
            Center(
              child: GestureDetector(
                onTap: _isCountdownActive ? _cancelSos : _triggerSos,
                child: Container(
                  width: 180,
                  height: 180,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF1E0D0D),
                    border: Border.all(
                      color: KtmTheme.danger,
                      width: 5,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x66FF3B30),
                        blurRadius: 36,
                        spreadRadius: 6,
                      ),
                    ],
                  ),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.cloud_upload_outlined, color: Colors.white, size: 28),
                        const SizedBox(height: 6),
                        Text(
                          _isCountdownActive ? '$_countdown' : 'SOS',
                          style: TextStyle(
                            fontSize: _isCountdownActive ? 38 : 34,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: 1.5,
                          ),
                        ),
                        if (_isCountdownActive)
                          const Text(
                            'TAP TO CANCEL',
                            style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.white70),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),

            const Text(
              'Share your location with trusted contacts',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white),
            ),
            const SizedBox(height: 4),
            const Text(
              'In case of crash, puncture, or distress, READY TO NAVIGATE sends your emergency contacts your live coordinates.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: KtmTheme.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 24),

            // Emergency Contact Card
            KtmCard(
              onTap: _showEditContactDialog,
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1B1B1E),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.person_add, color: KtmTheme.orange, size: 20),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Emergency Contact',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _emergencyContact,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: KtmTheme.orange),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.edit, color: Colors.white38, size: 18),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Share Location Toggle
            KtmCard(
              child: Row(
                children: [
                  Icon(Icons.share_location, color: KtmTheme.orange, size: 24),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Share Location', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
                        SizedBox(height: 2),
                        Text('Only works with your permission', style: TextStyle(fontSize: 10, color: KtmTheme.textSecondary)),
                      ],
                    ),
                  ),
                  Switch(
                    value: _shareLocationEnabled,
                    onChanged: (val) => setState(() => _shareLocationEnabled = val),
                    activeThumbColor: KtmTheme.orange,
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
