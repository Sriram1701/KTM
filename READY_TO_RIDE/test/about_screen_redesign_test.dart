import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/screens/settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('READY TO NAVIGATE: About Screen Redesign Tests', () {
    test('1. AboutAppConfig constants adhere to brand requirements', () {
      expect(AboutAppConfig.appName, equals('READY TO NAVIGATE'));
      expect(AboutAppConfig.appSubtitle, equals('Complete Motorcycle Navigation & Companion App'));
      expect(AboutAppConfig.featureDescription, equals('Smart Navigation • Bike Diagnostics • Voice Assistant • Maintenance'));
      expect(AboutAppConfig.supportEmail, equals('readytonavigatesupport@gmail.com'));
      expect(AboutAppConfig.logoAssetPath, equals('assets/images/ready_to_navigate_logo.png'));
      expect(
        AboutAppConfig.compatibilityNotice,
        equals('Designed for motorcycle riders, with compatibility depending on supported motorcycle models, hardware and firmware.'),
      );
      expect(
        AboutAppConfig.legalDisclaimer,
        equals(
          'READY TO NAVIGATE is an independent third-party application. It is not developed, owned, sponsored, endorsed or officially affiliated with KTM AG or its subsidiaries. All third-party trademarks belong to their respective owners.',
        ),
      );
      expect(
        AboutAppConfig.safetyDisclaimer,
        equals('Always ride responsibly. Never operate your phone or change app settings while riding. Keep your attention on the road.'),
      );
    });

    testWidgets('2. About screen renders logo, watermark, and branding hierarchy', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const MaterialApp(
          home: AboutKtmRideScreen(),
        ),
      );
      await tester.pump();

      // Check App Bar
      expect(find.text('ABOUT READY TO NAVIGATE'), findsOneWidget);

      // Check Primary Branding
      expect(find.text('READY TO NAVIGATE'), findsWidgets);
      expect(find.text('Complete Motorcycle Navigation & Companion App'), findsNothing);
      expect(
        find.text('Smart Navigation • Bike Diagnostics • Voice Assistant • Maintenance'),
        findsNothing,
      );
      expect(find.text('v1.0.0'), findsOneWidget);

      // Images: 1 primary header logo, 1 watermark in Stack
      final images = find.byType(Image);
      expect(images, findsNWidgets(2));
    });

    testWidgets('3. Sections: Support & Contact, Developer, Compatibility, Legal & Safety Disclaimers', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const MaterialApp(
          home: AboutKtmRideScreen(),
        ),
      );
      await tester.pump();

      // Section Headers
      expect(find.text('SUPPORT & CONTACT'), findsOneWidget);
      expect(find.text('DEVELOPER INFORMATION'), findsOneWidget);
      expect(find.text('PRODUCT COMPATIBILITY'), findsOneWidget);
      expect(find.text('LEGAL DISCLAIMER'), findsOneWidget);
      expect(find.text('SAFETY DISCLAIMER'), findsOneWidget);

      // Support & Contact elements
      expect(find.text('Contact Support'), findsOneWidget);
      expect(find.text('Support Email'), findsNothing);
      expect(find.text('readytonavigatesupport@gmail.com'), findsOneWidget);
      expect(find.text('Copy Email'), findsWidgets);
      expect(find.text('Email Now'), findsOneWidget);

      // Disclaimers text
      expect(find.text(AboutAppConfig.compatibilityNotice), findsOneWidget);
      expect(find.text(AboutAppConfig.legalDisclaimer), findsOneWidget);
      expect(find.text(AboutAppConfig.safetyDisclaimer), findsOneWidget);

      // Ensure old branding and unverified entities are completely absent
      expect(find.textContaining('Sri Web Squad'), findsNothing);
      expect(find.textContaining('Altavista Webscode'), findsNothing);
      expect(find.textContaining('Complete for KTM Bikes'), findsNothing);
      expect(find.textContaining('Sriwebsquad@gmail.com'), findsNothing);
    });

    testWidgets('4. Copy Email button copies support email to clipboard', (WidgetTester tester) async {
      final List<MethodCall> methodCalls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall methodCall) async {
          methodCalls.add(methodCall);
          return null;
        },
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: AboutKtmRideScreen()),
        ),
      );
      await tester.pump();

      // Tap Copy Email button
      final copyButton = find.widgetWithText(OutlinedButton, 'Copy Email');
      expect(copyButton, findsOneWidget);
      await tester.tap(copyButton);
      await tester.pump(const Duration(milliseconds: 300));

      // Verify clipboard call
      final clipboardCalls = methodCalls.where((c) => c.method == 'Clipboard.setData').toList();
      expect(clipboardCalls.isNotEmpty, isTrue);
      expect(clipboardCalls.last.arguments['text'], equals('readytonavigatesupport@gmail.com'));

      // Verify SnackBar appears
      expect(find.textContaining('Support email copied: readytonavigatesupport@gmail.com'), findsOneWidget);
    });
  });
}
