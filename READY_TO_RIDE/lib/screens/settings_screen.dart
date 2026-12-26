// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../models/app_models.dart';
import '../screens/bluetooth_screen.dart';
import '../screens/diagnostics_screen.dart';
import '../screens/garage_screen.dart';
import '../screens/vehicle_telemetry_screen.dart';
import '../models/app_version_model.dart';
import '../services/app_permission_service.dart';
import '../services/app_update_service.dart';
import '../widgets/optional_update_banner.dart';
import '../theme/ktm_theme.dart';
import '../utils/file_io_helper.dart';
import '../widgets/ktm_card.dart';
import '../services/auth_service.dart';
import '../services/entitlement_service.dart';
import '../services/telemetry_service.dart';
import '../screens/subscription_screen.dart';

/// KTM RIDE • Main Settings Screen
/// Clean 9-Section Architecture with modular detail screens
class SettingsScreen extends StatelessWidget {
  final VoidCallback? onBack;
  const SettingsScreen({super.key, this.onBack});

  static Widget buildBikeImage(String model) => AccountSettingsScreen.buildBikeImage(model);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else {
              onBack?.call();
            }
          },
        ),
        title: const Text(
          'ACCOUNT & SETTINGS',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
          ),
        ),
        backgroundColor: KtmTheme.background,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        children: [
          // THEME & DISPLAY
          _sectionHeader('THEME & DISPLAY'),
          _settingsNavigationTile(
            context: context,
            icon: Icons.palette_outlined,
            title: 'Theme & Display',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AppearanceSettingsScreen()),
              );
            },
          ),
          const SizedBox(height: 12),

          // BIKE & RIDING
          _sectionHeader('BIKE & RIDING'),
          _settingsNavigationTile(
            context: context,
            icon: Icons.bluetooth_searching_rounded,
            title: 'Bluetooth & TFT Connection',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const BikeConnectivityScreen()),
              );
            },
          ),
          _settingsNavigationTile(
            context: context,
            icon: Icons.mic_none_rounded,
            title: 'Voice Assistant',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const VoiceAssistantSettingsScreen()),
              );
            },
          ),
          _settingsNavigationTile(
            context: context,
            icon: Icons.alt_route_rounded,
            title: 'GPS & Ride Recording',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const RidePreferencesScreen()),
              );
            },
          ),
          _settingsNavigationTile(
            context: context,
            icon: Icons.speed_rounded,
            title: 'Units & Measurements',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AppPreferencesScreen()),
              );
            },
          ),
          _settingsNavigationTile(
            context: context,
            icon: Icons.vibration_rounded,
            title: 'Sound & Haptic Feedback',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AppPreferencesScreen()),
              );
            },
          ),
          const SizedBox(height: 12),

          // EXPENSES
          _sectionHeader('EXPENSES'),
          _settingsNavigationTile(
            context: context,
            icon: Icons.account_balance_wallet_outlined,
            title: 'Expenses & Fuel Preferences',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CostsPreferencesScreen()),
              );
            },
          ),
          const SizedBox(height: 12),

          // DATA & BACKUP
          _sectionHeader('DATA & BACKUP'),
          _settingsNavigationTile(
            context: context,
            icon: Icons.archive_outlined,
            title: 'Full Backup & Restore',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DataBackupScreen()),
              );
            },
          ),
          const SizedBox(height: 12),

          // ACCOUNT
          _sectionHeader('ACCOUNT'),
          _settingsNavigationTile(
            context: context,
            icon: Icons.person_outline_rounded,
            title: 'Profile & Rider Account',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AccountSettingsScreen()),
              );
            },
          ),
          _settingsNavigationTile(
            context: context,
            icon: Icons.security_rounded,
            title: 'Permissions',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PermissionHealthScreen()),
              );
            },
          ),
          ListenableBuilder(
            listenable: EntitlementService.instance,
            builder: (context, _) {
              final isAdFree = EntitlementService.instance.isAdFree;
              return _settingsNavigationTile(
                context: context,
                icon: Icons.workspace_premium_outlined,
                title: 'Ad-Free Subscription',
                subtitle: isAdFree ? 'Active' : 'Optional • Manage or Restore via Google Play',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
                  );
                },
              );
            },
          ),
          _settingsNavigationTile(
            context: context,
            icon: Icons.logout_rounded,
            title: 'Sign Out of Account',
            onTap: () => showSignOutConfirmationDialog(context),
          ),
          _settingsNavigationTile(
            context: context,
            icon: Icons.delete_forever_rounded,
            title: 'Delete Account',
            onTap: () => showDeleteAccountDialog(context),
          ),
          const SizedBox(height: 12),

          // ABOUT
          _sectionHeader('ABOUT'),
          _settingsNavigationTile(
            context: context,
            icon: Icons.info_outline_rounded,
            title: 'About App',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AboutKtmRideScreen()),
              );
            },
          ),
          const SizedBox(height: 8),

          _settingsNavigationTile(
            context: context,
            icon: Icons.system_update_rounded,
            title: 'Check for Updates',
            onTap: () async {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Checking Google Play for application updates...'),
                  duration: Duration(seconds: 2),
                ),
              );
              final status = await AppUpdateService.instance.checkUpdateStatus(forceRefresh: true);
              if (context.mounted) {
                if (status == AppUpdateStatus.upToDate) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('READY TO NAVIGATE is up to date.')),
                  );
                } else if (status == AppUpdateStatus.optionalUpdateAvailable) {
                  AppUpdateService.instance.startUpdateFlow();
                }
              }
            },
          ),
          const SizedBox(height: 8),

          _TelemetryConsentCard(accent: Theme.of(context).primaryColor),
          const SizedBox(height: 8),

          _settingsNavigationTile(
            context: context,
            icon: Icons.analytics_outlined,
            title: 'Diagnostics & Logs',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DiagnosticsScreen(initialTab: 2)),
              );
            },
          ),
          const SizedBox(height: 8),

          _settingsNavigationTile(
            context: context,
            icon: Icons.troubleshoot_rounded,
            title: 'Diagnostics & Support',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DiagnosticsScreen(initialTab: 0)),
              );
            },
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  static void showSignOutConfirmationDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141416),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Colors.white12),
        ),
        title: const Row(
          children: [
            Icon(Icons.logout_rounded, color: Colors.redAccent, size: 22),
            SizedBox(width: 10),
            Text(
              'Sign Out',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        content: const Text(
          'Are you sure you want to sign out from your Google account?\n\nYour motorcycle garage, offline places, and expense logs will remain safely saved on your device.',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 13,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'CANCEL',
              style: TextStyle(color: Colors.white60, fontWeight: FontWeight.bold),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFB71C1C),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              elevation: 0,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              Navigator.of(context).popUntil((route) => route.isFirst);
              await AuthService.instance.signOut();
            },
            child: const Text(
              'SIGN OUT',
              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> showDeleteAccountDialog(
    BuildContext context, {
    AuthService? authService,
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DeleteAccountDialog(
        parentContext: context,
        authService: authService,
      ),
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 8, left: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: KtmTheme.textSecondary,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _settingsNavigationTile({
    required BuildContext context,
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    final accent = Theme.of(context).primaryColor;
    final hasSubtitle = subtitle != null && subtitle.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: KtmTheme.card,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: BoxConstraints(minHeight: hasSubtitle ? 64 : 56),
            padding: EdgeInsets.symmetric(
              horizontal: 14,
              vertical: hasSubtitle ? 10 : 8,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.05),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: accent, size: 19),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: hasSubtitle
                      ? Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: 0.2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: const TextStyle(
                                fontSize: 11,
                                color: KtmTheme.textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        )
                      : Text(
                          title,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            letterSpacing: 0.2,
                          ),
                        ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white30,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// DETAIL SCREEN 1: APPEARANCE & CUSTOM THEME SYSTEM
// ============================================================================
class AppearanceSettingsScreen extends StatefulWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  State<AppearanceSettingsScreen> createState() => _AppearanceSettingsScreenState();
}

class _AppearanceSettingsScreenState extends State<AppearanceSettingsScreen> {
  late Color _previewColor;

  @override
  void initState() {
    super.initState();
    final current = Provider.of<AppStateProvider>(context, listen: false).accentColor;
    _previewColor = current;
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final activeAccent = Theme.of(context).primaryColor;

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        title: const Text('THEME & DISPLAY'),
        backgroundColor: KtmTheme.background,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        children: [
          // Live Component Preview Box (Requested in spec)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: KtmTheme.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _previewColor.withValues(alpha: 0.5), width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: _previewColor.withValues(alpha: 0.2),
                  blurRadius: 16,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'LIVE PREVIEW',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 1.1,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: _previewColor,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        KtmTheme.getThemeNameForColor(_previewColor),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: _previewColor.computeLuminance() > 0.4 ? Colors.black : Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // Mock App Bar / Tab sample
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: KtmTheme.background,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.two_wheeler_rounded,
                        color: state.hasRegisteredBike ? _previewColor : Colors.white38,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          state.hasRegisteredBike
                              ? state.activeBike.model.toUpperCase()
                              : 'No Motorcycle Registered',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                            color: state.hasRegisteredBike ? Colors.white : Colors.white54,
                          ),
                        ),
                      ),
                      if (state.hasRegisteredBike) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: _previewColor.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'ACTIVE',
                            style: TextStyle(color: _previewColor, fontSize: 9, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Racing Accent Presets
          const Text(
            'RACING ACCENT PRESETS',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: KtmTheme.presets.entries.map((entry) {
              final isSelected = entry.value.toARGB32() == _previewColor.toARGB32();
              return InkWell(
                onTap: () async {
                  setState(() {
                    _previewColor = entry.value;
                  });
                  await state.setAccentColor(entry.value);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Theme accent set to ${entry.key}')),
                    );
                  }
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: KtmTheme.card,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected ? entry.value : Colors.white12,
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: entry.value,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        entry.key,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                          color: isSelected ? Colors.white : KtmTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 22),

          // Display Mode
          const Text(
            'DISPLAY MODE',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1),
          ),
          const SizedBox(height: 10),
          KtmCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                RadioListTile<ThemeMode>(
                  title: const Text('High-Contrast KTM Dark (Recommended)', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                  subtitle: const Text('True OLED blacks for battery savings and high sunlight legibility', style: TextStyle(color: KtmTheme.textSecondary, fontSize: 11)),
                  value: ThemeMode.dark,
                  groupValue: state.displayMode,
                  activeColor: activeAccent,
                  onChanged: (mode) {
                    if (mode != null) state.setDisplayMode(mode);
                  },
                ),
                const Divider(color: Colors.white10),
                RadioListTile<ThemeMode>(
                  title: const Text('System Dynamic', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                  subtitle: const Text('Follows Android system dark mode schedule', style: TextStyle(color: KtmTheme.textSecondary, fontSize: 11)),
                  value: ThemeMode.system,
                  groupValue: state.displayMode,
                  activeColor: activeAccent,
                  onChanged: (mode) {
                    if (mode != null) state.setDisplayMode(mode);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

// ============================================================================
// DETAIL SCREEN 2: PERMISSION HEALTH DASHBOARD
// ============================================================================
class PermissionHealthScreen extends StatefulWidget {
  const PermissionHealthScreen({super.key});

  @override
  State<PermissionHealthScreen> createState() => _PermissionHealthScreenState();
}

class _PermissionHealthScreenState extends State<PermissionHealthScreen> {
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    await Provider.of<AppStateProvider>(context, listen: false).refreshPermissionHealth();
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final health = state.permissionHealth;
    final accent = Theme.of(context).primaryColor;

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        title: const Text('PERMISSION HEALTH'),
        backgroundColor: KtmTheme.background,
        actions: [
          IconButton(
            icon: _loading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.refresh_rounded),
            onPressed: _refresh,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: KtmTheme.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: const Text(
              'Manage system permissions required for motorcycle connectivity, live turn-by-turn navigation, and service notifications.',
              style: TextStyle(fontSize: 11, color: KtmTheme.textSecondary, height: 1.4),
            ),
          ),
          const SizedBox(height: 18),

          _permRow(
            title: 'Bluetooth & Nearby Devices',
            description: 'Connects to motorcycle display to show live navigation updates',
            isGood: (health['bluetooth'] ?? false) || (health['nearby_devices'] ?? false),
            actionLabel: 'Manage',
            onAction: () => state.openBluetoothSettings(),
          ),
          _permRow(
            title: 'GPS Location',
            description: 'Accurate speed, distance calculation & route tracking',
            isGood: health['location'] ?? false,
            actionLabel: 'Settings',
            onAction: () => state.openLocationSettings(),
          ),
          _permRow(
            title: 'Background Location',
            description: 'Allows automatic ride tracking when phone screen is locked',
            isGood: health['background_location'] ?? false,
            actionLabel: 'Configure',
            onAction: () => state.openAppDetailsSettings(),
          ),
          _permRow(
            title: 'Motorcycle Screen Sync',
            description: 'Syncs turn instructions from Google Maps onto your motorcycle display',
            isGood: health['notification_access'] ?? false,
            actionLabel: 'Authorize',
            onAction: () => AppPermissionService().showNotificationListenerConsentDialog(
              context,
              onConsentGranted: () => state.openNotificationSettings(),
            ),
          ),
          _permRow(
            title: 'Rider Notifications & Alerts',
            description: 'Displays turn cues, safety notices, and service reminders',
            isGood: health['notification_permission'] ?? false,
            actionLabel: 'Enable',
            onAction: () => AppPermissionService().requestNotificationPermission(
              context: context,
              onGranted: _refresh,
            ),
          ),
          _permRow(
            title: 'Battery Optimization Exemption',
            description: 'Prevents Android OS from killing background GPS during rides',
            isGood: health['battery_optimization'] ?? false,
            actionLabel: 'Check',
            onAction: () => state.openBatteryOptimizationSettings(),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: const Icon(Icons.settings_applications_rounded),
            label: const Text('OPEN ANDROID APP SETTINGS', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
            onPressed: () => state.openAppDetailsSettings(),
          ),
        ],
      ),
    );
  }

  Widget _permRow({
    required String title,
    required String description,
    required bool isGood,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: KtmTheme.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isGood ? KtmTheme.success.withValues(alpha: 0.3) : KtmTheme.warning.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            isGood ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
            color: isGood ? KtmTheme.success : KtmTheme.warning,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 2),
                Text(description, style: const TextStyle(fontSize: 10, color: KtmTheme.textSecondary)),
              ],
            ),
          ),
          TextButton(
            onPressed: onAction,
            child: Text(actionLabel, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// DETAIL SCREEN 3: APP PREFERENCES (UNITS, SOUND, HAPTICS)
// ============================================================================
class AppPreferencesScreen extends StatelessWidget {
  const AppPreferencesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final accent = Theme.of(context).primaryColor;

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        title: const Text('UNITS & PREFERENCES'),
        backgroundColor: KtmTheme.background,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        children: [
          _header('SPEEDOMETER & DISTANCE UNITS'),
          KtmCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                RadioListTile<String>(
                  title: const Text('Metric (km/h & Kilometers)', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                  subtitle: const Text('Standard for India, Europe & international racing', style: TextStyle(color: KtmTheme.textSecondary, fontSize: 11)),
                  value: 'km/h',
                  groupValue: state.speedUnit,
                  activeColor: accent,
                  onChanged: (v) {
                    if (v != null) state.setSpeedUnit(v);
                  },
                ),
                const Divider(color: Colors.white10),
                RadioListTile<String>(
                  title: const Text('Imperial (mph & Miles)', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                  subtitle: const Text('US / UK highway format', style: TextStyle(color: KtmTheme.textSecondary, fontSize: 11)),
                  value: 'mph',
                  groupValue: state.speedUnit,
                  activeColor: accent,
                  onChanged: (v) {
                    if (v != null) state.setSpeedUnit(v);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          _header('TEMPERATURE UNITS'),
          KtmCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => state.setTempUnit('°C'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: state.tempUnit == '°C' ? accent.withValues(alpha: 0.2) : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: state.tempUnit == '°C' ? accent : Colors.white12),
                      ),
                      child: Center(
                        child: Text(
                          'Celsius (°C)',
                          style: TextStyle(
                            color: state.tempUnit == '°C' ? accent : Colors.white70,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: () => state.setTempUnit('°F'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: state.tempUnit == '°F' ? accent.withValues(alpha: 0.2) : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: state.tempUnit == '°F' ? accent : Colors.white12),
                      ),
                      child: Center(
                        child: Text(
                          'Fahrenheit (°F)',
                          style: TextStyle(
                            color: state.tempUnit == '°F' ? accent : Colors.white70,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          _header('ALERTS & FEEDBACK'),
          KtmCard(
            padding: const EdgeInsets.all(6),
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Sound Alerts', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                  subtitle: const Text('Audible prompt when approaching turn maneuvers', style: TextStyle(color: KtmTheme.textSecondary, fontSize: 11)),
                  value: state.soundAlertsEnabled,
                  activeColor: accent,
                  onChanged: (val) => state.setSoundAlerts(val),
                ),
                const Divider(color: Colors.white10),
                SwitchListTile(
                  title: const Text('Haptic Vibration', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                  subtitle: const Text('Vibration pulse for critical alerts and connection state', style: TextStyle(color: KtmTheme.textSecondary, fontSize: 11)),
                  value: state.hapticsEnabled,
                  activeColor: accent,
                  onChanged: (val) => state.setHaptics(val),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 4),
      child: Text(
        text,
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1),
      ),
    );
  }
}

// ============================================================================
// DETAIL SCREEN 4: BIKE & CONNECTIVITY
// ============================================================================
class BikeConnectivityScreen extends StatelessWidget {
  const BikeConnectivityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final accent = Theme.of(context).primaryColor;
    final bike = state.activeBike;

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        title: const Text('BIKE & CONNECTIVITY'),
        backgroundColor: KtmTheme.background,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        children: [
          // Active bike summary
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: KtmTheme.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: state.isBluetoothConnected ? KtmTheme.success.withValues(alpha: 0.4) : Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        bike.model,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: state.isBluetoothConnected ? KtmTheme.success.withValues(alpha: 0.15) : Colors.white10,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        state.isBluetoothConnected ? 'CONNECTED' : 'DISCONNECTED',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: state.isBluetoothConnected ? KtmTheme.success : KtmTheme.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '"${bike.nickname}" • ODO: ${bike.odometer} km',
                  style: const TextStyle(fontSize: 12, color: KtmTheme.textSecondary),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.bluetooth_audio_rounded, size: 18),
                  label: const Text('OPEN BLUETOOTH MANAGER', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11)),
                  onPressed: () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const BluetoothScreen()));
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Pairing Guide
          const Text(
            'KTM MY RIDE PAIRING GUIDE',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1),
          ),
          const SizedBox(height: 10),
          KtmCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                _StepItem('1', 'Turn on motorcycle ignition key to illuminate the TFT display.'),
                _StepItem('2', 'Use handlebar switch to navigate to: SETTINGS > KTM MY RIDE > PAIRING > PHONE.'),
                _StepItem('3', 'Select PAIRING. Ensure Bluetooth is visible on your dashboard.'),
                _StepItem('4', 'Pair the motorcycle in Android Bluetooth Settings (passkey "000000" if prompted).'),
                _StepItem('5', 'Return to KTM RIDE and tap Connect to start authenticated BCCU communication.'),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Link to Advanced Diagnostics
          KtmCard(
            padding: const EdgeInsets.all(14),
            child: InkWell(
              onTap: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AdvancedDiagnosticsScreen()));
              },
              child: Row(
                children: [
                  Icon(Icons.developer_mode_rounded, color: accent),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text('Connection & Display Diagnostics', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                        SizedBox(height: 2),
                        Text('Check motorcycle pairing and display sync status', style: TextStyle(color: KtmTheme.textSecondary, fontSize: 11)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Colors.white30),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Link to Experimental Vehicle Telemetry Prototype
          KtmCard(
            padding: const EdgeInsets.all(14),
            child: InkWell(
              onTap: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const VehicleTelemetryScreen()));
              },
              child: Row(
                children: [
                  Icon(Icons.sensors_rounded, color: accent),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text('Vehicle Telemetry – Experimental', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                        SizedBox(height: 2),
                        Text('Investigate automatic Bluetooth vehicle telemetry & OBD requirements', style: TextStyle(color: KtmTheme.textSecondary, fontSize: 11)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Colors.white30),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepItem extends StatelessWidget {
  final String num;
  final String text;
  const _StepItem(this.num, this.text);

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).primaryColor;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(num, style: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 11, color: Colors.white70, height: 1.4)),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// DETAIL SCREEN 5: ADVANCED DIAGNOSTICS (SEPARATED FROM USER SETTINGS)
// ============================================================================
class AdvancedDiagnosticsScreen extends StatelessWidget {
  const AdvancedDiagnosticsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final accent = Theme.of(context).primaryColor;

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        title: const Text('MOTORCYCLE CONNECTION DIAGNOSTICS'),
        backgroundColor: KtmTheme.background,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: KtmTheme.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('MOTORCYCLE DASHBOARD LINK', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white)),
                const SizedBox(height: 8),
                _diagItem('Motorcycle State', state.bccuState),
                _diagItem('Connected Device', state.connectedDeviceName),
                _diagItem('Display Authentication', state.isBccuAuthenticated ? 'Active & Secure' : 'Waiting for connection'),
                _diagItem('Navigation Display Sync', state.navigationData.navigationActive ? 'Active' : 'Standby'),
              ],
            ),
          ),
          const SizedBox(height: 16),

          const Text('DISPLAY COMMUNICATION STATUS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: KtmTheme.card, borderRadius: BorderRadius.circular(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _featureStatusRow('Maneuver Arrow Symbols', state.navigationData.navigationActive ? 'Dispatched' : 'Ready'),
                _featureStatusRow('Distance & Unit Counter', state.navigationData.navigationActive ? 'Live Sync' : 'Ready'),
                _featureStatusRow('Street & Road Name', state.navigationData.navigationActive ? 'Active' : 'Ready'),
                _featureStatusRow('Rider Welcome Greeting', state.isBccuAuthenticated ? 'Delivered' : 'Pending'),
              ],
            ),
          ),
          const SizedBox(height: 16),

          const Text('RECENT DIAGNOSTIC EVENTS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1)),
          const SizedBox(height: 8),
          Container(
            height: 260,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: state.diagnosticLogs.isEmpty
                ? const Center(child: Text('No diagnostic events recorded yet', style: TextStyle(color: Colors.white30, fontSize: 11)))
                : ListView.builder(
                    itemCount: state.diagnosticLogs.length,
                    itemBuilder: (ctx, i) {
                      final log = state.diagnosticLogs[i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '[${log.level}] ${log.message}',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10,
                            color: log.level == 'ERROR' ? KtmTheme.danger : (log.level == 'WARN' ? KtmTheme.warning : accent),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  static Widget _featureStatusRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 11, color: Colors.white70),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF00E676)),
          ),
        ],
      ),
    );
  }

  static Widget _diagItem(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(width: 130, child: Text(label, style: const TextStyle(fontSize: 11, color: KtmTheme.textSecondary))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white))),
        ],
      ),
    );
  }
}

// ============================================================================
// DETAIL SCREEN 6: RIDE PREFERENCES
// ============================================================================
class RidePreferencesScreen extends StatelessWidget {
  const RidePreferencesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final accent = Theme.of(context).primaryColor;

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        title: const Text('RIDE PREFERENCES'),
        backgroundColor: KtmTheme.background,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        children: [
          KtmCard(
            padding: const EdgeInsets.all(6),
            child: SwitchListTile(
              title: const Text('Automatic Ride Recording', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
              subtitle: const Text('Auto-starts when motorcycle BLE is connected and GPS speed > threshold', style: TextStyle(color: KtmTheme.textSecondary, fontSize: 11)),
              value: state.autoRideRecording,
              activeColor: accent,
              onChanged: (val) => state.setAutoRideRecording(val),
            ),
          ),
          const SizedBox(height: 18),

          const Text('MINIMUM SPEED THRESHOLD', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1)),
          const SizedBox(height: 8),
          KtmCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Trigger Speed: ${state.minSpeedThresholdKmh.toInt()} km/h',
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Prevents stationary jitter or traffic stops from generating phantom rides',
                  style: TextStyle(color: KtmTheme.textSecondary, fontSize: 11),
                ),
                Slider(
                  value: state.minSpeedThresholdKmh,
                  min: 5,
                  max: 30,
                  divisions: 5,
                  activeColor: accent,
                  label: '${state.minSpeedThresholdKmh.toInt()} km/h',
                  onChanged: (val) => state.setMinSpeedThreshold(val),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          const Text('AUTO-STOP DELAY (IDLE TIMEOUT)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1)),
          const SizedBox(height: 8),
          KtmCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${state.autoStopDelayMinutes} minutes of standstill', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 2),
                      const Text('Finalizes ride record after stop', style: TextStyle(color: KtmTheme.textSecondary, fontSize: 11)),
                    ],
                  ),
                ),
                DropdownButton<int>(
                  value: state.autoStopDelayMinutes,
                  dropdownColor: KtmTheme.cardElevated,
                  items: const [
                    DropdownMenuItem(value: 3, child: Text('3 mins', style: TextStyle(color: Colors.white))),
                    DropdownMenuItem(value: 5, child: Text('5 mins', style: TextStyle(color: Colors.white))),
                    DropdownMenuItem(value: 10, child: Text('10 mins', style: TextStyle(color: Colors.white))),
                  ],
                  onChanged: (val) {
                    if (val != null) state.setAutoStopDelayMinutes(val);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// DETAIL SCREEN 7: COSTS & MAINTENANCE PREFERENCES
// ============================================================================
class CostsPreferencesScreen extends StatelessWidget {
  const CostsPreferencesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final accent = Theme.of(context).primaryColor;

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        title: const Text('EXPENSES & FUEL PREFERENCES'),
        backgroundColor: KtmTheme.background,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        children: [
          const Text('CURRENCY SYMBOL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1)),
          const SizedBox(height: 8),
          KtmCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: ['₹', '\$', '€', '£'].map((sym) {
                final isSelected = state.currencySymbol == sym;
                return InkWell(
                  onTap: () => state.setCurrencySymbol(sym),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: isSelected ? accent.withValues(alpha: 0.2) : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: isSelected ? accent : Colors.white12),
                    ),
                    child: Text(
                      sym,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: isSelected ? accent : Colors.white70,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 20),

          const Text('MILEAGE CALCULATION SPECIFICATION', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1)),
          const SizedBox(height: 8),
          KtmCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  'Full-Tank to Full-Tank Algorithm',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                SizedBox(height: 6),
                Text(
                  'KTM RIDE computes true motorcycle fuel economy by taking delta kilometers divided by fuel litres between consecutive full-tank refills. Partial refills contribute to monthly cost totals without corrupting mileage accuracy.',
                  style: TextStyle(fontSize: 11, color: KtmTheme.textSecondary, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          const Text('SERVICE REMINDER ADVANCE WARNING', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1)),
          const SizedBox(height: 8),
          KtmCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Advance Warning Distance',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Alerts you ${state.reminderThresholdKm} km before next service',
                            style: const TextStyle(fontSize: 11, color: KtmTheme.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: () => _showEditKmDialog(context, state),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: KtmTheme.background,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: accent, width: 1.2),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${state.reminderThresholdKm} km',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: accent),
                            ),
                            const SizedBox(width: 6),
                            Icon(Icons.edit_outlined, size: 14, color: accent),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [250, 300, 500, 1000].map((preset) {
                    final isSel = state.reminderThresholdKm == preset;
                    return InkWell(
                      onTap: () => state.setReminderThreshold(preset),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: isSel ? accent.withValues(alpha: 0.15) : KtmTheme.background,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: isSel ? accent : Colors.white12,
                          ),
                        ),
                        child: Text(
                          '$preset km',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: isSel ? FontWeight.w900 : FontWeight.w600,
                            color: isSel ? accent : KtmTheme.textSecondary,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showEditKmDialog(BuildContext context, AppStateProvider state) {
    final controller = TextEditingController(text: state.reminderThresholdKm.toString());
    final accent = Theme.of(context).primaryColor;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141416),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: accent.withValues(alpha: 0.5), width: 1),
        ),
        title: const Text(
          'SERVICE WARNING DISTANCE',
          style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 1.1),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter custom advance warning distance in kilometers:',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900),
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFF0B0B0C),
                suffixText: 'km',
                suffixStyle: TextStyle(color: accent, fontWeight: FontWeight.bold),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: accent, width: 1.5)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCEL', style: TextStyle(color: Colors.white54, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              final val = int.tryParse(controller.text.trim());
              if (val != null && val > 0) {
                state.setReminderThreshold(val);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Advance warning set to $val km')),
                );
              }
            },
            child: const Text('SAVE', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// DETAIL SCREEN 8: DATA EXPORT & LOCAL BACKUP
// ============================================================================
class DataBackupScreen extends StatelessWidget {
  const DataBackupScreen({super.key});

  void _executeImport(
    BuildContext context,
    AppStateProvider state,
    String content, {
    required BackupImportMode mode,
    String? filePrefix,
  }) {
    try {
      final result = state.importDatasetFromJson(content, mode: mode);
      final placesCount = result['savedPlaces'] ?? 0;
      final placesSuffix = placesCount > 0 ? ', $placesCount saved places' : '';
      final modeLabel = mode == BackupImportMode.overwrite ? 'Clean replaced' : 'Restored';
      final prefix = filePrefix != null ? '$filePrefix: ' : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$prefix$modeLabel ${result['rides']} rides, ${result['fuel']} fuel logs, ${result['expenses']} expenses$placesSuffix!',
          ),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to parse JSON: $e')),
      );
    }
  }

  void _showOverwriteConfirmationDialog({
    required BuildContext context,
    required VoidCallback onConfirm,
  }) {
    showDialog(
      context: context,
      builder: (confirmCtx) => AlertDialog(
        backgroundColor: const Color(0xFF141416),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Colors.redAccent, width: 1.2),
        ),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 22),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Confirm Clean Replace',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white),
              ),
            ),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to clean replace your data? Existing records in matching categories will be permanently replaced with the imported backup.\n\nBLE pairing and hardware keys will remain safe.',
              style: TextStyle(fontSize: 12, color: KtmTheme.textSecondary, height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(confirmCtx).pop(),
            child: const Text('CANCEL', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.of(confirmCtx).pop();
              onConfirm();
            },
            child: const Text('CONFIRM OVERWRITE', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showPasteImportDialog(BuildContext context, AppStateProvider state) {
    final controller = TextEditingController();
    BackupImportMode selectedMode = BackupImportMode.merge;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF141416),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: KtmTheme.orange.withValues(alpha: 0.5), width: 1.2),
          ),
          title: Row(
            children: [
              Icon(Icons.file_upload_rounded, color: KtmTheme.orange, size: 22),
              const SizedBox(width: 10),
              const Text(
                'Paste JSON Dataset',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Paste your previously exported JSON ride or expense backup below:',
                  style: TextStyle(fontSize: 12, color: KtmTheme.textSecondary),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  maxLines: 6,
                  style: const TextStyle(fontSize: 12, fontFamily: 'monospace', color: Colors.white),
                  decoration: InputDecoration(
                    hintText: '{\n  "rides": [...],\n  "fuel": [...]\n}',
                    hintStyle: const TextStyle(color: Colors.white30, fontSize: 11),
                    filled: true,
                    fillColor: const Color(0xFF0B0B0C),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Colors.white12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: KtmTheme.orange),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'RESTORE MODE',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1),
                ),
                const SizedBox(height: 6),
                RadioListTile<BackupImportMode>(
                  value: BackupImportMode.merge,
                  groupValue: selectedMode,
                  activeColor: KtmTheme.orange,
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Merge with Existing (Safe)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
                  subtitle: const Text('Preserves existing records, adds new items, avoids duplicates.', style: TextStyle(fontSize: 10, color: Colors.white54)),
                  onChanged: (val) => setDialogState(() => selectedMode = val ?? BackupImportMode.merge),
                ),
                RadioListTile<BackupImportMode>(
                  value: BackupImportMode.overwrite,
                  groupValue: selectedMode,
                  activeColor: Colors.redAccent,
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Clean Replace / Overwrite', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
                  subtitle: const Text('Replaces existing data for categories present in backup.', style: TextStyle(fontSize: 10, color: Colors.white54)),
                  onChanged: (val) => setDialogState(() => selectedMode = val ?? BackupImportMode.overwrite),
                ),
                if (selectedMode == BackupImportMode.overwrite)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 18),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Warning: Existing records in matching categories will be replaced! BLE credentials remain safe.',
                            style: TextStyle(fontSize: 10, color: Colors.white70),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('CANCEL', style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: selectedMode == BackupImportMode.overwrite ? Colors.redAccent : KtmTheme.orange,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                final text = controller.text.trim();
                if (text.isEmpty) return;
                if (selectedMode == BackupImportMode.overwrite) {
                  _showOverwriteConfirmationDialog(
                    context: context,
                    onConfirm: () {
                      Navigator.of(ctx).pop();
                      _executeImport(context, state, text, mode: BackupImportMode.overwrite);
                    },
                  );
                } else {
                  Navigator.of(ctx).pop();
                  _executeImport(context, state, text, mode: BackupImportMode.merge);
                }
              },
              child: const Text('RESTORE DATA', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  void _handleUploadFile(BuildContext context, AppStateProvider state) {
    pickAndReadFile((filename, content) {
      BackupImportMode selectedMode = BackupImportMode.merge;
      showDialog(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            backgroundColor: const Color(0xFF141416),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: KtmTheme.orange.withValues(alpha: 0.5), width: 1.2),
            ),
            title: Row(
              children: [
                Icon(Icons.cloud_upload_rounded, color: KtmTheme.orange, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Restore from $filename',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Choose how to apply this backup file:',
                    style: TextStyle(fontSize: 12, color: KtmTheme.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  RadioListTile<BackupImportMode>(
                    value: BackupImportMode.merge,
                    groupValue: selectedMode,
                    activeColor: KtmTheme.orange,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Merge with Existing (Safe)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
                    subtitle: const Text('Preserves existing records, adds new items, avoids duplicates.', style: TextStyle(fontSize: 10, color: Colors.white54)),
                    onChanged: (val) => setDialogState(() => selectedMode = val ?? BackupImportMode.merge),
                  ),
                  RadioListTile<BackupImportMode>(
                    value: BackupImportMode.overwrite,
                    groupValue: selectedMode,
                    activeColor: Colors.redAccent,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Clean Replace / Overwrite', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
                    subtitle: const Text('Replaces existing data for categories present in backup.', style: TextStyle(fontSize: 10, color: Colors.white54)),
                    onChanged: (val) => setDialogState(() => selectedMode = val ?? BackupImportMode.overwrite),
                  ),
                  if (selectedMode == BackupImportMode.overwrite)
                    Container(
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Warning: Existing records in matching categories will be replaced! BLE credentials remain safe.',
                              style: TextStyle(fontSize: 10, color: Colors.white70),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('CANCEL', style: TextStyle(color: Colors.white54)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: selectedMode == BackupImportMode.overwrite ? Colors.redAccent : KtmTheme.orange,
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  if (selectedMode == BackupImportMode.overwrite) {
                    _showOverwriteConfirmationDialog(
                      context: context,
                      onConfirm: () {
                        Navigator.of(ctx).pop();
                        _executeImport(context, state, content, mode: BackupImportMode.overwrite, filePrefix: 'Uploaded $filename');
                      },
                    );
                  } else {
                    Navigator.of(ctx).pop();
                    _executeImport(context, state, content, mode: BackupImportMode.merge, filePrefix: 'Uploaded $filename');
                  }
                },
                child: const Text('RESTORE DATA', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final accent = Theme.of(context).primaryColor;
    final bytes = state.calculateLocalStorageBytes();

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        title: const Text('FULL BACKUP & RESTORE'),
        backgroundColor: KtmTheme.background,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        children: [
          // FULL BACKUP SECTION
          const Text('FULL APPLICATION BACKUP', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: KtmTheme.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(Icons.archive_rounded, color: accent, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Complete User Data Backup', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white)),
                          const SizedBox(height: 2),
                          Text('Complete your user data backup. (${(bytes / 1024).toStringAsFixed(2)} KB)', style: const TextStyle(fontSize: 11, color: KtmTheme.textSecondary)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('GENERATE FULL BACKUP (JSON)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                    onPressed: () {
                      final json = state.exportAllDataAsJson();
                      downloadFile('ktm_full_backup.json', json);
                      Clipboard.setData(ClipboardData(text: json));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Full backup generated & copied to clipboard!')),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: TextButton.icon(
                    icon: const Icon(Icons.copy_all_rounded, size: 16),
                    label: const Text('COPY JSON TO CLIPBOARD', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
                    style: TextButton.styleFrom(foregroundColor: Colors.white70),
                    onPressed: () {
                      final json = state.exportAllDataAsJson();
                      Clipboard.setData(ClipboardData(text: json));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Complete JSON backup copied to clipboard!')),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // RESTORE DATA SECTION
          const Text('RESTORE DATASET', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.1)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: KtmTheme.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: KtmTheme.orange.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: KtmTheme.orange.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(Icons.cloud_upload_rounded, color: KtmTheme.orange, size: 20),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Restore Previous Backup',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.file_upload_outlined, size: 16),
                        label: const Text('SELECT FILE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: KtmTheme.orange,
                          side: BorderSide(color: KtmTheme.orange.withValues(alpha: 0.7)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () => _handleUploadFile(context, state),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.paste_rounded, size: 16),
                        label: const Text('PASTE JSON', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white24),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () => _showPasteImportDialog(context, state),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

// ============================================================================
// DETAIL SCREEN 9: ACCOUNT & RIDER
// ============================================================================
class AccountSettingsScreen extends StatelessWidget {
  const AccountSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final accent = Theme.of(context).primaryColor;

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
        title: const Text(
          'PROFILE & ACCOUNT',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
          ),
        ),
        backgroundColor: KtmTheme.background,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        children: [
          // 1. Profile Header with App Logo & Rider Name
          Center(
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF141416),
                    shape: BoxShape.circle,
                    border: Border.all(color: accent, width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.25),
                        blurRadius: 16,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/images/ready_to_navigate_logo.png',
                      height: 52,
                      width: 52,
                      fit: BoxFit.cover,
                      errorBuilder: (ctx, err, stack) => Icon(
                        Icons.sports_motorsports_rounded,
                        color: accent,
                        size: 40,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  state.riderDisplayName.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => _showEditProfileDialog(context, state),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: accent.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.edit_outlined, size: 14, color: accent),
                        const SizedBox(width: 6),
                        Text(
                          'Edit Profile',
                          style: TextStyle(
                            color: accent,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // 2. Rider Information Section
          _buildSectionHeader('RIDER INFORMATION', null),
          KtmCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildInfoRow('Rider Name', state.riderDisplayName),
                if (AuthService.instance.userEmail != null) ...[
                  const Divider(color: Colors.white10, height: 20),
                  _buildInfoRow(
                    'Google Account',
                    AuthService.instance.userEmail!,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 28),

          // 3. My Garage Section
          _buildSectionHeader(
            'MY GARAGE',
            ElevatedButton.icon(
              onPressed: () => GarageScreen.showAddBikeDialog(context, state),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text(
                'ADD MOTORCYCLE',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.5),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                elevation: 0,
              ),
            ),
          ),
          const SizedBox(height: 6),

          // List of Motorcycles
          ...state.bikes.map((bike) {
            final isActive = bike.id == state.activeBike.id;
            return Container(
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF141416),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isActive ? accent : Colors.white12,
                  width: isActive ? 1.8 : 1.0,
                ),
                boxShadow: isActive
                    ? [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.2),
                          blurRadius: 12,
                          spreadRadius: 1,
                        ),
                      ]
                    : null,
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Row: Model & Nickname on left, Active Badge or Select on right
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                bike.model,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              if (bike.nickname.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  '"${bike.nickname}"',
                                  style: TextStyle(
                                    color: accent,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (isActive)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: accent,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.check_circle_rounded, color: Colors.white, size: 13),
                                SizedBox(width: 4),
                                Text(
                                  'ACTIVE BIKE',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          OutlinedButton(
                            onPressed: () {
                              state.setActiveBike(bike);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Switched active bike to ${bike.model}'),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: accent,
                              side: BorderSide(color: accent.withValues(alpha: 0.6)),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              'SELECT',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Bike Image (supports custom photo and stock fallback)
                    GarageScreen.buildBikeImage(bike, height: 110),
                    const SizedBox(height: 10),

                    // Footer Row: Odometer and Edit/Delete Actions
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.speed_rounded, size: 14, color: KtmTheme.textSecondary),
                          const SizedBox(width: 6),
                          Text(
                            '${bike.odometer} ${state.distanceUnit}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (bike.year.isNotEmpty) ...[
                            const SizedBox(width: 10),
                            const Text('•', style: TextStyle(color: KtmTheme.textSecondary, fontSize: 11)),
                            const SizedBox(width: 10),
                            Text(
                              bike.year,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const Spacer(),
                          // Edit Button
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => GarageScreen.showEditBikeDialog(context, state, bike),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.edit_outlined, size: 14, color: accent),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Edit',
                                    style: TextStyle(
                                      color: accent,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          // Delete Button
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _showDeleteConfirmationDialog(context, state, bike),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              child: Icon(Icons.delete_outline_rounded, size: 15, color: Colors.redAccent),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 16),

          // 4. Session & Authentication Section
          _buildSectionHeader('AUTHENTICATION & SESSION', null),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => SettingsScreen.showSignOutConfirmationDialog(context),
              icon: const Icon(Icons.logout_rounded, size: 18, color: Colors.white),
              label: const Text(
                'SIGN OUT',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFB71C1C),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('account_delete_button'),
              onPressed: () => SettingsScreen.showDeleteAccountDialog(context),
              icon: const Icon(Icons.delete_forever_rounded, size: 18, color: Colors.redAccent),
              label: const Text(
                'DELETE ACCOUNT',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                  color: Colors.redAccent,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.redAccent),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  static Widget _buildSectionHeader(String title, Widget? trailing) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: KtmTheme.textSecondary,
              letterSpacing: 1.2,
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  static Widget _buildInfoRow(String label, String value, {bool isMuted = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: KtmTheme.textSecondary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                value,
                maxLines: 1,
                softWrap: false,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isMuted ? Colors.white38 : Colors.white,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Public helper for testing and external consumers
  static Widget buildBikeImage(String model) => _buildBikeImage(model);

  static Widget _buildBikeImage(String model) {
    final lower = model.toLowerCase();
    String asset = 'assets/images/ktm_duke_160.webp';
    String fallback = 'assets/images/motorcycle_naked_sport.png';

    if (lower.contains('160')) {
      asset = 'assets/images/ktm_duke_160.webp';
      fallback = 'assets/images/motorcycle_naked_sport.png';
    } else if (lower.contains('200')) {
      asset = 'assets/images/duke_200_orange.webp';
      fallback = 'assets/images/motorcycle_naked_sport.png';
    } else if (lower.contains('250') && (lower.contains('adv') || lower.contains('adventure'))) {
      asset = 'assets/images/ktm_duke_250.webp';
      fallback = 'assets/images/motorcycle_adventure.png';
    } else if (lower.contains('250')) {
      asset = 'assets/images/duke_250_orange.webp';
      fallback = 'assets/images/motorcycle_naked_sport.png';
    } else if (lower.contains('390') && (lower.contains('adv') || lower.contains('adventure'))) {
      asset = 'assets/images/duke_390_orange.webp';
      fallback = 'assets/images/motorcycle_adventure.png';
    } else if (lower.contains('390')) {
      asset = 'assets/images/duke_390_orange.webp';
      fallback = 'assets/images/motorcycle_naked_sport.png';
    } else if (lower.contains('rc')) {
      asset = 'assets/images/ktm_duke_160.webp';
      fallback = 'assets/images/motorcycle_supersport.png';
    } else {
      asset = 'assets/images/ktm_duke_160.webp';
    }

    return Container(
      height: 100,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Center(
        child: Image.asset(
          asset,
          fit: BoxFit.contain,
          alignment: Alignment.center,
          errorBuilder: (ctx, err, stack) => Image.asset(
            fallback,
            fit: BoxFit.contain,
            alignment: Alignment.center,
          ),
        ),
      ),
    );
  }

  void _showEditProfileDialog(BuildContext context, AppStateProvider state) {
    final nameController = TextEditingController(text: state.riderName);
    final accent = Theme.of(context).primaryColor;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: KtmTheme.cardElevated,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Edit Profile', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('RIDER NAME', style: TextStyle(color: KtmTheme.textSecondary, fontSize: 10, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            TextField(
              controller: nameController,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Enter your name',
                hintStyle: const TextStyle(color: Colors.white38),
                focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: accent)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCEL', style: TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              await state.setRiderName(nameController.text);
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Profile updated successfully'), duration: Duration(seconds: 2)),
                );
              }
            },
            child: const Text('SAVE', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showDeleteConfirmationDialog(BuildContext context, AppStateProvider state, BikeProfile bike) {
    if (state.bikes.length <= 1) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: KtmTheme.cardElevated,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Cannot Remove Bike', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          content: const Text(
            'Your garage must contain at least one registered motorcycle.',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('OK', style: TextStyle(color: KtmTheme.orange, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: KtmTheme.cardElevated,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 22),
            SizedBox(width: 8),
            Text('Remove Bike?', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          'Are you sure you want to remove "${bike.nickname}" (${bike.model}) from your garage? This cannot be undone.',
          style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCEL', style: TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              state.deleteBike(bike.id);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Removed ${bike.model} from garage'), duration: const Duration(seconds: 2)),
              );
            },
            child: const Text('REMOVE', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}


// ============================================================================
// DETAIL SCREEN 10: ABOUT READY TO NAVIGATE & SUPPORT
// ============================================================================

/// Centralized editable configuration for the About screen
class AboutAppConfig {
  static const String appName = 'READY TO NAVIGATE';
  static const String appSubtitle = 'Complete Motorcycle Navigation & Companion App';
  static const String featureDescription = 'Smart Navigation • Bike Diagnostics • Voice Assistant • Maintenance';
  static const String appVersion = 'v1.0.0';
  static const String logoAssetPath = 'assets/images/ready_to_navigate_logo.png';
  static const String supportEmail = 'readytonavigatesupport@gmail.com';
  static const String websiteBaseUrl = 'https://ready-to-navigate.web.app';
  static const String privacyPolicyUrl = '$websiteBaseUrl/privacy';
  static const String accountDeletionUrl = '$websiteBaseUrl/delete-account';
  static const String termsUrl = '$websiteBaseUrl/terms';
  static const String supportWebUrl = '$websiteBaseUrl/support';
  static const String developerTitle = 'Development Team';
  static const String developerDescription =
      'Passionate about motorcycle companion engineering, high-precision telemetry, and distraction-free rider navigation.';
  static const String compatibilityNotice =
      'Designed for motorcycle riders, with compatibility depending on supported motorcycle models, hardware and firmware.';
  static const String legalDisclaimer =
      'READY TO NAVIGATE is an independent third-party application. It is not developed, owned, sponsored, endorsed or officially affiliated with KTM AG or its subsidiaries. All third-party trademarks belong to their respective owners.';
  static const String safetyDisclaimer =
      'Always ride responsibly. Never operate your phone or change app settings while riding. Keep your attention on the road.';
}

class _AboutSectionHeader extends StatelessWidget {
  final String title;
  const _AboutSectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 12,
            decoration: BoxDecoration(
              color: const Color(0xFFFF6600),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: KtmTheme.textSecondary,
              letterSpacing: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

class AboutKtmRideScreen extends StatelessWidget {
  const AboutKtmRideScreen({super.key});

  Future<void> _launchEmail(BuildContext context) async {
    final uri = Uri.parse('mailto:${AboutAppConfig.supportEmail}?subject=READY%20TO%20NAVIGATE%20App%20Support');
    bool launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}

    if (!launched && context.mounted) {
      await _copyEmail(context, showNotification: true);
    }
  }

  Future<void> _copyEmail(BuildContext context, {bool showNotification = true}) async {
    await Clipboard.setData(const ClipboardData(text: AboutAppConfig.supportEmail));
    if (context.mounted && showNotification) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF141416),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFFFF6600), width: 1),
          ),
          content: const Row(
            children: [
              Icon(Icons.mark_email_read_rounded, color: Color(0xFFFF6600), size: 20),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Support email copied: ${AboutAppConfig.supportEmail}',
                  style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).primaryColor;

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        title: const Text('ABOUT READY TO NAVIGATE'),
        backgroundColor: KtmTheme.background,
        elevation: 0,
      ),
      body: Stack(
        children: [
          // Subtle, premium logo background watermark
          Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: Opacity(
                  opacity: 0.045,
                  child: Image.asset(
                    AboutAppConfig.logoAssetPath,
                    width: 320,
                    height: 320,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          ),
          // Main Scrollable Content
          ListView(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            children: [
              // Primary Logo Display
              Center(
                child: Column(
                  children: [
                    Container(
                      width: 110,
                      height: 110,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: accent.withValues(alpha: 0.6), width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.3),
                            blurRadius: 20,
                            spreadRadius: 1,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: Image.asset(
                          AboutAppConfig.logoAssetPath,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      AboutAppConfig.appName,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        fontStyle: FontStyle.italic,
                        fontFamily: 'Barlow Condensed',
                        fontFamilyFallback: const ['Titillium Web', 'Rajdhani', 'Impact', 'sans-serif'],
                        color: Colors.white,
                        letterSpacing: 1.6,
                        shadows: [
                          Shadow(
                            color: accent.withValues(alpha: 0.4),
                            offset: const Offset(1.5, 1.5),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      AboutAppConfig.appVersion,
                      style: TextStyle(
                        fontSize: 11,
                        color: KtmTheme.textMuted,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const OptionalUpdateBanner(),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // SUPPORT & CONTACT Section
              const _AboutSectionHeader(title: 'SUPPORT & CONTACT'),
              Material(
                color: KtmTheme.card,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: accent.withValues(alpha: 0.3), width: 1),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: accent.withValues(alpha: 0.4), width: 1),
                            ),
                            child: Icon(Icons.alternate_email_rounded, color: accent, size: 22),
                          ),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Contact Support',
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                ),
                                SizedBox(height: 4),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    AboutAppConfig.supportEmail,
                                    maxLines: 1,
                                    softWrap: false,
                                    style: TextStyle(
                                      color: Color(0xFFFF6600),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Copy Email',
                            icon: const Icon(Icons.copy_rounded, color: Colors.white70, size: 20),
                            onPressed: () => _copyEmail(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Divider(color: Colors.white12, height: 1),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                padding: const EdgeInsets.symmetric(vertical: 10),
                              ),
                              icon: const Icon(Icons.copy_rounded, size: 16),
                              label: const Text('Copy Email', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                              onPressed: () => _copyEmail(context),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: accent,
                                foregroundColor: Colors.black,
                                elevation: 0,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                padding: const EdgeInsets.symmetric(vertical: 10),
                              ),
                              icon: const Icon(Icons.send_rounded, size: 16),
                              label: const Text('Email Now', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                              onPressed: () => _launchEmail(context),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // DEVELOPER INFORMATION Section
              const _AboutSectionHeader(title: 'DEVELOPER INFORMATION'),
              KtmCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.code_rounded, color: Colors.white70, size: 20),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AboutAppConfig.developerTitle,
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          SizedBox(height: 4),
                          Text(
                            AboutAppConfig.developerDescription,
                            style: TextStyle(fontSize: 11, color: Colors.white70, height: 1.45),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // PRODUCT COMPATIBILITY Section
              const _AboutSectionHeader(title: 'PRODUCT COMPATIBILITY'),
              KtmCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.two_wheeler_rounded, color: Colors.white70, size: 20),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Text(
                        AboutAppConfig.compatibilityNotice,
                        style: TextStyle(fontSize: 11, color: Colors.white70, height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),

              // LEGAL DISCLAIMER Section
              const _AboutSectionHeader(title: 'LEGAL DISCLAIMER'),
              KtmCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.shield_outlined, color: Colors.white70, size: 20),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Text(
                        AboutAppConfig.legalDisclaimer,
                        style: TextStyle(fontSize: 11, color: Colors.white70, height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),

              // SAFETY DISCLAIMER Section
              const _AboutSectionHeader(title: 'SAFETY DISCLAIMER'),
              KtmCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF6600).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.sports_motorsports_rounded, color: Color(0xFFFF6600), size: 20),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Text(
                        AboutAppConfig.safetyDisclaimer,
                        style: TextStyle(fontSize: 11, color: Colors.white70, height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
              const _AboutSectionHeader(title: 'PRIVACY & COMPLIANCE'),
              KtmCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Column(
                  children: [
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.privacy_tip_outlined, color: Colors.white70, size: 18),
                      title: const Text('Privacy Policy', style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                      trailing: const Icon(Icons.open_in_new_rounded, color: Colors.white54, size: 16),
                      onTap: () => launchUrl(Uri.parse(AboutAppConfig.privacyPolicyUrl), mode: LaunchMode.externalApplication),
                    ),
                    const Divider(height: 1, color: Colors.white10),
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.delete_outline_rounded, color: Colors.white70, size: 18),
                      title: const Text('Account & Data Deletion Policy', style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                      trailing: const Icon(Icons.open_in_new_rounded, color: Colors.white54, size: 16),
                      onTap: () => launchUrl(Uri.parse(AboutAppConfig.accountDeletionUrl), mode: LaunchMode.externalApplication),
                    ),
                    const Divider(height: 1, color: Colors.white10),
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.description_outlined, color: Colors.white70, size: 18),
                      title: const Text('Terms & Conditions', style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                      trailing: const Icon(Icons.open_in_new_rounded, color: Colors.white54, size: 16),
                      onTap: () => launchUrl(Uri.parse(AboutAppConfig.termsUrl), mode: LaunchMode.externalApplication),
                    ),
                    const Divider(height: 1, color: Colors.white10),
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.support_agent_rounded, color: Colors.white70, size: 18),
                      title: const Text('Support Website', style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                      trailing: const Icon(Icons.open_in_new_rounded, color: Colors.white54, size: 16),
                      onTap: () => launchUrl(Uri.parse(AboutAppConfig.supportWebUrl), mode: LaunchMode.externalApplication),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Footer
              const Center(
                child: Text(
                  '© 2026 ${AboutAppConfig.appName}. All rights reserved.',
                  style: TextStyle(fontSize: 10, color: Colors.white38),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// DETAIL SCREEN 11: READY TO NAVIGATE AI VOICE ASSISTANT
// ============================================================================
class VoiceAssistantSettingsScreen extends StatelessWidget {
  const VoiceAssistantSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final accent = Theme.of(context).primaryColor;
    final voice = state.voiceAssistant;

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
        title: const Text(
          'VOICE ASSISTANT',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
          ),
        ),
        backgroundColor: KtmTheme.background,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        children: [
          // Master Switch
          _header('AI VOICE ASSISTANT'),
          KtmCard(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              title: const Text(
                'AI Voice Assistant',
                style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                voice.isEnabled ? 'Voice guidance active' : 'Voice guidance disabled',
                style: TextStyle(
                  color: voice.isEnabled ? KtmTheme.success : KtmTheme.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              value: voice.isEnabled,
              activeColor: accent,
              onChanged: (val) => voice.setEnabled(val),
            ),
          ),
          const SizedBox(height: 20),

          // Preferred Voice Language Selection
          _header('PREFERRED LANGUAGE'),
          KtmCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                RadioListTile<String>(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  title: const Text(
                    'தமிழ் (India)',
                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  value: 'ta-IN',
                  groupValue: voice.language,
                  activeColor: accent,
                  onChanged: (val) {
                    if (val != null) voice.setLanguage(val);
                  },
                ),
                const Divider(color: Colors.white10, height: 1),
                RadioListTile<String>(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  title: const Text(
                    'English (International)',
                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  value: 'en-US',
                  groupValue: voice.language,
                  activeColor: accent,
                  onChanged: (val) {
                    if (val != null) voice.setLanguage(val);
                  },
                ),
                const Divider(color: Colors.white10, height: 1),
                RadioListTile<String>(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  title: const Text(
                    'हिन्दी (Hindi)',
                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  value: 'hi-IN',
                  groupValue: voice.language,
                  activeColor: accent,
                  onChanged: (val) {
                    if (val != null) voice.setLanguage(val);
                  },
                ),
                const Divider(color: Colors.white10, height: 1),
                RadioListTile<String>(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  title: const Text(
                    'മലയാളം (Malayalam)',
                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  value: 'ml-IN',
                  groupValue: voice.language,
                  activeColor: accent,
                  onChanged: (val) {
                    if (val != null) voice.setLanguage(val);
                  },
                ),
                const Divider(color: Colors.white10, height: 1),
                RadioListTile<String>(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  title: const Text(
                    'ಕನ್ನಡ (Kannada)',
                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  value: 'kn-IN',
                  groupValue: voice.language,
                  activeColor: accent,
                  onChanged: (val) {
                    if (val != null) voice.setLanguage(val);
                  },
                ),
                const Divider(color: Colors.white10, height: 1),
                RadioListTile<String>(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  title: const Text(
                    'తెలుగు (Telugu)',
                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  value: 'te-IN',
                  groupValue: voice.language,
                  activeColor: accent,
                  onChanged: (val) {
                    if (val != null) voice.setLanguage(val);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Speech Speed
          _header('SPEECH SPEED'),
          KtmCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Speech Rate',
                      style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '${voice.speechRate.toStringAsFixed(1)}x',
                      style: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w900),
                    ),
                  ],
                ),
                Slider(
                  value: voice.speechRate,
                  min: 0.7,
                  max: 1.4,
                  divisions: 7,
                  activeColor: accent,
                  inactiveColor: Colors.white12,
                  onChanged: (v) => voice.setSpeechRate(v),
                ),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('0.7x Slow', style: TextStyle(color: KtmTheme.textMuted, fontSize: 10)),
                    Text('1.0x Normal', style: TextStyle(color: KtmTheme.textSecondary, fontSize: 10)),
                    Text('1.4x Fast', style: TextStyle(color: KtmTheme.textMuted, fontSize: 10)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Voice Alerts & Navigation
          _header('VOICE ALERTS & NAVIGATION'),
          KtmCard(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  title: const Text(
                    'Turn-by-Turn Voice Navigation',
                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text(
                    'Spoken direction prompts during navigation',
                    style: TextStyle(color: KtmTheme.textSecondary, fontSize: 11),
                  ),
                  value: voice.voiceNavigationEnabled,
                  activeColor: accent,
                  onChanged: (v) => voice.setVoiceNavigationEnabled(v),
                ),
                const Divider(color: Colors.white10, height: 1),
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  title: const Text(
                    'Overspeed Voice Warning',
                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text(
                    'Spoken alerts when exceeding speed limit',
                    style: TextStyle(color: KtmTheme.textSecondary, fontSize: 11),
                  ),
                  value: voice.voiceSpeedAlertsEnabled,
                  activeColor: accent,
                  onChanged: (v) => voice.setVoiceSpeedAlertsEnabled(v),
                ),
                const Divider(color: Colors.white10, height: 1),
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  title: const Text(
                    'Low Fuel & Safety Alerts',
                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text(
                    'Warnings for low fuel level and bike status',
                    style: TextStyle(color: KtmTheme.textSecondary, fontSize: 11),
                  ),
                  value: voice.voiceSafetyAlertsEnabled,
                  activeColor: accent,
                  onChanged: (v) => voice.setVoiceSafetyAlertsEnabled(v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Audio Test Button
          _header('AUDIO TEST'),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: () async {
                await voice.testTamilVoice();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Row(
                        children: [
                          Icon(Icons.volume_up_rounded, color: accent, size: 20),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Playing voice test audio...',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      backgroundColor: const Color(0xFF141416),
                      duration: const Duration(seconds: 3),
                      behavior: SnackBarBehavior.floating,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(color: accent, width: 1),
                      ),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.volume_up_rounded, color: Colors.white, size: 20),
              label: const Text(
                'TEST VOICE AUDIO',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  letterSpacing: 0.8,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                elevation: 4,
                shadowColor: accent.withValues(alpha: 0.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _header(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 4),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: KtmTheme.textSecondary,
          letterSpacing: 1.1,
        ),
      ),
    );
  }
}

class _TelemetryConsentCard extends StatelessWidget {
  final Color accent;
  const _TelemetryConsentCard({required this.accent});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TelemetryService.instance,
      builder: (context, _) {
        final telemetry = TelemetryService.instance;
        return Material(
          color: KtmTheme.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.privacy_tip_outlined, color: accent, size: 18),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Privacy & Diagnostics (Opt-In)',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    'Both options are optional and OFF by default. Never collects GPS, rider names, addresses, BLE MACs, or tokens.',
                    style: TextStyle(color: Colors.white60, fontSize: 11, height: 1.35),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile.adaptive(
                  key: const Key('analytics_consent_switch'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeColor: accent,
                  title: const Text(
                    'Anonymous Usage Analytics',
                    style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Helps understand feature usage without personal or location data.',
                    style: TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                  value: telemetry.analyticsConsent,
                  onChanged: (val) => telemetry.setAnalyticsConsent(val),
                ),
                SwitchListTile.adaptive(
                  key: const Key('crashlytics_consent_switch'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeColor: accent,
                  title: const Text(
                    'Crash & Error Diagnostics',
                    style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Sends sanitized crash traces to improve app stability.',
                    style: TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                  value: telemetry.crashlyticsConsent,
                  onChanged: (val) => telemetry.setCrashlyticsConsent(val),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  final BuildContext parentContext;
  final AuthService? authService;

  const _DeleteAccountDialog({
    required this.parentContext,
    this.authService,
  });

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  bool _confirmedPermanent = false;
  bool _isSubmitting = false;
  bool _isSuccess = false;
  String? _errorMessage;

  AuthService get _auth => widget.authService ?? AuthService.instance;

  Future<void> _handleDelete() async {
    if (_isSubmitting || !_confirmedPermanent) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final appState = widget.parentContext.read<AppStateProvider>();
    final result = await _auth.deleteAccount(
      onLocalCleanup: () => appState.clearDeletedUserLocalData(),
    );

    if (!mounted) return;

    switch (result.status) {
      case AccountDeletionStatus.success:
        setState(() {
          _isSubmitting = false;
          _isSuccess = true;
        });
        if (widget.parentContext.mounted) {
          ScaffoldMessenger.of(widget.parentContext).showSnackBar(
            const SnackBar(
              content: Text('Your account has been permanently deleted.'),
              duration: Duration(seconds: 3),
            ),
          );
          Navigator.of(widget.parentContext).popUntil((route) => route.isFirst);
        }
        if (mounted && Navigator.canPop(context)) {
          Navigator.of(context).pop();
        }
        break;
      case AccountDeletionStatus.cancelled:
        setState(() {
          _isSubmitting = false;
          _errorMessage = 'Google verification was cancelled. Your account was not deleted.';
        });
        break;
      case AccountDeletionStatus.inProgress:
        break;
      case AccountDeletionStatus.error:
        setState(() {
          _isSubmitting = false;
          _errorMessage = result.errorMessage ??
              'Unable to delete your account right now. Please try again.';
        });
        break;
    }
  }

  String _stageText(AccountDeletionStage stage) {
    switch (stage) {
      case AccountDeletionStage.reauthenticating:
        return 'Verifying your Google account...';
      case AccountDeletionStage.deletingBackend:
        return 'Deleting your account and server data...';
      case AccountDeletionStage.cleaningLocal:
        return 'Clearing local account data...';
      case AccountDeletionStage.completed:
        return 'Account deleted.';
      case AccountDeletionStage.idle:
        return 'Processing...';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _auth,
      builder: (context, _) {
        final busy = _isSubmitting || _auth.isDeletingAccount;
        return PopScope(
          canPop: !busy,
          child: AlertDialog(
            backgroundColor: const Color(0xFF141416),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Colors.redAccent),
            ),
            title: const Row(
              children: [
                Icon(Icons.delete_forever_rounded, color: Colors.redAccent, size: 22),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Delete Account',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'This action is permanent and cannot be undone.',
                    style: TextStyle(
                      color: Colors.redAccent,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Deleting your account will permanently remove:\n'
                    '• Your Firebase login account\n'
                    '• Server-side account & subscription profile records\n'
                    '• Local rider profile, garage bikes, fuel & expense logs, ride history, and saved places',
                    style: TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.45),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
                    ),
                    child: const Text(
                      'Subscription notice: Deleting your app account does not automatically cancel an active Google Play subscription. Please cancel any active subscription in Google Play first.',
                      style: TextStyle(color: Colors.amber, fontSize: 11.5, height: 1.4),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!busy && !_isSuccess)
                    CheckboxListTile(
                      key: const Key('delete_account_confirm_checkbox'),
                      value: _confirmedPermanent,
                      onChanged: (val) => setState(() => _confirmedPermanent = val ?? false),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      activeColor: Colors.redAccent,
                      title: const Text(
                        'I understand this is permanent and want to delete my account.',
                        style: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ),
                  if (busy) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.redAccent),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _stageText(_auth.deletionStage),
                            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (_errorMessage != null && !busy) ...[
                    const SizedBox(height: 8),
                    Text(
                      _errorMessage!,
                      key: const Key('delete_account_error_text'),
                      style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.of(context).pop(),
                child: const Text(
                  'CANCEL',
                  style: TextStyle(color: Colors.white60, fontWeight: FontWeight.bold),
                ),
              ),
              ElevatedButton(
                key: const Key('delete_account_submit_button'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFB71C1C),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.white12,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
                onPressed: (!busy && _confirmedPermanent) ? _handleDelete : null,
                child: Text(
                  _errorMessage != null ? 'RETRY' : 'DELETE ACCOUNT',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
