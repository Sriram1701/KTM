import '../providers/app_state.dart';
import 'ai_riding_companion.dart';

/// Enum representing the primary classified rider voice intent
enum VoiceIntentType {
  fuel,
  expense,
  maintenance,
  odometer,
  query,
  unknown,
}

/// Multi-turn conversation step state
enum ConversationStep {
  none,
  awaitingFuelAmount,
  awaitingOdometerReading,
}

/// Context passed between multi-turn conversational turns
class ConversationContext {
  final ConversationStep step;
  final Map<String, dynamic> data;

  const ConversationContext({
    this.step = ConversationStep.none,
    this.data = const {},
  });
}

/// Structured extraction result from rider's spoken command
class VoiceIntentResult {
  final VoiceIntentType type;
  final String rawText;
  final String languageDetected;
  final double? amount;
  final double? litres;
  final String? category;
  final int? odometerKm;
  final DateTime? date;
  final String? notes;
  final String? answer;
  final double confidence;
  final String confirmationTitle;
  final Map<String, String> confirmationItems;
  final String? action; // 'complete', 'reminder', 'update'
  final String? taskType; // 'engine_oil', 'chain_lube', 'tyre_check', 'brake_inspection', 'air_filter', etc.
  final bool needsOdometerInput;
  final bool needsAmountInput;
  final bool isLowerWarning;
  final String? spokenPrompt;
  final String? reportAction; // 'expenses', 'rides', 'service'

  const VoiceIntentResult({
    required this.type,
    required this.rawText,
    required this.languageDetected,
    this.amount,
    this.litres,
    this.category,
    this.odometerKm,
    this.date,
    this.notes,
    this.answer,
    this.confidence = 1.0,
    required this.confirmationTitle,
    required this.confirmationItems,
    this.action,
    this.taskType,
    this.needsOdometerInput = false,
    this.needsAmountInput = false,
    this.isLowerWarning = false,
    this.spokenPrompt,
    this.reportAction,
  });

  bool get isReadyForConfirmation =>
      type != VoiceIntentType.unknown &&
      type != VoiceIntentType.query &&
      !needsOdometerInput &&
      !needsAmountInput &&
      confirmationItems.isNotEmpty;

  VoiceIntentResult copyWith({
    VoiceIntentType? type,
    String? rawText,
    String? languageDetected,
    double? amount,
    double? litres,
    String? category,
    int? odometerKm,
    DateTime? date,
    String? notes,
    String? answer,
    double? confidence,
    String? confirmationTitle,
    Map<String, String>? confirmationItems,
    String? action,
    String? taskType,
    bool? needsOdometerInput,
    bool? needsAmountInput,
    bool? isLowerWarning,
    String? spokenPrompt,
    String? reportAction,
  }) {
    return VoiceIntentResult(
      type: type ?? this.type,
      rawText: rawText ?? this.rawText,
      languageDetected: languageDetected ?? this.languageDetected,
      amount: amount ?? this.amount,
      litres: litres ?? this.litres,
      category: category ?? this.category,
      odometerKm: odometerKm ?? this.odometerKm,
      date: date ?? this.date,
      notes: notes ?? this.notes,
      answer: answer ?? this.answer,
      confidence: confidence ?? this.confidence,
      confirmationTitle: confirmationTitle ?? this.confirmationTitle,
      confirmationItems: confirmationItems ?? this.confirmationItems,
      action: action ?? this.action,
      taskType: taskType ?? this.taskType,
      needsOdometerInput: needsOdometerInput ?? this.needsOdometerInput,
      needsAmountInput: needsAmountInput ?? this.needsAmountInput,
      isLowerWarning: isLowerWarning ?? this.isLowerWarning,
      spokenPrompt: spokenPrompt ?? this.spokenPrompt,
      reportAction: reportAction ?? this.reportAction,
    );
  }
}

/// Advanced Multilingual Natural Language Understanding (NLU) Engine
/// for Indian Languages: Tamil, English, Hindi, Malayalam, Kannada, Telugu,
/// Bengali, Marathi, Gujarati, Punjabi, Odia, Urdu, Assamese, and Code-mixed speech.
class VoiceAssistantEngine {
  /// Standard Indian average petrol price for calculation fallback
  static const double defaultFuelPricePerLitre = 103.50;

  /// Detect language family from raw spoken text
  static String detectLanguage(String text) {
    if (RegExp(r'[\u0B80-\u0BFF]').hasMatch(text)) return 'Tamil (தமிழ்)';
    if (RegExp(r'[\u0900-\u097F]').hasMatch(text)) return 'Hindi / Marathi (हिंदी)';
    if (RegExp(r'[\u0D00-\u0D7F]').hasMatch(text)) return 'Malayalam (മലയാളം)';
    if (RegExp(r'[\u0C80-\u0CFF]').hasMatch(text)) return 'Kannada (ಕನ್ನಡ)';
    if (RegExp(r'[\u0C00-\u0C7F]').hasMatch(text)) return 'Telugu (తెలుగు)';
    if (RegExp(r'[\u0980-\u09FF]').hasMatch(text)) return 'Bengali / Assamese (বাংলা)';
    if (RegExp(r'[\u0A80-\u0AFF]').hasMatch(text)) return 'Gujarati (ગુજરાતી)';
    if (RegExp(r'[\u0A00-\u0A7F]').hasMatch(text)) return 'Punjabi (ਪੰਜਾਬੀ)';
    if (RegExp(r'[\u0B00-\u0B7F]').hasMatch(text)) return 'Odia (ଓଡ଼ିଆ)';
    if (RegExp(r'[\u0600-\u06FF]').hasMatch(text)) return 'Urdu (اردو)';

    // Tanglish / Hinglish / Code-mixed Latin detection
    final lower = text.toLowerCase();
    if (lower.contains('innaiku') ||
        lower.contains('poten') ||
        lower.contains('selavu') ||
        lower.contains('aachu') ||
        lower.contains('panren') ||
        lower.contains('vai') ||
        lower.contains('pannu') ||
        lower.contains('ennoda')) {
      return 'Tanglish (Tamil + English)';
    }
    if (lower.contains('aaj') ||
        lower.contains('dala') ||
        lower.contains('bharwaya') ||
        lower.contains('rupaye') ||
        lower.contains('kharcha') ||
        lower.contains('karo')) {
      return 'Hinglish (Hindi + English)';
    }

    return 'English / Indian Multilingual';
  }

  /// Parses and extracts structured rider intent from natural speech
  static VoiceIntentResult parse(
    String rawText,
    AppStateProvider appState, {
    ConversationContext? context,
    double? customFuelPrice,
  }) {
    final clean = rawText.trim();
    if (clean.isEmpty) {
      return const VoiceIntentResult(
        type: VoiceIntentType.unknown,
        rawText: '',
        languageDetected: 'Unknown',
        confirmationTitle: 'Unknown Command',
        confirmationItems: {},
      );
    }

    final lower = clean.toLowerCase();
    final lang = detectLanguage(clean);

    // 0. MULTI-TURN CONVERSATION CONTEXT HANDLING
    if (context != null && context.step == ConversationStep.awaitingFuelAmount) {
      final numbers = _extractNumbers(clean);
      if (numbers.isNotEmpty) {
        final amount = numbers.first;
        final price = customFuelPrice ?? defaultFuelPricePerLitre;
        final litres = double.parse((amount / price).toStringAsFixed(2));
        final odo = appState.activeBike.odometer;

        final prompt = lang.contains('Tamil')
            ? 'இன்றைய பெட்ரோல் விலை லிட்டருக்கு ₹${price.toStringAsFixed(1)} எனில், சுமார் ${litres.toStringAsFixed(2)} லிட்டர். இதை உங்கள் Fuel Expenses-ல் பதிவு செய்யலாமா?'
            : 'At ₹${price.toStringAsFixed(1)}/Litre, ₹${amount.toStringAsFixed(0)} gives approx ${litres.toStringAsFixed(2)} Litres. Save this to your Fuel Expenses?';

        return VoiceIntentResult(
          type: VoiceIntentType.fuel,
          rawText: clean,
          languageDetected: lang,
          amount: amount,
          litres: litres,
          odometerKm: odo,
          date: DateTime.now(),
          spokenPrompt: prompt,
          confirmationTitle: 'Confirm Fuel Refill',
          confirmationItems: {
            'Amount': '₹${amount.toStringAsFixed(0)}',
            'Estimated Quantity': '$litres Litres',
            'Fuel Price': '₹${price.toStringAsFixed(1)} / L',
            'ODO Reading': '$odo km',
            'Date': 'Today',
          },
        );
      }
    }

    if (context != null && context.step == ConversationStep.awaitingOdometerReading) {
      final numbers = _extractNumbers(clean);
      if (numbers.isNotEmpty) {
        return _parseOdometer(clean, lower, lang, appState);
      }
    }

    // 1. ODOMETER INTENT (Prioritized for clear odometer queries and updates)
    if (_isOdometerIntent(lower)) {
      return _parseOdometer(clean, lower, lang, appState);
    }

    // 2. QUESTION / INQUIRY INTENT (Conversational AI Companion)
    if (_isQuestionIntent(lower)) {
      return _parseQuery(clean, lower, lang, appState);
    }

    // 3. MAINTENANCE INTENT (Includes Task Completion & Interval Setup)
    if (_isMaintenanceIntent(lower)) {
      return _parseMaintenance(clean, lower, lang, appState);
    }

    // 4. FUEL LOG INTENT
    if (_isFuelIntent(lower)) {
      return _parseFuel(clean, lower, lang, appState, customFuelPrice: customFuelPrice);
    }

    // 5. EXPENSE INTENT
    if (_isExpenseIntent(lower)) {
      return _parseExpense(clean, lower, lang, appState);
    }

    // Fallback: check if amounts exist and infer
    final extractedNums = _extractNumbers(clean);
    if (extractedNums.isNotEmpty && (lower.contains('rupee') || lower.contains('rs') || lower.contains('ரூபாய்') || lower.contains('₹'))) {
      return _parseExpense(clean, lower, lang, appState);
    }

    return VoiceIntentResult(
      type: VoiceIntentType.unknown,
      rawText: clean,
      languageDetected: lang,
      confirmationTitle: 'Command Not Recognized',
      confirmationItems: const {},
    );
  }

  // --- INTENT CLASSIFICATION HELPERS ---

  static bool _isQuestionIntent(String text) {
    if (text.contains('update') &&
        (text.contains('odo') || text.contains('odometer') || text.contains('reading') || text.contains('ரீடிங்'))) {
      return false;
    }
    if (text.contains('reminder') || text.contains('ரிமைண்டர்')) {
      return false;
    }
    if (text.contains('completed') ||
        text.contains('done') ||
        text.contains('finished') ||
        text.contains('முடிந்தது') ||
        text.contains('பண்ணிட்டேன்') ||
        text.contains('மாத்திட்டேன்')) {
      return false;
    }
    if (text.contains('என்னோட') || text.contains('ennoda') || text.contains('my odo')) {
      return false;
    }
    return text.contains('?') ||
        text.contains('when') ||
        text.contains('what') ||
        text.contains('why') ||
        text.contains('how') ||
        text.contains('how much') ||
        text.contains('spent') ||
        text.contains('spend') ||
        text.contains('last month') ||
        text.contains('போன') ||
        text.contains('கடந்த') ||
        text.contains('history') ||
        text.contains('ஹிஸ்டரி') ||
        text.contains('show me') ||
        text.contains('காட்டு') ||
        text.contains('பயணம்') ||
        text.contains('trips') ||
        text.contains('rides') ||
        text.contains('places') ||
        text.contains('saved') ||
        text.contains('should i') ||
        text.contains('ridden another') ||
        text.contains('ridden 500') ||
        text.contains('maintenance should i') ||
        text.contains('voltage is low') ||
        text.contains('low battery') ||
        text.contains('battery low') ||
        text.contains('tyre pressure guidance') ||
        text.contains('எப்போது') ||
        text.contains('எப்பொழுது') ||
        text.contains('எவ்வளவு') ||
        text.contains('எப்படி') ||
        (text.contains('என்ன') && !text.contains('என்னோட')) ||
        text.contains('summary') ||
        text.contains('ethana') ||
        text.contains('evvalo') ||
        text.contains('kitna') ||
        text.contains('kya');
  }

  static bool _isFuelIntent(String text) {
    return text.contains('பெட்ரோல்') ||
        text.contains('லிட்டர்') ||
        text.contains('petrol') ||
        text.contains('fuel') ||
        text.contains('diesel') ||
        text.contains('litres') ||
        text.contains('liter') ||
        text.contains('refill') ||
        text.contains('full tank') ||
        text.contains('poten') ||
        text.contains('adichu') ||
        text.contains('dala') ||
        text.contains('bharwaya') ||
        text.contains('hakiside') ||
        text.contains('kottinchanu');
  }

  static bool _isMaintenanceIntent(String text) {
    final isExplicitReminder = text.contains('reminder') ||
        text.contains('ரிமைண்டர்') ||
        text.contains('வை') ||
        text.contains('set') ||
        text.contains('அடுத்த') ||
        text.contains('due') ||
        text.contains('interval');

    final isServiceTopic = text.contains('maintenance') ||
        text.contains('சர்வீஸ்') ||
        text.contains('service') ||
        text.contains('oil change') ||
        text.contains('engine oil') ||
        text.contains('ஆயில் சேஞ்ச்') ||
        text.contains('chain clean') ||
        text.contains('chain lube') ||
        text.contains('chain lubrication') ||
        text.contains('chain maintenance') ||
        text.contains('செயின்') ||
        text.contains('brake pad') ||
        text.contains('brake inspection') ||
        text.contains('பிரேக்') ||
        text.contains('air filter') ||
        text.contains('பில்டர்') ||
        text.contains('tyre check') ||
        text.contains('tyre pressure') ||
        text.contains('டயர்') ||
        text.contains('general service') ||
        text.contains('next service');

    final isCompletion = text.contains('complete') ||
        text.contains('completed') ||
        text.contains('done') ||
        text.contains('finished') ||
        text.contains('முடிந்தது') ||
        text.contains('பண்ணிட்டேன்') ||
        text.contains('மாத்திட்டேன்') ||
        text.contains('ஆயிடுச்சு') ||
        text.contains('செக் பண்ணியாச்சு') ||
        text.contains('mark') ||
        text.contains('ho gaya') ||
        text.contains('kar diya') ||
        text.contains('maadide') ||
        text.contains('chesanu');

    if (isServiceTopic && isCompletion) {
      return true;
    }

    // If it mentions spent money or expense without reminder/completion, treat as expense
    if ((text.contains('செலவு') || text.contains('expense') || text.contains('rupee') || text.contains('ரூபாய்') || text.contains('rs')) &&
        !text.contains('reminder') && !text.contains('ரிமைண்டர்') && !text.contains('வை') && !isCompletion) {
      return false;
    }

    return (isExplicitReminder && isServiceTopic) || (text.contains('reminder') || text.contains('ரிமைண்டர்'));
  }

  static bool _isOdometerIntent(String text) {
    if ((text.contains('what') || text.contains('how') || text.contains('எவ்வளவு') || (text.contains('என்ன') && !text.contains('என்னோட'))) &&
        !text.contains('update') &&
        !text.contains('மாற்று')) {
      return false;
    }
    return (text.contains('odo') ||
            text.contains('ஓடோ') ||
            text.contains('odometer') ||
            text.contains('reading') ||
            text.contains('ரீடிங்') ||
            text.contains('update my odo') ||
            text.contains('update odometer')) &&
        !text.contains('reminder') &&
        !text.contains('service');
  }

  static bool _isExpenseIntent(String text) {
    return text.contains('expense') ||
        text.contains('செலவு') ||
        text.contains('ரூபாய்') ||
        text.contains('rupee') ||
        text.contains('rupees') ||
        text.contains('rs') ||
        text.contains('₹') ||
        text.contains('cost') ||
        text.contains('spend') ||
        text.contains('kharcha') ||
        text.contains('filter') ||
        text.contains('wash') ||
        text.contains('வாட்டர் வாஷ்');
  }

  // --- DETAILED PARSERS ---

  static VoiceIntentResult _parseFuel(
    String raw,
    String lower,
    String lang,
    AppStateProvider appState, {
    double? customFuelPrice,
  }) {
    double fuelPrice = customFuelPrice ?? defaultFuelPricePerLitre;
    final explicitPriceMatch = RegExp(r'(?:லிட்டர்|at|rate|price|@)\s*(?:₹|rs\.?)?\s*(\d+(?:\.\d+)?)', caseSensitive: false).firstMatch(raw);
    if (explicitPriceMatch != null) {
      final parsed = double.tryParse(explicitPriceMatch.group(1)!);
      if (parsed != null && parsed >= 50 && parsed <= 250) {
        fuelPrice = parsed;
      }
    }

    final numbers = _extractNumbers(raw);

    // If user says they refueled without specifying the amount (e.g. "இன்னைக்கு பெட்ரோல் போட்டேன்")
    if (numbers.isEmpty) {
      final prompt = lang.contains('Tamil')
          ? 'சரி! எவ்வளவு ரூபாய்க்கு பெட்ரோல் போட்டீங்க?'
          : 'Sure! How much did you spend on petrol?';
      return VoiceIntentResult(
        type: VoiceIntentType.fuel,
        rawText: raw,
        languageDetected: lang,
        needsAmountInput: true,
        spokenPrompt: prompt,
        confirmationTitle: 'Fuel Refill Amount',
        confirmationItems: {
          'Prompt': prompt,
          'Current Rate': '₹${fuelPrice.toStringAsFixed(1)} / L',
        },
      );
    }

    double? litres;
    double? amount;

    // Extract litres
    final litreMatch = RegExp(r'(\d+(?:\.\d+)?)\s*(?:லிட்டர்|litres?|ltrs?|liters?|l\b)', caseSensitive: false).firstMatch(raw);
    if (litreMatch != null) {
      litres = double.tryParse(litreMatch.group(1)!);
    }

    // Extract rupees/amount
    final amountMatch = RegExp(r'(?:₹|rs\.?|inr)?\s*(\d+(?:\.\d+)?)\s*(?:ரூபாய்|rupees?|rs|inr|rupai|rupaye|\b)', caseSensitive: false).firstMatch(raw);

    if (amountMatch != null && litres != null) {
      // If we matched litres, find another number for amount
      for (final n in numbers) {
        if ((n - litres).abs() > 0.01) {
          amount = n;
          break;
        }
      }
    } else if (numbers.isNotEmpty) {
      if (litres != null) {
        // Find remaining number as amount
        for (final n in numbers) {
          if ((n - litres).abs() > 0.01) {
            amount = n;
            break;
          }
        }
      } else {
        // Assume first number is amount if > 40, else litres
        final first = numbers.first;
        if (first > 40) {
          amount = first;
          litres = double.parse((amount / fuelPrice).toStringAsFixed(2));
        } else {
          litres = first;
          amount = double.parse((litres * fuelPrice).toStringAsFixed(2));
        }
      }
    }

    amount ??= litres != null ? double.parse((litres * fuelPrice).toStringAsFixed(2)) : 500.0;
    litres ??= double.parse((amount / fuelPrice).toStringAsFixed(2));

    final odo = appState.activeBike.odometer;

    final prompt = lang.contains('Tamil')
        ? 'இன்றைய பெட்ரோல் விலை லிட்டருக்கு ₹${fuelPrice.toStringAsFixed(1)} எனில், சுமார் ${litres.toStringAsFixed(2)} லிட்டர். இதை உங்கள் Fuel Expenses-ல் பதிவு செய்யலாமா?'
        : 'At ₹${fuelPrice.toStringAsFixed(1)}/Litre, ₹${amount.toStringAsFixed(0)} gives approx ${litres.toStringAsFixed(2)} Litres. Save this to your Fuel Expenses?';

    final confirmationItems = <String, String>{
      'Amount': '₹${amount.toStringAsFixed(0)}',
      'Quantity': '${litres.toStringAsFixed(2)} Litres',
      'Fuel Price': '₹${fuelPrice.toStringAsFixed(1)} / L',
      'Date': 'Today',
      'ODO Reading': '$odo km',
    };

    return VoiceIntentResult(
      type: VoiceIntentType.fuel,
      rawText: raw,
      languageDetected: lang,
      amount: amount,
      litres: litres,
      odometerKm: odo,
      date: DateTime.now(),
      spokenPrompt: prompt,
      confirmationTitle: 'Fuel Refill Entry',
      confirmationItems: confirmationItems,
    );
  }

  static VoiceIntentResult _parseExpense(
    String raw,
    String lower,
    String lang,
    AppStateProvider appState,
  ) {
    double? amount;
    final numbers = _extractNumbers(raw);
    if (numbers.isNotEmpty) {
      amount = numbers.first;
    } else {
      amount = 500.0;
    }

    String category = 'General Expense';
    if (lower.contains('oil') || lower.contains('ஆயில்') || lower.contains('engine oil')) {
      category = 'Engine Oil';
    } else if (lower.contains('filter') || lower.contains('பில்டர்') || lower.contains('air filter')) {
      category = 'Air Filter';
    } else if (lower.contains('wash') || lower.contains('வாஷ்') || lower.contains('cleaning')) {
      category = 'Water Wash & Detailing';
    } else if (lower.contains('chain') || lower.contains('செயின்') || lower.contains('lube')) {
      category = 'Chain Maintenance';
    } else if (lower.contains('brake') || lower.contains('பிரேக்') || lower.contains('pad')) {
      category = 'Brake Pads & Service';
    } else if (lower.contains('tyre') || lower.contains('tire') || lower.contains('டயர்')) {
      category = 'Tyre Service';
    } else if (lower.contains('accessory') || lower.contains('helmet') || lower.contains('gear')) {
      category = 'Accessories & Gear';
    }

    final odo = appState.activeBike.odometer;

    final confirmationItems = <String, String>{
      'Category': category,
      'Amount': '₹${amount.toStringAsFixed(0)}',
      'Notes': raw,
      'Date': 'Today',
      'ODO': '$odo km',
    };

    return VoiceIntentResult(
      type: VoiceIntentType.expense,
      rawText: raw,
      languageDetected: lang,
      amount: amount,
      category: category,
      odometerKm: odo,
      date: DateTime.now(),
      notes: raw,
      confirmationTitle: 'Motorcycle Expense Entry',
      confirmationItems: confirmationItems,
    );
  }

  static VoiceIntentResult _parseMaintenance(
    String raw,
    String lower,
    String lang,
    AppStateProvider appState,
  ) {
    final numbers = _extractNumbers(raw);

    // Identify task category and default interval
    String taskType = 'general_service';
    String maintenanceType = 'General Service';
    int defaultInterval = 5000;

    if (lower.contains('oil') || lower.contains('ஆயில்') || lower.contains('motorex')) {
      taskType = 'engine_oil';
      maintenanceType = 'Engine Oil Change';
      defaultInterval = 5000;
    } else if (lower.contains('chain') || lower.contains('செயின்') || lower.contains('lube')) {
      taskType = 'chain_lube';
      maintenanceType = 'Chain Maintenance';
      defaultInterval = 500;
    } else if (lower.contains('tyre') || lower.contains('tire') || lower.contains('டயர்')) {
      taskType = 'tyre_check';
      maintenanceType = 'Tyre Check';
      defaultInterval = 1000;
    } else if (lower.contains('brake') || lower.contains('பிரேக்') || lower.contains('pad')) {
      taskType = 'brake_inspection';
      maintenanceType = 'Brake Inspection';
      defaultInterval = 3000;
    } else if (lower.contains('filter') || lower.contains('பில்டர்') || lower.contains('air filter')) {
      taskType = 'air_filter';
      maintenanceType = 'Air Filter Cleaning/Replacement';
      defaultInterval = 6000;
    } else if (lower.contains('next service') || lower.contains('அடுத்த சர்வீஸ்')) {
      taskType = 'next_service';
      maintenanceType = 'Next Service';
      defaultInterval = 5000;
    }

    final currentOdo = appState.activeBike.odometer;

    // Check if rider is marking a task as COMPLETED
    final isCompletion = lower.contains('complete') ||
        lower.contains('completed') ||
        lower.contains('done') ||
        lower.contains('finished') ||
        lower.contains('முடிந்தது') ||
        lower.contains('பண்ணிட்டேன்') ||
        lower.contains('மாத்திட்டேன்') ||
        lower.contains('ஆயிடுச்சு') ||
        lower.contains('செக் பண்ணியாச்சு') ||
        lower.contains('ho gaya') ||
        lower.contains('kar diya') ||
        lower.contains('maadide') ||
        lower.contains('chesanu');

    if (isCompletion) {
      final compOdo = numbers.isNotEmpty ? numbers.first.toInt() : currentOdo;
      final nextDueOdo = compOdo + defaultInterval;

      String prompt = '';
      if (lang.contains('Tamil')) {
        prompt = '$maintenanceType ($compOdo km-ல்) முடிந்தது என பதிவு செய்யவா? அடுத்த சர்வீஸ் $nextDueOdo km-ல் கணக்கிடப்படும்.';
      } else if (lang.contains('Hindi')) {
        prompt = '$maintenanceType ($compOdo km पर) पूरा हुआ दर्ज करें? अगला $nextDueOdo km पर देय होगा।';
      } else if (lang.contains('Malayalam')) {
        prompt = '$maintenanceType ($compOdo km-ൽ) പൂർത്തിയായി എന്ന് രേഖപ്പെടുത്തണോ?';
      } else if (lang.contains('Kannada')) {
        prompt = '$maintenanceType ($compOdo km ನಲ್ಲಿ) ಪೂರ್ಣಗೊಂಡಿದೆ ಎಂದು ದಾಖಲಿಸಬೇಕೇ?';
      } else if (lang.contains('Telugu')) {
        prompt = '$maintenanceType ($compOdo km వద్ద) పూర్తయిందని నమోదు చేయాలా?';
      } else {
        prompt = 'Mark $maintenanceType as completed at $compOdo km? Next due will be at $nextDueOdo km.';
      }

      final confirmationItems = <String, String>{
        'Task': maintenanceType,
        'Completed At': '$compOdo km',
        'Next Due At': '$nextDueOdo km (Every $defaultInterval km)',
        'Status': 'Ready to Mark Completed',
      };

      return VoiceIntentResult(
        type: VoiceIntentType.maintenance,
        rawText: raw,
        languageDetected: lang,
        action: 'complete',
        taskType: taskType,
        odometerKm: compOdo,
        notes: '$maintenanceType completed via voice command',
        category: maintenanceType,
        spokenPrompt: prompt,
        confirmationTitle: 'Mark Maintenance Completed',
        confirmationItems: confirmationItems,
      );
    } else {
      // Rider setting or configuring reminder interval
      int intervalKm = defaultInterval;
      if (numbers.isNotEmpty) {
        intervalKm = numbers.first.toInt();
      }
      final dueOdo = currentOdo + intervalKm;

      String prompt = '';
      if (lang.contains('Tamil')) {
        prompt = '$maintenanceType $intervalKm km-க்கு ஒருமுறை செய்ய ரிமைண்டர் அமைக்கவா? அடுத்த இலக்கு $dueOdo km.';
      } else if (lang.contains('Hindi')) {
        prompt = '$maintenanceType हर $intervalKm km के लिए रिमाइंडर सेट करें? लक्ष्य $dueOdo km है।';
      } else if (lang.contains('Malayalam')) {
        prompt = '$maintenanceType ഓരോ $intervalKm km-ലും റിമൈൻഡർ സജ്ജമാക്കണോ?';
      } else if (lang.contains('Kannada')) {
        prompt = '$maintenanceType ಪ್ರತಿ $intervalKm km ಗೆ ಜ್ಞಾಪನೆ ಹೊಂದಿಸಬೇಕೇ?';
      } else if (lang.contains('Telugu')) {
        prompt = '$maintenanceType ప్రతి $intervalKm km కు రిమైండర్ సెట్ చేయాలా?';
      } else {
        prompt = 'Set $maintenanceType reminder every $intervalKm km (Target: $dueOdo km). Confirm?';
      }

      final confirmationItems = <String, String>{
        'Reminder': maintenanceType,
        'Interval': 'In $intervalKm km',
        'Target ODO': '$dueOdo km (Current: $currentOdo km)',
        'Status': 'Advance Alert Configured',
      };

      return VoiceIntentResult(
        type: VoiceIntentType.maintenance,
        rawText: raw,
        languageDetected: lang,
        action: 'reminder',
        taskType: taskType,
        odometerKm: dueOdo,
        notes: maintenanceType,
        category: maintenanceType,
        spokenPrompt: prompt,
        confirmationTitle: 'Maintenance Reminder',
        confirmationItems: confirmationItems,
      );
    }
  }

  static VoiceIntentResult _parseOdometer(
    String raw,
    String lower,
    String lang,
    AppStateProvider appState,
  ) {
    final currentOdo = appState.activeBike.odometer;
    final numbers = _extractNumbers(raw);

    // If no number is provided (e.g. "Update my odometer")
    if (numbers.isEmpty) {
      String promptText = 'What is your current odometer reading in kilometers?';
      if (lang.contains('Tamil')) {
        promptText = 'உங்கள் தற்போதைய ஓடோமீட்டர் ரீடிங் எத்தனை கிலோமீட்டர்?';
      } else if (lang.contains('Hindi')) {
        promptText = 'आपकी वर्तमान ओडोमीटर रीडिंग कितने किलोमीटर है?';
      } else if (lang.contains('Malayalam')) {
        promptText = 'നിങ്ങളുടെ നിലവിലെ ഓഡോമീറ്റർ റീഡിംഗ് എത്ര കിലോമീറ്റർ ആണ്?';
      } else if (lang.contains('Kannada')) {
        promptText = 'ನಿಮ್ಮ ಪ್ರಸ್ತುತ ಓಡೋಮೀಟರ್ ರೀಡಿಂಗ್ ಎಷ್ಟು ಕಿಲೋಮೀಟರ್?';
      } else if (lang.contains('Telugu')) {
        promptText = 'మీ ప్రస్తుత ఓడోమీటర్ రీడింగ్ ఎన్ని కిలోమీటర్లు?';
      }

      return VoiceIntentResult(
        type: VoiceIntentType.odometer,
        rawText: raw,
        languageDetected: lang,
        needsOdometerInput: true,
        spokenPrompt: promptText,
        confirmationTitle: 'Odometer Reading Required',
        confirmationItems: {
          'Prompt': promptText,
          'Current ODO': '$currentOdo km',
        },
      );
    }

    final newOdo = numbers.first.toInt();
    final isLower = newOdo < currentOdo;

    String confirmPrompt = '';
    if (isLower) {
      if (lang.contains('Tamil')) {
        confirmPrompt = 'எச்சரிக்கை: $newOdo km என்பது தற்போதைய அளவை ($currentOdo km) விட குறைவு. மாற்ற உறுதிப்படுத்தவும்.';
      } else if (lang.contains('Hindi')) {
        confirmPrompt = 'चेतावनी: $newOdo km वर्तमान रीडिंग ($currentOdo km) से कम है। क्या आप इसे सही करना चाहते हैं?';
      } else if (lang.contains('Malayalam')) {
        confirmPrompt = 'മുന്നറിയിപ്പ്: $newOdo km നിലവിലെ റീഡിംഗിനേക്കാൾ ($currentOdo km) കുറവാണ്. മാറ്റം സ്ഥിരീകരിക്കുക.';
      } else if (lang.contains('Kannada')) {
        confirmPrompt = 'ಎಚ್ಚರಿಕೆ: $newOdo km ಪ್ರಸ್ತುತ ರೀಡಿಂಗ್‌ಗಿಂತ ($currentOdo km) ಕಡಿಮೆಯಾಗಿದೆ. ಖಚಿತಪಡಿಸಿ.';
      } else if (lang.contains('Telugu')) {
        confirmPrompt = 'హెచ్చరిక: $newOdo km ప్రస్తుత రీడింగ్ ($currentOdo km) కంటే తక్కువగా ఉంది. నిర్ధారించండి.';
      } else {
        confirmPrompt = 'Warning: $newOdo km is lower than your current odometer ($currentOdo km). Are you sure you want to correct it?';
      }
    } else {
      if (lang.contains('Tamil')) {
        confirmPrompt = 'ஓடோமீட்டர் ரீடிங் $newOdo km என மாற்றவா?';
      } else if (lang.contains('Hindi')) {
        confirmPrompt = 'ओडोमीटर रीडिंग $newOdo km पर अपडेट करने की पुष्टि करें।';
      } else if (lang.contains('Malayalam')) {
        confirmPrompt = 'ഓഡോമീറ്റർ $newOdo km ആയി മാറ്റാൻ സ്ഥിരീകരിക്കുക.';
      } else if (lang.contains('Kannada')) {
        confirmPrompt = 'ಓಡೋಮೀಟರ್ $newOdo km ಗೆ ಅಪ್‌ಡೇಟ್ ಮಾಡಲು ಖಚಿತಪಡಿಸಿ.';
      } else if (lang.contains('Telugu')) {
        confirmPrompt = 'ఓడోమీటర్ రీடிంగ్ $newOdo km గా నవీకరించడానికి నిర్ధారించండి.';
      } else {
        confirmPrompt = 'Confirming odometer update to $newOdo km. Is this correct?';
      }
    }

    final confirmationItems = <String, String>{
      'Bike': appState.activeBike.model,
      'New ODO Reading': '$newOdo km',
      'Previous ODO': '$currentOdo km',
      if (isLower) 'Warning': 'Lower reading correction requires confirmation',
    };

    return VoiceIntentResult(
      type: VoiceIntentType.odometer,
      rawText: raw,
      languageDetected: lang,
      odometerKm: newOdo,
      isLowerWarning: isLower,
      spokenPrompt: confirmPrompt,
      confirmationTitle: isLower ? '⚠️ Confirm Odometer Correction' : 'Confirm Odometer Update',
      confirmationItems: confirmationItems,
    );
  }

  static VoiceIntentResult _parseQuery(
    String raw,
    String lower,
    String lang,
    AppStateProvider appState,
  ) {
    final answer = AiRidingCompanionEngine.generateAnswer(
      query: raw,
      lowerQuery: lower,
      language: lang,
      state: appState,
    );

    String? reportAction;
    if (lower.contains('expense') ||
        lower.contains('fuel') ||
        lower.contains('petrol') ||
        lower.contains('பெட்ரோல்') ||
        lower.contains('செலவு') ||
        lower.contains('spent') ||
        lower.contains('cost') ||
        lower.contains('maintenance') ||
        lower.contains('பராமரிப்பு') ||
        lower.contains('last month') ||
        lower.contains('month') ||
        lower.contains('போன') ||
        lower.contains('கடந்த')) {
      reportAction = 'expenses';
    } else if (lower.contains('ride') ||
        lower.contains('history') ||
        lower.contains('ஹிஸ்டரி') ||
        lower.contains('trip') ||
        lower.contains('பயணம்')) {
      reportAction = 'rides';
    } else if (lower.contains('service') ||
        lower.contains('சர்வீஸ்')) {
      reportAction = 'service';
    }

    return VoiceIntentResult(
      type: VoiceIntentType.query,
      rawText: raw,
      languageDetected: lang,
      answer: answer,
      reportAction: reportAction,
      confirmationTitle: 'Rider AI Companion',
      confirmationItems: {'Answer': answer},
    );
  }

  static List<double> _extractNumbers(String text) {
    // Normalize commas within numbers (e.g. 12,500 or 1,25,000 -> 12500 or 125000)
    var normalized = text;
    while (RegExp(r'\d+,\d+').hasMatch(normalized)) {
      normalized = normalized.replaceAllMapped(RegExp(r'(\d+),(\d+)'), (m) => '${m[1]}${m[2]}');
    }
    final matches = RegExp(r'\d+(?:\.\d+)?').allMatches(normalized);
    return matches.map((m) => double.tryParse(m.group(0)!) ?? 0.0).where((n) => n > 0).toList();
  }
}
