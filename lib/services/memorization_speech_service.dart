import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:manual_speech_to_text/manual_speech_to_text.dart';
import 'package:permission_handler/permission_handler.dart';

abstract class MemorizationSpeechService {
  Future<bool> initialize();
  Future<bool> hasPermission();
  Future<void> startListening();
  Future<void> stopListening();
  Stream<String> get transcriptStream;
  Stream<bool> get availabilityStream;
  Future<void> dispose();
}

class ManualSttMemorizationSpeechService implements MemorizationSpeechService {
  ManualSttMemorizationSpeechService(
    BuildContext context, {
    ManualSttController? controller,
  }) : _controller = controller ?? ManualSttController(context) {
    _configureController();
    _controller.listen(
      onListeningStateChanged: _handleStateChange,
      onListeningTextChanged: _handleTextChanged,
    );
  }

  static const Duration _transcriptDebounce = Duration(milliseconds: 800);
  static const Duration _disabledAutoPause = Duration(hours: 1);

  final ManualSttController _controller;
  final StreamController<String> _transcriptController =
      StreamController<String>.broadcast();
  final StreamController<bool> _availabilityController =
      StreamController<bool>.broadcast();

  bool _shouldKeepListening = false;
  String _lastEmittedText = '';
  Timer? _transcriptDebounceTimer;

  @override
  Stream<String> get transcriptStream => _transcriptController.stream;

  @override
  Stream<bool> get availabilityStream => _availabilityController.stream;

  @override
  Future<bool> hasPermission() async {
    final status = await Permission.microphone.status;
    return status.isGranted || status.isLimited;
  }

  @override
  Future<bool> initialize() async {
    if (!Platform.isAndroid) {
      _setAvailability(false);
      return false;
    }

    final granted = await hasPermission();
    final isReady = granted;
    _setAvailability(isReady);
    return isReady;
  }

  @override
  Future<void> startListening() async {
    _shouldKeepListening = true;
    final ready = await initialize();
    if (!ready) return;
    _lastEmittedText = '';
    _controller.startStt();
  }

  @override
  Future<void> stopListening() async {
    _shouldKeepListening = false;
    _transcriptDebounceTimer?.cancel();
    _transcriptDebounceTimer = null;
    _lastEmittedText = '';
    _controller.stopStt();
  }

  @override
  Future<void> dispose() async {
    await stopListening();
    _controller.dispose();
    await _transcriptController.close();
    await _availabilityController.close();
  }

  void _configureController() {
    _controller.clearTextOnStart = true;
    _controller.localId = _resolveArabicLocaleId();
    _controller.pauseIfMuteFor = _disabledAutoPause;
  }

  String _resolveArabicLocaleId() {
    return 'ar-SA';
  }

  void _handleTextChanged(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    _transcriptDebounceTimer?.cancel();
    _transcriptDebounceTimer = Timer(_transcriptDebounce, () {
      _emitTranscriptDelta(trimmed);
    });
  }

  void _emitTranscriptDelta(String currentText) {
    if (currentText.isEmpty || currentText == _lastEmittedText) return;

    if (_lastEmittedText.isNotEmpty && currentText.startsWith(_lastEmittedText)) {
      final delta = currentText.substring(_lastEmittedText.length).trim();
      if (delta.isEmpty) return;
      _lastEmittedText = currentText;
      _transcriptController.add(delta);
      return;
    }

    _lastEmittedText = currentText;
    _transcriptController.add(currentText);
  }

  void _handleStateChange(ManualSttState state) {
    switch (state) {
      case ManualSttState.listening:
        _setAvailability(true);
      case ManualSttState.paused:
      case ManualSttState.stopped:
        if (_shouldKeepListening) {
          _setAvailability(false);
        }
    }
  }

  void _setAvailability(bool value) {
    if (!_availabilityController.isClosed) {
      _availabilityController.add(value);
    }
  }
}
