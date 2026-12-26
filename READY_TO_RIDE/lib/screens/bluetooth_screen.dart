import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../services/bluetooth_service.dart';
import '../theme/ktm_theme.dart';
import '../widgets/ktm_angular_button.dart';
import '../widgets/ktm_angular_card.dart';
import '../widgets/ktm_angular_dialog.dart';
import '../widgets/ktm_angular_section_header.dart';
import '../widgets/ktm_angular_shape_border.dart';

/// Simplified READY TO NAVIGATE Bluetooth Connection Page
///
/// Features:
/// - Clean page header with back navigation and refresh/retry action.
/// - Simple Bluetooth connection status.
/// - One prominent SCAN BLUETOOTH button.
/// - DISCOVERED KTM MOTORCYCLES section with fresh scan results only.
/// - Simplified motorcycle cards: icon, name, signal bars, and clear CONNECT action.
/// - No MAC addresses, no numerical RSSI numbers, no custom permission banners.
/// - Native Android prompts for Bluetooth activation and runtime permissions.
class BluetoothScreen extends StatefulWidget {
  final bool autoScan;
  const BluetoothScreen({super.key, this.autoScan = false});

  @override
  State<BluetoothScreen> createState() => _BluetoothScreenState();
}

class _BluetoothScreenState extends State<BluetoothScreen> {
  bool _hasInitiatedAutoScan = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoScan) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_hasInitiatedAutoScan) {
          _hasInitiatedAutoScan = true;
          _triggerScan(context.read<AppStateProvider>());
        }
      });
    }
  }

  Future<void> _triggerScan(AppStateProvider state) async {
    // 1. If Bluetooth is OFF, prompt activation using Android's native prompt
    if (state.bluetoothState == RealBluetoothState.bluetoothOff) {
      await state.turnOnBluetooth();
      if (state.bluetoothState == RealBluetoothState.bluetoothOff) {
        return;
      }
    }

    // 2. If runtime permissions required, request them through native dialog
    if (!state.bluetoothService.permissionsGranted) {
      final granted = await state.requestBluetoothPermissions();
      if (!granted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Bluetooth permissions are required to scan for motorcycles.'),
              backgroundColor: Color(0xFF1C202E),
            ),
          );
        }
        return;
      }
    }

    // 3. Clear stale discovered results & start fresh scan
    await state.startScan();
  }

  Future<void> _connectOrDisconnect(
    AppStateProvider state,
    _UiBluetoothDevice device,
    bool isConnected,
    bool isConnecting,
  ) async {
    if (isConnected) {
      await state.disconnectDevice();
    } else if (!isConnecting) {
      bool initiated = true;
      if (device.bleDevice != null) {
        initiated = await state.connectDevice(device.bleDevice!);
      } else if (device.bondedDevice != null) {
        initiated = await state.connectBondedDevice(device.bondedDevice!);
      } else {
        await state.reconnectBike();
      }
      if (!initiated && mounted) {
        final message = !state.hasRegisteredBike
            ? 'Please add or select a motorcycle in Garage before connecting.'
            : 'Unable to start connection to ${device.name}.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: const Color(0xFF1C202E),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final devices = _getDiscoveredKtmMotorcycles(state);

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: KtmTheme.brandOrange),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'BLUETOOTH',
          style: TextStyle(
            color: KtmTheme.orange,
            fontSize: 18,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
          ),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          // RETRY Outlined Button
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: OutlinedButton.icon(
              onPressed: () {
                if (state.isScanning) {
                  state.stopScan();
                }
                _triggerScan(state);
              },
              icon: Icon(Icons.refresh, size: 14, color: KtmTheme.orange),
              label: Text(
                'RETRY',
                style: TextStyle(
                  color: KtmTheme.orange,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: KtmTheme.orange, width: 1.2),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                shape: const KtmAngularShapeBorder(
                  cutLength: 8,
                  topRightCut: true,
                  bottomLeftCut: true,
                ),
              ),
            ),
          ),
          // Info Help Button
          IconButton(
            icon: Icon(Icons.info_outline, color: KtmTheme.orange, size: 22),
            onPressed: () => _showHelpDialog(context),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Simple Connection Status
              _buildSimpleConnectionStatus(state),

              // 2. One prominent SCAN BLUETOOTH button
              KtmAngularButton(
                key: const Key('scan_bluetooth_button'),
                label: state.isScanning ? 'STOP SCAN' : 'SCAN BLUETOOTH',
                icon: state.isScanning ? Icons.stop_rounded : Icons.radar_rounded,
                isPrimary: true,
                height: 48,
                cutLength: 14,
                onPressed: () {
                  if (state.isScanning) {
                    state.stopScan();
                  } else {
                    _triggerScan(state);
                  }
                },
              ),
              const SizedBox(height: 20),

              // 3. Section Header: DISCOVERED KTM MOTORCYCLES
              const KtmAngularSectionHeader(
                title: 'DISCOVERED KTM MOTORCYCLES',
              ),
              const SizedBox(height: 12),

              // 4. Discovered KTM Motorcycle Results
              if (devices.isEmpty)
                _buildEmptyState(state.isScanning)
              else
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: devices.length,
                  itemBuilder: (context, index) {
                    return _buildMotorcycleCard(context, state, devices[index]);
                  },
                ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  /// Simple Bluetooth Connection Status Row
  Widget _buildSimpleConnectionStatus(AppStateProvider state) {
    final isAuthed = state.isBluetoothConnected;
    final isConnecting = state.isBccuConnecting || state.bluetoothService.isConnecting;
    final isBtOff = state.bluetoothState == RealBluetoothState.bluetoothOff;

    final Color dotColor;
    final String statusText;

    if (isBtOff) {
      dotColor = Colors.redAccent;
      statusText = 'BLUETOOTH IS OFF';
    } else if (isAuthed) {
      dotColor = KtmTheme.success;
      statusText = 'CONNECTED: ${state.connectedDeviceName.isNotEmpty ? state.connectedDeviceName : "KTM MOTORCYCLE"}';
    } else if (isConnecting) {
      dotColor = KtmTheme.orange;
      statusText = 'CONNECTING TO MOTORCYCLE...';
    } else if (state.isScanning) {
      dotColor = KtmTheme.orange;
      statusText = 'SEARCHING FOR MOTORCYCLES...';
    } else {
      dotColor = const Color(0xFF8E95A5);
      statusText = 'NOT CONNECTED';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dotColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: dotColor,
              boxShadow: [
                BoxShadow(
                  color: dotColor.withValues(alpha: 0.6),
                  blurRadius: 6,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              statusText,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: dotColor == const Color(0xFF8E95A5) ? Colors.white70 : dotColor,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (state.isScanning)
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: KtmTheme.orange,
              ),
            ),
        ],
      ),
    );
  }

  /// Simplified Motorcycle Card: Icon, Name, Signal Bars, and CONNECT Button
  Widget _buildMotorcycleCard(
    BuildContext context,
    AppStateProvider state,
    _UiBluetoothDevice device,
  ) {
    final isConnected = state.isBluetoothConnected &&
        (state.connectedDeviceName.contains(device.name) ||
         state.navigationService.connectedDeviceAddress?.toUpperCase() == device.id.toUpperCase());

    final isConnecting = (state.isBccuConnecting || state.bluetoothService.isConnecting) &&
        (state.navigationService.connectedDeviceAddress?.toUpperCase() == device.id.toUpperCase() ||
         state.connectedDeviceName.contains(device.name));

    return KtmAngularCard(
      hasLeftAccent: true,
      leftAccentColor: isConnected ? KtmTheme.success : KtmTheme.orange,
      cutLength: 14,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      onTap: () => _connectOrDisconnect(state, device, isConnected, isConnecting),
      child: Row(
        children: [
          // Motorcycle Icon
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFF1C202E),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: (isConnected ? KtmTheme.success : KtmTheme.orange).withValues(alpha: 0.25),
              ),
            ),
            child: Center(
              child: Icon(
                Icons.two_wheeler_rounded,
                color: isConnected ? KtmTheme.success : KtmTheme.orange,
                size: 24,
              ),
            ),
          ),
          const SizedBox(width: 14),

          // Discovered Device Name only (NO MAC address)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  device.name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                    color: Colors.white,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (isConnected) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: KtmTheme.success,
                        ),
                      ),
                      const SizedBox(width: 5),
                      const Text(
                        'CONNECTED',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: KtmTheme.success,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                ] else if (device.isBonded && device.bleDevice == null) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(
                        Icons.bluetooth_connected,
                        size: 11,
                        color: KtmTheme.orange.withValues(alpha: 0.8),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'PAIRED MOTORCYCLE',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: KtmTheme.orange.withValues(alpha: 0.85),
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Signal Bars (NO RSSI numbers)
          _buildSignalBars(device.rssi),
          const SizedBox(width: 14),

          // Clear CONNECT action button
          if (isConnecting)
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: KtmTheme.orange,
              ),
            )
          else
            ElevatedButton(
              onPressed: () => _connectOrDisconnect(state, device, isConnected, isConnecting),
              style: ElevatedButton.styleFrom(
                backgroundColor: isConnected
                    ? Colors.white.withValues(alpha: 0.1)
                    : KtmTheme.orange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                minimumSize: const Size(80, 36),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(
                    color: isConnected ? Colors.white24 : KtmTheme.orange,
                  ),
                ),
                elevation: 0,
              ),
              child: Text(
                isConnected ? 'DISCONNECT' : 'CONNECT',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                  color: isConnected ? Colors.white70 : Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 4 Stepped Green Signal Bars (Reflecting actual received signal)
  Widget _buildSignalBars(int rssi) {
    final int activeBars;
    if (rssi >= -65) {
      activeBars = 4;
    } else if (rssi >= -78) {
      activeBars = 3;
    } else if (rssi >= -90) {
      activeBars = 2;
    } else {
      activeBars = 1;
    }

    const heights = [5.0, 9.0, 13.0, 17.0];
    const activeColor = Color(0xFF00E676);
    const inactiveColor = Color(0xFF2C3240);

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(4, (index) {
        final isFilled = index < activeBars;
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 1.5),
          width: 3.5,
          height: heights[index],
          decoration: BoxDecoration(
            color: isFilled ? activeColor : inactiveColor,
            borderRadius: BorderRadius.circular(2),
          ),
        );
      }),
    );
  }

  /// Empty State when no KTM devices found
  Widget _buildEmptyState(bool isScanning) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: KtmTheme.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isScanning ? Icons.radar_rounded : Icons.two_wheeler_rounded,
            color: isScanning ? KtmTheme.orange : const Color(0xFF555D6E),
            size: 38,
          ),
          const SizedBox(height: 12),
          Text(
            isScanning
                ? 'Searching for nearby KTM motorcycles...'
                : 'No KTM motorcycles found nearby.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: 0.3,
            ),
          ),
          if (!isScanning) ...[
            const SizedBox(height: 6),
            const Text(
              'Turn on motorcycle ignition and tap SCAN BLUETOOTH.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF8E95A5),
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Simple KTM Pairing Help Dialog
  void _showHelpDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => KtmAngularDialog(
        title: Row(
          children: [
            Icon(Icons.two_wheeler_rounded, color: KtmTheme.orange, size: 22),
            const SizedBox(width: 10),
            const Text(
              'KTM Pairing Guide',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _HelpStepItem(
              step: '1',
              title: 'Ignition ON',
              description: 'Turn your motorcycle key to ON or press the starter button.',
            ),
            SizedBox(height: 10),
            _HelpStepItem(
              step: '2',
              title: 'Open TFT Connectivity',
              description: 'On handlebar switches, navigate to: MENU → SETTINGS → BLUETOOTH / CONNECTIVITY.',
            ),
            SizedBox(height: 10),
            _HelpStepItem(
              step: '3',
              title: 'Set to Pairing',
              description: 'Ensure Bluetooth is ON and select PAIRING.',
            ),
            SizedBox(height: 10),
            _HelpStepItem(
              step: '4',
              title: 'Tap to Connect',
              description: 'Your KTM bike will appear in the list. Tap CONNECT to pair.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'GOT IT',
              style: TextStyle(
                color: KtmTheme.orange,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static bool _isExcludedDevice(String rawName) {
    final lower = rawName.toLowerCase();
    const exclusions = [
      'headphone', 'earphone', 'headset', 'earbud', 'buds', 'airpods',
      'speaker', 'soundbar', 'audio', 'soundcore', 'jbl', 'boat', 'sony',
      'tv', 'television', 'smart tv', 'watch', 'band', 'fitbit', 'galaxy watch',
      'laptop', 'macbook', 'desktop', 'printer', 'mouse', 'keyboard'
    ];
    for (final ex in exclusions) {
      if (lower.contains(ex)) return true;
    }
    return false;
  }

  static bool _isCompatibleKtmMotorcycle(String rawName, ScanResult res) {
    if (rawName.trim().isEmpty && res.advertisementData.advName.isEmpty) {
      return res.advertisementData.serviceUuids.any((u) =>
          u.str.toLowerCase().contains('71ced1ac') || u.str.toLowerCase().contains('0700'));
    }

    final name = rawName.isNotEmpty ? rawName : res.advertisementData.advName;
    if (_isExcludedDevice(name)) {
      return false;
    }

    // Advertised Service UUID check (BCCU service)
    final hasKtmService = res.advertisementData.serviceUuids.any((u) =>
        u.str.toLowerCase().contains('71ced1ac') || u.str.toLowerCase().contains('0700'));
    if (hasKtmService) return true;

    // Name-based KTM motorcycle patterns
    final lower = name.toLowerCase().trim();
    if (lower.startsWith('ktm') ||
        lower.startsWith('duke') ||
        lower.startsWith('rc ') ||
        lower.startsWith('rc_') ||
        lower.startsWith('rc-') ||
        lower.startsWith('jodu') ||
        lower.contains('ktm my ride') ||
        lower.contains('my ride')) {
      return true;
    }

    return BondedDeviceInfo.isKtmName(name);
  }

  /// Filters to genuine KTM motorcycles from fresh scan results and verified bonded devices
  List<_UiBluetoothDevice> _getDiscoveredKtmMotorcycles(AppStateProvider state) {
    // If Bluetooth is OFF, show zero discovered devices (no stale results)
    if (state.bluetoothState == RealBluetoothState.bluetoothOff) {
      return [];
    }

    final Map<String, _UiBluetoothDevice> map = {};

    // 1. Live BLE Scan Results
    for (final res in state.scanResults) {
      final advName = res.advertisementData.advName;
      final platName = res.device.platformName;
      final resolvedName = platName.isNotEmpty ? platName : advName;

      if (!_isCompatibleKtmMotorcycle(resolvedName, res)) {
        continue;
      }

      final key = res.device.remoteId.str.toUpperCase().trim();
      if (key.isEmpty) continue;

      map[key] = _UiBluetoothDevice(
        id: res.device.remoteId.str,
        name: resolvedName.isNotEmpty ? resolvedName : 'KTM Motorcycle',
        isKtm: true,
        rssi: res.rssi,
        bleDevice: res.device,
        isBonded: false,
      );
    }

    // 2. Verified Paired/Bonded KTM Motorcycles from Android OS
    for (final bonded in state.bondedDevices) {
      if (!bonded.isKtm) continue;
      final key = bonded.address.toUpperCase().trim();
      if (key.isEmpty) continue;

      if (map.containsKey(key)) {
        // Merge duplicate: prefer live BLE scan information (bleDevice, live rssi), retain bonded flag
        final existing = map[key]!;
        map[key] = _UiBluetoothDevice(
          id: existing.id,
          name: existing.name.isNotEmpty && existing.name != 'KTM Motorcycle'
              ? existing.name
              : (bonded.name.isNotEmpty ? bonded.name : 'KTM Motorcycle'),
          isKtm: true,
          rssi: existing.rssi,
          bleDevice: existing.bleDevice,
          bondedDevice: bonded,
          isBonded: true,
        );
      } else {
        // Bonded-only KTM candidate (e.g. KTM3331 when TFT is in normal riding mode)
        map[key] = _UiBluetoothDevice(
          id: bonded.address,
          name: bonded.name.isNotEmpty ? bonded.name : 'KTM Motorcycle',
          isKtm: true,
          rssi: -75, // Nominal display signal for bonded device
          bleDevice: bonded.bleDevice,
          bondedDevice: bonded,
          isBonded: true,
        );
      }
    }

    final list = map.values.toList();

    // Prioritize connected device first, then bonded devices, then highest RSSI
    list.sort((a, b) {
      final aConnected = state.isBluetoothConnected &&
          (state.connectedDeviceName.contains(a.name) ||
           state.navigationService.connectedDeviceAddress?.toUpperCase() == a.id.toUpperCase());
      final bConnected = state.isBluetoothConnected &&
          (state.connectedDeviceName.contains(b.name) ||
           state.navigationService.connectedDeviceAddress?.toUpperCase() == b.id.toUpperCase());

      if (aConnected && !bConnected) return -1;
      if (!aConnected && bConnected) return 1;

      if (a.isBonded && !b.isBonded) return -1;
      if (!a.isBonded && b.isBonded) return 1;

      return b.rssi.compareTo(a.rssi);
    });

    return list;
  }
}

/// Helper model for unified device presentation
class _UiBluetoothDevice {
  final String id;
  final String name;
  final bool isKtm;
  final int rssi;
  final BluetoothDevice? bleDevice;
  final BondedDeviceInfo? bondedDevice;
  final bool isBonded;

  const _UiBluetoothDevice({
    required this.id,
    required this.name,
    required this.isKtm,
    required this.rssi,
    this.bleDevice,
    this.bondedDevice,
    this.isBonded = false,
  });
}

/// Help Step Item
class _HelpStepItem extends StatelessWidget {
  final String step;
  final String title;
  final String description;

  const _HelpStepItem({
    required this.step,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: KtmTheme.orange,
          ),
          child: Center(
            child: Text(
              step,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: const TextStyle(fontSize: 11, color: Colors.white70, height: 1.3),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
