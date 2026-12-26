import 'package:flutter/material.dart';
import '../theme/ktm_theme.dart';
import '../widgets/ktm_card.dart';

class RideModeScreen extends StatefulWidget {
  const RideModeScreen({super.key});

  @override
  State<RideModeScreen> createState() => _RideModeScreenState();
}

class _RideModeScreenState extends State<RideModeScreen> {
  String _activeMode = 'Road'; // Road, Sport, Street
  bool _navOnly = true;
  bool _dnd = false;
  bool _autoBrightness = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('RIDE MODE'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Minimal distraction, Maximum focus',
              style: TextStyle(fontSize: 12, color: KtmTheme.textSecondary),
            ),
            const SizedBox(height: 18),

            // 3 Mode Selector Cards
            Row(
              children: [
                Expanded(child: _modeTile('Road', Icons.directions_bike)),
                const SizedBox(width: 10),
                Expanded(child: _modeTile('Sport', Icons.flash_on)),
                const SizedBox(width: 10),
                Expanded(child: _modeTile('Street', Icons.location_city)),
              ],
            ),
            const SizedBox(height: 24),

            // Feature Toggles
            KtmCard(
              child: Column(
                children: [
                  _toggleRow(
                    icon: Icons.navigation_outlined,
                    title: 'Navigation Only',
                    subtitle: 'Hides non-critical notifications while moving',
                    value: _navOnly,
                    onChanged: (val) => setState(() => _navOnly = val),
                  ),
                  const Divider(color: Colors.white10),
                  _toggleRow(
                    icon: Icons.do_not_disturb_on_outlined,
                    title: 'Do Not Disturb',
                    subtitle: 'Silence incoming phone calls during rides',
                    value: _dnd,
                    onChanged: (val) => setState(() => _dnd = val),
                  ),
                  const Divider(color: Colors.white10),
                  _toggleRow(
                    icon: Icons.brightness_auto,
                    title: 'Auto Brightness',
                    subtitle: 'Adapt smartphone & HUD display to sunlight',
                    value: _autoBrightness,
                    onChanged: (val) => setState(() => _autoBrightness = val),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // Big Orange Activate Button
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: KtmTheme.orange,
                      content: Text('$_activeMode Mode Activated! Safe Riding.', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                    ),
                  );
                },
                child: Text('Activate $_activeMode Mode'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeTile(String name, IconData icon) {
    final isSelected = _activeMode == name;
    return GestureDetector(
      onTap: () => setState(() => _activeMode = name),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0x1FFF6600) : const Color(0xFF141416),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? KtmTheme.orange : Colors.white10,
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected ? KtmTheme.activeCardShadow : null,
        ),
        child: Column(
          children: [
            Icon(icon, color: isSelected ? KtmTheme.orange : Colors.white60, size: 28),
            const SizedBox(height: 8),
            Text(
              name,
              style: TextStyle(
                fontSize: 14,
                fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                color: isSelected ? Colors.white : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toggleRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: KtmTheme.orange, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
                Text(subtitle, style: const TextStyle(fontSize: 10, color: KtmTheme.textSecondary)),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: KtmTheme.orange,
          ),
        ],
      ),
    );
  }
}
