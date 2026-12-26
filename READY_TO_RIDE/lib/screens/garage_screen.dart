import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_models.dart';
import '../providers/app_state.dart';
import '../theme/ktm_theme.dart';
import '../widgets/bike_photo_processor_dialog.dart';
import '../widgets/ktm_angular_button.dart';

class GarageScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final bool autoOpenAddBike;
  final bool autoReturnOnAdd;

  const GarageScreen({
    super.key,
    this.onBack,
    this.autoOpenAddBike = false,
    this.autoReturnOnAdd = false,
  });

  static void showAddBikeDialog(
    BuildContext context,
    AppStateProvider state, {
    VoidCallback? onAdded,
  }) {
    _GarageScreenState.showSharedAddBikeDialog(
      context,
      state: state,
      onAdded: onAdded,
    );
  }

  static void showEditBikeDialog(
    BuildContext context,
    AppStateProvider state,
    BikeProfile bike,
  ) {
    _GarageScreenState.showSharedEditBikeDialog(context, state, bike);
  }

  static Widget buildBikeImage(BikeProfile bike, {double height = 120}) {
    return _GarageScreenState._buildBikeCardImage(bike, height: height);
  }

  @override
  State<GarageScreen> createState() => _GarageScreenState();
}

class _GarageScreenState extends State<GarageScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.autoOpenAddBike) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showAddBikeDialog(context);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else {
              widget.onBack?.call();
            }
          },
        ),
        title: const Text(
          'MY BIKE GALLERY',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
            color: Colors.white,
            letterSpacing: 1.2,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Add New Bike',
            icon: Icon(Icons.add, color: KtmTheme.orange, size: 26),
            onPressed: () => _showAddBikeDialog(context),
          ),
        ],
      ),
      body: state.bikes.isEmpty
          ? _buildEmptyGalleryState(context)
          : ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        itemCount: state.bikes.length,
        itemBuilder: (context, index) {
          final bike = state.bikes[index];
          final isSelected = bike.id == state.activeBike.id;

          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              gradient: isSelected
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        KtmTheme.orange.withValues(alpha: 0.14),
                        const Color(0xFF141416),
                      ],
                    )
                  : const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF171719),
                        Color(0xFF121214),
                      ],
                    ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isSelected ? KtmTheme.orange : KtmTheme.border,
                width: isSelected ? 1.5 : 1,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: KtmTheme.orange.withValues(alpha: 0.18),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: InkWell(
              onTap: () => state.setActiveBike(bike),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Row: Model & Nickname on left, Active/Select + Delete on right
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                bike.model,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '"${bike.nickname}"',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: KtmTheme.orange,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                if (isSelected)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: KtmTheme.orange,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'ACTIVE',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.white,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  )
                                else
                                  const Text(
                                    'Tap to Select',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: KtmTheme.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                const SizedBox(width: 8),
                                IconButton(
                                  key: Key('edit_bike_${bike.id}'),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    color: Colors.white70,
                                    size: 19,
                                  ),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                  tooltip: 'Edit Motorcycle',
                                  onPressed: () => showSharedEditBikeDialog(context, state, bike),
                                ),
                                const SizedBox(width: 4),
                                IconButton(
                                  key: Key('delete_bike_${bike.id}'),
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    color: Colors.white60,
                                    size: 20,
                                  ),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                  tooltip: 'Delete Motorcycle',
                                  onPressed: () => _showDeleteConfirmationDialog(context, state, bike),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Motorcycle Showcase Image
                    _buildBikeCardImage(bike),
                    const SizedBox(height: 8),

                    // Bottom Row: Odometer, Fuel %, Battery Voltage (NO technical protocol info)
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      runAlignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          'ODO: ${bike.odometer} ${state.distanceUnit}',
                          style: const TextStyle(fontSize: 12, color: Colors.white70, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'Fuel: ${bike.fuelLevel}%',
                          style: const TextStyle(fontSize: 12, color: Colors.white70, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'Battery: ${bike.batteryVoltage} V',
                          style: const TextStyle(fontSize: 12, color: Colors.white70, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static Widget _buildBikeCardImage(BikeProfile bike, {double height = 120}) {
    if (bike.customPhotoPath != null && bike.customPhotoPath!.isNotEmpty) {
      final customPath = bike.customPhotoPath!;
      if (customPath.startsWith('data:image')) {
        try {
          final commaIdx = customPath.indexOf(',');
          final base64Content = commaIdx != -1 ? customPath.substring(commaIdx + 1) : customPath;
          final bytes = base64Decode(base64Content);
          return Container(
            height: height,
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Center(
              child: Image.memory(
                bytes,
                fit: BoxFit.contain,
                alignment: Alignment.center,
              ),
            ),
          );
        } catch (e) {
          debugPrint('Error rendering custom photo: $e');
        }
      }
    }
    return _buildStockBikeCardImage(bike.model, height: height);
  }

  static Widget _buildStockBikeCardImage(String model, {double height = 120}) {
    final lower = model.toLowerCase();
    String asset = 'assets/images/ktm_duke_160.webp';
    String fallback = 'assets/images/motorcycle_naked_sport.png';

    if (lower.contains('160')) {
      asset = 'assets/images/ktm_duke_160.webp';
      fallback = 'assets/images/motorcycle_naked_sport.png';
    } else if (lower.contains('200')) {
      asset = 'assets/images/duke_200_orange.webp';
      fallback = 'assets/images/motorcycle_naked_sport.png';
    } else if (lower.contains('250') && (lower.contains('adv') || lower.contains('adventure'))) {
      asset = 'assets/images/ktm_duke_250.webp';
      fallback = 'assets/images/motorcycle_adventure.png';
    } else if (lower.contains('250')) {
      asset = 'assets/images/duke_250_orange.webp';
      fallback = 'assets/images/motorcycle_naked_sport.png';
    } else if (lower.contains('390') && (lower.contains('adv') || lower.contains('adventure'))) {
      asset = 'assets/images/duke_390_orange.webp';
      fallback = 'assets/images/motorcycle_adventure.png';
    } else if (lower.contains('390')) {
      asset = 'assets/images/duke_390_orange.webp';
      fallback = 'assets/images/motorcycle_naked_sport.png';
    } else if (lower.contains('rc')) {
      asset = 'assets/images/ktm_duke_160.webp';
      fallback = 'assets/images/motorcycle_supersport.png';
    } else {
      asset = 'assets/images/ktm_duke_160.webp';
    }

    return Container(
      height: height,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Center(
        child: Image.asset(
          asset,
          fit: BoxFit.contain,
          alignment: Alignment.center,
          errorBuilder: (ctx, err, stack) => Image.asset(
            fallback,
            fit: BoxFit.contain,
            alignment: Alignment.center,
          ),
        ),
      ),
    );
  }

  void _showAddBikeDialog(BuildContext context) {
    final state = context.read<AppStateProvider>();
    showSharedAddBikeDialog(
      context,
      state: state,
      onAdded: () {
        if (widget.autoReturnOnAdd && mounted && Navigator.canPop(context)) {
          Navigator.pop(context);
        }
      },
    );
  }

  static void showSharedAddBikeDialog(
    BuildContext context, {
    required AppStateProvider state,
    VoidCallback? onAdded,
  }) {
    String selectedCategory = 'DUKE';
    String selectedModelKey = '250';
    String selectedColor = 'Electronic Orange';
    final nicknameController = TextEditingController();
    final odometerController = TextEditingController();
    String? odometerError;

    // Structured categories and models matching specifications
    final Map<String, Map<String, Map<String, dynamic>>> categoriesData = {
      'DUKE': {
        '160': {
          'fullName': 'KTM Duke 160',
          'defaultNick': 'The Orange Beast',
          'baseAsset': 'assets/images/ktm_duke_160.webp',
        },
        '200': {
          'fullName': 'KTM Duke 200',
          'defaultNick': 'The Street Fighter',
          'baseAsset': 'assets/images/duke_200_orange.webp',
        },
        '250': {
          'fullName': 'KTM Duke 250',
          'defaultNick': 'Urban Rebel',
          'baseAsset': 'assets/images/duke_250_orange.webp',
        },
        '390': {
          'fullName': 'KTM 390 Duke',
          'defaultNick': 'Track Weapon',
          'baseAsset': 'assets/images/duke_390_orange.webp',
        },
      },
      'RC': {
        '160': {
          'fullName': 'KTM RC 160',
          'defaultNick': 'Corner Carver',
          'baseAsset': 'assets/images/ktm_duke_160.webp',
        },
        '200': {
          'fullName': 'KTM RC 200',
          'defaultNick': 'Apex Hunter',
          'baseAsset': 'assets/images/duke_200_orange.webp',
        },
        '390': {
          'fullName': 'KTM RC 390',
          'defaultNick': 'Supersport Beast',
          'baseAsset': 'assets/images/duke_390_orange.webp',
        },
      },
      'ADVENTURE': {
        '250': {
          'fullName': 'KTM 250 Adventure',
          'defaultNick': 'Trail Blazer',
          'baseAsset': 'assets/images/ktm_duke_250.webp',
        },
        '390': {
          'fullName': 'KTM 390 Adventure',
          'defaultNick': 'Global Explorer',
          'baseAsset': 'assets/images/duke_390_orange.webp',
        },
      },
    };

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final currentModels = categoriesData[selectedCategory]!;
          if (!currentModels.containsKey(selectedModelKey)) {
            selectedModelKey = currentModels.keys.first;
          }
          final currentModelInfo = currentModels[selectedModelKey]!;

          return Dialog(
            backgroundColor: const Color(0xFF12141A),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: KtmTheme.orange, width: 1.5),
            ),
            insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Popup Header: "Add New Bike" with Close button
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Add New Bike',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: 0.5,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white60, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 1. BIKE CATEGORY SELECTION: DUKE, RC, ADVENTURE
                  const Text(
                    'Select Bike Type',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white70),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: ['DUKE', 'RC', 'ADVENTURE'].map((cat) {
                      final isSelected = selectedCategory == cat;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: InkWell(
                            onTap: () {
                              setModalState(() {
                                selectedCategory = cat;
                                selectedModelKey = categoriesData[cat]!.keys.first;
                              });
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: isSelected ? KtmTheme.orange : const Color(0xFF1E212B),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isSelected ? const Color(0xFFFF8800) : Colors.white12,
                                  width: isSelected ? 1.5 : 1,
                                ),
                              ),
                              child: Text(
                                cat,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: isSelected ? Colors.white : Colors.white60,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  // 2. MODEL SELECTION (Dynamically displays corresponding models)
                  const Text(
                    'Select Model',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white70),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: currentModels.keys.map((mKey) {
                      final isSelected = selectedModelKey == mKey;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: InkWell(
                            onTap: () {
                              setModalState(() {
                                selectedModelKey = mKey;
                              });
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: isSelected ? KtmTheme.orange : const Color(0xFF1E212B),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isSelected ? const Color(0xFFFF8800) : Colors.white12,
                                  width: isSelected ? 1.5 : 1,
                                ),
                              ),
                              child: Text(
                                mKey,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: isSelected ? Colors.white : Colors.white60,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  // 3. LIVE BIKE PREVIEW CARD (Body paint color changes ONLY, shape/angle/background identical)
                  Container(
                    height: 140,
                    decoration: BoxDecoration(
                      color: const Color(0xFF151820),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x4DFF6600)),
                      gradient: const RadialGradient(
                        colors: [Color(0x33FF6600), Color(0xFF151820)],
                        radius: 0.85,
                      ),
                    ),
                    child: Center(
                      child: _buildPreviewFilteredBike(
                        category: selectedCategory,
                        modelKey: selectedModelKey,
                        baseAsset: currentModelInfo['baseAsset'] as String,
                        colorName: selectedColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),

                  // Model title & 3 synchronized indicator dots
                  Center(
                    child: Text(
                      (currentModelInfo['fullName'] as String).toUpperCase(),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildIndicatorDot(selectedColor == 'Electronic Orange'),
                      const SizedBox(width: 5),
                      _buildIndicatorDot(selectedColor == 'Dark Galvano / Black'),
                      const SizedBox(width: 5),
                      _buildIndicatorDot(selectedColor == 'Atlantic Blue'),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 4. COLOR SELECTION (Electronic Orange, Dark Galvano / Black, Atlantic Blue)
                  const Text(
                    'Select Color',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white70),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: _buildColorOptionTile(
                          name: 'Electronic Orange',
                          dotColor: const Color(0xFFFF6600),
                          isSelected: selectedColor == 'Electronic Orange',
                          onTap: () {
                            setModalState(() {
                              selectedColor = 'Electronic Orange';
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildColorOptionTile(
                          name: 'Dark Galvano / Black',
                          dotColor: const Color(0xFF1C1E24),
                          hasBorder: true,
                          isSelected: selectedColor == 'Dark Galvano / Black',
                          onTap: () {
                            setModalState(() {
                              selectedColor = 'Dark Galvano / Black';
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _buildColorOptionTile(
                          name: 'Atlantic Blue',
                          dotColor: const Color(0xFF164377),
                          isSelected: selectedColor == 'Atlantic Blue',
                          onTap: () {
                            setModalState(() {
                              selectedColor = 'Atlantic Blue';
                            });
                          },
                        ),
                      ),
                      const Expanded(child: SizedBox()),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 5. BIKE NICKNAME INPUT
                  const Text(
                    'Bike Nickname',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white70),
                  ),
                  const SizedBox(height: 5),
                  TextField(
                    controller: nicknameController,
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                    decoration: InputDecoration(
                      hintText: 'Enter bike nickname',
                      hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                      filled: true,
                      fillColor: const Color(0xFF1A1D24),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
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
                  const SizedBox(height: 12),

                  // 6. CURRENT ODOMETER INPUT (KM)
                  const Text(
                    'Current Odometer (km)',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white70),
                  ),
                  const SizedBox(height: 5),
                  TextField(
                    key: const Key('add_bike_odometer_field'),
                    controller: odometerController,
                    keyboardType: TextInputType.number,
                    onChanged: (_) {
                      if (odometerError != null) {
                        setModalState(() => odometerError = null);
                      }
                    },
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                    decoration: InputDecoration(
                      hintText: 'e.g. 4250 (default 0)',
                      hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                      errorText: odometerError,
                      filled: true,
                      fillColor: const Color(0xFF1A1D24),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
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
                  const SizedBox(height: 12),

                  // 7. ADD TO MY GARAGE BUTTON
                  ElevatedButton(
                    onPressed: () {
                      final rawOdo = odometerController.text.trim();
                      final parsedOdo = rawOdo.isEmpty ? 0 : int.tryParse(rawOdo);
                      if (parsedOdo == null || parsedOdo < 0 || parsedOdo > 999999) {
                        setModalState(() {
                          odometerError = 'Enter a valid odometer (0–999999 km)';
                        });
                        return;
                      }

                      final fullName = currentModelInfo['fullName'] as String;

                      final typedNick = nicknameController.text.trim();
                      final defaultNick = (currentModelInfo['defaultNick'] as String?) ?? fullName;

                      state.addBike(
                        BikeProfile(
                          id: 'bike-${DateTime.now().millisecondsSinceEpoch}',
                          model: '$fullName ($selectedColor)',
                          year: '2025',
                          nickname: typedNick.isNotEmpty ? typedNick : defaultNick,
                          odometer: parsedOdo,
                          fuelLevel: 100,
                          batteryVoltage: 12.8,
                          tftStatus: 'Disconnected',
                          tftVerified: false,
                          deviceName: 'KTM_${fullName.replaceAll(' ', '_')}',
                        ),
                      );
                      Navigator.pop(ctx);
                      onAdded?.call();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: KtmTheme.orange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      elevation: 4,
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add, size: 18),
                        SizedBox(width: 6),
                        Text(
                          'Add to My Garage',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Changes ONLY the body paint color in preview while keeping model, wheels, angle, and chassis identical
  static Widget _buildPreviewFilteredBike({
    required String category,
    required String modelKey,
    required String baseAsset,
    required String colorName,
  }) {
    // For Duke 390, official angle-matched studio shots are available
    if (category == 'DUKE' && modelKey == '390') {
      String asset = 'assets/images/duke_390_orange.webp';
      if (colorName == 'Dark Galvano / Black') {
        asset = 'assets/images/duke_390_black.webp';
      } else if (colorName == 'Atlantic Blue') {
        asset = 'assets/images/duke_390_blue.webp';
      }
      return Image.asset(
        asset,
        fit: BoxFit.contain,
        alignment: Alignment.center,
        height: 120,
        cacheHeight: 240,
        errorBuilder: (ctx, err, stack) => Image.asset(
          'assets/images/duke_390_orange.webp',
          fit: BoxFit.contain,
          alignment: Alignment.center,
          height: 120,
          cacheHeight: 240,
          errorBuilder: (context, error, stackTrace) => Image.asset('assets/images/motorcycle_naked_sport.png', fit: BoxFit.contain, alignment: Alignment.center, height: 120),
        ),
      );
    }

    final bikeImage = Image.asset(
      baseAsset,
      fit: BoxFit.contain,
      alignment: Alignment.center,
      height: 120,
      cacheHeight: 240,
      errorBuilder: (ctx, err, stack) => Image.asset(
        'assets/images/motorcycle_naked_sport.png',
        fit: BoxFit.contain,
        alignment: Alignment.center,
        height: 120,
        cacheHeight: 240,
      ),
    );

    if (colorName == 'Dark Galvano / Black') {
      return ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.2126, 0.7152, 0.0722, 0, 0,
          0.2126, 0.7152, 0.0722, 0, 0,
          0.2126, 0.7152, 0.0722, 0, 0,
          0,      0,      0,      1, 0,
        ]),
        child: bikeImage,
      );
    } else if (colorName == 'Atlantic Blue') {
      return ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.1, 0.2, 0.7, 0, 0,
          0.1, 0.3, 0.8, 0, 0,
          0.2, 0.4, 1.2, 0, 0,
          0,   0,   0,   1, 0,
        ]),
        child: bikeImage,
      );
    } else {
      return bikeImage;
    }
  }

  static Widget _buildIndicatorDot(bool isActive) {
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        color: isActive ? KtmTheme.orange : const Color(0xFF4A4E5A),
        shape: BoxShape.circle,
      ),
    );
  }

  static Widget _buildColorOptionTile({
    required String name,
    required Color dotColor,
    required bool isSelected,
    required VoidCallback onTap,
    bool hasBorder = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0x2BFF6600) : const Color(0xFF1A1D24),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? KtmTheme.orange : Colors.white12,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
                border: hasBorder ? Border.all(color: Colors.white38) : null,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                name,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected ? Colors.white : Colors.white70,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteConfirmationDialog(
    BuildContext context,
    AppStateProvider state,
    BikeProfile bike,
  ) {
    if (state.bikes.length <= 1) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: KtmTheme.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: KtmTheme.border),
          ),
          title: Row(
            children: [
              Icon(Icons.info_outline, color: KtmTheme.orange, size: 24),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Cannot Delete Bike',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18),
                ),
              ),
            ],
          ),
          content: const Text(
            'You must have at least one motorcycle in your garage. Add a new motorcycle first before deleting this one.',
            style: TextStyle(color: KtmTheme.textSecondary, fontSize: 14, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'OK',
                style: TextStyle(color: KtmTheme.orange, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: KtmTheme.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: KtmTheme.border),
        ),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 26),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Delete Motorcycle?',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18),
              ),
            ),
          ],
        ),
        content: RichText(
          text: TextSpan(
            style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.4),
            children: [
              const TextSpan(text: 'Are you sure you want to remove '),
              TextSpan(
                text: '"${bike.nickname}" (${bike.model})',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              const TextSpan(
                text: ' from your garage?\n\nThis motorcycle will be removed and cannot be undone.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(
              'CANCEL',
              style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700),
            ),
          ),
          ElevatedButton(
            key: const Key('confirm_delete_bike_button'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              final ok = state.deleteBike(bike.id);
              Navigator.of(ctx).pop();
              if (ok) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: KtmTheme.card,
                    content: Text(
                      '${bike.model} ("${bike.nickname}") removed from garage',
                      style: const TextStyle(color: Colors.white),
                    ),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text(
              'DELETE',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyGalleryState(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: KtmTheme.orange.withValues(alpha: 0.12),
                border: Border.all(color: KtmTheme.orange.withValues(alpha: 0.35), width: 2),
                boxShadow: [
                  BoxShadow(
                    color: KtmTheme.orange.withValues(alpha: 0.25),
                    blurRadius: 18,
                  ),
                ],
              ),
              child: Icon(Icons.two_wheeler_rounded, color: KtmTheme.orange, size: 46),
            ),
            const SizedBox(height: 22),
            const Text(
              'MY BIKE GALLERY IS EMPTY',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Add your motorcycle to track fuel, Odometer, service reminders, and upload custom transparent bike photos.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white60, fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 26),
            SizedBox(
              width: 240,
              child: KtmAngularButton(
                label: 'ADD YOUR BIKE',
                icon: Icons.add,
                onPressed: () => _showAddBikeDialog(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static void showSharedEditBikeDialog(BuildContext context, AppStateProvider state, BikeProfile bike) {
    final nicknameController = TextEditingController(text: bike.nickname);
    final modelController = TextEditingController(text: bike.model);
    final odoController = TextEditingController(text: bike.odometer.toString());
    final fuelController = TextEditingController(text: bike.fuelLevel.toString());
    final batteryController = TextEditingController(text: bike.batteryVoltage.toString());
    String? currentCustomPhoto = bike.customPhotoPath;
    String? validationError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          return Dialog(
            backgroundColor: const Color(0xFF141416),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: KtmTheme.orange.withValues(alpha: 0.5)),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440, maxHeight: 620),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'EDIT MOTORCYCLE',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: 1.0,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white60),
                          onPressed: () => Navigator.pop(dialogCtx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Custom Photo Preview & Upload / Replace / Remove
                            Center(
                              child: Container(
                                width: double.infinity,
                                height: 130,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0B0B0C),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: KtmTheme.orange.withValues(alpha: 0.3)),
                                ),
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    if (currentCustomPhoto != null && currentCustomPhoto!.isNotEmpty)
                                      _renderCustomPreview(currentCustomPhoto!)
                                    else
                                      _buildStockBikeCardImage(bike.model),
                                    Positioned(
                                      bottom: 6,
                                      right: 6,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: Colors.black87,
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: Colors.white24),
                                        ),
                                        child: Text(
                                          currentCustomPhoto != null ? 'Custom Photo' : 'Default Asset',
                                          style: TextStyle(
                                            color: currentCustomPhoto != null ? KtmTheme.orange : Colors.white60,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    icon: Icon(
                                      currentCustomPhoto != null ? Icons.photo_camera_back : Icons.add_a_photo_outlined,
                                      size: 16,
                                      color: KtmTheme.orange,
                                    ),
                                    label: Text(
                                      currentCustomPhoto != null ? 'REPLACE PHOTO' : 'UPLOAD PHOTO',
                                      style: TextStyle(color: KtmTheme.orange, fontSize: 11, fontWeight: FontWeight.w800),
                                    ),
                                    onPressed: () async {
                                      final newPhotoBase64 = await BikePhotoProcessorDialog.show(dialogCtx);
                                      if (newPhotoBase64 != null) {
                                        setDialogState(() {
                                          currentCustomPhoto = newPhotoBase64;
                                        });
                                      }
                                    },
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(color: KtmTheme.orange.withValues(alpha: 0.5)),
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                    ),
                                  ),
                                ),
                                if (currentCustomPhoto != null) ...[
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.delete_outline, size: 16, color: Colors.redAccent),
                                    label: const Text('REMOVE', style: TextStyle(color: Colors.redAccent, fontSize: 11, fontWeight: FontWeight.w800)),
                                    onPressed: () {
                                      setDialogState(() {
                                        currentCustomPhoto = null;
                                      });
                                    },
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(color: Colors.redAccent),
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 16),
                            // Model Input
                            _buildInputField(label: 'MOTORCYCLE MODEL', controller: modelController),
                            const SizedBox(height: 12),
                            // Nickname Input
                            _buildInputField(label: 'NICKNAME', controller: nicknameController),
                            const SizedBox(height: 12),
                            // Odometer & Fuel Row
                            Row(
                              children: [
                                Expanded(
                                  child: _buildInputField(
                                    label: 'ODOMETER (KM)',
                                    controller: odoController,
                                    keyboardType: TextInputType.number,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildInputField(
                                    label: 'FUEL LEVEL (%)',
                                    controller: fuelController,
                                    keyboardType: TextInputType.number,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            // Battery Voltage Input
                            _buildInputField(
                              label: 'BATTERY VOLTAGE (V)',
                              controller: batteryController,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            ),
                            if (validationError != null) ...[
                              const SizedBox(height: 10),
                              Text(
                                validationError!,
                                style: const TextStyle(
                                  color: Color(0xFFFF5252),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Action Buttons (Save & Cancel)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(dialogCtx),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white70,
                              side: const BorderSide(color: Colors.white24),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            child: const Text('CANCEL', style: TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: KtmAngularButton(
                            label: 'SAVE CHANGES',
                            icon: Icons.check,
                            onPressed: () {
                              final updatedModel = modelController.text.trim();
                              final updatedNick = nicknameController.text.trim();
                              final parsedOdo = int.tryParse(odoController.text.trim());
                              final parsedFuel = int.tryParse(fuelController.text.trim());
                              final parsedBattery = double.tryParse(batteryController.text.trim());

                              if (parsedOdo == null || parsedOdo < 0 || parsedOdo > 999999) {
                                setDialogState(() {
                                  validationError = 'Enter a valid odometer (0–999999 ${state.distanceUnit})';
                                });
                                return;
                              }
                              if (parsedFuel == null || parsedFuel < 0 || parsedFuel > 100) {
                                setDialogState(() {
                                  validationError = 'Fuel level must be between 0% and 100%.';
                                });
                                return;
                              }
                              if (parsedBattery == null || parsedBattery <= 0 || parsedBattery > 24.0) {
                                setDialogState(() {
                                  validationError = 'Battery voltage must be between 0.1 and 24.0 V.';
                                });
                                return;
                              }

                              final updatedBike = bike.copyWith(
                                model: updatedModel.isNotEmpty ? updatedModel : bike.model,
                                nickname: updatedNick.isNotEmpty ? updatedNick : bike.nickname,
                                odometer: parsedOdo,
                                fuelLevel: parsedFuel,
                                batteryVoltage: parsedBattery,
                                customPhotoPath: currentCustomPhoto,
                                clearCustomPhoto: currentCustomPhoto == null,
                              );

                              state.updateBike(updatedBike);
                              Navigator.pop(dialogCtx);
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static Widget _renderCustomPreview(String customPath) {
    if (customPath.startsWith('data:image')) {
      try {
        final commaIdx = customPath.indexOf(',');
        final base64Content = commaIdx != -1 ? customPath.substring(commaIdx + 1) : customPath;
        final bytes = base64Decode(base64Content);
        return Image.memory(bytes, fit: BoxFit.contain);
      } catch (_) {}
    }
    return const Icon(Icons.two_wheeler, color: Colors.white54, size: 48);
  }

  static Widget _buildInputField({
    required String label,
    required TextEditingController controller,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Colors.white70,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: const Color(0xFF0F1117),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Colors.white12),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: KtmTheme.orange, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }

}
