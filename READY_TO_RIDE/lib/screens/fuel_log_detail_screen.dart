import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../theme/ktm_theme.dart';
import 'add_fuel_screen.dart';

class FuelLogDetailScreen extends StatelessWidget {
  final String entryId;

  const FuelLogDetailScreen({super.key, required this.entryId});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    // Find the latest computed entry from active bike fuel entries
    final entries = state.activeBikeFuelEntries;
    final index = entries.indexWhere((e) => e.id == entryId);

    if (index == -1) {
      return Scaffold(
        appBar: AppBar(title: const Text('FUEL LOG DETAIL')),
        body: const Center(
          child: Text('Entry not found or deleted', style: TextStyle(color: Colors.white70)),
        ),
      );
    }

    final entry = entries[index];
    final dateStr = DateFormat('dd MMM yyyy, hh:mm a').format(entry.createdAt);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'FUEL LOG DETAIL',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 0.8),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Highlight Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF141416),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: KtmTheme.orange.withValues(alpha: 0.3)),
                        boxShadow: [
                          BoxShadow(
                            color: KtmTheme.orange.withValues(alpha: 0.1),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: KtmTheme.orange.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(Icons.local_gas_station, color: KtmTheme.orange, size: 26),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entry.isFullTank ? 'Full Tank' : 'Partial Refill',
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${entry.quantityLitres.toStringAsFixed(2)} Litres',
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white70),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  dateStr,
                                  style: const TextStyle(fontSize: 11, color: KtmTheme.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '₹ ${entry.totalAmount.round()}',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: KtmTheme.orange,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Details Section
                    const Text(
                      'Details',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.5),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF12141A),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: Column(
                        children: [
                          _buildDetailRow('Fuel Quantity', '${entry.quantityLitres.toStringAsFixed(2)} Litres'),
                          _divider(),
                          _buildDetailRow('Total Amount', '₹ ${entry.totalAmount.toStringAsFixed(2)}'),
                          _divider(),
                          _buildDetailRow('Price Per Litre', '₹ ${entry.pricePerLitre.toStringAsFixed(2)}'),
                          _divider(),
                          _buildDetailRow('ODO Reading', '${entry.odometerKm} km'),
                          _divider(),
                          _buildDetailRow('Refill Type', entry.isFullTank ? 'Full Tank' : 'Partial Refill'),
                          if (entry.stationName.isNotEmpty) ...[
                            _divider(),
                            _buildDetailRow('Fuel Station', entry.stationName),
                          ],
                          if (entry.notes.isNotEmpty) ...[
                            _divider(),
                            _buildDetailRow('Notes', entry.notes),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Mileage Calculation Section
                    const Text(
                      'Mileage Calculation',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.5),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF12141A),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: entry.calculatedMileage != null
                              ? KtmTheme.success.withValues(alpha: 0.3)
                              : Colors.white10,
                        ),
                      ),
                      child: entry.calculatedMileage != null
                          ? Column(
                              children: [
                                _buildDetailRow('Previous Full Tank ODO', '${entry.previousFullTankOdo} km'),
                                _divider(),
                                _buildDetailRow('Current Full Tank ODO', '${entry.odometerKm} km'),
                                _divider(),
                                _buildDetailRow('Distance Travelled', '${entry.distanceTravelled} km'),
                                _divider(),
                                _buildDetailRow('Fuel Used', '${entry.fuelUsedInInterval} L'),
                                _divider(),
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text(
                                        'Mileage',
                                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white),
                                      ),
                                      Text(
                                        '${entry.calculatedMileage} km/L',
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w900,
                                          color: KtmTheme.success,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.info_outline, size: 18, color: KtmTheme.orange.withValues(alpha: 0.8)),
                                    const SizedBox(width: 8),
                                    const Expanded(
                                      child: Text(
                                        'Mileage Pending – Add your next full-tank refill.',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'Mileage is calculated from full-tank to full-tank intervals. Partial refills are accumulated until your next full tank.',
                                  style: TextStyle(fontSize: 11, color: KtmTheme.textSecondary, height: 1.4),
                                ),
                              ],
                            ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),

            // Bottom Action Buttons: Edit and Delete
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(
                children: [
                  // Edit Button
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white24),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit', style: TextStyle(fontWeight: FontWeight.bold)),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (ctx) => AddFuelScreen(existingEntry: entry)),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Delete Button
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF381515),
                        foregroundColor: const Color(0xFFFF5252),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: const BorderSide(color: Color(0x66FF5252)),
                        ),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text('Delete', style: TextStyle(fontWeight: FontWeight.bold)),
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            backgroundColor: const Color(0xFF151822),
                            title: const Text('Delete Fuel Log?', style: TextStyle(color: Colors.white)),
                            content: const Text(
                              'Are you sure you want to delete this fuel entry? This will permanently recalculate all mileage and statistics.',
                              style: TextStyle(color: Colors.white70),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD32F2F)),
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Delete', style: TextStyle(color: Colors.white)),
                              ),
                            ],
                          ),
                        );

                        if (confirm == true) {
                          await state.deleteFuelEntry(entry.id);
                          if (context.mounted) {
                            Navigator.pop(context);
                          }
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12.5, color: KtmTheme.textSecondary, fontWeight: FontWeight.w600)),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 13, color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider() {
    return const Divider(height: 1, color: Colors.white10);
  }
}