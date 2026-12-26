import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_models.dart';
import '../providers/app_state.dart';
import '../services/maintenance_notification_service.dart';
import '../theme/ktm_theme.dart';
import '../widgets/ktm_card.dart';
import '../widgets/ktm_segmented_tab.dart';

class ServiceReminderScreen extends StatefulWidget {
  const ServiceReminderScreen({super.key});

  @override
  State<ServiceReminderScreen> createState() => _ServiceReminderScreenState();
}

class _ServiceReminderScreenState extends State<ServiceReminderScreen> {
  int _selectedTab = 0; // 0: Upcoming, 1: History

  @override
  void initState() {
    super.initState();
    MaintenanceNotificationService().addListener(_onNotificationStateChanged);
  }

  void _onNotificationStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    MaintenanceNotificationService().removeListener(_onNotificationStateChanged);
    super.dispose();
  }

  void _showCustomizeIntervalDialog(BuildContext context, AppStateProvider state, ServiceReminder reminder) {
    final kmController = TextEditingController(text: '${reminder.intervalKm}');
    final daysController = TextEditingController(text: reminder.intervalDays != null ? '${reminder.intervalDays}' : '');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF141416),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: KtmTheme.orange, width: 1.5),
          ),
          title: Row(
            children: [
              Icon(Icons.tune, color: KtmTheme.orange, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Customize Interval: ${reminder.title}',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Configure repeat reminder interval for this task. The next due odometer will be calculated from your last confirmed completion reading:',
                style: TextStyle(fontSize: 11, color: Colors.white70, height: 1.4),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: kmController,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                decoration: InputDecoration(
                  labelText: 'Repeat Every (KM)',
                  labelStyle: const TextStyle(color: Colors.white60, fontSize: 12),
                  suffixText: 'km',
                  suffixStyle: TextStyle(color: KtmTheme.orange, fontWeight: FontWeight.bold),
                  filled: true,
                  fillColor: const Color(0xFF0D0E13),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: daysController,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                decoration: InputDecoration(
                  labelText: 'Repeat Every (Days / optional)',
                  labelStyle: const TextStyle(color: Colors.white60, fontSize: 12),
                  suffixText: 'days',
                  suffixStyle: TextStyle(color: KtmTheme.orange, fontWeight: FontWeight.bold),
                  filled: true,
                  fillColor: const Color(0xFF0D0E13),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 12),
              const Text('Quick KM Presets:', style: TextStyle(fontSize: 10, color: Colors.white60)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [500, 600, 1000, 3000, 5000, 10000].map((km) {
                  final isSel = kmController.text == '$km';
                  return InkWell(
                    onTap: () {
                      setDialogState(() {
                        kmController.text = '$km';
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isSel ? KtmTheme.orange : const Color(0xFF1E222B),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '$km km',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isSel ? Colors.white : Colors.white70,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
            ),
            ElevatedButton(
              onPressed: () {
                final km = int.tryParse(kmController.text.trim());
                final days = int.tryParse(daysController.text.trim());
                if (km != null && km > 0) {
                  state.updateMaintenanceInterval(reminder.id, intervalKm: km, intervalDays: days);
                }
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: const Color(0xFF141416),
                    content: Text(
                      '🔧 ${reminder.title} interval updated to $km km. Background alerts armed.',
                      style: const TextStyle(color: Color(0xFF00E676), fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: KtmTheme.orange,
                foregroundColor: Colors.white,
              ),
              child: const Text('Save Interval'),
            ),
          ],
        ),
      ),
    );
  }

  void _showMarkCompletedDialog(BuildContext context, AppStateProvider state, ServiceReminder reminder) {
    final odoController = TextEditingController(text: '${state.activeBike.odometer}');
    final notesController = TextEditingController(text: 'Routine service');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141416),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF00E676), width: 1.5),
        ),
        title: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Color(0xFF00E676), size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Complete: ${reminder.title}',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Record completion reading. Next reminder will automatically be scheduled from this confirmed odometer reading:',
              style: TextStyle(fontSize: 11, color: Colors.white70, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: odoController,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              decoration: InputDecoration(
                labelText: 'Completed at Odometer (KM)',
                labelStyle: const TextStyle(color: Colors.white60, fontSize: 12),
                suffixText: 'km',
                suffixStyle: TextStyle(color: KtmTheme.orange, fontWeight: FontWeight.bold),
                filled: true,
                fillColor: const Color(0xFF0D0E13),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notesController,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                labelText: 'Notes / Service Center (optional)',
                labelStyle: const TextStyle(color: Colors.white60, fontSize: 12),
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
              final odo = int.tryParse(odoController.text.trim()) ?? state.activeBike.odometer;
              final notes = notesController.text.trim();
              await state.markMaintenanceTaskCompleted(
                reminder.id,
                atOdometer: odo,
                notes: notes.isNotEmpty ? notes : null,
              );
              if (context.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: const Color(0xFF141416),
                    content: Text(
                      '✓ ${reminder.title} marked completed at $odo km. Added to Maintenance History.',
                      style: const TextStyle(color: Color(0xFF00E676), fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00E676),
              foregroundColor: Colors.black,
            ),
            child: const Text('Confirm Done', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showAddCustomTaskDialog(BuildContext context, AppStateProvider state) {
    final titleController = TextEditingController();
    final kmController = TextEditingController(text: '3000');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141416),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: KtmTheme.orange, width: 1.5),
        ),
        title: Row(
          children: [
            Icon(Icons.add_task_rounded, color: KtmTheme.orange, size: 22),
            const SizedBox(width: 8),
            const Text(
              'Add Custom Maintenance Task',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Add your custom motorcycle service task (e.g. Coolant Flush, Spark Plug Replacement, Fork Oil):',
              style: TextStyle(fontSize: 11, color: Colors.white70, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: titleController,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              decoration: InputDecoration(
                labelText: 'Task Title',
                labelStyle: const TextStyle(color: Colors.white60, fontSize: 12),
                hintText: 'e.g. Motul Coolant Flush',
                hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
                filled: true,
                fillColor: const Color(0xFF0D0E13),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: kmController,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              decoration: InputDecoration(
                labelText: 'Interval (KM)',
                labelStyle: const TextStyle(color: Colors.white60, fontSize: 12),
                suffixText: 'km',
                suffixStyle: TextStyle(color: KtmTheme.orange, fontWeight: FontWeight.bold),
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
              final title = titleController.text.trim();
              final km = int.tryParse(kmController.text.trim()) ?? 3000;
              if (title.isNotEmpty) {
                await state.addCustomMaintenanceTask(title: title, intervalKm: km);
              }
              if (context.mounted) Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: KtmTheme.orange,
              foregroundColor: Colors.white,
            ),
            child: const Text('Add Task'),
          ),
        ],
      ),
    );
  }

  void _showOdometerDialog(BuildContext context, AppStateProvider state) {
    final currentOdo = state.activeBike.odometer;
    final controller = TextEditingController(text: '$currentOdo');
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final enteredVal = int.tryParse(controller.text.trim()) ?? currentOdo;
          final isLower = enteredVal < currentOdo;

          return AlertDialog(
            backgroundColor: const Color(0xFF141416),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: isLower ? Colors.amber : KtmTheme.orange, width: 1.5),
            ),
            title: Row(
              children: [
                Icon(isLower ? Icons.warning_amber_rounded : Icons.edit_road, color: isLower ? Colors.amber : KtmTheme.orange, size: 22),
                const SizedBox(width: 8),
                Text(
                  isLower ? 'Confirm Odometer Correction' : 'Update Odometer',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isLower) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.amber.withValues(alpha: 0.5)),
                    ),
                    child: Text(
                      'Warning: $enteredVal km is lower than your current odometer ($currentOdo km). Accidental overwriting is protected. Explicit confirmation required to correct.',
                      style: const TextStyle(color: Colors.amber, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                ] else ...[
                  const Text(
                    'Manually entered odometer reading. All service reminders will synchronize automatically:',
                    style: TextStyle(fontSize: 11, color: Colors.white70, height: 1.4),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setDialogState(() {}),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                  decoration: InputDecoration(
                    suffixText: 'km',
                    suffixStyle: TextStyle(color: KtmTheme.orange, fontWeight: FontWeight.bold),
                    filled: true,
                    fillColor: const Color(0xFF0D0E13),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: isLower ? Colors.amber : KtmTheme.orange)),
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
                onPressed: () {
                  final newOdo = int.tryParse(controller.text.trim());
                  if (newOdo != null) {
                    state.updateOdometer(newOdo);
                  }
                  Navigator.pop(ctx);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: isLower ? Colors.amber : KtmTheme.orange,
                  foregroundColor: isLower ? Colors.black : Colors.white,
                ),
                child: Text(isLower ? 'Confirm Correction' : 'Save Odometer'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final odo = state.activeBike.odometer;
    final reminders = state.serviceReminders;
    final history = state.activeBikeMaintenanceEntries;

    // Check if there is an active due reminder for notification banner
    final dueAlert = reminders.where((r) => r.dueOdometer <= odo).toList();

    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0C),
      appBar: AppBar(
        title: const Text('SERVICE REMINDER'),
        backgroundColor: const Color(0xFF0D0E13),
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Update Manual Odometer',
            icon: Icon(Icons.edit_calendar, color: KtmTheme.orange),
            onPressed: () => _showOdometerDialog(context, state),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Interactive Due Notification Banner with Done & Not Done Actions
            if (dueAlert.isNotEmpty) ...[
              _buildDueNotificationBanner(context, state, dueAlert.first),
              const SizedBox(height: 14),
            ],

            // Tabs: Upcoming / History
            KtmSegmentedTab(
              tabs: const ['Upcoming', 'History'],
              selectedIndex: _selectedTab,
              onTabChanged: (index) => setState(() => _selectedTab = index),
            ),
            const SizedBox(height: 18),

            // Odometer Banner
            KtmCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'CURRENT ODOMETER (MANUAL)',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: KtmTheme.textSecondary, letterSpacing: 0.5),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$odo km',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => _showOdometerDialog(context, state),
                    icon: Icon(Icons.edit, size: 14, color: KtmTheme.orange),
                    label: const Text('Update', style: TextStyle(color: Colors.white, fontSize: 11)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.white24),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            if (_selectedTab == 0) ...[
              // Upcoming Service Tasks with Configurable Intervals & Mark Done
              ...reminders.map((reminder) {
                final remaining = reminder.dueOdometer - odo;
                final isUrgent = remaining <= 250;
                final icon = _getTaskIcon(reminder.taskType);

                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _buildServiceCard(
                    context: context,
                    state: state,
                    reminder: reminder,
                    title: reminder.title,
                    dueText: reminder.status,
                    progress: reminder.percentage,
                    icon: icon,
                    isUrgent: isUrgent,
                    onCustomize: () => _showCustomizeIntervalDialog(context, state, reminder),
                    onMarkDone: () => _showMarkCompletedDialog(context, state, reminder),
                  ),
                );
              }),
              const SizedBox(height: 10),

              // Add Custom Maintenance Task Button
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: () => _showAddCustomTaskDialog(context, state),
                  icon: Icon(Icons.add_task_rounded, color: KtmTheme.orange, size: 18),
                  label: Text(
                    '+ Add Custom Maintenance Task',
                    style: TextStyle(color: KtmTheme.orange, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: KtmTheme.orange, width: 1.2),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Action button: View Service History
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => setState(() => _selectedTab = 1),
                  child: const Text('View Service History'),
                ),
              ),
            ] else ...[
              // Real Maintenance History Tab
              if (history.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
                  decoration: BoxDecoration(
                    color: const Color(0xFF141416),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: const Column(
                    children: [
                      Icon(Icons.history_toggle_off_rounded, color: Colors.white24, size: 48),
                      SizedBox(height: 12),
                      Text(
                        'No Maintenance History Yet',
                        style: TextStyle(color: Colors.white70, fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Mark service tasks as completed or log maintenance entries to track your motorcycle history.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white38, fontSize: 12),
                      ),
                    ],
                  ),
                )
              else
                ...history.map((entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _buildRealHistoryCard(context, state, entry),
                    )),
            ],
          ],
        ),
      ),
    );
  }

  // Due Notification Banner with Rider Actions: Done / Not Done
  Widget _buildDueNotificationBanner(BuildContext context, AppStateProvider state, ServiceReminder reminder) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1412),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: KtmTheme.orange, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: KtmTheme.orange.withValues(alpha: 0.2),
            blurRadius: 14,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: KtmTheme.orange.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.notifications_active_rounded, color: KtmTheme.orange, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${reminder.title} is due. Have you completed it?',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => state.snoozeMaintenanceTask(reminder.id),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white70,
                    side: const BorderSide(color: Colors.white24),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('Not Done', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => _showMarkCompletedDialog(context, state, reminder),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00E676),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('Done', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildServiceCard({
    required BuildContext context,
    required AppStateProvider state,
    required ServiceReminder reminder,
    required String title,
    required String dueText,
    required double progress,
    required IconData icon,
    required bool isUrgent,
    required VoidCallback onCustomize,
    required VoidCallback onMarkDone,
  }) {
    return KtmCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isUrgent ? const Color(0x26FF3B30) : const Color(0x26FF6600),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: isUrgent ? KtmTheme.danger : KtmTheme.orange),
                ),
                child: Icon(icon, color: isUrgent ? KtmTheme.danger : KtmTheme.orange, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dueText,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isUrgent ? KtmTheme.danger : KtmTheme.orange,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: const Color(0xFF1E222B),
              valueColor: AlwaysStoppedAnimation<Color>(isUrgent ? KtmTheme.danger : KtmTheme.orange),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Every ${reminder.intervalKm} km',
                  style: const TextStyle(fontSize: 11, color: Colors.white54, fontWeight: FontWeight.bold),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    children: [
                      InkWell(
                        onTap: onCustomize,
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0x1AFF6600),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0x4DFF6600)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.tune, size: 12, color: KtmTheme.orange),
                              const SizedBox(width: 4),
                              Text(
                                'Customize',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: KtmTheme.orange),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: onMarkDone,
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0x1A00E676),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0x4D00E676)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle_outline_rounded, size: 12, color: Color(0xFF00E676)),
                              SizedBox(width: 4),
                              Text(
                                'Mark Done',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF00E676)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRealHistoryCard(BuildContext context, AppStateProvider state, MaintenanceEntry entry) {
    return KtmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  entry.maintenanceType,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0x2600E676),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'COMPLETED',
                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF00E676)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                '${entry.odometerKm} km • ${entry.dateStr}',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: KtmTheme.orange),
              ),
              if (entry.nextServiceOdo != null) ...[
                const SizedBox(width: 8),
                Text(
                  '• Next Due: ${entry.nextServiceOdo} km',
                  style: const TextStyle(fontSize: 11, color: Colors.white60),
                ),
              ],
            ],
          ),
          if (entry.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              entry.description,
              style: const TextStyle(fontSize: 11, color: KtmTheme.textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  IconData _getTaskIcon(String taskType) {
    switch (taskType) {
      case 'engine_oil':
        return Icons.oil_barrel;
      case 'chain_lube':
        return Icons.link;
      case 'tyre_check':
        return Icons.tire_repair;
      case 'brake_inspection':
        return Icons.disc_full_rounded;
      case 'air_filter':
        return Icons.filter_alt_rounded;
      case 'general_service':
      case 'next_service':
        return Icons.build_circle;
      default:
        return Icons.build_circle_rounded;
    }
  }
}
