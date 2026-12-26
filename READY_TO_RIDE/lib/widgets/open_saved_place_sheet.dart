import 'package:flutter/material.dart';
import '../models/map_place.dart';
import '../theme/ktm_theme.dart';

/// Selection bottom sheet displayed when a user taps any saved place.
/// Offers two choices:
/// 1. "Open in READY TO NAVIGATE" (in-app map, marker & TFT route sync)
/// 2. "Continue in Google Maps" (external driving intent/web fallback)
class OpenSavedPlaceSheet extends StatelessWidget {
  final MapPlace place;
  final VoidCallback onOpenInApp;
  final VoidCallback onContinueInGoogleMaps;
  final VoidCallback? onCancel;

  const OpenSavedPlaceSheet({
    super.key,
    required this.place,
    required this.onOpenInApp,
    required this.onContinueInGoogleMaps,
    this.onCancel,
  });

  /// Static helper to display the sheet modal
  static Future<void> show({
    required BuildContext context,
    required MapPlace place,
    required VoidCallback onOpenInApp,
    required VoidCallback onContinueInGoogleMaps,
    VoidCallback? onCancel,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141416),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => OpenSavedPlaceSheet(
        place: place,
        onOpenInApp: onOpenInApp,
        onContinueInGoogleMaps: onContinueInGoogleMaps,
        onCancel: onCancel,
      ),
    );
  }

  bool get _hasValidCoordinates {
    return (place.latitude != 0.0 || place.longitude != 0.0) &&
        place.latitude >= -90.0 &&
        place.latitude <= 90.0 &&
        place.longitude >= -180.0 &&
        place.longitude <= 180.0;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag Handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Header Row: Title & Close Button
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: KtmTheme.orange.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.bookmark_rounded, color: KtmTheme.orange, size: 20),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Open Saved Place',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('cancel_open_saved_place_button'),
                  icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 22),
                  onPressed: () {
                    Navigator.of(context).pop();
                    onCancel?.call();
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Place Details Card
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF0D0E13),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E222B),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Icon(Icons.place_rounded, color: KtmTheme.orange, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          place.name.isNotEmpty ? place.name : 'Saved Destination',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (place.address.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            place.address,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white60,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(
                              _hasValidCoordinates ? Icons.gps_fixed_rounded : Icons.gps_not_fixed_rounded,
                              size: 13,
                              color: _hasValidCoordinates ? const Color(0xFF00E676) : Colors.orangeAccent,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                _hasValidCoordinates
                                    ? place.coordinatesDisplay
                                    : (place.name.isNotEmpty ? 'Named Search Coordinates' : 'Coordinates Pending'),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: _hasValidCoordinates ? Colors.white54 : Colors.orangeAccent,
                                  fontFamily: 'monospace',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (place.formattedDistance != null) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: KtmTheme.orange.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  place.formattedDistance!,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: KtmTheme.orange,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Option 1: Open in READY TO NAVIGATE
            _buildActionOption(
              context: context,
              key: const Key('open_in_ready_to_navigate_option'),
              icon: Icons.explore_rounded,
              iconColor: KtmTheme.orange,
              iconBgColor: KtmTheme.orange.withValues(alpha: 0.15),
              title: 'Open in READY TO NAVIGATE',
              subtitle: 'View destination on map, plan route & sync with KTM TFT display',
              borderColor: KtmTheme.orange.withValues(alpha: 0.35),
              onTap: () {
                Navigator.of(context).pop();
                onOpenInApp();
              },
            ),
            const SizedBox(height: 10),

            // Option 2: Continue in Google Maps
            _buildActionOption(
              context: context,
              key: const Key('continue_in_google_maps_option'),
              icon: Icons.map_rounded,
              iconColor: const Color(0xFF4285F4),
              iconBgColor: const Color(0xFF4285F4).withValues(alpha: 0.15),
              title: 'Continue in Google Maps',
              subtitle: 'Open external Google Maps with turn-by-turn driving directions',
              borderColor: Colors.white12,
              onTap: () {
                Navigator.of(context).pop();
                onContinueInGoogleMaps();
              },
            ),
            const SizedBox(height: 14),

            // Cancel Button
            TextButton(
              key: const Key('cancel_open_saved_place_text_button'),
              onPressed: () {
                Navigator.of(context).pop();
                onCancel?.call();
              },
              style: TextButton.styleFrom(
                foregroundColor: Colors.white60,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text(
                'Cancel',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionOption({
    required BuildContext context,
    required Key key,
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    required String subtitle,
    required Color borderColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        splashColor: iconColor.withValues(alpha: 0.1),
        highlightColor: iconColor.withValues(alpha: 0.05),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: const Color(0xFF0D0E13),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white60,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white38, size: 14),
            ],
          ),
        ),
      ),
    );
  }
}
