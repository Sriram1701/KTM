import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/app_models.dart';
import '../providers/app_state.dart';
import '../theme/ktm_theme.dart';

class AddFuelScreen extends StatefulWidget {
  final FuelEntry? existingEntry;

  const AddFuelScreen({super.key, this.existingEntry});

  @override
  State<AddFuelScreen> createState() => _AddFuelScreenState();
}

class _AddFuelScreenState extends State<AddFuelScreen> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _quantityController;
  late TextEditingController _amountController;
  late TextEditingController _odoController;
  late TextEditingController _stationController;
  late TextEditingController _notesController;

  bool _isFullTank = true;
  late DateTime _selectedDateTime;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final entry = widget.existingEntry;

    _quantityController = TextEditingController(
      text: entry != null ? entry.quantityLitres.toString() : '',
    );
    _amountController = TextEditingController(
      text: entry != null ? entry.totalAmount.toStringAsFixed(entry.totalAmount % 1 == 0 ? 0 : 2) : '',
    );
    _stationController = TextEditingController(text: entry?.stationName ?? '');
    _notesController = TextEditingController(text: entry?.notes ?? '');
    _isFullTank = entry?.isFullTank ?? true;
    _selectedDateTime = entry?.createdAt ?? DateTime.now();

    // Initial ODO suggestion from existing entry or Bike Garage active bike ODO
    final initialOdo = entry?.odometerKm; // will be initialized in didChangeDependencies
    _odoController = TextEditingController(text: initialOdo?.toString() ?? '');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.existingEntry == null && _odoController.text.isEmpty) {
      final activeOdo = context.read<AppStateProvider>().activeBike.odometer;
      _odoController.text = activeOdo.toString();
    }
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _amountController.dispose();
    _odoController.dispose();
    _stationController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  double get _calculatedPricePerLitre {
    final qty = double.tryParse(_quantityController.text) ?? 0.0;
    final amt = double.tryParse(_amountController.text) ?? 0.0;
    if (qty > 0 && amt > 0) {
      return amt / qty;
    }
    return 0.0;
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDateTime,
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

    if (pickedDate != null && mounted) {
      final pickedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(_selectedDateTime),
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

      if (pickedTime != null && mounted) {
        setState(() {
          _selectedDateTime = DateTime(
            pickedDate.year,
            pickedDate.month,
            pickedDate.day,
            pickedTime.hour,
            pickedTime.minute,
          );
        });
      }
    }
  }

  Future<void> _handleSave() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    final qty = double.tryParse(_quantityController.text) ?? 0.0;
    final amt = double.tryParse(_amountController.text) ?? 0.0;
    final odo = int.tryParse(_odoController.text) ?? 0;

    if (qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Fuel quantity must be greater than zero')),
      );
      return;
    }
    if (amt <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Total amount must be greater than zero')),
      );
      return;
    }
    if (odo < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Odometer reading cannot be negative')),
      );
      return;
    }

    final state = context.read<AppStateProvider>();
    final activeBike = state.activeBike;

    // Check if entered ODO is lower than bike's current garage ODO (and user is not editing existing)
    if (widget.existingEntry == null && odo < activeBike.odometer) {
      final shouldProceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF151822),
          title: const Text('Odometer Notice', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Text(
            'The entered ODO ($odo km) is lower than your current Bike Garage ODO (${activeBike.odometer} km). Do you still want to record this log?',
            style: const TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Edit ODO', style: TextStyle(color: Colors.white60)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: KtmTheme.orange),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Proceed', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );

      if (shouldProceed != true) return;
    }

    setState(() => _isSubmitting = true);

    try {
      if (widget.existingEntry != null) {
        final ppl = qty > 0 ? (amt / qty) : 0.0;
        final updated = widget.existingEntry!.copyWith(
          quantityLitres: qty,
          totalAmount: amt,
          pricePerLitre: double.parse(ppl.toStringAsFixed(2)),
          odometerKm: odo,
          isFullTank: _isFullTank,
          stationName: _stationController.text.trim(),
          notes: _notesController.text.trim(),
          createdAt: _selectedDateTime,
        );
        await state.updateFuelEntry(updated);
      } else {
        await state.addFuelEntry(
          quantityLitres: qty,
          totalAmount: amt,
          odometerKm: odo,
          isFullTank: _isFullTank,
          createdAt: _selectedDateTime,
          stationName: _stationController.text.trim(),
          notes: _notesController.text.trim(),
        );
      }

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving fuel entry: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final activeOdo = state.activeBike.odometer;
    final isEditing = widget.existingEntry != null;
    final dateStr = DateFormat('dd MMM yyyy, hh:mm a').format(_selectedDateTime);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditing ? 'EDIT FUEL ENTRY' : 'ADD FUEL',
          style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 0.8),
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Fuel Quantity (Litres) *
                      const Text(
                        'Fuel Quantity (Litres) *',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _quantityController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                        decoration: InputDecoration(
                          hintText: 'e.g. 10.20',
                          suffixText: 'L',
                          suffixStyle: TextStyle(color: KtmTheme.orange, fontWeight: FontWeight.bold),
                          filled: true,
                          fillColor: const Color(0xFF141416),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white10)),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: KtmTheme.orange)),
                        ),
                        onChanged: (_) => setState(() {}),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) return 'Enter fuel quantity';
                          final num = double.tryParse(val);
                          if (num == null || num <= 0) return 'Enter a valid quantity > 0';
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),

                      // 2. Total Amount
                      Text(
                        'Total Amount (${state.currencySymbol}) *',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _amountController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                        decoration: InputDecoration(
                          hintText: 'e.g. 1050',
                          prefixText: '${state.currencySymbol} ',
                          prefixStyle: TextStyle(color: KtmTheme.orange, fontWeight: FontWeight.bold),
                          filled: true,
                          fillColor: const Color(0xFF141416),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white10)),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: KtmTheme.orange)),
                        ),
                        onChanged: (_) => setState(() {}),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) return 'Enter total amount';
                          final num = double.tryParse(val);
                          if (num == null || num <= 0) return 'Enter a valid amount > 0';
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),

                      // 3. Price Per Litre & ODO Reading Row
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Price Per Litre (Auto Calculated)
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Price Per Litre (${state.currencySymbol})',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white70),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  height: 52,
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  alignment: Alignment.centerLeft,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0F1118),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.white12),
                                  ),
                                  child: Text(
                                    _calculatedPricePerLitre > 0
                                        ? '${state.currencySymbol} ${_calculatedPricePerLitre.toStringAsFixed(2)}'
                                        : '—',
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),

                          // ODO Reading
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'ODO Reading (${state.distanceUnit}) *',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white70),
                                ),
                                const SizedBox(height: 6),
                                TextFormField(
                                  controller: _odoController,
                                  keyboardType: TextInputType.number,
                                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                                  decoration: InputDecoration(
                                    hintText: 'e.g. $activeOdo',
                                    filled: true,
                                    fillColor: const Color(0xFF141416),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white10)),
                                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: KtmTheme.orange)),
                                  ),
                                  validator: (val) {
                                    if (val == null || val.trim().isEmpty) return 'Enter ODO';
                                    final num = int.tryParse(val);
                                    if (num == null || num < 0) return 'Invalid ODO';
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Suggested: $activeOdo ${state.distanceUnit}',
                                  style: TextStyle(fontSize: 10, color: KtmTheme.orange, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // 4. Full Tank / Partial Refill Toggle
                      Material(
                        color: const Color(0xFF141416),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: const BorderSide(color: Colors.white12),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: SwitchListTile.adaptive(
                          key: const Key('add_fuel_full_tank_switch'),
                          value: _isFullTank,
                          onChanged: (val) => setState(() => _isFullTank = val),
                          activeTrackColor: KtmTheme.orange,
                          title: const Text(
                            'Full Tank Refill',
                            style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                          subtitle: const Text(
                            'Enables accurate tank-to-tank mileage calculation',
                            style: TextStyle(color: Colors.white54, fontSize: 11),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // 5. Date & Time
                      const Text(
                        'Date & Time',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: _pickDateTime,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF141416),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  dateStr,
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(Icons.calendar_today_outlined, size: 18, color: KtmTheme.orange),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // 6. Fuel Station (Optional)
                      const Text(
                        'Fuel Station (Optional)',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _stationController,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        decoration: InputDecoration(
                          hintText: 'e.g. IndianOil - Highway Fuel Station',
                          hintStyle: const TextStyle(color: Colors.white30, fontSize: 13),
                          filled: true,
                          fillColor: const Color(0xFF141416),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white10)),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: KtmTheme.orange)),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // 7. Notes (Optional)
                      const Text(
                        'Notes (Optional)',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _notesController,
                        maxLines: 2,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        decoration: InputDecoration(
                          hintText: 'e.g. Smooth ride to Coimbatore',
                          hintStyle: const TextStyle(color: Colors.white30, fontSize: 13),
                          filled: true,
                          fillColor: const Color(0xFF141416),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white10)),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: KtmTheme.orange)),
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),

              // Bottom Save Button
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: KtmTheme.orange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 4,
                    ),
                    onPressed: _isSubmitting ? null : _handleSave,
                    child: _isSubmitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Text(
                            isEditing ? 'Update Fuel Entry' : 'Save Fuel Entry',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}