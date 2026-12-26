import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../providers/app_state.dart';
import '../screens/settings_screen.dart';
import '../services/app_permission_service.dart';
import '../services/telemetry_service.dart';
import '../services/voice_assistant_engine.dart';
import '../theme/ktm_theme.dart';

enum AssistantUiState {
  readyToListen,
  listening,
  processing,
  confirmation,
  queryAnswer,
  success,
  error,
}

enum AssistantErrorType {
  none,
  permissionDenied,
  permissionPermanentlyDenied,
  speechUnavailable,
  networkError,
  noSpeechDetected,
  unknownCommand,
}

/// Modal Bottom Sheet for READY TO NAVIGATE AI Voice Assistant
class VoiceAssistantBottomSheet extends StatefulWidget {
  const VoiceAssistantBottomSheet({super.key});

  /// STT silence detection pause window (1.8s) for optimal post-speech responsiveness
  static const Duration sttPauseForDuration = Duration(milliseconds: 1800);

  /// STT maximum listen window
  static const Duration sttListenForDuration = Duration(seconds: 30);

  /// STT command-optimized recognition mode
  static const stt.ListenMode sttListenMode = stt.ListenMode.confirmation;

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const VoiceAssistantBottomSheet(),
    );
  }

  @override
  State<VoiceAssistantBottomSheet> createState() => _VoiceAssistantBottomSheetState();
}

class _VoiceAssistantBottomSheetState extends State<VoiceAssistantBottomSheet>
    with SingleTickerProviderStateMixin {
  AssistantUiState _uiState = AssistantUiState.listening;
  AssistantErrorType _errorType = AssistantErrorType.none;
  String _transcript = '';
  VoiceIntentResult? _intentResult;
  String _errorMessage = '';
  bool _isManualInput = false;
  bool _isEditingDetails = false;
  bool _isProcessingCommand = false;
  String _lastProcessedText = '';

  ConversationContext _conversationContext = const ConversationContext();

  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _speechAvailable = false;
  bool _isSpeechListening = false;

  late TextEditingController _manualTextController;
  late TextEditingController _editAmountController;
  late TextEditingController _editQuantityController;
  late TextEditingController _editOdoController;

  late AnimationController _waveController;
  bool _isInitializingSpeech = false;

  @override
  void initState() {
    super.initState();
    _manualTextController = TextEditingController();
    _editAmountController = TextEditingController();
    _editQuantityController = TextEditingController();
    _editOdoController = TextEditingController();

    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    // Contextual permission: Only start listening if microphone permission is already granted.
    // Otherwise wait for user to explicitly tap mic or grant permission.
    _checkMicOnOpen();
  }

  Future<void> _checkMicOnOpen() async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      _initAndStartSpeech();
      return;
    }
    try {
      final isGranted = await AppPermissionService().checkMicrophonePermission();
      if (isGranted) {
        _initAndStartSpeech();
      } else {
        if (mounted) {
          setState(() {
            _uiState = AssistantUiState.readyToListen;
            _isSpeechListening = false;
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _uiState = AssistantUiState.readyToListen;
          _isSpeechListening = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _stopListening();
    _waveController.dispose();
    _manualTextController.dispose();
    _editAmountController.dispose();
    _editQuantityController.dispose();
    _editOdoController.dispose();
    super.dispose();
  }

  Future<void> _initAndStartSpeech() async {
    if (_isInitializingSpeech) return;
    _isInitializingSpeech = true;

    try {
      // 1. Contextual permission check via serialized coordinator
      if (!kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST')) {
        final status = await Permission.microphone.status;
        if (status.isPermanentlyDenied) {
          if (mounted) {
            setState(() {
              _uiState = AssistantUiState.error;
              _errorType = AssistantErrorType.permissionPermanentlyDenied;
              _errorMessage =
                  'Microphone permission is blocked in system settings. Tap below to open app settings and grant permission.';
            });
          }
          return;
        }

        if (!status.isGranted) {
          final req = await AppPermissionService().requestSingleSafe(Permission.microphone);
          if (!req.isGranted) {
            if (mounted) {
              setState(() {
                _uiState = AssistantUiState.error;
                _errorType = req.isPermanentlyDenied
                    ? AssistantErrorType.permissionPermanentlyDenied
                    : AssistantErrorType.permissionDenied;
                _errorMessage = req.isPermanentlyDenied
                    ? 'Microphone permission is blocked in system settings. Tap below to open app settings.'
                    : 'Microphone permission was not granted. Tap "Grant Permission" or type your command below.';
              });
            }
            return;
          }
        }
      }

      // 2. Initialize Speech-to-Text engine safely
      try {
        _speechAvailable = await _speech.initialize(
          onError: (err) {
            debugPrint('STT Error: ${err.errorMsg}');
            // Avoid aborting immediately on transient speech timeouts if user already spoke
            if (err.errorMsg == 'error_no_match' || err.errorMsg == 'error_speech_timeout') {
              if (mounted && _transcript.trim().isNotEmpty && !_isProcessingCommand) {
                _processVoiceInput(_transcript);
                return;
              }
            }
            if (mounted && _transcript.isEmpty && !_isProcessingCommand) {
              setState(() {
                _isSpeechListening = false;
                _uiState = AssistantUiState.error;
                _errorType = (err.errorMsg.contains('network') || err.errorMsg.contains('internet'))
                    ? AssistantErrorType.networkError
                    : AssistantErrorType.noSpeechDetected;
                _errorMessage = (err.errorMsg.contains('network') || err.errorMsg.contains('internet'))
                    ? 'Network error reaching speech recognition service. Please check your connection or type below.'
                    : 'Could not catch what you said. Tap the mic to try again or ask a motorcycle question.';
              });
            }
          },
          onStatus: (status) {
            debugPrint('STT Status: $status');
            if (status == 'done' || status == 'notListening') {
              if (mounted) {
                setState(() => _isSpeechListening = false);
                if (_transcript.trim().isNotEmpty && _uiState == AssistantUiState.listening && !_isProcessingCommand) {
                  _processVoiceInput(_transcript);
                }
              }
            }
          },
        );
      } on PlatformException catch (pe) {
        debugPrint('STT initialize PlatformException: $pe');
        _speechAvailable = false;
      } catch (e) {
        debugPrint('STT initialize error: $e');
        _speechAvailable = false;
      }

      if (_speechAvailable) {
        _startListening();
      } else {
        if (mounted) {
          setState(() {
            _uiState = AssistantUiState.error;
            _errorType = AssistantErrorType.speechUnavailable;
            _errorMessage =
                'Speech recognition is currently unavailable on this device. You can type below.';
          });
        }
      }
    } on PlatformException catch (pe) {
      debugPrint('Speech setup PlatformException: $pe');
      if (mounted) {
        setState(() {
          _uiState = AssistantUiState.readyToListen;
          _isSpeechListening = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _uiState = AssistantUiState.error;
          _errorType = AssistantErrorType.speechUnavailable;
          _errorMessage = 'Speech service could not be started. You can type below.';
        });
      }
    } finally {
      _isInitializingSpeech = false;
    }
  }

  void _startListening() async {
    if (!_speechAvailable) {
      await _initAndStartSpeech();
      return;
    }

    setState(() {
      _uiState = AssistantUiState.listening;
      _errorType = AssistantErrorType.none;
      _transcript = '';
      _intentResult = null;
      _isManualInput = false;
      _isSpeechListening = true;
      _isProcessingCommand = false;
      _lastProcessedText = '';
    });

    final voiceLang = context.read<AppStateProvider>().voiceAssistant.language;
    try {
      await _speech.listen(
        onResult: (result) {
          if (mounted) {
            setState(() {
              _transcript = result.recognizedWords;
            });
            if (result.finalResult && _transcript.trim().isNotEmpty) {
              _processVoiceInput(_transcript);
            }
          }
        },
        listenOptions: stt.SpeechListenOptions(
          localeId: voiceLang,
          listenMode: VoiceAssistantBottomSheet.sttListenMode,
          partialResults: true,
          cancelOnError: false,
          listenFor: VoiceAssistantBottomSheet.sttListenForDuration,
          pauseFor: VoiceAssistantBottomSheet.sttPauseForDuration,
        ),
      );
    } catch (_) {}
  }

  void _stopListening() async {
    try {
      await _speech.stop();
    } catch (_) {}
    if (mounted) {
      setState(() => _isSpeechListening = false);
    }
  }

  void _processVoiceInput(String spokenText) {
    final cleanText = spokenText.trim();
    if (cleanText.isEmpty || _isProcessingCommand) return;
    if (cleanText == _lastProcessedText && _uiState == AssistantUiState.processing) return;
    _manualTextController.clear();
    _isProcessingCommand = true;
    _lastProcessedText = cleanText;

    // Immediately stop listening to release the microphone and prevent trailing inputs
    _stopListening();

    setState(() {
      _transcript = cleanText;
      _uiState = AssistantUiState.processing;
    });

    final appState = context.read<AppStateProvider>();

    Future.delayed(const Duration(milliseconds: 100), () {
      if (!mounted) return;
      final voiceLang = appState.voiceAssistant.language;
      final result = VoiceAssistantEngine.parse(
        cleanText,
        appState,
        context: _conversationContext,
      );

      setState(() {
        _intentResult = result;
        _isEditingDetails = false;
        _isProcessingCommand = false;

        if (result.type == VoiceIntentType.unknown) {
          _uiState = AssistantUiState.error;
          _errorType = AssistantErrorType.unknownCommand;
          _errorMessage =
              'Could not understand command. Tap mic to try again or ask a motorcycle question.';
          TelemetryService.instance.logEvent(
            'voice_assistant_query',
            parameters: {
              'input_mode': _isManualInput ? 'text' : 'voice',
              'result': 'failure',
            },
          );
        } else {
          TelemetryService.instance.logEvent(
            'voice_assistant_query',
            parameters: {
              'input_mode': _isManualInput ? 'text' : 'voice',
              'result': 'success',
            },
          );
          if (result.needsAmountInput) {
            // Multi-turn: waiting for fuel amount
            _conversationContext = const ConversationContext(step: ConversationStep.awaitingFuelAmount);
            _uiState = AssistantUiState.queryAnswer;
            appState.voiceAssistant.speak(
              result.spokenPrompt ?? 'How much did you spend on petrol?',
              languageOverride: voiceLang,
            );
          } else if (result.needsOdometerInput) {
          // Multi-turn: waiting for odometer reading
          _conversationContext = const ConversationContext(step: ConversationStep.awaitingOdometerReading);
          _uiState = AssistantUiState.queryAnswer;
          appState.voiceAssistant.speak(
            result.spokenPrompt ?? 'What is your current odometer reading in kilometers?',
            languageOverride: voiceLang,
          );
        } else if (result.type == VoiceIntentType.query) {
          _conversationContext = const ConversationContext();
          _uiState = AssistantUiState.queryAnswer;
          appState.voiceAssistant.speak(result.answer ?? '', languageOverride: voiceLang);
        } else {
          // Confirmation required
          _conversationContext = const ConversationContext();
          _uiState = AssistantUiState.confirmation;
          if (result.spokenPrompt != null && result.spokenPrompt!.isNotEmpty) {
            appState.voiceAssistant.speak(result.spokenPrompt!, languageOverride: voiceLang);
          }
          if (result.amount != null) {
            _editAmountController.text = result.amount!.toStringAsFixed(0);
          }
          if (result.litres != null) {
            _editQuantityController.text = result.litres!.toStringAsFixed(2);
          }
          if (result.odometerKm != null) {
            _editOdoController.text = result.odometerKm.toString();
          }
        }
        }
      });
    });
  }

  Future<void> _confirmAndSave() async {
    if (_intentResult == null) return;
    final state = context.read<AppStateProvider>();
    final result = _intentResult!;

    setState(() {
      _uiState = AssistantUiState.processing;
    });

    try {
      switch (result.type) {
        case VoiceIntentType.fuel:
          final amt = double.tryParse(_editAmountController.text) ?? result.amount ?? 500.0;
          final ltr = double.tryParse(_editQuantityController.text) ?? result.litres ?? (amt / 103.5);
          final odo = int.tryParse(_editOdoController.text) ?? result.odometerKm ?? state.activeBike.odometer;

          await state.addFuelEntry(
            quantityLitres: ltr,
            totalAmount: amt,
            odometerKm: odo,
            isFullTank: true,
            createdAt: result.date ?? DateTime.now(),
          );
          break;

        case VoiceIntentType.expense:
          final amt = double.tryParse(_editAmountController.text) ?? result.amount ?? 500.0;
          final odo = int.tryParse(_editOdoController.text) ?? result.odometerKm ?? state.activeBike.odometer;

          await state.addExpenseEntry(
            category: result.category ?? 'General Expense',
            amount: amt,
            odometerKm: odo,
            createdAt: result.date ?? DateTime.now(),
            description: result.notes ?? 'Voice recorded expense',
          );
          break;

        case VoiceIntentType.maintenance:
          final odo = int.tryParse(_editOdoController.text) ?? result.odometerKm ?? state.activeBike.odometer;

          if (result.action == 'complete') {
            final taskId = result.taskType ?? result.category ?? 'general_service';
            final hasMatchingReminder = state.serviceReminders.any((r) => r.id == taskId);
            if (hasMatchingReminder) {
              await state.markMaintenanceTaskCompleted(
                taskId,
                atOdometer: odo,
                notes: result.notes,
              );
            } else {
              await state.addMaintenanceEntry(
                maintenanceType: result.category ?? result.taskType ?? 'Periodic Service',
                amount: 0.0,
                odometerKm: odo,
                date: DateTime.now(),
                serviceCenter: 'Self / Recorded via Voice',
                description: result.notes ?? '',
              );
            }
          } else if (result.action == 'reminder') {
            final taskId = result.taskType ?? 'srv-oil';
            final interval = (result.odometerKm != null && result.odometerKm! > state.activeBike.odometer)
                ? (result.odometerKm! - state.activeBike.odometer)
                : 500;
            final hasMatchingReminder = state.serviceReminders.any((r) => r.id == taskId);
            if (hasMatchingReminder) {
              await state.updateMaintenanceInterval(taskId, intervalKm: interval);
            } else {
              await state.addCustomMaintenanceTask(
                title: result.category ?? 'Service Reminder',
                intervalKm: interval,
              );
            }
          } else {
            await state.addMaintenanceEntry(
              maintenanceType: result.category ?? 'Periodic Service',
              amount: 0.0,
              odometerKm: odo,
              date: DateTime.now(),
              serviceCenter: 'Authorized Service Center',
            );
          }
          break;

        case VoiceIntentType.odometer:
          final odo = int.tryParse(_editOdoController.text) ?? result.odometerKm ?? state.activeBike.odometer;
          state.updateOdometer(odo);
          break;

        case VoiceIntentType.query:
        case VoiceIntentType.unknown:
          break;
      }

      if (mounted) {
        setState(() {
          _uiState = AssistantUiState.success;
        });
        await Future.delayed(const Duration(milliseconds: 1400));
        if (mounted) {
          Navigator.pop(context);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _uiState = AssistantUiState.error;
          _errorType = AssistantErrorType.unknownCommand;
          _errorMessage = 'Failed to save entry: $e';
        });
      }
    }
  }

  void _showReportDialog(String reportType) {
    final state = context.read<AppStateProvider>();
    showDialog(
      context: context,
      builder: (ctx) {
        final accent = Theme.of(ctx).primaryColor;
        return AlertDialog(
          backgroundColor: const Color(0xFF141416),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(reportType == 'rides' ? Icons.route_rounded : Icons.receipt_long_rounded, color: accent, size: 20),
              const SizedBox(width: 8),
              Text(
                reportType == 'rides' ? 'RIDE RECORDS REPORT' : 'EXPENSES SUMMARY',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.8),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (reportType == 'rides') ...[
                    _reportStatRow('Total Rides Recorded', '${state.totalRidesCount}'),
                    _reportStatRow('Total Distance', '${state.totalRideDistanceKm.toStringAsFixed(1)} km'),
                    _reportStatRow('Total Saddle Time', state.totalRidingTimeStr),
                    _reportStatRow('Average Speed', '${state.averageRidingSpeedKmh.toStringAsFixed(1)} km/h'),
                  ] else ...[
                    _reportStatRow('Total Fuel Fills', '${state.activeBikeFuelEntries.length}'),
                    _reportStatRow('Total Maintenance Entries', '${state.activeBikeMaintenanceEntries.length}'),
                    _reportStatRow('General Expenses', '${state.activeBikeExpenseEntries.length}'),
                    const SizedBox(height: 12),
                    const Text('Recent Fuel Log:', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    if (state.activeBikeFuelEntries.isEmpty)
                      const Text('No fuel entries recorded yet.', style: TextStyle(color: Colors.white38, fontSize: 11))
                    else
                      ...state.activeBikeFuelEntries.take(4).map((f) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              '• ${f.quantityLitres.toStringAsFixed(1)} L | ${state.currencySymbol}${f.totalAmount.toStringAsFixed(0)} (${f.odometerKm} km)',
                              style: const TextStyle(color: Colors.white, fontSize: 11),
                            ),
                          )),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('CLOSE', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              icon: const Icon(Icons.copy_rounded, size: 14),
              label: const Text('COPY JSON', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
              onPressed: () {
                final json = reportType == 'rides' ? state.exportRidesAsJson() : state.exportCostsAsJson();
                Clipboard.setData(ClipboardData(text: json));
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Report exported to clipboard in JSON format'),
                    backgroundColor: KtmTheme.card,
                    duration: Duration(seconds: 2),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _reportStatRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF8E95A5))),
          Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).primaryColor;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final appState = context.watch<AppStateProvider>();
    final activeBike = appState.activeBike;
    final bikeIdentity = activeBike.nickname.isNotEmpty ? activeBike.nickname : activeBike.displayModel;

    return Container(
      padding: EdgeInsets.fromLTRB(18, 12, 18, 18 + bottomInset),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: accent.withValues(alpha: 0.6), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.8),
            blurRadius: 28,
            offset: const Offset(0, -6),
          ),
          BoxShadow(
            color: accent.withValues(alpha: 0.15),
            blurRadius: 18,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header Row: Active Bike Identity & Language Selector
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.mic, size: 16, color: accent),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'READY TO NAVIGATE VOICE ASSISTANT',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            '$bikeIdentity Companion',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Preferred Language Badge Linking to Settings
                  InkWell(
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const VoiceAssistantSettingsScreen()),
                      );
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.language_rounded, size: 12, color: accent),
                          const SizedBox(width: 4),
                          Text(
                            appState.voiceAssistant.languageDisplayName,
                            style: const TextStyle(fontSize: 10, color: Colors.white70, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white60, size: 20),
                    onPressed: () => Navigator.pop(context),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Active State Switcher
          _buildActiveState(accent, appState),
        ],
      ),
    );
  }

  Widget _buildActiveState(Color accent, AppStateProvider appState) {
    switch (_uiState) {
      case AssistantUiState.readyToListen:
      case AssistantUiState.listening:
        return _buildListeningView(accent, appState);
      case AssistantUiState.processing:
        return _buildProcessingView(accent);
      case AssistantUiState.confirmation:
        return _buildConfirmationView(accent);
      case AssistantUiState.queryAnswer:
        return _buildQueryAnswerView(accent, appState);
      case AssistantUiState.success:
        return _buildSuccessView(accent);
      case AssistantUiState.error:
        return _buildErrorView(accent);
    }
  }

  Widget _buildListeningView(Color accent, AppStateProvider appState) {
    final riderName = appState.riderDisplayName;
    final isTamil = appState.voiceAssistant.language.toLowerCase().contains('ta');

    final greeting = (riderName.isNotEmpty && riderName.toLowerCase() != 'rider')
        ? (isTamil ? 'வணக்கம் $riderName!' : 'Hi $riderName!')
        : (isTamil ? 'வணக்கம்!' : 'Hi Rider!');

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Friendly Greeting Banner
        if (_transcript.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              greeting,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Colors.white70,
              ),
            ),
          ),

        // Pulsing Wave Visualizer & Mic
        GestureDetector(
          onTap: () {
            if (_isSpeechListening) {
              _stopListening();
            } else {
              _startListening();
            }
          },
          child: AnimatedBuilder(
            animation: _waveController,
            builder: (ctx, child) {
              final scale = 1.0 + (_waveController.value * 0.12);
              return Container(
                width: 68 * scale,
                height: 68 * scale,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: 0.15),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.4 + (_waveController.value * 0.4)),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.3 * _waveController.value),
                      blurRadius: 18,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Center(
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _isSpeechListening ? accent : const Color(0xFF1E212B),
                      border: Border.all(color: accent, width: 1.5),
                    ),
                    child: Icon(_isSpeechListening ? Icons.mic : Icons.mic_none, color: Colors.white, size: 26),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),

        // State indicator & Transcript
        Text(
          _transcript.isNotEmpty
              ? '"$_transcript"'
              : (_isSpeechListening ? 'Listening... Speak naturally' : 'Tap mic to speak'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: _transcript.isNotEmpty ? 15 : 13,
            fontWeight: FontWeight.bold,
            color: _transcript.isNotEmpty ? KtmTheme.orange : Colors.white,
          ),
        ),
        const SizedBox(height: 12),

        // Motorcycle-related voice prompts
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            if (isTamil) ...[
              _suggestionChip('⛽ இன்னைக்கு பெட்ரோல் போட்டேன்', accent),
              _suggestionChip('💰 இந்த மாசம் பெட்ரோல் செலவு எவ்வளவு?', accent),
              _suggestionChip('🔧 அடுத்த சர்வீஸ் எப்போது?', accent),
              _suggestionChip('🏍️ என் ரைடு ஹிஸ்டரி', accent),
            ] else ...[
              _suggestionChip('⛽ I filled petrol today', accent),
              _suggestionChip('💰 How much spent on petrol this month?', accent),
              _suggestionChip('🔧 When is my next service?', accent),
              _suggestionChip('🏍️ Show me my ride history', accent),
            ],
          ],
        ),
        const SizedBox(height: 12),

        // Text input fallback toggle
        if (!_isManualInput)
          TextButton.icon(
            icon: const Icon(Icons.keyboard_outlined, size: 16, color: Colors.white70),
            label: const Text('Type command manually instead', style: TextStyle(color: Colors.white70, fontSize: 12)),
            onPressed: () => setState(() => _isManualInput = true),
          )
        else
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _manualTextController,
                  autofocus: true,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: isTamil ? 'எ.கா: 500 ரூபாய்க்கு பெட்ரோல் போட்டேன்' : 'e.g. 500 rupees petrol filled today',
                    hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
                    filled: true,
                    fillColor: const Color(0xFF0B0B0C),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: accent)),
                  ),
                  onSubmitted: _processVoiceInput,
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                style: IconButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
                icon: const Icon(Icons.send_rounded, size: 18),
                onPressed: () => _processVoiceInput(_manualTextController.text),
              ),
            ],
          ),
      ],
    );
  }

  Widget _suggestionChip(String label, Color accent) {
    return InkWell(
      onTap: () => _processVoiceInput(label),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFF0B0B0C),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white12),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 10.5, color: Colors.white70, fontWeight: FontWeight.w500),
        ),
      ),
    );
  }

  Widget _buildProcessingView(Color accent) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: accent, strokeWidth: 2.5),
          const SizedBox(height: 16),
          const Text(
            'Processing command with motorcycle AI...',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
          ),
          if (_transcript.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '“$_transcript”',
              style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Color(0xFF8E95A5)),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildConfirmationView(Color accent) {
    final result = _intentResult!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Title & detected language
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              result.confirmationTitle.toUpperCase(),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: accent,
                letterSpacing: 0.8,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white10,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                result.languageDetected,
                style: const TextStyle(fontSize: 10, color: Colors.white70, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        if (result.spokenPrompt != null) ...[
          const SizedBox(height: 6),
          Text(
            result.spokenPrompt!,
            style: const TextStyle(fontSize: 12, color: Colors.white, height: 1.3),
          ),
        ],
        const SizedBox(height: 12),

        // Prominent Warning Banner if new odometer is lower than current
        if (result.isLowerWarning)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.amber, width: 1.2),
            ),
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    result.spokenPrompt ??
                        'Warning: New reading is lower than current odometer. Explicit confirmation required to correct.',
                    style: const TextStyle(color: Colors.amber, fontSize: 11, fontWeight: FontWeight.bold, height: 1.3),
                  ),
                ),
              ],
            ),
          ),

        // Confirmation details card or Inline Editors
        if (!_isEditingDetails)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF0B0B0C),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              children: result.confirmationItems.entries.map((e) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(e.key, style: const TextStyle(fontSize: 12, color: Color(0xFF8E95A5))),
                      Text(
                        e.value,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF0B0B0C),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: accent.withValues(alpha: 0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('EDIT DETAILS BEFORE SAVING', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                if (result.type == VoiceIntentType.fuel || result.type == VoiceIntentType.expense)
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _editAmountController,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                          decoration: InputDecoration(
                            labelText: 'Amount (${context.read<AppStateProvider>().currencySymbol})',
                            labelStyle: const TextStyle(color: Colors.white60, fontSize: 11),
                            isDense: true,
                            contentPadding: const EdgeInsets.all(10),
                            filled: true,
                            fillColor: const Color(0xFF141416),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      if (result.type == VoiceIntentType.fuel) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _editQuantityController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                            decoration: InputDecoration(
                              labelText: 'Litres',
                              labelStyle: const TextStyle(color: Colors.white60, fontSize: 11),
                              isDense: true,
                              contentPadding: const EdgeInsets.all(10),
                              filled: true,
                              fillColor: const Color(0xFF141416),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: _editOdoController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                  decoration: InputDecoration(
                    labelText: 'Odometer (km)',
                    labelStyle: const TextStyle(color: Colors.white60, fontSize: 11),
                    isDense: true,
                    contentPadding: const EdgeInsets.all(10),
                    filled: true,
                    fillColor: const Color(0xFF141416),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),

        // Action Buttons: Confirm & Save, Edit Details, Cancel
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white70,
                  side: const BorderSide(color: Colors.white24),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: accent,
                  side: BorderSide(color: accent.withValues(alpha: 0.6)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () {
                  setState(() {
                    _isEditingDetails = !_isEditingDetails;
                  });
                },
                child: Text(
                  _isEditingDetails ? 'Done Edit' : 'Edit Details',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _confirmAndSave,
                child: const Text('Confirm & Save', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQueryAnswerView(Color accent, AppStateProvider appState) {
    final result = _intentResult!;
    final isAwaitingAmount = result.needsAmountInput;
    final isAwaitingOdo = result.needsOdometerInput;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.sports_motorsports_rounded, size: 18, color: accent),
            const SizedBox(width: 8),
            const Text(
              'MOTORCYCLE COMPANION',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.8),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  Icon(Icons.volume_up_rounded, size: 12, color: accent),
                  const SizedBox(width: 4),
                  Text('Spoken', style: TextStyle(fontSize: 10, color: accent, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF0B0B0C),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: accent.withValues(alpha: 0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_transcript.isNotEmpty) ...[
                Text(
                  '"$_transcript"',
                  style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: Colors.white.withValues(alpha: 0.6)),
                ),
                const SizedBox(height: 6),
              ],
              Text(
                (isAwaitingAmount || isAwaitingOdo)
                    ? (result.spokenPrompt ?? 'Please provide details:')
                    : (result.answer ?? ''),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white, height: 1.4),
              ),

              // Interactive amount chips when assistant asks "சரி! எவ்வளவு ரூபாய்க்கு பெட்ரோல் போட்டீங்க?"
              if (isAwaitingAmount) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _quickAmountChip('${appState.currencySymbol}200', accent),
                    _quickAmountChip('${appState.currencySymbol}500', accent),
                    _quickAmountChip('${appState.currencySymbol}1,000', accent),
                    _quickAmountChip('${appState.currencySymbol}1,500', accent),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _manualTextController,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        decoration: InputDecoration(
                          hintText: 'Enter amount (e.g. 500)',
                          hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                          filled: true,
                          fillColor: const Color(0xFF141416),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                        onSubmitted: (val) {
                          if (val.trim().isNotEmpty) _processVoiceInput(val.trim());
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () {
                        final val = _manualTextController.text.trim();
                        if (val.isNotEmpty) {
                          _processVoiceInput(val);
                        }
                      },
                      child: const Text('SUBMIT', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11)),
                    ),
                  ],
                ),
              ],

              if (isAwaitingOdo) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _manualTextController,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        decoration: InputDecoration(
                          hintText: 'e.g. 12500 km',
                          hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                          suffixText: 'km',
                          suffixStyle: TextStyle(color: accent, fontWeight: FontWeight.bold),
                          filled: true,
                          fillColor: const Color(0xFF141416),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () {
                        final val = _manualTextController.text.trim();
                        if (val.isNotEmpty) {
                          _processVoiceInput(val);
                        }
                      },
                      child: const Text('SUBMIT', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11)),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Action Buttons Row: View Report, Export JSON, Cancel / Done
        if (result.reportAction != null && !isAwaitingAmount && !isAwaitingOdo)
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white70,
                    side: const BorderSide(color: Colors.white24),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accent,
                    side: BorderSide(color: accent.withValues(alpha: 0.6)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.file_download_outlined, size: 14),
                  label: const Text('Export JSON', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                  onPressed: () {
                    final json = result.reportAction == 'rides'
                        ? appState.exportRidesAsJson()
                        : appState.exportCostsAsJson();
                    Clipboard.setData(ClipboardData(text: json));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Report copied to clipboard in JSON format'),
                        backgroundColor: KtmTheme.card,
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.analytics_outlined, size: 14),
                  label: const Text('View Report', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                  onPressed: () => _showReportDialog(result.reportAction!),
                ),
              ),
            ],
          )
        else
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accent,
                    side: BorderSide(color: accent.withValues(alpha: 0.6)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.mic, size: 16),
                  label: const Text('ASK FOLLOW-UP', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                  onPressed: _startListening,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1E212B),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('DONE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _quickAmountChip(String amountStr, Color accent) {
    return ActionChip(
      backgroundColor: const Color(0xFF1E212B),
      side: BorderSide(color: accent.withValues(alpha: 0.4)),
      label: Text(amountStr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11)),
      onPressed: () {
        _processVoiceInput(amountStr);
      },
    );
  }

  Widget _buildSuccessView(Color accent) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: KtmTheme.success.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check_rounded, color: KtmTheme.success, size: 32),
          ),
          const SizedBox(height: 12),
          const Text(
            'Record Saved Successfully!',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white),
          ),
          const SizedBox(height: 4),
          const Text(
            'Your motorcycle log has been updated.',
            style: TextStyle(fontSize: 11, color: Color(0xFF8E95A5)),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorView(Color accent) {
    String errorHeader;
    String actionLabel;
    VoidCallback actionCallback;

    switch (_errorType) {
      case AssistantErrorType.permissionPermanentlyDenied:
        errorHeader = 'MICROPHONE PERMISSION BLOCKED';
        actionLabel = 'OPEN SETTINGS';
        actionCallback = () => openAppSettings();
        break;
      case AssistantErrorType.permissionDenied:
        errorHeader = 'MICROPHONE PERMISSION REQUIRED';
        actionLabel = 'GRANT PERMISSION';
        actionCallback = _initAndStartSpeech;
        break;
      case AssistantErrorType.speechUnavailable:
        errorHeader = 'SPEECH SERVICE UNAVAILABLE';
        actionLabel = 'TYPE MANUALLY';
        actionCallback = () => setState(() => _isManualInput = true);
        break;
      case AssistantErrorType.networkError:
        errorHeader = 'CONNECTION ERROR';
        actionLabel = 'RETRY MIC';
        actionCallback = _startListening;
        break;
      case AssistantErrorType.noSpeechDetected:
      case AssistantErrorType.unknownCommand:
      case AssistantErrorType.none:
        errorHeader = 'COULD NOT UNDERSTAND';
        actionLabel = 'RETRY MIC';
        actionCallback = _startListening;
        break;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.error_outline, size: 18, color: KtmTheme.danger),
            const SizedBox(width: 8),
            Text(
              errorHeader,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: KtmTheme.danger),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _errorMessage.isNotEmpty ? _errorMessage : 'Please speak clearly or type your command below.',
          style: const TextStyle(fontSize: 12, color: Colors.white70),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white24),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => Navigator.pop(context),
                child: const Text('DISMISS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: actionCallback,
                child: Text(actionLabel, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
