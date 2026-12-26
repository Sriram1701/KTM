import 'package:flutter/material.dart';
import '../models/app_version_model.dart';
import '../services/app_update_service.dart';
import '../theme/ktm_theme.dart';

/// Mandatory Update Required Screen
///
/// Displayed when the installed version is below the configured minimum supported version.
/// Completely blocks access to main application features (WhatsApp-style hard gate).
/// Back navigation is disabled.
class UpdateRequiredScreen extends StatefulWidget {
  final AppUpdateService? updateService;

  const UpdateRequiredScreen({
    super.key,
    this.updateService,
  });

  @override
  State<UpdateRequiredScreen> createState() => _UpdateRequiredScreenState();
}

class _UpdateRequiredScreenState extends State<UpdateRequiredScreen> {
  bool _isLaunchingUpdate = false;
  String? _statusFeedback;

  AppUpdateService get _service => widget.updateService ?? AppUpdateService.instance;

  Future<void> _handleUpdateNow() async {
    setState(() {
      _isLaunchingUpdate = true;
      _statusFeedback = null;
    });

    final success = await _service.startUpdateFlow();

    if (mounted) {
      setState(() {
        _isLaunchingUpdate = false;
        if (!success) {
          _statusFeedback = 'Opening app store listing... If the store does not open, please check network or visit Google Play Store directly.';
        }
      });
    }
  }

  Future<void> _handleCheckAgain() async {
    setState(() {
      _isLaunchingUpdate = true;
      _statusFeedback = null;
    });

    await _service.checkUpdateStatus(forceRefresh: true);

    if (mounted) {
      setState(() {
        _isLaunchingUpdate = false;
        if (_service.isMandatoryUpdateRequired) {
          _statusFeedback = 'Update still required to continue.';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final installed = _service.installedVersion.toString();
    final requiredVer = _service.policy.minimumSupportedVersion;
    final isSideloaded = _service.installationSource == InstallationSource.sideload;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: KtmTheme.background,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // App Logo
                        Container(
                          width: 104,
                          height: 104,
                          decoration: BoxDecoration(
                            color: const Color(0xFF141416),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: KtmTheme.orange.withAlpha(120), width: 1.5),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x33FF6600),
                                blurRadius: 24,
                                offset: Offset(0, 6),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.all(12),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Image.asset(
                              'assets/images/ready_to_navigate_logo.png',
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) => const Icon(
                                Icons.two_wheeler_rounded,
                                size: 54,
                                color: Color(0xFFFF6600),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Title: Update Required
                        const Text(
                          'Update Required',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Consumer-Friendly Message
                        const Text(
                          'A new version of READY TO NAVIGATE is available. Please update the app to continue.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14.5,
                            color: Colors.white70,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Version Comparison Card
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF141416),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              Column(
                                children: [
                                  const Text(
                                    'INSTALLED',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white38,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'v$installed',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white60,
                                    ),
                                  ),
                                ],
                              ),
                              Container(
                                width: 1,
                                height: 32,
                                color: Colors.white12,
                              ),
                              Column(
                                children: [
                                  const Text(
                                    'REQUIRED',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFFFF6600),
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'v$requiredVer+',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 28),

                        // Prominent Update Now Button
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton.icon(
                            onPressed: _isLaunchingUpdate ? null : _handleUpdateNow,
                            icon: _isLaunchingUpdate
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: Colors.black,
                                    ),
                                  )
                                : const Icon(Icons.system_update_rounded, color: Colors.black, size: 22),
                            label: Text(
                              _isLaunchingUpdate ? 'LAUNCHING UPDATE...' : 'UPDATE NOW',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: Colors.black,
                                letterSpacing: 0.6,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: KtmTheme.orange,
                              elevation: 4,
                              shadowColor: KtmTheme.orange.withAlpha(120),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),

                        // Check Again / Sideload Helper
                        const SizedBox(height: 12),
                        TextButton.icon(
                          onPressed: _isLaunchingUpdate ? null : _handleCheckAgain,
                          icon: const Icon(Icons.refresh_rounded, size: 16, color: Colors.white60),
                          label: const Text(
                            'Already updated? Check again',
                            style: TextStyle(fontSize: 12.5, color: Colors.white60),
                          ),
                        ),

                        if (_statusFeedback != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _statusFeedback!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11.5, color: Color(0xFFFFB300)),
                          ),
                        ],

                        const SizedBox(height: 24),

                        // Data Preservation Note
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F1118),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.white.withAlpha(15)),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.shield_rounded, color: Color(0xFF00E676), size: 18),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Your saved places, bike garage, fuel logs, and rider settings will be preserved safely after updating.',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Colors.white54,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        if (isSideloaded) ...[
                          const SizedBox(height: 12),
                          const Text(
                            'Installed via Package Installer. If Google Play Store is unavailable, please obtain the latest official APK from your authorized KTM distribution source.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 10.5, color: Colors.white38),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
