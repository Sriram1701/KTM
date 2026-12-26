import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/map_place.dart';
import '../providers/app_state.dart';
import '../services/places_service.dart';
import '../theme/ktm_theme.dart';
import '../widgets/ktm_card.dart';
import '../widgets/open_saved_place_sheet.dart';

class SavedPlacesScreen extends StatefulWidget {
  const SavedPlacesScreen({super.key});

  @override
  State<SavedPlacesScreen> createState() => _SavedPlacesScreenState();
}

class _SavedPlacesScreenState extends State<SavedPlacesScreen> {
  final PlacesService _placesService = PlacesService();

  @override
  void initState() {
    super.initState();
    _placesService.addListener(_onPlacesUpdated);
  }

  void _onPlacesUpdated() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _placesService.removeListener(_onPlacesUpdated);
    super.dispose();
  }

  void _showAddPlaceDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final addressCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141416),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.add_location_alt, color: KtmTheme.orange, size: 22),
            const SizedBox(width: 8),
            const Text(
              'Add Saved Place',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              decoration: InputDecoration(
                hintText: 'Place name (e.g. Yelagiri Hills / OMR Hub)',
                hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                filled: true,
                fillColor: const Color(0xFF0D0E13),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: addressCtrl,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Area / Landmark (optional)',
                hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                filled: true,
                fillColor: const Color(0xFF0D0E13),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            onPressed: () async {
              final text = nameCtrl.text.trim();
              final addressText = addressCtrl.text.trim();
              if (text.isEmpty) return;

              final appState = context.read<AppStateProvider>();
              final query = addressText.isNotEmpty ? '$text, $addressText' : text;
              final matches = await _placesService.searchPlaces(
                query,
                userLat: appState.hasValidGpsLocation ? appState.currentLatitude : null,
                userLon: appState.hasValidGpsLocation ? appState.currentLongitude : null,
              );
              if (matches.isEmpty || !PlacesService.isValidCoordinates(matches.first.latitude, matches.first.longitude)) {
                if (context.mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Could not locate coordinates. Please search and save the place from the Map tab.'),
                    ),
                  );
                }
                return;
              }

              final match = matches.first;
              final newPlace = MapPlace(
                id: 'user_${DateTime.now().millisecondsSinceEpoch}',
                name: text,
                address: addressText.isNotEmpty ? addressText : match.address,
                latitude: match.latitude,
                longitude: match.longitude,
                category: 'Favorite',
              );
              await _placesService.savePlace(newPlace);
              if (context.mounted) Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: KtmTheme.orange,
              foregroundColor: Colors.white,
            ),
            child: const Text('Save Place'),
          ),
        ],
      ),
    ).whenComplete(() {
      nameCtrl.dispose();
      addressCtrl.dispose();
    });
  }

  void _showPlaceOptions(BuildContext context, MapPlace place, AppStateProvider state) {
    OpenSavedPlaceSheet.show(
      context: context,
      place: place,
      onOpenInApp: () {
        state.setPendingNavigationPlace(place);
        state.requestTabNavigation(1);
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      },
      onContinueInGoogleMaps: () => _launchExternalGoogleMaps(context, place, state),
    );
  }

  Future<void> _launchExternalGoogleMaps(BuildContext context, MapPlace place, AppStateProvider state) async {
    final hasValidCoordinates = (place.latitude != 0.0 || place.longitude != 0.0) &&
        place.latitude >= -90.0 &&
        place.latitude <= 90.0 &&
        place.longitude >= -180.0 &&
        place.longitude <= 180.0;

    final String destinationQuery;
    if (hasValidCoordinates) {
      destinationQuery = '${place.latitude},${place.longitude}';
    } else if (place.name.trim().isNotEmpty) {
      destinationQuery = Uri.encodeComponent(place.name.trim());
    } else if (place.address.trim().isNotEmpty) {
      destinationQuery = Uri.encodeComponent(place.address.trim());
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Coordinates and name unavailable for this saved place.'),
          backgroundColor: Color(0xFF1E202C),
        ),
      );
      return;
    }

    final originParam = state.hasValidGpsLocation
        ? '&origin=${state.currentLatitude},${state.currentLongitude}'
        : '';

    final googleNavUri = Uri.parse('google.navigation:q=$destinationQuery&mode=d');
    final webDirectionsUri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$destinationQuery$originParam',
    );

    try {
      if (await canLaunchUrl(googleNavUri)) {
        await launchUrl(googleNavUri, mode: LaunchMode.externalApplication);
      } else if (await canLaunchUrl(webDirectionsUri)) {
        await launchUrl(webDirectionsUri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(webDirectionsUri, mode: LaunchMode.platformDefault);
      }
    } catch (_) {
      try {
        await launchUrl(webDirectionsUri, mode: LaunchMode.externalApplication);
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'Could not launch Google Maps. Please ensure a web browser or Google Maps is available.',
                style: TextStyle(color: Colors.white, fontSize: 13),
              ),
              backgroundColor: const Color(0xFF1E202C),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final savedPlaces = _placesService.savedPlaces;

    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0C),
      appBar: AppBar(
        title: const Text('SAVED PLACES'),
        backgroundColor: const Color(0xFF0D0E13),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Home & Work Primary Cards
            KtmCard(
              onTap: () {
                final homeMatch = savedPlaces.where((p) {
                  final n = p.name.trim().toLowerCase();
                  final c = (p.category ?? '').trim().toLowerCase();
                  return n == 'home' || c == 'home';
                });
                if (homeMatch.isNotEmpty) {
                  _launchExternalGoogleMaps(context, homeMatch.first, state);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Save a place named "Home" first to enable 1-tap navigation.')),
                  );
                }
              },
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: const Color(0x26FF6600),
                    child: Icon(Icons.home, color: KtmTheme.orange, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Home', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white)),
                        Text('Tap to navigate to Home', style: TextStyle(fontSize: 11, color: KtmTheme.textSecondary)),
                      ],
                    ),
                  ),
                  Icon(Icons.directions, color: KtmTheme.orange),
                ],
              ),
            ),
            const SizedBox(height: 10),

            KtmCard(
              onTap: () {
                final workMatch = savedPlaces.where((p) {
                  final n = p.name.trim().toLowerCase();
                  final c = (p.category ?? '').trim().toLowerCase();
                  return n == 'work' || c == 'work';
                });
                if (workMatch.isNotEmpty) {
                  _launchExternalGoogleMaps(context, workMatch.first, state);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Save a place named "Work" first to enable 1-tap navigation.')),
                  );
                }
              },
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: const Color(0x26FF6600),
                    child: Icon(Icons.work, color: KtmTheme.orange, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Work', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white)),
                        Text('Tap to navigate to Work', style: TextStyle(fontSize: 11, color: KtmTheme.textSecondary)),
                      ],
                    ),
                  ),
                  Icon(Icons.directions, color: KtmTheme.orange),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // My Places Section
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'My Places',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${savedPlaces.length} places',
                  style: const TextStyle(fontSize: 12, color: Colors.white54),
                ),
              ],
            ),
            const SizedBox(height: 12),

            if (savedPlaces.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 30),
                decoration: BoxDecoration(
                  color: const Color(0xFF141416),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white10),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.location_off_rounded, color: Colors.white24, size: 36),
                    SizedBox(height: 8),
                    Text('No saved places yet', style: TextStyle(color: Colors.white60, fontSize: 13, fontWeight: FontWeight.bold)),
                  ],
                ),
              )
            else
              ...savedPlaces.map((place) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: KtmCard(
                      onTap: () => _showPlaceOptions(context, place, state),
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E222B),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.white12),
                            ),
                            child: Icon(Icons.place, color: KtmTheme.orange, size: 20),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  place.name,
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  place.address,
                                  style: const TextStyle(fontSize: 11, color: KtmTheme.textSecondary),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.white38, size: 20),
                            onPressed: () => _placesService.deletePlace(place.id),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.navigation, color: Colors.white54, size: 18),
                        ],
                      ),
                    ),
                  )),
            const SizedBox(height: 20),

            // Big orange Add Place button
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: () => _showAddPlaceDialog(context),
                icon: const Icon(Icons.add_location_alt, size: 18),
                label: const Text('Add Place'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: KtmTheme.orange,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
