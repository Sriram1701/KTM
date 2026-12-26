import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_models.dart';
import '../providers/app_state.dart';
import '../theme/ktm_theme.dart';
import '../widgets/ktm_card.dart';
import '../widgets/ktm_segmented_tab.dart';

class RideHistoryScreen extends StatefulWidget {
  const RideHistoryScreen({super.key});

  @override
  State<RideHistoryScreen> createState() => _RideHistoryScreenState();
}

class _RideHistoryScreenState extends State<RideHistoryScreen> {
  int _selectedTab = 0; // 0: Trips, 1: Stats

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final rides = state.rideRecords;

    return Scaffold(
      appBar: AppBar(
        title: const Text('RIDE HISTORY'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Tabs: Trips / Stats
            KtmSegmentedTab(
              tabs: const ['Trips', 'Stats'],
              selectedIndex: _selectedTab,
              onTabChanged: (index) => setState(() => _selectedTab = index),
            ),
            const SizedBox(height: 18),

            // Top Metrics Summary Cards (Pure calculated data from real rides)
            Row(
              children: [
                Expanded(
                  child: _buildMetricTile(
                    label: 'Total Distance',
                    value: state.totalRideDistanceKm > 0
                        ? '${state.totalRideDistanceKm.toStringAsFixed(1)} km'
                        : '0.0 km',
                    icon: Icons.alt_route,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildMetricTile(
                    label: 'Total Rides',
                    value: '${state.totalRidesCount}',
                    icon: Icons.two_wheeler,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildMetricTile(
                    label: 'Avg. Speed',
                    value: state.totalRidesCount > 0
                        ? '${state.averageRidingSpeedKmh.round()} km/h'
                        : '–',
                    icon: Icons.speed,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            if (_selectedTab == 0) ...[
              // Recent Rides Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Recent Rides',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: 0.5,
                    ),
                  ),
                  if (rides.isNotEmpty)
                    Text(
                      '${rides.length} ${rides.length == 1 ? 'ride' : 'rides'}',
                      style: const TextStyle(fontSize: 11, color: KtmTheme.textSecondary),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Empty state or real rides list
              if (rides.isEmpty)
                _buildEmptyState()
              else
                ...rides.map((r) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _buildRideCard(context, state, r),
                    )),
            ] else ...[
              // Stats Overview View
              _buildStatsDetailCard(state),
            ],
          ],
        ),
      ),
    );
  }



  Widget _buildEmptyState() {
    return KtmCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      child: Center(
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: const Color(0x22FF6600),
                shape: BoxShape.circle,
                border: Border.all(color: KtmTheme.borderOrange),
              ),
              child: Icon(Icons.two_wheeler, color: KtmTheme.orange, size: 28),
            ),
            const SizedBox(height: 16),
            const Text(
              'No Recorded Rides Yet',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white),
            ),
            const SizedBox(height: 6),
            const Text(
              'Your rides will be recorded automatically when connected to your KTM Duke and moving, or you can record manually using the button above.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: KtmTheme.textSecondary, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricTile({required String label, required String value, required IconData icon}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: KtmTheme.orange, size: 18),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: KtmTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRideCard(BuildContext context, AppStateProvider state, RideRecord r) {
    final isAuto = r.recordingType == 'automatic';

    return KtmCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0x22FF6600),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: KtmTheme.borderOrange),
            ),
            child: Icon(Icons.two_wheeler, color: KtmTheme.orange, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        r.title,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: isAuto ? const Color(0x2200E676) : const Color(0x22FF6600),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: isAuto ? KtmTheme.success : KtmTheme.orange,
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        isAuto ? 'AUTO' : 'MANUAL',
                        style: TextStyle(
                          fontSize: 8,
                          fontWeight: FontWeight.w900,
                          color: isAuto ? KtmTheme.success : KtmTheme.orange,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${r.distanceKm.toStringAsFixed(1)} km • ${r.durationStr} • ${r.avgSpeed.toStringAsFixed(0)} km/h',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white70),
                ),
                const SizedBox(height: 2),
                Text(
                  '${r.date} • ${r.startTimeStr} - ${r.endTimeStr}',
                  style: const TextStyle(fontSize: 10, color: KtmTheme.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 18, color: Colors.white38),
            onPressed: () => _confirmDeleteRide(context, state, r),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteRide(BuildContext context, AppStateProvider state, RideRecord r) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF141416),
        title: const Text('Delete Ride', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
        content: Text(
          'Delete ride recorded on ${r.date} (${r.distanceKm.toStringAsFixed(1)} km)?\nTotal distance will be recalculated.',
          style: const TextStyle(color: KtmTheme.textSecondary, fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(dialogCtx).pop();
              await state.deleteRideRecord(r.id);
            },
            style: ElevatedButton.styleFrom(backgroundColor: KtmTheme.danger),
            child: const Text('Delete', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsDetailCard(AppStateProvider state) {
    return Column(
      children: [
        KtmCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Riding Statistics & Summary',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white),
              ),
              const SizedBox(height: 4),
              const Text(
                'Calculated metrics from your genuine GPS recorded trips',
                style: TextStyle(fontSize: 11, color: KtmTheme.textSecondary),
              ),
              const SizedBox(height: 18),
              _statRow('Total Traveled Distance', '${state.totalRideDistanceKm.toStringAsFixed(1)} km'),
              const Divider(color: Colors.white10, height: 18),
              _statRow('Total Recorded Rides', '${state.totalRidesCount}'),
              const Divider(color: Colors.white10, height: 18),
              _statRow('Total Riding Time', state.totalRidingTimeStr),
              const Divider(color: Colors.white10, height: 18),
              _statRow('Average Speed', state.totalRidesCount > 0 ? '${state.averageRidingSpeedKmh.toStringAsFixed(1)} km/h' : '–'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _statRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
        Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white)),
      ],
    );
  }
}