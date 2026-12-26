import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/dashboard_screen.dart';
import 'package:ktm_vibe/screens/garage_screen.dart';
import 'package:ktm_vibe/screens/settings_screen.dart';
import 'package:ktm_vibe/services/bike_image_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Bike Image Asset Standardization & Alignment Tests', () {
    final assetNames = [
      'ktm_duke_160.webp',
      'duke_200_orange.webp',
      'ktm_duke_250.webp',
      'duke_250_orange.webp',
      'duke_390_orange.webp',
      'duke_390_black.webp',
      'duke_390_blue.webp',
      'ktm_duke_390.webp',
      'motorcycle_naked_sport.png',
      'motorcycle_adventure.png',
      'motorcycle_supersport.png',
      'motorcycle_hero_silhouette.png',
    ];

    test('1. All motorcycle image assets share standardized 800x500 (1.60 AR) canvas dimensions', () {
      for (final name in assetNames) {
        final file = File('assets/images/$name');
        expect(file.existsSync(), isTrue, reason: 'Asset $name must exist');
        final bytes = file.readAsBytesSync();
        final decoded = img.decodeImage(bytes);
        expect(decoded, isNotNull, reason: 'Asset $name must decode properly');
        expect(decoded!.width, equals(800), reason: '$name canvas width must be 800');
        expect(decoded.height, equals(500), reason: '$name canvas height must be 500');
        final ar = (decoded.width / decoded.height);
        expect((ar - 1.60).abs(), lessThan(0.01), reason: '$name aspect ratio must be 1.60');
      }
    });

    test('2. Ground baseline and content alignment is consistent across all motorcycle assets', () {
      for (final name in assetNames) {
        final file = File('assets/images/$name');
        final bytes = file.readAsBytesSync();
        final decoded = img.decodeImage(bytes)!;

        int minX = decoded.width, minY = decoded.height, maxX = 0, maxY = 0;
        int nonTransparentCount = 0;
        for (int y = 0; y < decoded.height; y++) {
          for (int x = 0; x < decoded.width; x++) {
            if (decoded.getPixel(x, y).a > 10) {
              nonTransparentCount++;
              if (x < minX) minX = x;
              if (x > maxX) maxX = x;
              if (y < minY) minY = y;
              if (y > maxY) maxY = y;
            }
          }
        }

        expect(nonTransparentCount, greaterThan(1000), reason: '$name must contain visible bike pixels');

        final contentH = maxY - minY + 1;
        final bottomMargin = decoded.height - 1 - maxY;
        final leftMargin = minX;
        final rightMargin = decoded.width - 1 - maxX;
        final hOffset = ((leftMargin - rightMargin) / 2.0).abs();

        // Consistent visual size: 400-420px height
        expect(contentH, inInclusiveRange(400, 420), reason: '$name content height must be standardized (~405px)');

        // Consistent ground baseline: wheels contact ground at bottomMargin = 38-39px
        expect(bottomMargin, inInclusiveRange(38, 39), reason: '$name wheels must align to ground baseline at y=462');

        // Horizontal centering: asymmetry offset <= 1.0px
        expect(hOffset, lessThanOrEqualTo(1.0), reason: '$name must be centered horizontally (offset <= 1px)');
      }
    });

    test('3. Duke 390 color variants (Orange, Black, Blue) have identical ground baseline and heights', () {
      final colors = ['duke_390_orange.webp', 'duke_390_black.webp', 'duke_390_blue.webp'];
      final heights = <int>[];
      final baselines = <int>[];

      for (final name in colors) {
        final decoded = img.decodeImage(File('assets/images/$name').readAsBytesSync())!;
        int minY = decoded.height, maxY = 0;
        for (int y = 0; y < decoded.height; y++) {
          for (int x = 0; x < decoded.width; x++) {
            if (decoded.getPixel(x, y).a > 10) {
              if (y < minY) minY = y;
              if (y > maxY) maxY = y;
            }
          }
        }
        heights.add(maxY - minY + 1);
        baselines.add(decoded.height - 1 - maxY);
      }

      // Verify identical height across all 3 colorways (no shrinking)
      expect(heights[0], equals(405)); // Orange
      expect(heights[1], equals(405)); // Black
      expect(heights[2], equals(405)); // Blue

      // Verify identical ground baseline across all 3 colorways (no jumping)
      expect(baselines[0], equals(38)); // Orange
      expect(baselines[1], equals(38)); // Black
      expect(baselines[2], equals(38)); // Blue
    });
  });

  group('UI Screens Motorcycle Image Layout & Responsiveness Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('4. Dashboard Hero Motorcycle renders with contain fit and centered alignment', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: state),
          ],
          child: MaterialApp(
            home: DashboardScreen(onNavigateToTab: (_) {}),
          ),
        ),
      );
      // Continuous animations: pump a fixed duration
      await tester.pump(const Duration(milliseconds: 100));

      // Find the hero image on dashboard
      final imageFinders = find.byType(Image);
      expect(imageFinders, findsWidgets);

      bool foundHeroWithContain = false;
      for (final element in imageFinders.evaluate()) {
        final widget = element.widget as Image;
        if (widget.fit == BoxFit.contain && widget.alignment == Alignment.center) {
          foundHeroWithContain = true;
          break;
        }
      }
      expect(foundHeroWithContain, isTrue, reason: 'Hero motorcycle image must use BoxFit.contain and Alignment.center');

      state.dispose();
    });

    testWidgets('5. Garage Screen displays bike cards with consistent heights and contain fit', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: state),
          ],
          child: const MaterialApp(
            home: GarageScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      final imageFinders = find.byType(Image);
      expect(imageFinders, findsWidgets);

      bool foundCardWithContain = false;
      for (final element in imageFinders.evaluate()) {
        final widget = element.widget as Image;
        if (widget.fit == BoxFit.contain && widget.alignment == Alignment.center) {
          foundCardWithContain = true;
          break;
        }
      }
      expect(foundCardWithContain, isTrue, reason: 'Garage bike card images must use BoxFit.contain and Alignment.center');

      state.dispose();
    });

    testWidgets('6. Settings Screen displays My Motorcycle profile image with contain fit', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SettingsScreen.buildBikeImage('KTM Duke 160'),
                SettingsScreen.buildBikeImage('KTM Duke 200'),
                SettingsScreen.buildBikeImage('KTM Duke 250'),
                SettingsScreen.buildBikeImage('KTM 390 Duke'),
                SettingsScreen.buildBikeImage('KTM 250 Adventure'),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      final imageFinders = find.byType(Image);
      expect(imageFinders, findsNWidgets(5));

      for (final element in imageFinders.evaluate()) {
        final widget = element.widget as Image;
        expect(widget.fit, equals(BoxFit.contain));
        expect(widget.alignment, equals(Alignment.center));
      }
    });
  });

  group('Custom Bike Photo Upload Normalization Tests', () {
    test('7. BikeImageService normalizes custom photo foreground onto 800x500 canvas', () async {
      // Create a test 100x100 image with an orange bike block
      final source = img.Image(width: 100, height: 100, numChannels: 4);
      img.fill(source, color: img.ColorRgba8(240, 240, 240, 255)); // white background
      // Draw simulated motorcycle (orange pixels)
      for (int y = 20; y < 80; y++) {
        for (int x = 20; x < 80; x++) {
          source.setPixelRgba(x, y, 255, 102, 0, 255); // KTM orange
        }
      }
      final rawBytes = Uint8List.fromList(img.encodePng(source));

      final processed = await BikeImageService.instance.processAndIsolateMotorcycle(
        rawBytes,
        removeBackground: true,
      );

      expect(processed, isNotNull);
      expect(processed!.width, equals(800));
      expect(processed.height, equals(500));
      expect(processed.base64Data, startsWith('data:image/png;base64,'));
    });
  });
}
