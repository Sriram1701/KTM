import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../services/auth_service.dart';
import '../services/telemetry_service.dart';
import '../services/user_sync_service.dart';
import '../theme/ktm_theme.dart';
import '../widgets/bikeville_motion.dart';

/// Mandatory first-launch Rider Setup screen shown after Google authentication
/// when the rider has not yet configured their rider name.
/// Styled with Bikeville showroom UI/UX while keeping AppStateProvider logic intact.
class RiderSetupScreen extends StatefulWidget {
  final VoidCallback? onCompleted;

  const RiderSetupScreen({
    super.key,
    this.onCompleted,
  });

  @override
  State<RiderSetupScreen> createState() => _RiderSetupScreenState();
}

class _RiderSetupScreenState extends State<RiderSetupScreen> {
  final TextEditingController _nameController = TextEditingController();
  String? _errorMessage;
  bool _isSaving = false;
  String? _initialGooglePrefill;

  @override
  void initState() {
    super.initState();
    final googleName = AuthService.instance.currentUser?.displayName?.trim() ?? '';
    if (_nameController.text.isEmpty && googleName.isNotEmpty) {
      final capped =
          googleName.length > 32 ? googleName.substring(0, 32) : googleName;
      _nameController.text = capped;
      _initialGooglePrefill = capped;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _handleContinue() async {
    if (_isSaving) return;

    final trimmed = _nameController.text.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _errorMessage = 'Please enter your rider name to continue.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final appState = context.read<AppStateProvider>();
      await appState.setRiderName(trimmed);
      final currentUser = AuthService.instance.currentUser;
      // Fire-and-forget sync to Admin User Management without blocking offline riders
      UserSyncService.instance
          .syncRiderProfile(
            id: currentUser?.uid,
            riderName: trimmed,
            email: currentUser?.email,
            bikeModel: appState.activeBike.model,
            bikeNickname: appState.activeBike.nickname,
          )
          .catchError((_) => false);
      final setupMethod =
          (_initialGooglePrefill != null && trimmed == _initialGooglePrefill)
              ? 'google_prefill'
              : 'manual';
      TelemetryService.instance.logEvent(
        'rider_setup_completed',
        parameters: {'setup_method': setupMethod},
      );
      if (mounted) {
        widget.onCompleted?.call();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Unable to save your rider profile. Please try again.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryAccent = Theme.of(context).primaryColor;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: KtmTheme.ink,
        body: Stack(
          fit: StackFit.expand,
          children: [
            BikevilleShowroomBackdrop(
              imageAsset: 'assets/images/ktm_duke_smoke_halo.jpg',
              imageOpacity: 0.18,
              accentColor: primaryAccent,
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Floating Bikeville Pill Header
                        BikevillePillHeader(
                          brandTitle: 'RIDER PROFILE',
                          progress: 1.0,
                          accentColor: primaryAccent,
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: KtmTheme.ink,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'STEP 02',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: KtmTheme.warmWhite,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),

                        // 2. Brand Emblem
                        Center(
                          child: Container(
                            width: 74,
                            height: 74,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: KtmTheme.obsidian,
                              border: Border.all(color: primaryAccent, width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: primaryAccent.withValues(alpha: 0.32),
                                  blurRadius: 22,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: Image.asset(
                                'assets/images/ready_to_navigate_logo.png',
                                fit: BoxFit.contain,
                                errorBuilder: (ctx, err, stack) => Icon(
                                  Icons.sports_motorsports_rounded,
                                  size: 38,
                                  color: primaryAccent,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // 3. Heading & Helper Subtitle
                        const Text(
                          'RIDER SETUP',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Barlow Condensed',
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.8,
                            fontStyle: FontStyle.italic,
                            color: KtmTheme.warmWhite,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Shown on your Dashboard and KTM TFT welcome greeting',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: KtmTheme.textSecondary,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 18),

                        // 4. Live TFT Welcome Preview Card (Bikeville Showroom Card)
                        Container(
                          key: const Key('rider_setup_live_preview'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: KtmTheme.obsidian,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: primaryAccent.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            children: [
                              Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.skewX(-0.14),
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: primaryAccent.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Icon(
                                    Icons.sports_motorsports,
                                    color: primaryAccent,
                                    size: 18,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      'READY TO NAVIGATE',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: KtmTheme.warmWhite,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'WELCOME, ${(_nameController.text.trim().isNotEmpty ? _nameController.text.trim() : 'RIDER').toUpperCase()}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: primaryAccent,
                                        letterSpacing: 0.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // 5. Rider Name Input Card
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: KtmTheme.obsidian,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: KtmTheme.border,
                              width: 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'RIDER NAME',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.2,
                                  color: primaryAccent,
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _nameController,
                                enabled: !_isSaving,
                                textCapitalization: TextCapitalization.words,
                                textInputAction: TextInputAction.done,
                                maxLength: 32,
                                style: const TextStyle(
                                  color: KtmTheme.warmWhite,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                                onChanged: (_) {
                                  setState(() {
                                    if (_errorMessage != null) {
                                      _errorMessage = null;
                                    }
                                  });
                                },
                                onSubmitted: (_) => _handleContinue(),
                                decoration: InputDecoration(
                                  counterText: '',
                                  hintText: 'e.g. Alex',
                                  hintStyle: TextStyle(
                                    color: KtmTheme.bone.withValues(alpha: 0.35),
                                    fontWeight: FontWeight.w400,
                                  ),
                                  prefixIcon: Icon(
                                    Icons.person_outline_rounded,
                                    color: primaryAccent,
                                    size: 20,
                                  ),
                                  filled: true,
                                  fillColor: KtmTheme.ink,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 14,
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(
                                      color: KtmTheme.bone.withValues(alpha: 0.14),
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(
                                      color: primaryAccent,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                              if (_errorMessage != null) ...[
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.error_outline_rounded,
                                      color: Colors.redAccent,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        _errorMessage!,
                                        style: const TextStyle(
                                          color: Color(0xFFFFB4B4),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // 6. Bikeville Pill+Wheel Continue Button
                        BikevillePillButton(
                          label: 'Continue',
                          loadingLabel: 'Saving profile...',
                          isLoading: _isSaving,
                          tone: BikevilleButtonTone.orange,
                          accentColor: primaryAccent,
                          trailingIcon: Icons.arrow_forward_rounded,
                          height: 54,
                          onPressed: _isSaving ? null : _handleContinue,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
