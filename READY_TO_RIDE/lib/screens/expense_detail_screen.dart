import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../theme/ktm_theme.dart';
import 'add_expense_screen.dart';

class ExpenseDetailScreen extends StatelessWidget {
  final String entryId;

  const ExpenseDetailScreen({super.key, required this.entryId});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final entries = state.activeBikeExpenseEntries;
    final index = entries.indexWhere((e) => e.id == entryId);

    if (index == -1) {
      return Scaffold(
        appBar: AppBar(title: const Text('EXPENSE DETAIL')),
        body: const Center(
          child: Text('Expense entry not found or deleted', style: TextStyle(color: Colors.white70)),
        ),
      );
    }

    final entry = entries[index];
    final dateStr = DateFormat('dd MMM yyyy, hh:mm a').format(entry.createdAt);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'EXPENSE DETAIL',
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
                            child: Icon(_getCategoryIcon(entry.category), color: KtmTheme.orange, size: 24),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entry.category,
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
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
                            '₹ ${entry.amount.round()}',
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
                          _buildDetailRow('Category', entry.category),
                          _divider(),
                          _buildDetailRow('Amount', '₹ ${entry.amount.toStringAsFixed(2)}'),
                          _divider(),
                          _buildDetailRow('ODO Reading', '${entry.odometerKm} km'),
                          if (entry.vendor.isNotEmpty) ...[
                            _divider(),
                            _buildDetailRow('Vendor / Service Center', entry.vendor),
                          ],
                          if (entry.description.isNotEmpty) ...[
                            _divider(),
                            _buildDetailRow('Description', entry.description),
                          ],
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
                          MaterialPageRoute(builder: (ctx) => AddExpenseScreen(existingEntry: entry)),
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
                            title: const Text('Delete Expense?', style: TextStyle(color: Colors.white)),
                            content: const Text(
                              'Are you sure you want to delete this expense record? This will permanently update all expense analytics.',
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
                          await state.deleteExpenseEntry(entry.id);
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

  IconData _getCategoryIcon(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('oil') && !lower.contains('filter')) return Icons.opacity;
    if (lower.contains('filter')) return Icons.filter_alt_outlined;
    if (lower.contains('chain')) return Icons.link;
    if (lower.contains('tyre') || lower.contains('tire')) return Icons.album_outlined;
    if (lower.contains('brake')) return Icons.pan_tool_outlined;
    if (lower.contains('service')) return Icons.build_circle_outlined;
    if (lower.contains('repair')) return Icons.home_repair_service_outlined;
    if (lower.contains('insurance')) return Icons.shield_outlined;
    if (lower.contains('accessory')) return Icons.motorcycle;
    return Icons.receipt_long;
  }
}