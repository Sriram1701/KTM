import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_models.dart';
import '../providers/app_state.dart';
import '../theme/ktm_theme.dart';
import '../widgets/ktm_card.dart';
import '../widgets/status_badge.dart';
import 'main_shell.dart';

// SCREEN 2: GOOGLE LOGIN
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0C),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const SizedBox(height: 20),
              // Approved READY TO NAVIGATE Logo & Brand Typography
              Column(
                children: [
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: KtmTheme.orange.withValues(alpha: 0.35),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.asset(
                        'assets/images/ready_to_navigate_logo.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'READY TO NAVIGATE',
                    style: TextStyle(
                      fontFamily: 'Barlow Condensed',
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w900,
                      fontSize: 26,
                      letterSpacing: 2.0,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Welcome Back',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Sign in to continue your journey',
                    style: TextStyle(fontSize: 13, color: KtmTheme.textSecondary),
                  ),
                ],
              ),

              // Action Buttons
              Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(builder: (_) => const SelectBikeScreen()),
                        );
                      },
                      icon: const Icon(Icons.g_mobiledata, color: Colors.red, size: 30),
                      label: const Text(
                        'Continue with Google',
                        style: TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 15),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(builder: (_) => const SelectBikeScreen()),
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.white24),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Continue as Guest Rider', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 24),

                  const Text(
                    'By continuing, you agree to our\nTerms & Privacy Policy',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: Colors.white38, height: 1.4),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// SCREEN 3: SELECT YOUR BIKE
class SelectBikeScreen extends StatefulWidget {
  const SelectBikeScreen({super.key});

  @override
  State<SelectBikeScreen> createState() => _SelectBikeScreenState();
}

class _SelectBikeScreenState extends State<SelectBikeScreen> {
  String _selectedModel = 'Duke 160';
  String _selectedYear = '2025';

  final List<String> _models = ['Duke 160', 'Duke 200', 'Duke 250', 'Duke 390'];
  final List<String> _years = ['2024', '2025', '2026'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SELECT YOUR BIKE'),
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Choose your KTM bike details',
              style: TextStyle(fontSize: 12, color: KtmTheme.textSecondary),
            ),
            const SizedBox(height: 14),

            // Brand Selection Pills: KTM, Model, Year
            Row(
              children: [
                _pill('KTM', true),
                const SizedBox(width: 8),
                _pill('Model', false),
                const SizedBox(width: 8),
                _pill('Year', false),
              ],
            ),
            const SizedBox(height: 18),

            const Text(
              'Model',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white),
            ),
            const SizedBox(height: 10),

            // 2x2 Model Grid
            Expanded(
              child: GridView.count(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.25,
                children: _models.map((model) {
                  final isSelected = _selectedModel == model;
                  return KtmCard(
                    onTap: () => setState(() => _selectedModel = model),
                    isSelected: isSelected,
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.two_wheeler,
                          color: isSelected ? KtmTheme.orange : Colors.white60,
                          size: 38,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          model,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),

            const Text(
              'Year',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white),
            ),
            const SizedBox(height: 10),

            // Year Selector Pills: 2024, 2025, 2026
            Row(
              children: _years.map((year) {
                final isSelected = _selectedYear == year;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: InkWell(
                      onTap: () => setState(() => _selectedYear = year),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSelected ? KtmTheme.orange : const Color(0xFF141416),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: isSelected ? KtmTheme.orange : Colors.white12),
                        ),
                        child: Text(
                          year,
                          style: TextStyle(
                            fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                            color: isSelected ? Colors.white : Colors.white70,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),

            // Next Action Button
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: () {
                  final state = context.read<AppStateProvider>();
                  state.addBike(
                    BikeProfile(
                      id: 'bike-${DateTime.now().millisecondsSinceEpoch}',
                      model: 'KTM $_selectedModel',
                      year: _selectedYear,
                      nickname: '',
                      odometer: 0,
                      fuelLevel: 0,
                      batteryVoltage: 0.0,
                      tftStatus: 'Disconnected',
                      tftVerified: false,
                      deviceName: '',
                    ),
                  );
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (_) => const BluetoothSetupScreen()),
                  );
                },
                child: const Text('Next'),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Widget _pill(String label, bool isOrange) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: isOrange ? KtmTheme.orange : const Color(0xFF141416),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isOrange ? KtmTheme.orange : Colors.white12),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: isOrange ? Colors.white : Colors.white70,
        ),
      ),
    );
  }
}

// SCREEN 4: BLUETOOTH SETUP
class BluetoothSetupScreen extends StatelessWidget {
  const BluetoothSetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final isConnected = state.isBluetoothConnected;

    return Scaffold(
      appBar: AppBar(
        title: const Text('BLUETOOTH SETUP'),
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          children: [
            // Motorcycle illustration with BLE icon
            Container(
              height: 160,
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFF141416),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white10),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Icon(Icons.two_wheeler, size: 84, color: Colors.white12),
                  Positioned(
                    right: 40,
                    top: 40,
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: const BoxDecoration(
                        color: Color(0xFF0D1B2A),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(color: Color(0x664285F4), blurRadius: 16),
                        ],
                      ),
                      child: const Icon(Icons.bluetooth, color: Color(0xFF4FC3F7), size: 24),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Pairing Checklist
            KtmCard(
              child: Column(
                children: [
                  _checkItem(Icons.check_circle, 'Enable Bluetooth', true),
                  const SizedBox(height: 10),
                  _checkItem(Icons.check_circle, 'Allow location & permissions', true),
                  const SizedBox(height: 10),
                  _checkItem(Icons.check_circle, 'Scan for KTM devices', true),
                  const SizedBox(height: 10),
                  _checkItem(
                    isConnected ? Icons.check_circle : Icons.radio_button_unchecked,
                    'Pair and connect',
                    isConnected,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Connected Bike Card
            KtmCard(
              borderColor: isConnected ? KtmTheme.success : KtmTheme.orange,
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isConnected ? const Color(0x2600E676) : const Color(0x26FF6600),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.bluetooth_connected,
                      color: isConnected ? KtmTheme.success : KtmTheme.orange,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          state.connectedDeviceName.isNotEmpty ? state.connectedDeviceName : 'KTM_DUKE_160',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isConnected ? 'Ready for Gen-3 TFT mirror' : 'Ready to pair',
                          style: TextStyle(
                            fontSize: 11,
                            color: isConnected ? KtmTheme.success : KtmTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusBadge(
                    status: isConnected ? BadgeStatus.connected : BadgeStatus.disconnected,
                    label: isConnected ? 'Connected' : 'Ready',
                  ),
                ],
              ),
            ),
            const Spacer(),

            // Next Action Button
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (_) => const MainShell()),
                  );
                },
                child: const Text('Next'),
              ),
            ),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }

  Widget _checkItem(IconData icon, String label, bool isDone) {
    return Row(
      children: [
        Icon(icon, color: isDone ? KtmTheme.success : Colors.white30, size: 18),
        const SizedBox(width: 12),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isDone ? FontWeight.w700 : FontWeight.w500,
            color: isDone ? Colors.white : Colors.white60,
          ),
        ),
      ],
    );
  }
}

