import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/garage_screen.dart';
import 'package:ktm_vibe/services/bike_image_service.dart';

void main() {
  group('READY TO NAVIGATE – My Bike Gallery Customization & Photo Upload Tests', () {
    testWidgets('1. Edit Motorcycle: Edit button opens dialog, updates bike details & photo, and saves persistently', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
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
      await tester.pumpAndSettle();

      // 1. Verify Edit button is present on the first bike card
      final firstBike = state.bikes.first;
      expect(find.byKey(Key('edit_bike_${firstBike.id}')), findsOneWidget);

      // 2. Tap the Edit button
      await tester.tap(find.byKey(Key('edit_bike_${firstBike.id}')));
      await tester.pumpAndSettle();

      // 3. Verify Edit Dialog opened
      expect(find.text('EDIT MOTORCYCLE'), findsOneWidget);
      expect(find.text('SAVE CHANGES'), findsOneWidget);
      expect(find.text('CANCEL'), findsOneWidget);

      // 4. Update the nickname
      final nicknameField = find.widgetWithText(TextField, firstBike.nickname);
      expect(nicknameField, findsOneWidget);
      await tester.enterText(nicknameField, 'Apex Predator 99');

      // 5. Update the ODO
      final odoField = find.widgetWithText(TextField, firstBike.odometer.toString());
      expect(odoField, findsOneWidget);
      await tester.enterText(odoField, '18500');

      // 6. Save changes
      await tester.tap(find.text('SAVE CHANGES'));
      await tester.pumpAndSettle();

      // 7. Verify updated data in UI
      expect(find.text('"Apex Predator 99"'), findsOneWidget);
      expect(find.text('ODO: 18500 km'), findsOneWidget);

      // 8. Verify state persistence
      final updated = state.bikes.firstWhere((b) => b.id == firstBike.id);
      expect(updated.nickname, equals('Apex Predator 99'));
      expect(updated.odometer, equals(18500));

      state.dispose();
    });

    testWidgets('2. Custom Bike Photo: Displays custom transparent photo and supports removing it', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      // Create a test 2x2 transparent PNG base64
      final testImg = img.Image(width: 2, height: 2);
      testImg.setPixelRgba(0, 0, 255, 102, 0, 255); // KTM Orange
      testImg.setPixelRgba(1, 1, 0, 0, 0, 0); // Transparent
      final testPngBytes = img.encodePng(testImg);
      final testBase64 = 'data:image/png;base64,${base64Encode(testPngBytes)}';

      // Attach custom photo to active bike
      final firstBike = state.bikes.first;
      state.updateBike(firstBike.copyWith(customPhotoPath: testBase64));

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
      await tester.pumpAndSettle();

      // Open Edit Dialog
      await tester.tap(find.byKey(Key('edit_bike_${firstBike.id}')));
      await tester.pumpAndSettle();

      // Custom photo indicates Custom Photo tag and REMOVE button
      expect(find.text('Custom Photo'), findsOneWidget);
      expect(find.text('REMOVE'), findsOneWidget);

      // Tap REMOVE photo
      await tester.tap(find.text('REMOVE'));
      await tester.pumpAndSettle();

      expect(find.text('Default Asset'), findsOneWidget);
      expect(find.text('UPLOAD PHOTO'), findsOneWidget);

      // Save changes
      await tester.tap(find.text('SAVE CHANGES'));
      await tester.pumpAndSettle();

      final reverted = state.bikes.firstWhere((b) => b.id == firstBike.id);
      expect(reverted.customPhotoPath, isNull);

      state.dispose();
    });

    test('3. Background Removal Engine: Isolates motorcycle foreground and protects KTM Orange', () async {
      // Create a simulated 20x20 motorcycle test image:
      // White ambient background (wall/sky), with KTM orange bike tank in center
      final sim = img.Image(width: 20, height: 20);
      for (int y = 0; y < 20; y++) {
        for (int x = 0; x < 20; x++) {
          sim.setPixelRgba(x, y, 240, 240, 240, 255); // Background
        }
      }
      // Center orange motorcycle tank
      for (int y = 8; y < 14; y++) {
        for (int x = 6; x < 14; x++) {
          sim.setPixelRgba(x, y, 255, 102, 0, 255); // Protected KTM Orange
        }
      }

      final rawBytes = Uint8List.fromList(img.encodePng(sim));
      final processed = await BikeImageService.instance.processAndIsolateMotorcycle(
        rawBytes,
        removeBackground: true,
      );

      expect(processed, isNotNull);
      expect(processed!.base64Data, startsWith('data:image/png;base64,'));

      // Verify the result is decoded as a valid PNG
      final outputImg = img.decodeImage(processed.pngBytes);
      expect(outputImg, isNotNull);

      // Background corner (0,0) should be transparent (alpha == 0)
      final cornerPixel = outputImg!.getPixel(0, 0);
      expect(cornerPixel.a, equals(0));

      // Protected orange center pixel should remain visible (alpha > 0)
      final centerPixel = outputImg.getPixel(10, 10);
      expect(centerPixel.a, greaterThan(0));
    });

    testWidgets('4. Empty Gallery State: Renders clean empty state when gallery has no bikes', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      // Remove all bikes
      while (state.bikes.isNotEmpty) {
        state.deleteBike(state.bikes.first.id);
      }
      expect(state.bikes, isEmpty);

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
      await tester.pumpAndSettle();

      // Empty state verification
      expect(find.text('MY BIKE GALLERY IS EMPTY'), findsOneWidget);
      expect(find.text('ADD YOUR BIKE'), findsOneWidget);
      expect(find.byIcon(Icons.two_wheeler_rounded), findsOneWidget);

      state.dispose();
    });
  });
}
