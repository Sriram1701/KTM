import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/entitlement_service.dart';
import '../theme/ktm_theme.dart';

class SubscriptionScreen extends StatefulWidget {
  final EntitlementService? entitlementService;

  const SubscriptionScreen({
    super.key,
    this.entitlementService,
  });

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  EntitlementService get _service =>
      widget.entitlementService ?? EntitlementService.instance;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await _service.initialize();
      await _service.refreshStoreProducts();
    });
  }

  String _formatDateMs(int ms) {
    if (ms <= 0) return '—';
    final dt = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    return DateFormat('dd MMM yyyy').format(dt);
  }

  Color _statusColor(AdFreeStatus status, bool isActive) {
    if (isActive && status == AdFreeStatus.active) {
      return const Color(0xFF00E676);
    }
    if (isActive && status == AdFreeStatus.grace) {
      return const Color(0xFFFFB300);
    }
    if (isActive && status == AdFreeStatus.canceled) {
      return KtmTheme.orange;
    }
    if (status == AdFreeStatus.revoked || status == AdFreeStatus.expired) {
      return const Color(0xFFFF5252);
    }
    return Colors.white70;
  }

  String _statusHeadline(AdFreeEntitlement ent, bool isActive) {
    final effective = ent.effectiveStatus();
    if (isActive) {
      switch (effective) {
        case AdFreeStatus.active:
          return 'Ad-Free Active';
        case AdFreeStatus.grace:
          return 'Payment Issue (Grace Period)';
        case AdFreeStatus.canceled:
          return 'Canceled (Active Until Expiry)';
        default:
          return 'Ad-Free Active';
      }
    }
    switch (effective) {
      case AdFreeStatus.expired:
        return 'Subscription Expired';
      case AdFreeStatus.revoked:
        return 'Subscription Revoked / Refunded';
      case AdFreeStatus.none:
      default:
        return 'Free Plan';
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).primaryColor;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'AD-FREE SUBSCRIPTION',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 0.8),
        ),
      ),
      body: ListenableBuilder(
        listenable: _service,
        builder: (context, _) {
          final isActive = _service.isAdFree;
          final ent = _service.entitlement;
          final effectiveStatus = ent.effectiveStatus();
          final badgeColor = _statusColor(effectiveStatus, isActive);
          final product = _service.productDetails;
          final priceText = _service.formattedPrice;

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Current Entitlement Status Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141416),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isActive
                            ? badgeColor.withValues(alpha: 0.6)
                            : Colors.white12,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: badgeColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                isActive
                                    ? Icons.verified_rounded
                                    : Icons.workspace_premium_outlined,
                                color: badgeColor,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'CURRENT PLAN STATUS',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white54,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _statusHeadline(ent, isActive),
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: badgeColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (ent.expiresAtMs > 0) ...[
                          const SizedBox(height: 12),
                          Text(
                            isActive
                                ? (ent.autoRenewing
                                    ? 'Renews on ${_formatDateMs(ent.expiresAtMs)}'
                                    : 'Access ends on ${_formatDateMs(ent.expiresAtMs)}')
                                : 'Ended on ${_formatDateMs(ent.expiresAtMs)}',
                            style: const TextStyle(fontSize: 12, color: Colors.white70),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Plan Details Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141416),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                product?.title ?? 'READY TO NAVIGATE Ad-Free',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            if (_service.isLoadingProduct)
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: accent,
                                ),
                              )
                            else if (priceText != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: accent.withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Text(
                                  '$priceText / month',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: accent,
                                  ),
                                ),
                              )
                            else
                              const Text(
                                'Unavailable',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white54,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          product?.description.isNotEmpty == true
                              ? product!.description
                              : 'Remove future promotional banners when enabled while supporting ongoing READY TO NAVIGATE development. Verified securely via Google Play Billing.',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Colors.white70,
                            height: 1.4,
                          ),
                        ),
                        if (!_service.isLoadingProduct && priceText == null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: Colors.amber.withValues(alpha: 0.35),
                              ),
                            ),
                            child: const Text(
                              'Google Play pricing for product "${EntitlementService.adFreeProductId}" is currently unavailable. Check Play Store connectivity or Play Console configuration.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.amberAccent,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),

                        if (_service.statusMessage != null) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.white12),
                            ),
                            child: Text(
                              _service.statusMessage!,
                              style: const TextStyle(fontSize: 12, color: Colors.white),
                            ),
                          ),
                        ],

                        if (_service.errorMessage != null) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFF5252).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFFFF5252).withValues(alpha: 0.45),
                              ),
                            ),
                            child: Text(
                              _service.errorMessage!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFFFF8A80),
                              ),
                            ),
                          ),
                        ],

                        // Primary Subscribe / Retry Button
                        if (_service.hasPendingVerification)
                          ElevatedButton.icon(
                            key: const Key('subscription_retry_button'),
                            onPressed: _service.isBusy
                                ? null
                                : () => _service.retryPendingVerification(),
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('RETRY VERIFICATION'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: accent,
                              foregroundColor: Colors.white,
                              minimumSize: const Size.fromHeight(44),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          )
                        else
                          ElevatedButton.icon(
                            key: const Key('subscription_subscribe_button'),
                            onPressed: (_service.isBusy ||
                                    isActive ||
                                    !_service.isProductAvailable)
                                ? null
                                : () => _service.startSubscriptionPurchase(),
                            icon: _service.isPurchasing || _service.isVerifying
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(
                                    isActive
                                        ? Icons.check_circle_rounded
                                        : Icons.shopping_bag_outlined,
                                    size: 18,
                                  ),
                            label: Text(
                              isActive
                                  ? 'SUBSCRIPTION ACTIVE'
                                  : _service.isVerifying
                                      ? 'VERIFYING WITH SERVER...'
                                      : _service.isPendingPurchase
                                          ? 'PAYMENT PENDING...'
                                          : priceText != null
                                              ? 'SUBSCRIBE ($priceText / MO)'
                                              : 'UNAVAILABLE ON PLAY STORE',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: accent,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: Colors.white12,
                              disabledForegroundColor: Colors.white54,
                              minimumSize: const Size.fromHeight(44),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),

                        const SizedBox(height: 10),

                        // Restore Purchases Button
                        OutlinedButton.icon(
                          key: const Key('subscription_restore_button'),
                          onPressed: _service.isBusy
                              ? null
                              : () => _service.restorePurchases(),
                          icon: _service.isRestoring
                              ? SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: accent,
                                  ),
                                )
                              : const Icon(Icons.restore_rounded, size: 18),
                          label: Text(
                            _service.isRestoring
                                ? 'RESTORING PURCHASES...'
                                : 'RESTORE PURCHASES',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white24),
                            minimumSize: const Size.fromHeight(42),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Billing & Account Deletion Notice
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0D0E13),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: const Text(
                      'Subscriptions are billed and managed through Google Play. Canceling or deleting your app account does not automatically cancel an active Google Play subscription—manage or cancel anytime in Google Play Store → Payments & subscriptions.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.white60,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
