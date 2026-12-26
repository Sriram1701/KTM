import 'package:flutter/foundation.dart';

/// Navigation source identifier to prevent collision and distinguish between
/// in-app READY TO NAVIGATE map navigation and external Google Maps notification stream.
enum NavigationSource {
  none,
  readyToRideMap,
  googleMapsApp,
}

/// Navigation session states
enum NavigationSessionState {
  ready,
  navigating,
  recalculating,
  bluetoothDisconnected,
  arrived,
  stopped,
}

/// Structured navigation data model parsed from real turn-by-turn navigation updates.
@immutable
class NavigationData {
  final bool navigationActive;
  final NavigationSource navigationSource;
  final NavigationSessionState sessionState;
  final String turnDirection; // 'left', 'right', 'straight', 'uTurn', 'roundabout', 'arrive', 'slightLeft', 'slightRight', 'unknown'
  final String? distanceFormatted;
  final int? distanceMeters;
  final String instruction;
  final String roadName;
  final String? destinationEta;
  final String? destinationDistance;
  final DateTime? timestamp;
  final bool dataAvailable;
  final bool hasStaleData;
  final String? rawTitle;
  final String? rawText;
  final String tftTransmissionStatus;
  final double? destinationLat;
  final double? destinationLng;

  const NavigationData({
    this.navigationActive = false,
    this.navigationSource = NavigationSource.none,
    this.sessionState = NavigationSessionState.ready,
    this.turnDirection = 'unknown',
    this.distanceFormatted,
    this.distanceMeters,
    this.instruction = '',
    this.roadName = '',
    this.destinationEta,
    this.destinationDistance,
    this.timestamp,
    this.dataAvailable = false,
    this.hasStaleData = false,
    this.rawTitle,
    this.rawText,
    this.tftTransmissionStatus = 'TFT Protocol Unverified (Operating in Phone HUD Mode)',
    this.destinationLat,
    this.destinationLng,
  });

  /// Alias or resolved destination title
  String? get destinationName => rawTitle;

  /// Factory constructor to parse raw notification extras intercepted from Google Maps.
  factory NavigationData.fromGoogleMapsNotification(Map<dynamic, dynamic> map) {
    final bool active = map['navigationActive'] == true;
    if (!active) {
      return const NavigationData(
        navigationActive: false,
        dataAvailable: false,
        instruction: 'Navigation Inactive',
        tftTransmissionStatus: 'Waiting for Google Maps Navigation',
      );
    }

    final String title = (map['title'] ?? '').toString().trim();
    final String text = (map['text'] ?? '').toString().trim();
    final String subText = (map['subText'] ?? '').toString().trim();
    final String bigText = (map['bigText'] ?? '').toString().trim();
    final int? postTime = map['postTime'] is int ? map['postTime'] as int : null;

    final bool isArrival = map['isDestinationArrival'] == true || isDestinationArrivalText(title, text, bigText);
    final nativeDirection = (map['turnDirection'] ?? '').toString().trim();
    final parsedDirection = isArrival
        ? 'arrive'
        : (nativeDirection.isNotEmpty && nativeDirection != 'unknown'
            ? nativeDirection
            : parseTurnDirection(title, text, bigText));
    final parsedDistance = isArrival ? (formatted: null, meters: null) : parseDistanceWithFallback(title, text);
    final parsedInstruction = isArrival ? 'Destination Reached' : parseInstruction(title, text, bigText);
    final parsedRoad = parseRoadName(title, text, subText, bigText);

    // Parse destination ETA and remaining distance
    String? destEta = (map['destinationEta'] ?? '').toString().trim();
    String? destDist = (map['destinationDistance'] ?? '').toString().trim();

    if (destEta.isEmpty && destDist.isEmpty && !isArrival) {
      final parsedDest = parseDestinationDetails(title, text, subText, bigText, parsedDistance.formatted);
      destEta = parsedDest.eta ?? '';
      destDist = parsedDest.remainingDistance ?? '';
    }

    return NavigationData(
      navigationActive: true,
      navigationSource: NavigationSource.googleMapsApp,
      sessionState: isArrival ? NavigationSessionState.arrived : NavigationSessionState.navigating,
      turnDirection: parsedDirection,
      distanceFormatted: parsedDistance.formatted,
      distanceMeters: parsedDistance.meters,
      instruction: parsedInstruction,
      roadName: parsedRoad,
      destinationEta: destEta.isNotEmpty ? destEta : null,
      destinationDistance: destDist.isNotEmpty ? destDist : null,
      timestamp: postTime != null ? DateTime.fromMillisecondsSinceEpoch(postTime) : DateTime.now(),
      dataAvailable: true,
      rawTitle: title,
      rawText: text,
      tftTransmissionStatus: 'TFT Protocol Unverified (Operating in Phone HUD Mode)',
    );
  }

  String get sourceDisplayName {
    switch (navigationSource) {
      case NavigationSource.readyToRideMap:
        return 'READY TO NAVIGATE Map';
      case NavigationSource.googleMapsApp:
        return 'Google Maps App';
      case NavigationSource.none:
        return 'None';
    }
  }

  String get sessionStateDisplayName {
    switch (sessionState) {
      case NavigationSessionState.ready:
        return 'Ready';
      case NavigationSessionState.navigating:
        return 'Navigating';
      case NavigationSessionState.recalculating:
        return 'Recalculating...';
      case NavigationSessionState.bluetoothDisconnected:
        return 'Bluetooth Disconnected';
      case NavigationSessionState.arrived:
        return 'Arrived';
      case NavigationSessionState.stopped:
        return 'Stopped';
    }
  }

  bool get isStale {
    if (hasStaleData) return true;
    if (navigationActive && timestamp != null) {
      return DateTime.now().difference(timestamp!).inSeconds > 60;
    }
    return false;
  }

  /// Whether destination arrival is explicitly indicated
  bool get isDestinationArrival {
    if (turnDirection == 'arrive') return true;
    return isDestinationArrivalText(rawTitle ?? '', rawText ?? '', instruction);
  }

  static bool isDestinationArrivalText(String title, String text, String bigText) {
    final combined = '$title $text $bigText'.toLowerCase();
    return RegExp(r"\b(arrived\s+at|you\s+have\s+arrived|you'?ve\s+arrived|destination\s+reached|reached\s+your\s+destination|destination\s+is\s+on\s+the|destination\s+on\s+the)\b")
            .hasMatch(combined) ||
        (RegExp(r'\barrived\b').hasMatch(combined) && !RegExp(r'\b(turn|onto|in\s+\d+)\b').hasMatch(combined));
  }

  /// Returns a concise 1-line maneuver string (max 16 chars) suitable for TFT display without text overlap
  String get conciseInstruction {
    if (turnDirection == 'arrive' || isDestinationArrival) return 'Arrived';

    final lower = instruction.toLowerCase();
    if (lower.contains('u-turn') || lower.contains('make a u') || lower.contains('uturn')) return 'U-Turn';
    if (lower.contains('roundabout') || lower.contains('rotary') || lower.contains('traffic circle')) return 'Roundabout';
    if (lower.contains('sharp left') || lower.contains('hard left')) return 'Sharp Left';
    if (lower.contains('sharp right') || lower.contains('hard right')) return 'Sharp Right';
    if (lower.contains('slight left') || lower.contains('bear left') || lower.contains('keep left') || lower.contains('stay left') || lower.contains('fork left')) return 'Keep Left';
    if (lower.contains('slight right') || lower.contains('bear right') || lower.contains('keep right') || lower.contains('stay right') || lower.contains('fork right')) return 'Keep Right';
    if (lower.contains('turn left') || (lower.contains('left') && !lower.contains('right'))) return 'Turn Left';
    if (lower.contains('turn right') || (lower.contains('right') && !lower.contains('left'))) return 'Turn Right';
    if (lower.contains('arrived') || lower.contains('destination')) return 'Destination';
    if (lower.contains('straight') || lower.contains('continue') || lower.contains('head ') ||
        lower.startsWith('towards') || lower.startsWith('toward') || lower.contains('proceed')) {
      return 'Continue';
    }

    // If instruction equals roadName, avoid repeating the road name
    if (roadName.isNotEmpty && (instruction.toLowerCase() == roadName.toLowerCase() || instruction.toLowerCase().contains(roadName.toLowerCase()))) {
      return turnDirection != 'unknown' && turnDirection != 'straight'
          ? (turnDirection == 'left' ? 'Turn Left' : (turnDirection == 'right' ? 'Turn Right' : 'Continue'))
          : 'Continue';
    }

    if (instruction.length <= 16) return instruction;
    return instruction.substring(0, 16).trim();
  }

  /// Parses distances checking both title and text for modern Google Maps notifications.
  static ({String? formatted, int? meters}) parseDistanceWithFallback(String title, String text) {
    // If Google Maps says 'Now' or '0 m', the turn is happening immediately
    if (RegExp(r'^\s*now\b', caseSensitive: false).hasMatch(title) || RegExp(r'^\s*now\b', caseSensitive: false).hasMatch(text)) {
      return (formatted: '0 m', meters: 0);
    }

    final distRegex = RegExp(r'(\d+(?:\.\d+)?)\s*\b(km|kilometers?|m|meters?|mi|miles?|ft|feet)\b', caseSensitive: false);
    final isTitleDistLead = distRegex.hasMatch(title) && !RegExp(r'\b(turn|onto|keep|head|toward)\b', caseSensitive: false).hasMatch(title);

    if (isTitleDistLead) {
      final res = parseDistance(title);
      if (res.formatted != null) return res;
    }

    // Check for explicit "In <dist>" next-turn prefix in text
    final inDistRegex = RegExp(r'\bIn\s+(\d+(?:\.\d+)?\s*(?:km|kilometers?|m|meters?|mi|miles?|ft|feet))\b', caseSensitive: false);
    final inMatch = inDistRegex.firstMatch(text);
    if (inMatch != null) {
      final res = parseDistance(inMatch.group(1)!);
      if (res.formatted != null) return res;
    }

    // Check if text starts with standalone distance before bullet metadata (e.g. "350 m • 18 min")
    final textParts = text.split('•');
    final firstPart = textParts.first.trim();
    if (firstPart.isNotEmpty && !firstPart.contains('min') && !firstPart.contains('hr') && !firstPart.contains('hour')) {
      final res = parseDistance(firstPart);
      if (res.formatted != null) return res;
    }

    return (formatted: null, meters: null);
  }

  /// Extracts the maneuver instruction (e.g. 'Turn right onto Grand Southern Trunk Rd').
  static String parseInstruction(String title, String text, String bigText) {
    if (RegExp(r'^\s*(?:proceed\s+)?towards?\b', caseSensitive: false).hasMatch(title)) {
      return 'Continue';
    }
    final distRegex = RegExp(r'(\d+(?:\.\d+)?)\s*\b(km|kilometers?|m|meters?|mi|miles?|ft|feet)\b', caseSensitive: false);
    final isTitleDistLead = (distRegex.hasMatch(title) || RegExp(r'^\s*now\b', caseSensitive: false).hasMatch(title)) &&
        !RegExp(r'\b(turn|onto|keep|head|toward|exit)\b', caseSensitive: false).hasMatch(title);

    if (isTitleDistLead) {
      if (text.isNotEmpty) return text;
      if (bigText.isNotEmpty) return bigText;
      return title;
    }
    return title.isNotEmpty ? title : (text.isNotEmpty ? text : 'Continue');
  }

  /// Parses turn direction from title, text, and optional bigText using precise word boundaries.
  static String parseTurnDirection(String title, String text, [String bigText = '']) {
    final combined = '${title.toLowerCase()} ${text.toLowerCase()} ${bigText.toLowerCase()}'.trim();

    if (RegExp(r'\b(arrived|destination|reached)\b', caseSensitive: false).hasMatch(combined)) {
      return 'arrive';
    }
    if (RegExp(r'\b(u-?turn|make a u)\b', caseSensitive: false).hasMatch(combined)) {
      if (RegExp(r'\b(left|to the left)\b', caseSensitive: false).hasMatch(combined)) {
        return 'uTurnLeft';
      }
      return 'uTurnRight'; // Default to right U-turn for Indian riding context (RHD / drive on left)
    }
    if (RegExp(r'\b(roundabout|traffic circle|rotary)\b', caseSensitive: false).hasMatch(combined) ||
        RegExp(r'\btake\s+(?:the\s+)?\d+(?:st|nd|rd|th)\s+exit\b', caseSensitive: false).hasMatch(combined)) {
      return 'roundabout';
    }
    if (RegExp(r'\b(sharp|hard)\s+(?:turn\s+)?right\b', caseSensitive: false).hasMatch(combined)) {
      return 'sharpRight';
    }
    if (RegExp(r'\b(sharp|hard)\s+(?:turn\s+)?left\b', caseSensitive: false).hasMatch(combined)) {
      return 'sharpLeft';
    }
    if (RegExp(r'\b(keep|stay)\s+right\b', caseSensitive: false).hasMatch(combined)) {
      return 'keepRight';
    }
    if (RegExp(r'\b(keep|stay)\s+left\b', caseSensitive: false).hasMatch(combined)) {
      return 'keepLeft';
    }
    if (RegExp(r'\b(slight(?:ly)?|bear|soft|fork)\s+right\b', caseSensitive: false).hasMatch(combined)) {
      return 'slightRight';
    }
    if (RegExp(r'\b(slight(?:ly)?|bear|soft|fork)\s+left\b', caseSensitive: false).hasMatch(combined)) {
      return 'slightLeft';
    }
    if (RegExp(r'\b(turn right|take the exit right|exit right|right onto|ramp right|merge right)\b', caseSensitive: false).hasMatch(combined)) {
      return 'right';
    }
    if (RegExp(r'\b(turn left|take the exit left|exit left|left onto|ramp left|merge left)\b', caseSensitive: false).hasMatch(combined)) {
      return 'left';
    }
    if (RegExp(r'\b(continue|straight|head toward|head north|head south|head east|head west|head |towards?|proceed|merge onto|take\s+(?:the\s+)?exit)\b', caseSensitive: false).hasMatch(combined) ||
        combined.trim().startsWith('towards') || combined.trim().startsWith('toward')) {
      return 'straight';
    }
    if (RegExp(r'\bright\b', caseSensitive: false).hasMatch(combined) && !RegExp(r'\bleft\b', caseSensitive: false).hasMatch(combined)) {
      return 'right';
    }
    if (RegExp(r'\bleft\b', caseSensitive: false).hasMatch(combined) && !RegExp(r'\bright\b', caseSensitive: false).hasMatch(combined)) {
      return 'left';
    }

    return 'unknown';
  }

  /// Parses human-readable distances into formatted string and estimated meters.
  static ({String? formatted, int? meters}) parseDistance(String source) {
    final tokenRegex = RegExp(
      r'(\d+(?:\.\d+)?)\s*\b(km|kilometers?|m|meters?|mi|miles?|ft|feet)\b',
      caseSensitive: false,
    );
    final match = tokenRegex.firstMatch(source);
    if (match != null) {
      final valStr = match.group(1);
      final unit = match.group(2)?.toLowerCase() ?? '';
      final val = double.tryParse(valStr ?? '');
      if (val != null) {
        if (unit.startsWith('km')) {
          return (formatted: '${val.toStringAsFixed(1)} km', meters: (val * 1000).round());
        } else if (unit == 'm' || unit.startsWith('meter')) {
          return (formatted: '${val.round()} m', meters: val.round());
        } else if (unit.startsWith('mi')) {
          return (formatted: '${val.toStringAsFixed(1)} mi', meters: (val * 1609.34).round());
        } else if (unit.startsWith('ft') || unit.startsWith('feet')) {
          return (formatted: '${val.round()} ft', meters: (val * 0.3048).round());
        }
      }
    }

    return (formatted: null, meters: null);
  }

  /// Extracts the road name or maneuver location.
  static String parseRoadName(String title, String text, String subText, String bigText) {
    final ontoRegex = RegExp(r'onto\s+([^,•\n]+)', caseSensitive: false);
    final towardsRegex = RegExp(r'toward(?:s)?\s+([^,•\n]+)', caseSensitive: false);

    for (final source in [title, text, bigText]) {
      if (source.isEmpty) continue;
      final ontoMatch = ontoRegex.firstMatch(source);
      if (ontoMatch != null) {
        return ontoMatch.group(1)!.trim();
      }
      final towardsMatch = towardsRegex.firstMatch(source);
      if (towardsMatch != null) {
        return towardsMatch.group(1)!.trim();
      }
    }

    if (subText.isNotEmpty && !subText.contains('min') && !subText.contains('km')) {
      return subText.split('•').first.trim();
    }

    // Split text by bullet if present (e.g. "OMR Road • 15 min left")
    if (text.contains('•')) {
      final parts = text.split('•');
      for (final p in parts) {
        final trimmed = p.trim();
        if (!trimmed.contains('min') && !trimmed.contains('km') && !trimmed.contains('m') && trimmed.isNotEmpty) {
          return trimmed;
        }
      }
    }

    final isTitlePureDist = RegExp(
      r'^\s*(?:In\s+)?\d+(?:\.\d+)?\s*(km|kilometers?|m|meters?|mi|miles?|ft|feet)\s*$',
      caseSensitive: false,
    ).hasMatch(title);

    if (!isTitlePureDist && title.isNotEmpty) {
      return title;
    }
    if (text.isNotEmpty && !RegExp(r'^\s*(?:In\s+)?\d+', caseSensitive: false).hasMatch(text)) {
      return text;
    }

    return 'Current Route';
  }

  /// Extracts destination ETA and remaining distance from Google Maps fields.
  static ({String? eta, String? remainingDistance}) parseDestinationDetails(
    String title,
    String text,
    String subText,
    String bigText,
    String? nextTurnDistance,
  ) {
    String normWs(String s) => s.replaceAll('\u00A0', ' ').replaceAll('\u202F', ' ').trim();
    final timeRegex = RegExp(r'\b(\d{1,2}:\d{2}\s*(?:AM|PM|am|pm)?)\b');
    final durationRegex = RegExp(
      r'\b(\d+\s*(?:hours?|hrs?|hr|h)\s*\d+\s*(?:minutes?|mins?|min|m)|\d+\s*(?:hours?|hrs?|hr|h)|\d+\s*(?:minutes?|mins?|min))\b',
      caseSensitive: false,
    );
    final distRegex = RegExp(r'(\d+(?:\.\d+)?)\s*\b(km|kilometers?|mi|miles?|m|meters?|ft|feet)\b', caseSensitive: false);

    String? foundEta;
    String? foundDistance;

    final candidates = [normWs(subText), normWs(text), normWs(bigText), normWs(title)];
    for (int idx = 0; idx < candidates.length; idx++) {
      final candidate = candidates[idx];
      if (candidate.isEmpty) continue;
      final isSummaryField = idx == 0;

      if (foundEta == null) {
        final tMatch = timeRegex.firstMatch(candidate);
        if (tMatch != null) {
          foundEta = tMatch.group(1)!.trim();
        } else {
          final dMatch = durationRegex.firstMatch(candidate);
          if (dMatch != null) {
            foundEta = dMatch.group(1)!.trim();
          }
        }
      }

      if (foundDistance == null) {
        final hasEtaOrDuration = timeRegex.hasMatch(candidate) || durationRegex.hasMatch(candidate);
        // Mask time and duration spans so "20m" inside "1h 20m" is never parsed as 20 metres.
        var masked = candidate.replaceAllMapped(timeRegex, (m) => ' ' * m.group(0)!.length);
        masked = masked.replaceAllMapped(durationRegex, (m) => ' ' * m.group(0)!.length);

        for (final match in distRegex.allMatches(masked)) {
          final d = match.group(0)!.trim();
          final prefix = masked.substring(0, match.start);
          final isExplicitInNextTurn = RegExp(r'\bin\s+$', caseSensitive: false).hasMatch(prefix);
          final isTitleLeadNextTurn = idx == 3 && match.start == 0 && (nextTurnDistance != null && nextTurnDistance.isNotEmpty);
          final isUntaggedNextTurnMatch = !isSummaryField &&
              !hasEtaOrDuration &&
              nextTurnDistance != null &&
              nextTurnDistance.isNotEmpty &&
              d.toLowerCase() == nextTurnDistance.toLowerCase();
          final isNextTurn = isExplicitInNextTurn || isTitleLeadNextTurn || isUntaggedNextTurnMatch;

          // Check if distance token is part of a road name (e.g. "100 Feet Rd", "4th Cross St")
          final remaining = masked.substring(match.end);
          final isPartOfRoadName = RegExp(r'^\s*(?:rd|road|street|st|ave|avenue|hwy|highway|lane|bypass)\b', caseSensitive: false).hasMatch(remaining);

          if (!isNextTurn && !isPartOfRoadName) {
            final parsed = parseDistance(d);
            if (parsed.formatted != null) {
              foundDistance = parsed.formatted;
              break;
            }
          }
        }
      }

      if (foundEta != null && foundDistance != null) break;
    }

    return (eta: foundEta, remainingDistance: foundDistance);
  }

  NavigationData copyWith({
    bool? navigationActive,
    NavigationSource? navigationSource,
    NavigationSessionState? sessionState,
    String? turnDirection,
    String? distanceFormatted,
    int? distanceMeters,
    String? instruction,
    String? roadName,
    String? destinationEta,
    String? destinationDistance,
    DateTime? timestamp,
    bool? dataAvailable,
    bool? hasStaleData,
    String? rawTitle,
    String? rawText,
    String? tftTransmissionStatus,
    double? destinationLat,
    double? destinationLng,
  }) {
    return NavigationData(
      navigationActive: navigationActive ?? this.navigationActive,
      navigationSource: navigationSource ?? this.navigationSource,
      sessionState: sessionState ?? this.sessionState,
      turnDirection: turnDirection ?? this.turnDirection,
      distanceFormatted: distanceFormatted ?? this.distanceFormatted,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      instruction: instruction ?? this.instruction,
      roadName: roadName ?? this.roadName,
      destinationEta: destinationEta ?? this.destinationEta,
      destinationDistance: destinationDistance ?? this.destinationDistance,
      timestamp: timestamp ?? this.timestamp,
      dataAvailable: dataAvailable ?? this.dataAvailable,
      hasStaleData: hasStaleData ?? this.hasStaleData,
      rawTitle: rawTitle ?? this.rawTitle,
      rawText: rawText ?? this.rawText,
      tftTransmissionStatus: tftTransmissionStatus ?? this.tftTransmissionStatus,
      destinationLat: destinationLat ?? this.destinationLat,
      destinationLng: destinationLng ?? this.destinationLng,
    );
  }
}
