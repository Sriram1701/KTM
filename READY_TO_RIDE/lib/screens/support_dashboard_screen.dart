import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/remote_support_service.dart';
import '../theme/ktm_theme.dart';

/// Technical Support Dashboard
/// Allows support specialists to monitor, triage, and resolve
/// rider-submitted diagnostic reports across different motorcycle models.
class SupportDashboardScreen extends StatefulWidget {
  const SupportDashboardScreen({super.key});

  @override
  State<SupportDashboardScreen> createState() => _SupportDashboardScreenState();
}

class _SupportDashboardScreenState extends State<SupportDashboardScreen> {
  final RemoteSupportService _supportService = RemoteSupportService();
  String _selectedModelFilter = 'All';
  SupportStatus? _selectedStatusFilter;
  String _searchQuery = '';
  final bool _showTestReportsOnly = false;

  @override
  void initState() {
    super.initState();
    _supportService.addListener(_onServiceChanged);
  }

  @override
  void dispose() {
    _supportService.removeListener(_onServiceChanged);
    super.dispose();
  }

  void _onServiceChanged() {
    if (mounted) setState(() {});
  }

  Color _getStatusColor(SupportStatus status) {
    switch (status) {
      case SupportStatus.received:
        return Colors.blueAccent;
      case SupportStatus.underReview:
        return Colors.orangeAccent;
      case SupportStatus.troubleshootingSuggested:
        return Colors.amberAccent;
      case SupportStatus.waitingForRider:
        return Colors.purpleAccent;
      case SupportStatus.resolved:
        return const Color(0xFF00E676);
      case SupportStatus.physicalInspectionRequired:
        return Colors.redAccent;
    }
  }

  IconData _getStatusIcon(SupportStatus status) {
    switch (status) {
      case SupportStatus.received:
        return Icons.mark_email_unread_rounded;
      case SupportStatus.underReview:
        return Icons.search_rounded;
      case SupportStatus.troubleshootingSuggested:
        return Icons.tips_and_updates_rounded;
      case SupportStatus.waitingForRider:
        return Icons.hourglass_top_rounded;
      case SupportStatus.resolved:
        return Icons.check_circle_rounded;
      case SupportStatus.physicalInspectionRequired:
        return Icons.build_circle_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final allTickets = _supportService.allTickets;

    // Filter tickets
    final filteredTickets = allTickets.where((t) {
      if (_selectedModelFilter != 'All' && !t.bikeModel.toLowerCase().contains(_selectedModelFilter.toLowerCase())) {
        return false;
      }
      if (_selectedStatusFilter != null && t.status != _selectedStatusFilter) {
        return false;
      }
      if (_showTestReportsOnly && !t.isTestReport) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final matchId = t.ticketId.toLowerCase().contains(query);
        final matchModel = t.bikeModel.toLowerCase().contains(query);
        final matchNotes = t.riderNotes.toLowerCase().contains(query);
        final matchCategory = t.primaryIssueCategory.toLowerCase().contains(query);
        if (!matchId && !matchModel && !matchNotes && !matchCategory) {
          return false;
        }
      }
      return true;
    }).toList();

    // Calculate recurring problem metrics
    final totalReports = allTickets.length;
    final tftIssues = allTickets.where((t) => t.primaryIssueCategory.contains('TFT') || t.issueSummary.contains('TFT')).length;
    final hardwareInspection = allTickets.where((t) => t.requiresPhysicalInspection).length;
    final resolvedCount = allTickets.where((t) => t.status == SupportStatus.resolved).length;

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SUPPORT SPECIALIST DASHBOARD',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 1.1),
            ),
            Text(
              'Technical Remote Diagnostics Triage',
              style: TextStyle(fontSize: 10, color: KtmTheme.textSecondary),
            ),
          ],
        ),
        backgroundColor: KtmTheme.background,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          // Security & Auth Banner
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF141416),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.greenAccent.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.verified_user_rounded, color: Color(0xFF00E676), size: 20),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AUTHORIZED SUPPORT PORTAL ACTIVE',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF00E676), letterSpacing: 0.8),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Encrypted session • Audit log active • Sensitive user data automatically sanitized',
                        style: TextStyle(fontSize: 10, color: KtmTheme.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Recurring Issue Analytics Overview
          const Text(
            'CROSS-FLEET RECURRING ISSUE METRICS',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 1.0),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _metricTile('TOTAL REPORTS', '$totalReports', Colors.white, Icons.assignment_outlined),
              const SizedBox(width: 8),
              _metricTile('TFT FAILURES', '$tftIssues', Colors.orangeAccent, Icons.memory_rounded),
              const SizedBox(width: 8),
              _metricTile('PHYSICAL INSPECTION', '$hardwareInspection', Colors.redAccent, Icons.build_circle_outlined),
              const SizedBox(width: 8),
              _metricTile('RESOLVED', '$resolvedCount', const Color(0xFF00E676), Icons.check_circle_outline_rounded),
            ],
          ),
          const SizedBox(height: 16),

          // Search & Filter Bar
          TextField(
            onChanged: (val) => setState(() => _searchQuery = val),
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Search by Ticket ID, model, or symptoms...',
              hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
              prefixIcon: const Icon(Icons.search, color: Colors.white38, size: 20),
              filled: true,
              fillColor: const Color(0xFF141416),
              contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Colors.white12),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Colors.white12),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: KtmTheme.orange),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Bike Model Filters
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _modelChip('All'),
                const SizedBox(width: 6),
                _modelChip('Duke 390'),
                const SizedBox(width: 6),
                _modelChip('Duke 160'),
                const SizedBox(width: 6),
                _modelChip('250 Adventure'),
                const SizedBox(width: 6),
                _statusDropdownChip(),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Ticket List Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'SUBMITTED TICKETS (${filteredTickets.length})',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary, letterSpacing: 0.8),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _selectedModelFilter == 'All' ? 'Fleet-wide' : '$_selectedModelFilter only',
                style: TextStyle(fontSize: 10, color: KtmTheme.orange, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (filteredTickets.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFF141416),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white10),
              ),
              child: const Column(
                children: [
                  Icon(Icons.inbox_rounded, color: Colors.white24, size: 40),
                  SizedBox(height: 10),
                  Text('No diagnostic reports matching filter criteria', style: TextStyle(color: Colors.white54, fontSize: 13)),
                ],
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filteredTickets.length,
              separatorBuilder: (context, index) => const SizedBox(height: 10),
              itemBuilder: (ctx, idx) {
                final ticket = filteredTickets[idx];
                return _ticketCard(context, ticket);
              },
            ),


          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _metricTile(String label, String value, Color color, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF141416),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: Colors.white54),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modelChip(String model) {
    final isSelected = _selectedModelFilter == model;
    return GestureDetector(
      onTap: () => setState(() => _selectedModelFilter = model),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? KtmTheme.orange.withValues(alpha: 0.2) : const Color(0xFF141416),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? KtmTheme.orange : Colors.white12,
          ),
        ),
        child: Text(
          model,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            color: isSelected ? KtmTheme.orange : Colors.white70,
          ),
        ),
      ),
    );
  }

  Widget _statusDropdownChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _selectedStatusFilter != null ? KtmTheme.orange : Colors.white12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<SupportStatus?>(
          value: _selectedStatusFilter,
          dropdownColor: const Color(0xFF1E2130),
          isDense: true,
          hint: const Text('Status Filter', style: TextStyle(color: Colors.white70, fontSize: 11)),
          style: const TextStyle(color: Colors.white, fontSize: 11),
          items: [
            const DropdownMenuItem(value: null, child: Text('All Statuses')),
            ...SupportStatus.values.map(
              (s) => DropdownMenuItem(
                value: s,
                child: Text(s.displayName),
              ),
            ),
          ],
          onChanged: (val) => setState(() => _selectedStatusFilter = val),
        ),
      ),
    );
  }

  Widget _ticketCard(BuildContext context, RemoteDiagnosticTicket ticket) {
    final statusColor = _getStatusColor(ticket.status);
    final statusIcon = _getStatusIcon(ticket.status);
    final dateStr = DateFormat('MMM dd, HH:mm').format(ticket.submittedAt);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: ticket.requiresPhysicalInspection ? Colors.redAccent.withValues(alpha: 0.4) : Colors.white10,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _openTicketDetailModal(context, ticket),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top row: Ticket ID, Test badge & Status Pill
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Text(
                          ticket.ticketId,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.8),
                        ),
                        if (ticket.isTestReport) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.blueAccent.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: Colors.blueAccent.withValues(alpha: 0.3)),
                            ),
                            child: const Text(
                              'TEST DATA',
                              style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: Colors.lightBlueAccent),
                            ),
                          ),
                        ],
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(statusIcon, color: statusColor, size: 12),
                          const SizedBox(width: 4),
                          Text(
                            ticket.status.displayName.toUpperCase(),
                            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: statusColor),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Motorcycle & Device Info
                Row(
                  children: [
                    Icon(Icons.two_wheeler_rounded, size: 14, color: KtmTheme.orange),
                    const SizedBox(width: 6),
                    Text(
                      '${ticket.bikeModel} (${ticket.bikeYear}) • ${ticket.odometerKm} km',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    const Spacer(),
                    Text(
                      dateStr,
                      style: const TextStyle(fontSize: 10, color: Colors.white38),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${ticket.phoneModel} • ${ticket.androidVersion} • App v${ticket.appVersion}',
                  style: const TextStyle(fontSize: 10, color: KtmTheme.textSecondary),
                ),
                const SizedBox(height: 10),

                // Primary Issue Category & Summary
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            ticket.requiresPhysicalInspection ? Icons.warning_amber_rounded : Icons.info_outline_rounded,
                            size: 13,
                            color: ticket.requiresPhysicalInspection ? Colors.redAccent : Colors.orangeAccent,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            ticket.primaryIssueCategory.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: ticket.requiresPhysicalInspection ? Colors.redAccent : Colors.orangeAccent,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        ticket.issueSummary,
                        style: const TextStyle(fontSize: 11, color: Colors.white70),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Footer: Stages passed & tap for review
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Overall: ${ticket.overallResult} (${ticket.diagnosticSummary['passed'] ?? 0}/${ticket.diagnosticSummary['totalStages'] ?? 14} stages passed)',
                      style: TextStyle(
                        fontSize: 9.5,
                        color: ticket.overallResult == 'PASSED'
                            ? const Color(0xFF00E676)
                            : (ticket.overallResult == 'PARTIALLY_WORKING' ? Colors.amber : Colors.redAccent),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Row(
                      children: [
                        Text('Triage & Guidance', style: TextStyle(fontSize: 10.5, color: KtmTheme.orange, fontWeight: FontWeight.bold)),
                        Icon(Icons.chevron_right_rounded, size: 14, color: KtmTheme.orange),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openTicketDetailModal(BuildContext context, RemoteDiagnosticTicket ticket) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF10121A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _SupportTicketDetailView(
        ticket: ticket,
        supportService: _supportService,
      ),
    );
  }
}

/// Detailed Modal for Triage, Troubleshooting Guidance, and Status Update
class _SupportTicketDetailView extends StatefulWidget {
  final RemoteDiagnosticTicket ticket;
  final RemoteSupportService supportService;

  const _SupportTicketDetailView({
    required this.ticket,
    required this.supportService,
  });

  @override
  State<_SupportTicketDetailView> createState() => _SupportTicketDetailViewState();
}

class _SupportTicketDetailViewState extends State<_SupportTicketDetailView> {
  late SupportStatus _currentStatus;
  final TextEditingController _guidanceController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _currentStatus = widget.ticket.status;
    _guidanceController.text = widget.ticket.troubleshootingGuidance ?? '';
  }

  @override
  void dispose() {
    _guidanceController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ticket = widget.ticket;

    return Container(
      height: MediaQuery.of(context).size.height * 0.90,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag Handle
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        ticket.ticketId,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.8),
                      ),
                      if (ticket.isTestReport) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.blue.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text('TEST DATA', style: TextStyle(color: Colors.lightBlueAccent, fontSize: 8.5, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    '${ticket.bikeModel} (${ticket.bikeYear}) • ${ticket.phoneModel}',
                    style: const TextStyle(fontSize: 11, color: KtmTheme.textSecondary),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white70),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Colors.white12),
          const SizedBox(height: 12),

          Expanded(
            child: ListView(
              children: [
                // Rider Problem Statement
                if (ticket.riderNotes.isNotEmpty) ...[
                  const Text('RIDER REPORTED SYMPTOMS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary)),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141416),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Text(
                      ticket.riderNotes,
                      style: const TextStyle(fontSize: 12, color: Colors.white, fontStyle: FontStyle.italic),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // Update Status Section
                const Text('TICKET STATUS WORKFLOW', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF141416),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Column(
                    children: [
                      DropdownButtonFormField<SupportStatus>(
                        initialValue: _currentStatus,
                        dropdownColor: const Color(0xFF1E2130),
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                        decoration: const InputDecoration(
                          labelText: 'Assigned Support Status',
                          labelStyle: TextStyle(color: Colors.white60, fontSize: 12),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                        items: SupportStatus.values.map((s) {
                          return DropdownMenuItem(
                            value: s,
                            child: Text(s.displayName),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _currentStatus = val);
                        },
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _currentStatus.description,
                        style: const TextStyle(fontSize: 10.5, color: Colors.white54),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Troubleshooting Guidance Box (Edit by engineer)
                const Text('TROUBLESHOOTING RECOMMENDATION (VISIBLE TO RIDER)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary)),
                const SizedBox(height: 6),
                TextField(
                  controller: _guidanceController,
                  maxLines: 4,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                  decoration: InputDecoration(
                    hintText: 'Enter verified software fix, pairing cache clear steps, or physical workshop inspection requirement...',
                    hintStyle: const TextStyle(color: Colors.white38, fontSize: 11),
                    filled: true,
                    fillColor: const Color(0xFF141416),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Colors.white12)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Colors.white12)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: KtmTheme.orange)),
                  ),
                ),
                const SizedBox(height: 14),

                // Add Internal Support Engineer Note
                const Text('INTERNAL SUPPORT ENGINEER NOTE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary)),
                const SizedBox(height: 6),
                TextField(
                  controller: _noteController,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                  decoration: InputDecoration(
                    hintText: 'e.g. Verified with dealer bulletin #24-08; firmware update required.',
                    hintStyle: const TextStyle(color: Colors.white38, fontSize: 11),
                    filled: true,
                    fillColor: const Color(0xFF141416),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Colors.white12)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Colors.white12)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: KtmTheme.orange)),
                  ),
                ),
                const SizedBox(height: 14),

                // Support Audit Trail
                const Text('TAMPER-EVIDENT AUDIT TRAIL', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: KtmTheme.textSecondary)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF141416),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Column(
                    children: ticket.auditTrail.map((entry) {
                      final timeStr = DateFormat('MMM dd, HH:mm:ss').format(entry.timestamp);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.circle, size: 6, color: KtmTheme.orange),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        entry.actor,
                                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white),
                                      ),
                                      Text(timeStr, style: const TextStyle(fontSize: 9, color: Colors.white38)),
                                    ],
                                  ),
                                  Text(
                                    entry.action,
                                    style: const TextStyle(fontSize: 10, color: Colors.white70),
                                  ),
                                  if (entry.details != null && entry.details!.isNotEmpty) ...[
                                    Text(
                                      entry.details!,
                                      style: const TextStyle(fontSize: 9.5, color: KtmTheme.textSecondary, fontStyle: FontStyle.italic),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),

          // Bottom Action: Save Changes
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              icon: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2))
                  : const Icon(Icons.save_rounded, color: Colors.black),
              label: Text(
                _saving ? 'SAVING...' : 'UPDATE TICKET & AUDIT LOG',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.black, letterSpacing: 0.8),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: KtmTheme.orange,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _saving
                  ? null
                  : () async {
                      final navigator = Navigator.of(context);
                      final messenger = ScaffoldMessenger.of(context);
                      final ticketId = ticket.ticketId;
                      setState(() => _saving = true);
                      await widget.supportService.updateTicketStatus(
                        ticketId: ticket.ticketId,
                        newStatus: _currentStatus,
                        engineerName: 'Support Specialist (Local)',
                        note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
                        updatedGuidance: _guidanceController.text.trim().isEmpty ? null : _guidanceController.text.trim(),
                      );
                      if (!mounted) return;
                      navigator.pop();
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text('Ticket $ticketId updated successfully.'),
                          backgroundColor: const Color(0xFF141416),
                        ),
                      );
                    },
            ),
          ),
        ],
      ),
    );
  }
}
