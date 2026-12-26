import 'package:flutter/material.dart';
import '../services/app_update_service.dart';
import '../theme/ktm_theme.dart';

/// Optional Update Banner
///
/// Displayed non-intrusively (e.g. in Dashboard or Settings) when an optional update is available.
/// Allows the rider to update at their convenience without blocking normal application features.
class OptionalUpdateBanner extends StatefulWidget {
  final AppUpdateService? updateService;

  const OptionalUpdateBanner({
    super.key,
    this.updateService,
  });

  @override
  State<OptionalUpdateBanner> createState() => _OptionalUpdateBannerState();
}

class _OptionalUpdateBannerState extends State<OptionalUpdateBanner> {
  bool _dismissed = false;
  bool _isLaunching = false;

  AppUpdateService get _service => widget.updateService ?? AppUpdateService.instance;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _service,
      builder: (context, _) {
        if (_dismissed || !_service.isOptionalUpdateAvailable) {
          return const SizedBox.shrink();
        }

        final targetVer = _service.policy.latestVersion;

        return Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF141416),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: KtmTheme.orange.withAlpha(100)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x22FF6600),
                blurRadius: 12,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: KtmTheme.orange.withAlpha(35),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.system_update_rounded, color: Color(0xFFFF6600), size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Update Available • v$targetVer',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: 0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'A new update is available with performance and stability improvements.',
                          style: TextStyle(fontSize: 11.5, color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => setState(() => _dismissed = true),
                    child: const Text('NOT NOW', style: TextStyle(fontSize: 11.5, color: Colors.white54)),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: _isLaunching
                        ? null
                        : () async {
                            setState(() => _isLaunching = true);
                            await _service.startUpdateFlow();
                            if (mounted) setState(() => _isLaunching = false);
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: KtmTheme.orange,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      minimumSize: const Size(80, 36),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: Text(
                      _isLaunching ? 'OPENING...' : 'UPDATE',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: Colors.black),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
