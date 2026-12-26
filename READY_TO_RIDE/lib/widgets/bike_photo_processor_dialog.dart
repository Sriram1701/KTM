import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/bike_image_service.dart';
import '../theme/ktm_theme.dart';
import 'ktm_angular_button.dart';

/// Interactive modal for Motorcycle Photo Upload, Cropping, Background Removal,
/// and Stepped Processing Animation.
class BikePhotoProcessorDialog extends StatefulWidget {
  final Uint8List rawImageBytes;

  const BikePhotoProcessorDialog({super.key, required this.rawImageBytes});

  /// Static helper to trigger the complete image selection and processing flow
  static Future<String?> show(BuildContext context) async {
    // 1. Ask user for source: Camera or Gallery
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: const Color(0xFF141416),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'UPLOAD MOTORCYCLE PHOTO',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Select a photo from gallery or snap a photo of your bike',
                style: TextStyle(color: Colors.white60, fontSize: 13),
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: KtmTheme.orange.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.photo_library_outlined, color: KtmTheme.orange),
                ),
                title: const Text('Choose from Gallery', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                subtitle: const Text('JPG, JPEG or PNG', style: TextStyle(color: Colors.white54, fontSize: 12)),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
              const Divider(color: Colors.white10),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: KtmTheme.orange.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.camera_alt_outlined, color: KtmTheme.orange),
                ),
                title: const Text('Take Photo using Camera', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                subtitle: const Text('Capture your bike in good lighting', style: TextStyle(color: Colors.white54, fontSize: 12)),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
            ],
          ),
        ),
      ),
    );

    if (source == null || !context.mounted) return null;

    // 2. Pick the raw image bytes
    final rawBytes = await BikeImageService.instance.pickMotorcyclePhoto(source: source);
    if (rawBytes == null || !context.mounted) return null;

    // 3. Open the processor modal dialog
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => BikePhotoProcessorDialog(rawImageBytes: rawBytes),
    );
  }

  @override
  State<BikePhotoProcessorDialog> createState() => _BikePhotoProcessorDialogState();
}

enum _ProcessorStep { crop, processing, preview, error }

class _BikePhotoProcessorDialogState extends State<BikePhotoProcessorDialog> with SingleTickerProviderStateMixin {
  _ProcessorStep _currentStep = _ProcessorStep.crop;

  // Normalized crop bounds [0.0 - 1.0]
  final double _cropLeft = 0.05;
  final double _cropTop = 0.08;
  final double _cropRight = 0.95;
  final double _cropBottom = 0.92;
  bool _removeBackground = true;

  // Stepped progress animation state
  int _progressStepIndex = 0;
  final List<String> _progressMessages = [
    'Uploading Image...',
    'Processing Motorcycle Image...',
    'Removing Background...',
    'Preparing Your Bike...',
  ];

  ProcessedBikeImage? _processedResult;
  String? _errorMessage;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF0F1117),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: KtmTheme.orange.withValues(alpha: 0.5), width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: _buildCurrentStepContent(),
        ),
      ),
    );
  }

  Widget _buildCurrentStepContent() {
    switch (_currentStep) {
      case _ProcessorStep.crop:
        return _buildCropStep();
      case _ProcessorStep.processing:
        return _buildProcessingStep();
      case _ProcessorStep.preview:
        return _buildPreviewStep();
      case _ProcessorStep.error:
        return _buildErrorStep();
    }
  }

  // STEP 1: CROP & REPOSITION INTERFACE
  Widget _buildCropStep() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'CROP & ALIGN BIKE',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.0,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white60),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Position crop box so your complete bike (wheels, mirrors, exhaust) is inside the frame.',
          style: TextStyle(color: Colors.white70, fontSize: 12),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(
                    widget.rawImageBytes,
                    fit: BoxFit.contain,
                  ),
                  // Semi-transparent crop guide overlay
                  LayoutBuilder(
                    builder: (ctx, constraints) {
                      return Stack(
                        children: [
                          Positioned(
                            left: constraints.maxWidth * _cropLeft,
                            top: constraints.maxHeight * _cropTop,
                            width: constraints.maxWidth * (_cropRight - _cropLeft),
                            height: constraints.maxHeight * (_cropBottom - _cropTop),
                            child: Container(
                              decoration: BoxDecoration(
                                border: Border.all(color: KtmTheme.orange, width: 2),
                                color: KtmTheme.orange.withValues(alpha: 0.1),
                              ),
                              child: Stack(
                                children: [
                                  // Grid guide lines
                                  Positioned.fill(
                                    child: CustomPaint(
                                      painter: _GridPainter(color: KtmTheme.orange.withValues(alpha: 0.3)),
                                    ),
                                  ),
                                  // Center motorcycle target icon
                                  const Center(
                                    child: Icon(
                                      Icons.two_wheeler,
                                      color: Colors.white30,
                                      size: 32,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Options row: Auto-isolate toggle
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF141416),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            children: [
              Icon(Icons.auto_fix_high, color: KtmTheme.orange, size: 20),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Auto-remove background (Transparent PNG)',
                  style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              Switch(
                value: _removeBackground,
                activeThumbColor: KtmTheme.orange,
                onChanged: (val) => setState(() => _removeBackground = val),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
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
                label: 'PROCESS PHOTO',
                icon: Icons.check,
                onPressed: _startProcessing,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // STEP 2: PROFESSIONAL STEPPED PROCESSING EXPERIENCE
  Widget _buildProcessingStep() {
    final progressVal = (_progressStepIndex + 1) / _progressMessages.length;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Glowing racing animation circle
          Container(
            width: 80,
            height: 80,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: KtmTheme.orange.withValues(alpha: 0.1),
              border: Border.all(color: KtmTheme.orange.withValues(alpha: 0.4), width: 2),
              boxShadow: [
                BoxShadow(
                  color: KtmTheme.orange.withValues(alpha: 0.3),
                  blurRadius: 20,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(KtmTheme.orange),
              strokeWidth: 3,
            ),
          ),
          const SizedBox(height: 28),
          Text(
            _progressMessages[_progressStepIndex],
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Isolating motorcycle contours & generating transparent layer...',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 24),
          // Progress bar track
          Container(
            width: 240,
            height: 6,
            decoration: BoxDecoration(
              color: Colors.white12,
              borderRadius: BorderRadius.circular(3),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: progressVal,
              child: Container(
                decoration: BoxDecoration(
                  color: KtmTheme.orange,
                  borderRadius: BorderRadius.circular(3),
                  boxShadow: [
                    BoxShadow(
                      color: KtmTheme.orange.withValues(alpha: 0.6),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '${(progressVal * 100).toInt()}%',
            style: TextStyle(color: KtmTheme.orange, fontSize: 12, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }

  // STEP 3: FINAL PREVIEW & CONFIRMATION
  Widget _buildPreviewStep() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'MOTORCYCLE PREVIEW',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.0,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: KtmTheme.success.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: KtmTheme.success),
              ),
              child: const Text(
                'TRANSPARENT PNG',
                style: TextStyle(color: KtmTheme.success, fontSize: 10, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0B0B0C),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: KtmTheme.orange.withValues(alpha: 0.3)),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Subtle transparent checkerboard / grid backdrop
                CustomPaint(
                  painter: _CheckerboardPainter(),
                ),
                // Soft orange center halo
                Center(
                  child: Container(
                    width: 180,
                    height: 180,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          KtmTheme.orange.withValues(alpha: 0.25),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
                // Isolated motorcycle image
                if (_processedResult != null)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Image.memory(
                        _processedResult!.pngBytes,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('RE-CROP', style: TextStyle(fontWeight: FontWeight.w800)),
                onPressed: () => setState(() => _currentStep = _ProcessorStep.crop),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white70,
                  side: const BorderSide(color: Colors.white24),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KtmAngularButton(
                label: 'USE PHOTO',
                icon: Icons.check_circle_outline,
                onPressed: () {
                  Navigator.pop(context, _processedResult?.base64Data);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  // STEP 4: ERROR / RETRY SCREEN
  Widget _buildErrorStep() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, color: Colors.redAccent, size: 54),
          const SizedBox(height: 16),
          const Text(
            'IMAGE PROCESSING FAILED',
            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          Text(
            _errorMessage ?? 'Unable to process the motorcycle photo. Please try again with a clearer image.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white60, fontSize: 13),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.white70),
                child: const Text('CANCEL'),
              ),
              const SizedBox(width: 14),
              ElevatedButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text('RETRY'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: KtmTheme.orange,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => setState(() => _currentStep = _ProcessorStep.crop),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _startProcessing() async {
    setState(() {
      _currentStep = _ProcessorStep.processing;
      _progressStepIndex = 0;
    });

    try {
      // Step 1: Uploading
      await Future.delayed(const Duration(milliseconds: 350));
      if (!mounted) return;
      setState(() => _progressStepIndex = 1);

      // Step 2: Processing Motorcycle Image
      await Future.delayed(const Duration(milliseconds: 400));
      if (!mounted) return;
      setState(() => _progressStepIndex = 2);

      // Step 3: Removing Background & Isolating Silhouette
      final result = await BikeImageService.instance.processAndIsolateMotorcycle(
        widget.rawImageBytes,
        cropLeft: _cropLeft,
        cropTop: _cropTop,
        cropRight: _cropRight,
        cropBottom: _cropBottom,
        removeBackground: _removeBackground,
      );

      // Step 4: Preparing Your Bike
      if (!mounted) return;
      setState(() => _progressStepIndex = 3);
      await Future.delayed(const Duration(milliseconds: 350));

      if (result == null) {
        throw Exception('Failed to decode or process image');
      }

      if (!mounted) return;
      setState(() {
        _processedResult = result;
        _currentStep = _ProcessorStep.preview;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _currentStep = _ProcessorStep.error;
      });
    }
  }
}

class _GridPainter extends CustomPainter {
  final Color color;
  _GridPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;

    // 1/3 and 2/3 rule of thirds
    canvas.drawLine(Offset(size.width / 3, 0), Offset(size.width / 3, size.height), paint);
    canvas.drawLine(Offset(size.width * 2 / 3, 0), Offset(size.width * 2 / 3, size.height), paint);
    canvas.drawLine(Offset(0, size.height / 3), Offset(size.width, size.height / 3), paint);
    canvas.drawLine(Offset(0, size.height * 2 / 3), Offset(size.width, size.height * 2 / 3), paint);
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) => false;
}

class _CheckerboardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const squareSize = 14.0;
    final paintLight = Paint()..color = const Color(0xFF141721);
    final paintDark = Paint()..color = const Color(0xFF0D0F15);

    for (double y = 0; y < size.height; y += squareSize) {
      for (double x = 0; x < size.width; x += squareSize) {
        final isEven = ((x / squareSize).floor() + (y / squareSize).floor()) % 2 == 0;
        canvas.drawRect(
          Rect.fromLTWH(x, y, squareSize, squareSize),
          isEven ? paintLight : paintDark,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CheckerboardPainter oldDelegate) => false;
}
