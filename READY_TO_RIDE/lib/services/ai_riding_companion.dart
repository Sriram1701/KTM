import '../providers/app_state.dart';
import '../models/app_models.dart';
import 'places_service.dart';

/// Intelligent, Conversational AI Riding Companion Engine
///
/// Designed with a two-tier architecture:
/// - Tier 1: Local Knowledge & Telemetry Engine (Instant 0ms latency, zero API costs, 100% offline & privacy-safe).
///   Ingests verified motorcycle telemetry (active model, odometer, battery voltage, service reminders, fuel entries).
///   Never hallucinates bike telemetry; clearly explains when live BLE data is disconnected.
/// - Tier 2: Pluggable Secure Server-side AI Proxy Interface (for cloud LLM extensions like Gemini / GPT).
class AiRidingCompanionEngine {
  /// Generates natural conversational answers based on rider query and verified bike state
  static String generateAnswer({
    required String query,
    required String lowerQuery,
    required String language,
    required AppStateProvider state,
  }) {
    final isTamil = language.contains('Tamil');
    final activeBike = state.activeBike;
    final bikeModel = activeBike.displayModel;
    final currentOdo = activeBike.odometer;
    final isBleConnected = state.isBluetoothConnected;

    // 1. ENGINE OIL QUESTION: "When should I change my engine oil?"
    if (lowerQuery.contains('oil') ||
        lowerQuery.contains('ஆயில்') ||
        lowerQuery.contains('motorex') ||
        lowerQuery.contains('engine oil')) {
      return _generateEngineOilGuidance(
        bikeModel: bikeModel,
        currentOdo: currentOdo,
        state: state,
        isTamil: isTamil,
        isBleConnected: isBleConnected,
      );
    }

    // 2. 500 KILOMETRES RIDDEN MAINTENANCE: "I have ridden another 500 kilometres. What maintenance should I do?"
    if ((lowerQuery.contains('500') && (lowerQuery.contains('ridden') || lowerQuery.contains('kilometre') || lowerQuery.contains('km') || lowerQuery.contains('maintenance') || lowerQuery.contains('ஓட்டி'))) ||
        (lowerQuery.contains('what maintenance') && lowerQuery.contains('should i do'))) {
      return _generate500KmMaintenanceGuidance(
        bikeModel: bikeModel,
        currentOdo: currentOdo,
        isTamil: isTamil,
      );
    }

    // 3. BATTERY VOLTAGE LOW: "My bike battery voltage is low. What should I check?"
    if (lowerQuery.contains('battery') ||
        lowerQuery.contains('voltage') ||
        lowerQuery.contains('வோல்டேஜ்') ||
        lowerQuery.contains('பேட்டரி')) {
      return _generateBatteryTroubleshooting(
        activeBike: activeBike,
        isBleConnected: isBleConnected,
        isTamil: isTamil,
      );
    }

    // 4. NEXT SERVICE DUE: "What is my next service due?"
    if (lowerQuery.contains('next service') ||
        lowerQuery.contains('service due') ||
        lowerQuery.contains('அடுத்த சர்வீஸ்') ||
        lowerQuery.contains('service reminder')) {
      return _generateNextServiceGuidance(
        bikeModel: bikeModel,
        currentOdo: currentOdo,
        state: state,
        isTamil: isTamil,
      );
    }

    // 5. TYRE PRESSURE & WHEEL CARE
    if (lowerQuery.contains('tyre') ||
        lowerQuery.contains('tire') ||
        lowerQuery.contains('pressure') ||
        lowerQuery.contains('டயர்') ||
        lowerQuery.contains('psi')) {
      return _generateTyrePressureGuidance(
        bikeModel: bikeModel,
        isTamil: isTamil,
      );
    }

    // 6. BRAKE INSPECTION & BRAKE FLUID
    if (lowerQuery.contains('brake') ||
        lowerQuery.contains('பிரேக்') ||
        lowerQuery.contains('pad') ||
        lowerQuery.contains('fluid')) {
      return _generateBrakeGuidance(
        bikeModel: bikeModel,
        isTamil: isTamil,
      );
    }

    // 7. CHAIN MAINTENANCE
    if (lowerQuery.contains('chain') ||
        lowerQuery.contains('செயின்') ||
        lowerQuery.contains('lube') ||
        lowerQuery.contains('slack')) {
      return _generateChainGuidance(
        bikeModel: bikeModel,
        isTamil: isTamil,
      );
    }

    // 8. FUEL & EXPENSE SUMMARY INQUIRIES
    final isLastMonth = lowerQuery.contains('last month') ||
        lowerQuery.contains('போன') ||
        lowerQuery.contains('கடந்த') ||
        lowerQuery.contains('previous month');

    final isExplicitExpenseOrMaintenance =
        lowerQuery.contains('maintenance') ||
        lowerQuery.contains('பராமரிப்பு') ||
        lowerQuery.contains('service cost') ||
        lowerQuery.contains('சர்வீஸ் செலவு') ||
        lowerQuery.contains('expense') ||
        lowerQuery.contains('செலவு') ||
        lowerQuery.contains('cost') ||
        lowerQuery.contains('spent');

    if (lowerQuery.contains('fuel') ||
        lowerQuery.contains('பெட்ரோல்') ||
        lowerQuery.contains('petrol') ||
        lowerQuery.contains('mileage') ||
        lowerQuery.contains('மைலேஜ்') ||
        (isLastMonth && !isExplicitExpenseOrMaintenance)) {
      return _generateFuelExpenseSummary(state: state, isTamil: isTamil, isLastMonth: isLastMonth);
    }

    if (lowerQuery.contains('maintenance') ||
        lowerQuery.contains('பராமரிப்பு') ||
        lowerQuery.contains('service cost') ||
        lowerQuery.contains('சர்வீஸ் செலவு')) {
      return _generateMaintenanceExpenseSummary(state: state, isTamil: isTamil);
    }

    if (lowerQuery.contains('expense') ||
        lowerQuery.contains('செலவு') ||
        lowerQuery.contains('cost') ||
        lowerQuery.contains('spent')) {
      return _generateGeneralExpenseSummary(state: state, isTamil: isTamil, isLastMonth: isLastMonth);
    }

    // 8B. RIDE HISTORY & TRAVEL STATS
    if (lowerQuery.contains('ride history') ||
        lowerQuery.contains('my rides') ||
        lowerQuery.contains('ஹிஸ்டரி') ||
        lowerQuery.contains('பயணங்கள்') ||
        lowerQuery.contains('trips') ||
        lowerQuery.contains('rides')) {
      return _generateRideHistorySummary(state: state, isTamil: isTamil);
    }

    // 8C. SAVED PLACES & LOCATIONS
    if (lowerQuery.contains('saved') ||
        lowerQuery.contains('places') ||
        lowerQuery.contains('locations') ||
        lowerQuery.contains('சேமித்த')) {
      return _generateSavedPlacesSummary(state: state, isTamil: isTamil);
    }

    // 9. NAVIGATION & MAPS
    if (lowerQuery.contains('navigate') ||
        lowerQuery.contains('map') ||
        lowerQuery.contains('route') ||
        lowerQuery.contains('வழி') ||
        lowerQuery.contains('நேவிகேஷன்')) {
      if (isTamil) {
        return 'READY TO NAVIGATE மேப் திரையில் சென்று சேருமிடத்தை தேடுங்கள். டர்ன்-பை-டர்ன் வழிகாட்டுதல் தானாக உங்கள் TFT டேஷ்போர்டில் காண்பிக்கப்படும்.';
      }
      return 'To start navigation, open the Navigation tab and search your destination. Turn-by-turn maneuvers will synchronize with your motorcycle instrument cluster.';
    }

    // 10. BLUETOOTH & TFT CONNECTION
    if (lowerQuery.contains('connect') ||
        lowerQuery.contains('bluetooth') ||
        lowerQuery.contains('tft') ||
        lowerQuery.contains('இணைக்க')) {
      if (isTamil) {
        return isBleConnected
            ? 'உங்கள் $bikeModel Gen-3 TFT டேஷ்போர்டுடன் இணைக்கப்பட்டுள்ளது.'
            : 'உங்கள் பைக் தற்போது இணைக்கப்படவில்லை. புளூடூத் திரையைத் திறந்து Pair செய்யவும்.';
      }
      return isBleConnected
          ? 'Your $bikeModel is connected to the digital instrument cluster.'
          : 'Your motorcycle is currently disconnected. Open the Bluetooth screen to pair and link.';
    }

    // 11. GENERAL ODOMETER / BIKE STATUS
    if (isTamil) {
      return 'உங்கள் $bikeModel தற்போதைய ஓடோமீட்டர் ரீடிங் $currentOdo km. பைக் பராமரிப்பு, பேட்டரி, ஆயில் அல்லது அடுத்த சர்வீஸ் பற்றி எந்த கேள்வியும் கேட்கலாம்.';
    }
    return 'Your $bikeModel current odometer reading is $currentOdo km. You can ask me about oil intervals, battery health, 500 km checks, or next scheduled service.';
  }

  // --- SPECIALIZED GUIDANCE GENERATORS ---

  static String _generateEngineOilGuidance({
    required String bikeModel,
    required int currentOdo,
    required AppStateProvider state,
    required bool isTamil,
    required bool isBleConnected,
  }) {
    // Street singles (Duke / RC / Adventure) standard interval: 5,000 km or 1 year
    const int oilIntervalKm = 5000;
    final oilReminders = state.serviceReminders.where((r) =>
        r.taskType.toLowerCase().contains('oil') ||
        r.title.toLowerCase().contains('oil'));

    int nextOilOdo = ((currentOdo / oilIntervalKm).floor() + 1) * oilIntervalKm;
    if (oilReminders.isNotEmpty) {
      final configured = oilReminders.first.dueOdometer;
      if (configured >= currentOdo) {
        nextOilOdo = configured;
      }
    }
    final remainingKm = (nextOilOdo - currentOdo).clamp(0, oilIntervalKm);

    final telemetryNote = isBleConnected
        ? ''
        : (isTamil
            ? ' (லைவ் புளூடூத் இணைப்பு இல்லாததால் கடைசியாக பதிவு செய்யப்பட்ட $currentOdo km கணக்கில் கொள்ளப்பட்டது)'
            : ' (Live BLE disconnected; based on last saved odometer of $currentOdo km)');

    if (isTamil) {
      return 'உங்கள் $bikeModel-க்கு ஒவ்வொரு 5,000 km அல்லது 1 ஆண்டிற்கு ஒருமுறை என்ஜின் ஆயில் மற்றும் ஆயில் ஃபில்டர் மாற்ற வேண்டும்$telemetryNote. '
          'அடுத்த ஆயில் சேஞ்ச் $nextOilOdo km-ல் செய்ய வேண்டும் (இன்னும் $remainingKm km உள்ளது). '
          'பரிந்துரைக்கப்பட்ட கிரேடு: 10W-50 அல்லது 15W-50 Fully Synthetic JASO MA2 ஆயில். '
          'பைக்கை நேராக நிறுத்தி ஆயில் சைட் கிளாஸில் MIN மற்றும் MAX அளவுக்கு இடையே உள்ளதா என சரிபார்க்கவும்.';
    }

    return 'For your $bikeModel, engine oil and oil filter should be replaced every 5,000 km (or 12 months)$telemetryNote. '
        'Based on your odometer of $currentOdo km, your next oil change is due at $nextOilOdo km (in $remainingKm km). '
        'Use 10W-50 or 15W-50 Fully Synthetic JASO MA2 motorcycle oil. Always inspect oil level via the inspection sight glass with the bike standing upright.';
  }

  static String _generate500KmMaintenanceGuidance({
    required String bikeModel,
    required int currentOdo,
    required bool isTamil,
  }) {
    if (isTamil) {
      return '500 கிமீ பயணம் செய்த பிறகு உங்கள் $bikeModel-ல் செய்ய வேண்டிய 4 முக்கிய பராமரிப்புகள்:\n'
          '1. செயின் கிளீனிங் & லூப்: O/X-ரிங் செயின் கிளீனர் கொண்டு அழுக்கை நீக்கி, நல்ல செயின் லூப் அடிக்கவும் (மிக முக்கியம்).\n'
          '2. செயின் தளர்வு (Slack): செயின் 10-15 mm இடைவெளியில் உள்ளதா என சோதிக்கவும்.\n'
          '3. டயர் பிரஷர்: முன்புறம் 29 PSI, பின்புறம் 32 PSI உள்ளதா என குளிர்ச்சியான நிலையில் பரிசோதிக்கவும்.\n'
          '4. ஆயில் சைட் கிளாஸ்: என்ஜின் ஆயில் அளவு கண்ணாடியில் சரியாக உள்ளதா என உறுதிப்படுத்தவும்.';
    }

    return 'After riding 500 kilometres on your $bikeModel, perform these 4 essential checks:\n'
        '1. Drive Chain Cleaning & Lubrication: Clean chain with kerosene/O-ring cleaner and apply high-viscosity chain lube (crucial every 500 km).\n'
        '2. Chain Slack Inspection: Verify free play is within 10 to 15 mm on the lower run.\n'
        '3. Cold Tyre Pressure: Check and set to 29 PSI (Front) and 32 PSI (Rear).\n'
        '4. Engine Oil Sight Glass: Verify oil level rests between MIN and MAX marks with bike standing vertical.';
  }

  static String _generateBatteryTroubleshooting({
    required BikeProfile activeBike,
    required bool isBleConnected,
    required bool isTamil,
  }) {
    final liveVoltage = activeBike.batteryVoltage;
    final telemetryNote = isBleConnected
        ? (isTamil ? 'தற்போதைய சென்சார் ரீடிங்: ${liveVoltage.toStringAsFixed(1)}V.' : 'Live sensor reading: ${liveVoltage.toStringAsFixed(1)}V.')
        : (isTamil ? 'புளூடூத் இணைப்பு இல்லை; நிலையான அடிப்படை மதிப்பு: ${liveVoltage.toStringAsFixed(1)}V.' : 'Live telemetry disconnected; base static voltage is ${liveVoltage.toStringAsFixed(1)}V.');

    if (isTamil) {
      return 'பேட்டரி வோல்டேஜ் குறைவாக இருந்தால் பின்வருவனவற்றை சரிபார்க்கவும் ($telemetryNote):\n'
          '1. டெர்மினல் இணைப்புகள்: 10mm போல்ட்கள் இறுக்கமாகவும், வெள்ளை உப்புப் படிவம் இல்லாமலும் உள்ளதா என பார்க்கவும்.\n'
          '2. நிலையான மின்னழுத்தம்: இன்ஜின் ஆஃப் செய்த நிலையில் 12.6V - 12.8V இருக்க வேண்டும். 12.2V-க்கு கீழ் இருந்தால் சார்ஜ் குறைவு.\n'
          '3. சார்ஜிங் சிஸ்டம்: இன்ஜினை ஸ்டார்ட் செய்து 4,000 RPM-ல் முறுக்கும் போது 13.8V முதல் 14.4V வரை உயர வேண்டும்.\n'
          '4. பாதுகாப்பு: தொடர்ந்து செல்ப் மோட்டாரை இயக்க வேண்டாம். சார்ஜ் ஏறவில்லை என்றால் மல்டிமீட்டர் மற்றும் ரெகுலேட்டர்-ரெக்டிஃபையர் பரிசோதனைக்கு அணுகவும்.';
    }

    return 'Safe battery troubleshooting guidance ($telemetryNote):\n'
        '1. Terminal Inspection: Ensure both positive and negative 10mm terminals are tight and free of white oxidation/sulphation.\n'
        '2. Static Resting Voltage: A healthy 12V battery shows 12.6V to 12.8V resting. Below 12.2V indicates discharge.\n'
        '3. Alternator Charging Check: Start the engine and rev to ~4,000 RPM; voltage should climb to 13.8V - 14.4V to confirm stator and RR function.\n'
        '4. Recharging & Safety: Use an intelligent motorcycle trickle charger (0.8A - 1.5A). Avoid repeated starter cranking to protect the starter sprag clutch.';
  }

  static String _generateNextServiceGuidance({
    required String bikeModel,
    required int currentOdo,
    required AppStateProvider state,
    required bool isTamil,
  }) {
    final reminders = List<ServiceReminder>.from(state.serviceReminders);
    if (reminders.isNotEmpty) {
      // Find item with lowest dueOdometer that is either upcoming or overdue
      reminders.sort((a, b) => a.dueOdometer.compareTo(b.dueOdometer));
      final next = reminders.first;
      final diff = next.dueOdometer - currentOdo;
      final isOverdue = diff < 0;

      if (isTamil) {
        if (isOverdue) {
          return 'எச்சரிக்கை: உங்கள் அடுத்த சர்வீஸ் (${next.title}) ${next.dueOdometer} km-ல் செய்யப்பட வேண்டும். இது ஏற்கனவே ${diff.abs()} km கடந்துவிட்டது. உடனே சர்வீஸ் செய்யவும்.';
        }
        return 'உங்கள் அடுத்த சர்வீஸ்: ${next.title}. இது ${next.dueOdometer} km-ல் திட்டமிடப்பட்டுள்ளது (இன்னும் $diff km உள்ளது). '
            'முக்கிய பணிகள்: ஏர் ஃபில்டர் கிளீனிங், பிரேக் பேட் மற்றும் ஸ்பார்க் பிளக் பரிசோதனை.';
      }

      if (isOverdue) {
        return 'Alert: Your next service item "${next.title}" was due at ${next.dueOdometer} km. It is currently overdue by ${diff.abs()} km. Please service promptly.';
      }
      return 'Your next scheduled service is "${next.title}" at ${next.dueOdometer} km (in $diff km). '
          'Standard inspection points include air filter, spark plug gap, brake pads, and fastener torques.';
    }

    // Default interval calculation if no custom reminder exists
    final defaultDue = ((currentOdo / 5000).floor() + 1) * 5000;
    final remaining = defaultDue - currentOdo;
    if (isTamil) {
      return 'உங்கள் $bikeModel-க்கு பொதுவான சர்வீஸ் ஒவ்வொரு 5,000 km-க்கு பரிந்துரைக்கப்படுகிறது. அடுத்த சர்வீஸ் $defaultDue km-ல் (இன்னும் $remaining km-ல்) உள்ளது.';
    }
    return 'Standard scheduled service for $bikeModel is recommended every 5,000 km. Your next recommended service milestone is at $defaultDue km (in $remaining km).';
  }

  static String _generateTyrePressureGuidance({
    required String bikeModel,
    required bool isTamil,
  }) {
    if (isTamil) {
      return '$bikeModel பரிந்துரைக்கப்படும் குளிர்ச்சியான டயர் பிரஷர்:\n'
          '• தனி நபர் பயணம் (Solo): முன்புறம் 29 PSI | பின்புறம் 32 PSI.\n'
          '• பில்லியன் / லக்கேஜுடன் (Pillion): முன்புறம் 30 PSI | பின்புறம் 34-36 PSI.\n'
          'டயர் சூடாவதற்கு முன் வாரத்திற்கு ஒருமுறை பிரஷர் பார்க்கவும்.';
    }
    return 'Recommended cold tyre pressures for $bikeModel:\n'
        '• Solo Rider: Front 29 PSI | Rear 32 PSI.\n'
        '• With Pillion / Luggage: Front 30 PSI | Rear 34-36 PSI.\n'
        'Always check pressures before riding when tyres are cold to prevent irregular tyre wear.';
  }

  static String _generateBrakeGuidance({
    required String bikeModel,
    required bool isTamil,
  }) {
    if (isTamil) {
      return '$bikeModel பிரேக் பராமரிப்பு குறிப்புகள்:\n'
          '• பிரேக் பேட் தடிமன் குறைந்தபட்சம் 1.5 mm இருக்க வேண்டும்; அதற்கு கீழ் தேய்ந்தால் உடனே மாற்றவும்.\n'
          '• DOT 4 அல்லது DOT 5.1 ஹைட்ராலிக் பிரேக் ஆயில் பயன்படுத்தவும். ஆயில் நிறம் அடர் பழுப்பு நிறமாக மாறினால் மாற்ற வேண்டும்.\n'
          '• டிஸ்க் ரோட்டரில் ஆயில் அல்லது கிரீஸ் படாமல் பார்த்துக் கொள்ளவும்.';
    }
    return 'Brake inspection guidance for $bikeModel:\n'
        '• Brake Pad Thickness: Replace brake pads before lining wears below 1.5 mm.\n'
        '• Hydraulic Fluid: Use DOT 4 or DOT 5.1 brake fluid. Flush fluid every 2 years or if it turns dark.\n'
        '• Disc Rotors: Inspect for scoring or warpage. Keep rotor surfaces clean of chain lubricant spray.';
  }

  static String _generateChainGuidance({
    required String bikeModel,
    required bool isTamil,
  }) {
    if (isTamil) {
      return '$bikeModel செயின் பராமரிப்பு:\n'
          '• ஒவ்வொரு 500 km-க்கு ஒருமுறை O-ரிங் செயின் கிளீனர் கொண்டு சுத்தம் செய்து லூப் செய்யவும்.\n'
          '• கீழ் பக்க செயின் ஃப்ரீ-ப்ளே 10 முதல் 15 mm இடைவெளியில் இருக்க வேண்டும்.\n'
          '• பெட்ரோல் அல்லது டீசல் கொண்டு செயின் கழுவ வேண்டாம் (O-ரிங் ரப்பர் சேதமடையும்).';
    }
    return 'Drive chain guidance for $bikeModel:\n'
        '• Clean and lubricate every 500 km using dedicated O-ring safe cleaner and lubricant.\n'
        '• Maintain lower chain slack between 10 and 15 mm with the motorcycle on its side stand.\n'
        '• Never use petrol or harsh wire brushes that can damage internal rubber O/X-rings.';
  }

  static String _generateFuelExpenseSummary({
    required AppStateProvider state,
    required bool isTamil,
    bool isLastMonth = false,
  }) {
    final now = DateTime.now();
    final targetMonth = isLastMonth ? (now.month == 1 ? 12 : now.month - 1) : now.month;
    final targetYear = isLastMonth ? (now.month == 1 ? now.year - 1 : now.year) : now.year;

    final bikeFuel = state.activeBikeFuelEntries;
    final targetEntries = bikeFuel.where(
        (e) => e.createdAt.month == targetMonth && e.createdAt.year == targetYear).toList();
    final totalSpent = targetEntries.fold<double>(0.0, (s, e) => s + e.totalAmount);
    final totalLitres = targetEntries.fold<double>(0.0, (s, e) => s + e.quantityLitres);

    final monthNameEn = isLastMonth ? 'Last month' : 'This month';
    final monthNameTa = isLastMonth ? 'கடந்த மாதம்' : 'இந்த மாதம்';

    if (targetEntries.isEmpty) {
      if (isTamil) {
        return '$monthNameTa எந்த பெட்ரோல் பதிவும் சேர்க்கப்படவில்லை. மொத்தம் ${bikeFuel.length} பதிவுகள் சேமிக்கப்பட்டுள்ளன.';
      }
      return '$monthNameEn you have no fuel entries recorded. Total recorded fuel fills: ${bikeFuel.length}.';
    }

    if (isTamil) {
      return '$monthNameTa நீங்கள் பெட்ரோலுக்கு ₹${totalSpent.toStringAsFixed(0)} (${totalLitres.toStringAsFixed(1)} லிட்டர்) செலவு செய்துள்ளீர்கள். (${targetEntries.length} முறை நிரப்பப்பட்டது).';
    }
    return '$monthNameEn you spent ₹${totalSpent.toStringAsFixed(0)} on fuel across ${totalLitres.toStringAsFixed(1)} Litres (${targetEntries.length} refills recorded).';
  }

  static String _generateMaintenanceExpenseSummary({
    required AppStateProvider state,
    required bool isTamil,
  }) {
    final maintExpenses = state.activeBikeExpenseEntries.where((e) {
      final cat = e.category.toLowerCase();
      return cat.contains('maintenance') ||
          cat.contains('service') ||
          cat.contains('oil') ||
          cat.contains('chain') ||
          cat.contains('brake') ||
          cat.contains('tyre') ||
          cat.contains('repair');
    }).toList();
    final directMaint = state.activeBikeMaintenanceEntries;
    final totalCount = maintExpenses.length + directMaint.length;

    final totalSpent = maintExpenses.fold<double>(0.0, (s, e) => s + e.amount) +
        directMaint.fold<double>(0.0, (s, e) => s + e.amount);

    if (isTamil) {
      return 'பைக் பராமரிப்பு மற்றும் சர்வீஸ் உதிரிபாகங்களுக்காக இதுவரை மொத்தம் ₹${totalSpent.toStringAsFixed(0)} செலவிடப்பட்டுள்ளது ($totalCount பதிவுகள்).';
    }
    return 'You have recorded ₹${totalSpent.toStringAsFixed(0)} in maintenance and service expenses across $totalCount entries.';
  }

  static String _generateGeneralExpenseSummary({
    required AppStateProvider state,
    required bool isTamil,
    bool isLastMonth = false,
  }) {
    final now = DateTime.now();
    final targetMonth = isLastMonth ? (now.month == 1 ? 12 : now.month - 1) : now.month;
    final targetYear = isLastMonth ? (now.month == 1 ? now.year - 1 : now.year) : now.year;

    final targetExpenses = state.activeBikeExpenseEntries.where(
        (e) => e.createdAt.month == targetMonth && e.createdAt.year == targetYear).toList();
    final totalSpent = targetExpenses.fold<double>(0.0, (s, e) => s + e.amount);

    final monthNameEn = isLastMonth ? 'Last month' : 'This month';
    final monthNameTa = isLastMonth ? 'கடந்த மாதம்' : 'இந்த மாதம்';

    if (targetExpenses.isEmpty) {
      if (isTamil) {
        return '$monthNameTa வேறு எந்த செலவு பதிவும் இல்லை.';
      }
      return 'No general expenses recorded for $monthNameEn.';
    }

    if (isTamil) {
      return '$monthNameTa பைக் செலவுகளுக்காக ₹${totalSpent.toStringAsFixed(0)} பதிவாகியுள்ளது (${targetExpenses.length} செலவுகள்).';
    }
    return '$monthNameEn you recorded ₹${totalSpent.toStringAsFixed(0)} in motorcycle expenses (${targetExpenses.length} entries).';
  }

  static String _generateRideHistorySummary({
    required AppStateProvider state,
    required bool isTamil,
  }) {
    final ridesCount = state.totalRidesCount;
    final dist = state.totalRideDistanceKm.toStringAsFixed(1);
    final timeStr = state.totalRidingTimeStr;

    if (ridesCount == 0) {
      if (isTamil) {
        return 'இதுவரை எந்த பயண பதிவுகளும் சேமிக்கப்படவில்லை. தானியங்கி ரைடு ரெக்கார்டிங் ஆன் செய்யப்பட்டுள்ளது.';
      }
      return 'No saved rides found in your ride history yet. Automatic GPS ride recording will log your next ride.';
    }

    if (isTamil) {
      return 'நீங்கள் இதுவரை $ridesCount பயணங்களை நிறைவு செய்துள்ளீர்கள். மொத்தம் $dist km தூரம், $timeStr பயணித்துள்ளீர்கள்.';
    }
    return 'You have completed $ridesCount rides covering $dist km with a total saddle time of $timeStr.';
  }

  static String _generateSavedPlacesSummary({
    required AppStateProvider state,
    required bool isTamil,
  }) {
    final places = PlacesService().savedPlaces;
    if (places.isEmpty) {
      if (isTamil) {
        return 'நீங்கள் இன்னும் எந்த இடங்களையும் சேமிக்கவில்லை. நேவிகேஷன் திரையில் இடங்களை சேமிக்கலாம்.';
      }
      return 'You do not have any saved places yet. You can save destinations in the Navigation screen.';
    }

    final names = places.map((p) => p.name).take(3).join(', ');
    if (isTamil) {
      return 'உங்களிடம் ${places.length} சேமித்த இடங்கள் உள்ளன: $names. வழித்தடத்தை தொடங்க நேவிகேஷன் திறக்கவும்.';
    }
    return 'You have ${places.length} saved locations ($names). Open Navigation to start route guidance.';
  }
}
