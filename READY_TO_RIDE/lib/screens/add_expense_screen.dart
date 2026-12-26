import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/app_models.dart';
import '../providers/app_state.dart';
import '../theme/ktm_theme.dart';

const List<String> ktmExpenseCategories = [
  'Engine Oil',
  'Oil Filter',
  'Air Filter',
  'Chain Maintenance',
  'Tyres',
  'Brake Pads',
  'General Service',
  'Repairs',
  'Accessories',
  'Insurance',
  'Other',
];

class AddExpenseScreen extends StatefulWidget {
  final ExpenseEntry? existingEntry;

  const AddExpenseScreen({super.key, this.existingEntry});

  @override
  State<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends State<AddExpenseScreen> {
  final _formKey = GlobalKey<FormState>();

  late String _selectedCategory;
  late TextEditingController _amountController;
  late TextEditingController _odoController;
  late TextEditingController _vendorController;
  late TextEditingController _descController;
  late DateTime _selectedDate;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final entry = widget.existingEntry;

    _selectedCategory = entry?.category ?? ktmExpenseCategories.first;
    _amountController = TextEditingController(
      text: entry != null ? entry.amount.toStringAsFixed(entry.amount % 1 == 0 ? 0 : 2) : '',
    );
    _vendorController = TextEditingController(text: entry?.vendor ?? '');
    _descController = TextEditingController(text: entry?.description ?? '');
    _selectedDate = entry?.createdAt ?? DateTime.now();

    final initialOdo = entry?.odometerKm;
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
    _amountController.dispose();
    _odoController.dispose();
    _vendorController.dispose();
    _descController.dispose();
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

  Future<void> _handleSave() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    final amt = double.tryParse(_amountController.text) ?? 0.0;
    final odo = int.tryParse(_odoController.text) ?? 0;

    if (amt <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Amount must be greater than zero')),
      );
      return;
    }
    if (odo < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Odometer reading cannot be negative')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final state = context.read<AppStateProvider>();
      if (widget.existingEntry != null) {
        final updated = widget.existingEntry!.copyWith(
          category: _selectedCategory,
          amount: amt,
          odometerKm: odo,
          description: _descController.text.trim(),
          vendor: _vendorController.text.trim(),
          createdAt: _selectedDate,
        );
        await state.updateExpenseEntry(updated);
      } else {
        await state.addExpenseEntry(
          category: _selectedCategory,
          amount: amt,
          odometerKm: odo,
          createdAt: _selectedDate,
          description: _descController.text.trim(),
          vendor: _vendorController.text.trim(),
        );
      }

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving expense: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final activeOdo = state.activeBike.odometer;
    final isEditing = widget.existingEntry != null;
    final dateStr = DateFormat('dd MMM yyyy').format(_selectedDate);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditing ? 'EDIT EXPENSE' : 'ADD EXPENSE',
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
                      // 1. Category *
                      const Text(
                        'Category *',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF141416),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _selectedCategory,
                            isExpanded: true,
                            dropdownColor: const Color(0xFF181B26),
                            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                            icon: Icon(Icons.arrow_drop_down, color: KtmTheme.orange),
                            items: ktmExpenseCategories.map((cat) {
                              return DropdownMenuItem<String>(
                                value: cat,
                                child: Text(cat),
                              );
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) setState(() => _selectedCategory = val);
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // 2. Amount
                      Text(
                        'Amount (${state.currencySymbol}) *',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _amountController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                        decoration: InputDecoration(
                          hintText: 'e.g. 1250',
                          prefixText: '${state.currencySymbol} ',
                          prefixStyle: TextStyle(color: KtmTheme.orange, fontWeight: FontWeight.bold),
                          filled: true,
                          fillColor: const Color(0xFF141416),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white10)),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: KtmTheme.orange)),
                        ),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) return 'Enter expense amount';
                          final num = double.tryParse(val);
                          if (num == null || num <= 0) return 'Enter a valid amount > 0';
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),

                      // 3. ODO Reading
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
                      const SizedBox(height: 16),

                      // 4. Date
                      const Text(
                        'Date',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: _pickDate,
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

                      // 5. Vendor / Service Center (Optional)
                      const Text(
                        'Vendor / Service Center (Optional)',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _vendorController,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        decoration: InputDecoration(
                          hintText: 'e.g. KTM Service Center',
                          hintStyle: const TextStyle(color: Colors.white30, fontSize: 13),
                          filled: true,
                          fillColor: const Color(0xFF141416),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white10)),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: KtmTheme.orange)),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // 6. Description
                      const Text(
                        'Description',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _descController,
                        maxLines: 2,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        decoration: InputDecoration(
                          hintText: 'e.g. Motul 7100 10W50 Full Synthetic',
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
                            isEditing ? 'Update Expense' : 'Save Expense',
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