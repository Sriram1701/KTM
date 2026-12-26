import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/app_models.dart';
import '../providers/app_state.dart';
import '../theme/ktm_theme.dart';

const List<String> ktmMaintenanceTypes = [
  'Engine Oil Change',
  'Oil Filter Change',
  'Air Filter Change',
  'Chain Cleaning & Lubrication',
  'Brake Pad Replacement',
  'Tyre Replacement',
  'General Service',
  'Repairs',
  'Other',
];

class AddMaintenanceScreen extends StatefulWidget {
  final MaintenanceEntry? existingEntry;

  const AddMaintenanceScreen({super.key, this.existingEntry});

  @override
  State<AddMaintenanceScreen> createState() => _AddMaintenanceScreenState();
}

class _AddMaintenanceScreenState extends State<AddMaintenanceScreen> {
  final _formKey = GlobalKey<FormState>();

  late String _selectedType;
  late TextEditingController _amountController;
  late TextEditingController _odoController;
  late TextEditingController _serviceCenterController;
  late TextEditingController _descController;
  late TextEditingController _nextOdoController;
  late DateTime _selectedDate;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final entry = widget.existingEntry;

    _selectedType = entry?.maintenanceType ?? ktmMaintenanceTypes.first;
    _amountController = TextEditingController(
      text: entry != null ? entry.amount.toStringAsFixed(entry.amount % 1 == 0 ? 0 : 2) : '',
    );
    _serviceCenterController = TextEditingController(text: entry?.serviceCenter ?? 'KTM Authorized Service');
    _descController = TextEditingController(text: entry?.description ?? '');
    _nextOdoController = TextEditingController(text: entry?.nextServiceOdo?.toString() ?? '');
    _selectedDate = entry?.date ?? DateTime.now();

    final initialOdo = entry?.odometerKm;
    _odoController = TextEditingController(text: initialOdo?.toString() ?? '');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.existingEntry == null && _odoController.text.isEmpty) {
      final activeOdo = context.read<AppStateProvider>().activeBike.odometer;
      _odoController.text = activeOdo.toString();
      if (_nextOdoController.text.isEmpty) {
        _nextOdoController.text = (activeOdo + 5000).toString();
      }
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _odoController.dispose();
    _serviceCenterController.dispose();
    _descController.dispose();
    _nextOdoController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: now.add(const Duration(days: 1)),
      builder: (context, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: ColorScheme.dark(
            primary: KtmTheme.orange,
            onPrimary: Colors.white,
            surface: Color(0xFF141416),
            onSurface: Colors.white,
          ),
          dialogTheme: const DialogThemeData(backgroundColor: Color(0xFF141416)),
        ),
        child: child!,
      ),
    );

    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    try {
      final amount = double.parse(_amountController.text.trim());
      final odo = int.parse(_odoController.text.trim());
      final serviceCenter = _serviceCenterController.text.trim();
      final desc = _descController.text.trim();
      final nextOdo = _nextOdoController.text.trim().isNotEmpty
          ? int.tryParse(_nextOdoController.text.trim())
          : null;

      final state = context.read<AppStateProvider>();

      if (widget.existingEntry != null) {
        final updated = widget.existingEntry!.copyWith(
          maintenanceType: _selectedType,
          amount: amount,
          odometerKm: odo,
          date: _selectedDate,
          serviceCenter: serviceCenter,
          description: desc,
          nextServiceOdo: nextOdo,
        );
        await state.updateMaintenanceEntry(updated);
      } else {
        await state.addMaintenanceEntry(
          maintenanceType: _selectedType,
          amount: amount,
          odometerKm: odo,
          date: _selectedDate,
          serviceCenter: serviceCenter,
          description: desc,
          nextServiceOdo: nextOdo,
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.existingEntry != null ? 'Maintenance record updated' : 'Maintenance record saved',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            backgroundColor: KtmTheme.orange,
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving record: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final activeBike = state.activeBike;
    final isEditing = widget.existingEntry != null;

    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0C),
      appBar: AppBar(
        title: Text(
          isEditing ? 'EDIT MAINTENANCE' : 'ADD MAINTENANCE',
          style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 0.8),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Active Bike Banner
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF141416),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.two_wheeler, color: KtmTheme.orange, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              activeBike.model,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Colors.white),
                            ),
                            Text(
                              '"${activeBike.nickname}" • ODO: ${activeBike.odometer} ${state.distanceUnit}',
                              style: const TextStyle(fontSize: 11, color: Color(0xFF8E95A5)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Maintenance Type Dropdown
                _buildLabel('Maintenance Type *'),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF141416),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedType,
                      isExpanded: true,
                      dropdownColor: const Color(0xFF181A24),
                      icon: Icon(Icons.arrow_drop_down, color: KtmTheme.orange),
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                      items: ktmMaintenanceTypes.map((type) {
                        return DropdownMenuItem<String>(
                          value: type,
                          child: Text(type),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedType = val);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Cost / Amount
                _buildLabel('Amount (${state.currencySymbol}) *'),
                TextFormField(
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                  decoration: _buildInputDecoration(
                    hintText: 'e.g. 1250',
                    prefixText: '${state.currencySymbol} ',
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) return 'Enter amount (or 0 if covered under warranty)';
                    final n = double.tryParse(val.trim());
                    if (n == null || n < 0) return 'Enter a valid non-negative amount';
                    return null;
                  },
                ),
                const SizedBox(height: 18),

                // Odometer Reading
                _buildLabel('Current Odometer Reading (${state.distanceUnit}) *'),
                TextFormField(
                  controller: _odoController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                  decoration: _buildInputDecoration(
                    hintText: 'e.g. 14200',
                    suffixText: state.distanceUnit,
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) return 'Enter odometer reading';
                    final n = int.tryParse(val.trim());
                    if (n == null || n <= 0) return 'Enter valid odometer';
                    return null;
                  },
                ),
                const SizedBox(height: 18),

                // Date Picker Field
                _buildLabel('Service Date *'),
                InkWell(
                  onTap: _pickDate,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141416),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            DateFormat('dd MMMM yyyy').format(_selectedDate),
                            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(Icons.calendar_today, color: KtmTheme.orange, size: 18),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Service Center / Vendor
                _buildLabel('Service Center / Vendor'),
                TextFormField(
                  controller: _serviceCenterController,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: _buildInputDecoration(hintText: 'e.g. KTM Authorized Service Center'),
                ),
                const SizedBox(height: 18),

                // Next Service Reminder ODO (Optional)
                _buildLabel('Next Service Reminder (${state.distanceUnit}) — Optional'),
                TextFormField(
                  controller: _nextOdoController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: _buildInputDecoration(
                    hintText: 'e.g. 19200 (in 5,000 ${state.distanceUnit})',
                    suffixText: state.distanceUnit,
                  ),
                ),
                const SizedBox(height: 18),

                // Description / Parts Replaced
                _buildLabel('Work Description / Notes'),
                TextFormField(
                  controller: _descController,
                  maxLines: 3,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: _buildInputDecoration(hintText: 'e.g. Motul 7100 10W50 engine oil replaced, chain cleaned and lubed with Motul C2'),
                ),
                const SizedBox(height: 30),

                // Submit Button
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _isSubmitting ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: KtmTheme.orange,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 4,
                    ),
                    child: _isSubmitting
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(
                            isEditing ? 'UPDATE MAINTENANCE' : 'SAVE MAINTENANCE RECORD',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                          ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFFB0B7C3),
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  InputDecoration _buildInputDecoration({
    required String hintText,
    String? prefixText,
    String? suffixText,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(color: Color(0xFF6B7280), fontSize: 13),
      prefixText: prefixText,
      prefixStyle: TextStyle(color: KtmTheme.orange, fontWeight: FontWeight.bold, fontSize: 15),
      suffixText: suffixText,
      suffixStyle: const TextStyle(color: Color(0xFF8E95A5), fontSize: 13),
      filled: true,
      fillColor: const Color(0xFF141416),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white12)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white12)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: KtmTheme.orange, width: 1.5)),
    );
  }
}