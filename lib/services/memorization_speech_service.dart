import 'dart:async';
import 'dart:io';

import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

abstract class MemorizationSpeechService {
  Future<bool> initialize();
  Future<bool> hasPermission();
  Future<void> startListening();
  Future<void> stopListening();
  Stream<String> get transcriptStream;
  Stream<bool> get availabilityStream;
  Future<void> dispose();
}

class SpeechToTextMemorizationSpeechService
    implements MemorizationSpeechService {
  SpeechToTextMemorizationSpeechService({SpeechToText? speechToText})
    : _speechToText = speechToText ?? SpeechToText();

  final SpeechToText _speechToText;
  final StreamController<String> _transcriptController =
      StreamController<String>.broadcast();
  final StreamController<bool> _availabilityController =
      StreamController<bool>.broadcast();

  bool _initialized = false;
  bool _isAvailable = false;
  bool _isListeningSessionStarting = false;
  bool _shouldKeepListening = false;
  String? _arabicLocaleId;

  @override
  Stream<String> get transcriptStream => _transcriptController.stream;

  @override
  Stream<bool> get availabilityStream => _availabilityController.stream;

  @override
  Future<bool> hasPermission() => _speechToText.hasPermission;

  @override
  Future<bool> initialize() async {
    if (!Platform.isAndroid) {
      _setAvailability(false);
      return false;
    }

    if (!_initialized) {
      final ready = await _speechToText.initialize(
        onStatus: _handleStatus,
        onError: _handleError,
        options: [
          SpeechToText.androidNoBluetooth,
          SpeechToText.androidIntentLookup,
        ],
      );
      if (!ready) {
        _initialized = false;
        _setAvailability(false);
        return false;
      }
      _initialized = true;
    }

    _arabicLocaleId ??= await _resolveArabicLocaleId();
    final hasPermission = await _speechToText.hasPermission;
    final isReady = _speechToText.isAvailable && hasPermission;
    _setAvailability(isReady);
    return isReady;
  }

  @override
  Future<void> startListening() async {
    _shouldKeepListening = true;
    final ready = await initialize();
    if (!ready) return;
    await _beginListeningSession();
  }

  @override
  Future<void> stopListening() async {
    _shouldKeepListening = false;
    if (_speechToText.isListening) {
      await _speechToText.stop();
    }
  }

  @override
  Future<void> dispose() async {
    await stopListening();
    await _transcriptController.close();
    await _availabilityController.close();
  }

  Future<void> _beginListeningSession() async {
    if (!_shouldKeepListening || _isListeningSessionStarting) return;
    if (_speechToText.isListening) return;

    _isListeningSessionStarting = true;
    try {
      await _speechToText.listen(
        onResult: _handleResult,
        listenOptions: SpeechListenOptions(
          onDevice: false,
          partialResults: true,
          cancelOnError: false,
          listenMode: ListenMode.dictation,
          localeId: _arabicLocaleId,
        ),
      );
    } catch (_) {
      _setAvailability(false);
    } finally {
      _isListeningSessionStarting = false;
    }
  }

  Future<String?> _resolveArabicLocaleId() async {
    final locales = await _speechToText.locales();
    for (final locale in locales) {
      if (locale.localeId.toLowerCase().startsWith('ar')) {
        return locale.localeId;
      }
    }
    return null;
  }

  void _handleResult(SpeechRecognitionResult result) {
    if (!result.finalResult) return;
    final words = result.recognizedWords.trim();
    if (words.isEmpty) return;
    _transcriptController.add(words);
  }

  void _handleError(SpeechRecognitionError error) {
    final isRecoverable = !error.permanent;
    _setAvailability(isRecoverable && _isAvailable);
  }

  void _handleStatus(String status) {
    if (!_shouldKeepListening || !_isAvailable) return;
    if (status == SpeechToText.notListeningStatus ||
        status == SpeechToText.doneStatus) {
      unawaited(_beginListeningSession());
    }
  }

  void _setAvailability(bool value) {
    _isAvailable = value;
    if (!_availabilityController.isClosed) {
      _availabilityController.add(value);
    }
  }
}
