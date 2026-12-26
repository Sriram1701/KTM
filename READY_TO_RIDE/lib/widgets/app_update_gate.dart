import 'package:flutter/material.dart';
import '../screens/update_required_screen.dart';
import '../services/app_update_service.dart';

/// AppUpdateGate wraps the primary application entry widget.
///
/// If a mandatory update is required, it renders the [UpdateRequiredScreen],
/// blocking any access to the primary application and its features.
/// When the app resumes from the background (e.g. after returning from Play Store),
/// it automatically re-evaluates the version and unlocks the app once updated.
class AppUpdateGate extends StatefulWidget {
  final Widget child;
  final AppUpdateService? updateService;

  const AppUpdateGate({
    super.key,
    required this.child,
    this.updateService,
  });

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate> with WidgetsBindingObserver {
  late final AppUpdateService _service;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service = widget.updateService ?? AppUpdateService.instance;
    _service.addListener(_onServiceChanged);

    // Initial check post frame if using default singleton
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.updateService == null) {
        _service.checkUpdateStatus();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _service.removeListener(_onServiceChanged);
    super.dispose();
  }

  void _onServiceChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Re-verify version when rider returns from Google Play Store
      _service.recheckOnResume();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_service.isMandatoryUpdateRequired) {
      return UpdateRequiredScreen(updateService: _service);
    }

    return widget.child;
  }
}
