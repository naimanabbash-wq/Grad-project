import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quran/constants/enums.dart';
import 'package:quran/models/local_setting_model.dart';
import 'package:quran/models/reading_settings_model.dart';
import 'package:quran/models/surah_model.dart';
import 'package:quran/models/verse_model.dart';
import 'package:quran/providers/quran_provider.dart';
import 'package:quran/providers/surah_details_provider.dart';
import 'package:quran/services/memorization_speech_service.dart';

class _FakeQuranProvider extends ChangeNotifier implements QuranProvider {
  _FakeQuranProvider(this.surahs)
    : localSetting = LocalSettingModel(quranType: EQuranType.reading);

  @override
  List<SurahModel> surahs;

  @override
  LocalSettingModel localSetting;

  @override
  void changeQuranType(int index) {
    localSetting.quranType = EQuranType.values[index];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMemorizationSpeechService implements MemorizationSpeechService {
  final StreamController<String> _transcriptController =
      StreamController<String>.broadcast();
  final StreamController<bool> _availabilityController =
      StreamController<bool>.broadcast();

  bool isAvailable = true;
  bool permissionGranted = true;
  bool emitUnavailableDuringInitialize = false;
  int initializeCalls = 0;
  int startListeningCalls = 0;
  int stopListeningCalls = 0;

  @override
  Stream<bool> get availabilityStream => _availabilityController.stream;

  @override
  Stream<String> get transcriptStream => _transcriptController.stream;

  @override
  Future<bool> initialize() async {
    initializeCalls++;
    if (emitUnavailableDuringInitialize) {
      _availabilityController.add(false);
    }
    return isAvailable;
  }

  @override
  Future<bool> hasPermission() async {
    return permissionGranted;
  }

  @override
  Future<void> startListening() async {
    startListeningCalls++;
  }

  @override
  Future<void> stopListening() async {
    stopListeningCalls++;
  }

  void emitTranscript(String text) {
    _transcriptController.add(text);
  }

  void emitAvailability(bool isAvailable) {
    this.isAvailable = isAvailable;
    _availabilityController.add(isAvailable);
  }

  @override
  Future<void> dispose() async {
    await _transcriptController.close();
    await _availabilityController.close();
  }
}

void main() {
  group('SurahDetailsProvider memorization session', () {
    testWidgets('correct match advances expected ayah', (
      WidgetTester tester,
    ) async {
      final speech = _FakeMemorizationSpeechService();
      final played = <String>[];
      final provider = await _buildProvider(
        tester,
        verses: [
          _verse(
            verseNumber: 1,
            pageNumber: 1,
            verseKey: '1:1',
            text: 'الحمد لله رب العالمين',
          ),
          _verse(
            verseNumber: 2,
            pageNumber: 1,
            verseKey: '1:2',
            text: 'الرحمن الرحيم',
          ),
        ],
        speechService: speech,
        onPlayback: (verse) async => played.add(verse.verseKey ?? ''),
      );

      await provider.toggleMemorizationSession();
      expect(provider.isMemorizationActive, isTrue);
      expect(provider.expectedVerseKey, '1:1');

      speech.emitTranscript('ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَٰلَمِينَ');
      await tester.pump();

      expect(
        provider.lastMemorizationTranscript,
        'ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَٰلَمِينَ',
      );
      expect(provider.expectedVerseKey, '1:2');
      expect(played, isEmpty);

      provider.dispose();
    });

    testWidgets('incorrect match replays current ayah and keeps pointer', (
      WidgetTester tester,
    ) async {
      final speech = _FakeMemorizationSpeechService();
      final played = <String>[];
      final provider = await _buildProvider(
        tester,
        verses: [
          _verse(
            verseNumber: 1,
            pageNumber: 1,
            verseKey: '1:1',
            text: 'الحمد لله رب العالمين',
          ),
          _verse(
            verseNumber: 2,
            pageNumber: 1,
            verseKey: '1:2',
            text: 'الرحمن الرحيم',
          ),
        ],
        speechService: speech,
        onPlayback: (verse) async => played.add(verse.verseKey ?? ''),
      );

      await provider.toggleMemorizationSession();
      speech.emitTranscript('تبت يدا ابي لهب وتب');
      await tester.pump();

      expect(provider.expectedVerseKey, '1:1');
      expect(played, ['1:1']);

      provider.dispose();
    });

    testWidgets('10s silence triggers next-ayah playback and pointer advance', (
      WidgetTester tester,
    ) async {
      final speech = _FakeMemorizationSpeechService();
      final played = <String>[];
      final provider = await _buildProvider(
        tester,
        verses: [
          _verse(
            verseNumber: 1,
            pageNumber: 1,
            verseKey: '1:1',
            text: 'الحمد لله رب العالمين',
          ),
          _verse(
            verseNumber: 2,
            pageNumber: 1,
            verseKey: '1:2',
            text: 'الرحمن الرحيم',
          ),
        ],
        speechService: speech,
        onPlayback: (verse) async => played.add(verse.verseKey ?? ''),
      );

      await provider.toggleMemorizationSession();
      await provider.handleMemorizationSilenceForTest();
      await tester.pump();

      expect(provider.expectedVerseKey, '1:2');
      expect(played, ['1:1', '1:2']);

      provider.dispose();
    });

    testWidgets(
      '10s silence at last verse of page plays current and first verse of next page',
      (WidgetTester tester) async {
        final speech = _FakeMemorizationSpeechService();
        final played = <String>[];
        final provider = await _buildProvider(
          tester,
          verses: [
            _verse(
              verseNumber: 1,
              pageNumber: 1,
              verseKey: '1:1',
              text: 'الحمد لله رب العالمين',
            ),
            _verse(
              verseNumber: 2,
              pageNumber: 2,
              verseKey: '2:1',
              text: 'الرحمن الرحيم',
            ),
          ],
          speechService: speech,
          onPlayback: (verse) async => played.add(verse.verseKey ?? ''),
        );

        await provider.toggleMemorizationSession();
        await provider.handleMemorizationSilenceForTest();
        await tester.pump();

        expect(provider.currentPageSequenceIndex, 1);
        expect(provider.expectedVerseKey, '2:1');
        expect(played, ['1:1', '2:1']);

        provider.dispose();
      },
    );

    testWidgets(
      '10s silence at very last verse plays current verse then completes session',
      (WidgetTester tester) async {
        final speech = _FakeMemorizationSpeechService();
        final played = <String>[];
        final provider = await _buildProvider(
          tester,
          verses: [
            _verse(
              verseNumber: 1,
              pageNumber: 1,
              verseKey: '1:1',
              text: 'الحمد لله رب العالمين',
            ),
          ],
          speechService: speech,
          onPlayback: (verse) async => played.add(verse.verseKey ?? ''),
        );

        await provider.toggleMemorizationSession();
        await provider.handleMemorizationSilenceForTest();
        await tester.pump();

        expect(provider.isMemorizationActive, isFalse);
        expect(provider.sessionStatus, EMemorizationSessionStatus.completed);
        expect(played, ['1:1']);

        provider.dispose();
      },
    );

    testWidgets('end of page sequence jumps to next page sequence', (
      WidgetTester tester,
    ) async {
      final speech = _FakeMemorizationSpeechService();
      final provider = await _buildProvider(
        tester,
        verses: [
          _verse(
            verseNumber: 1,
            pageNumber: 1,
            verseKey: '1:1',
            text: 'الحمد لله رب العالمين',
          ),
          _verse(
            verseNumber: 2,
            pageNumber: 2,
            verseKey: '1:2',
            text: 'الرحمن الرحيم',
          ),
        ],
        speechService: speech,
        onPlayback: (_) async {},
      );

      await provider.toggleMemorizationSession();
      speech.emitTranscript('الحمد لله رب العالمين');
      await tester.pump();

      expect(provider.currentPageSequenceIndex, 1);
      expect(provider.expectedVerseKey, '1:2');
      expect(provider.memorizationScrollTargetIndex, 1);

      provider.dispose();
    });

    testWidgets('last ayah completion ends session as completed', (
      WidgetTester tester,
    ) async {
      final speech = _FakeMemorizationSpeechService();
      final provider = await _buildProvider(
        tester,
        verses: [
          _verse(
            verseNumber: 1,
            pageNumber: 1,
            verseKey: '1:1',
            text: 'الحمد لله رب العالمين',
          ),
        ],
        speechService: speech,
        onPlayback: (_) async {},
      );

      await provider.toggleMemorizationSession();
      speech.emitTranscript('الحمد لله رب العالمين');
      await tester.pump();

      expect(provider.isMemorizationActive, isFalse);
      expect(provider.sessionStatus, EMemorizationSessionStatus.completed);

      provider.dispose();
    });

    testWidgets(
      'stt unavailable enters retry mode and retries every 5 seconds',
      (WidgetTester tester) async {
        final speech = _FakeMemorizationSpeechService()
          ..isAvailable = false
          ..permissionGranted = true;
        final provider = await _buildProvider(
          tester,
          verses: [
            _verse(
              verseNumber: 1,
              pageNumber: 1,
              verseKey: '1:1',
              text: 'الحمد لله رب العالمين',
            ),
            _verse(
              verseNumber: 2,
              pageNumber: 1,
              verseKey: '1:2',
              text: 'الرحمن الرحيم',
            ),
          ],
          speechService: speech,
          onPlayback: (_) async {},
        );

        await provider.toggleMemorizationSession();
        expect(provider.sessionStatus, EMemorizationSessionStatus.retrying);
        final initialInitializeCalls = speech.initializeCalls;

        await tester.pump(const Duration(seconds: 5));
        expect(speech.initializeCalls, greaterThan(initialInitializeCalls));

        speech.isAvailable = true;
        await tester.pump(const Duration(seconds: 5));
        expect(provider.sessionStatus, EMemorizationSessionStatus.listening);

        provider.dispose();
      },
    );

    testWidgets('startup ignores transient unavailable availability event', (
      WidgetTester tester,
    ) async {
      final speech = _FakeMemorizationSpeechService()
        ..isAvailable = true
        ..permissionGranted = true
        ..emitUnavailableDuringInitialize = true;
      final provider = await _buildProvider(
        tester,
        verses: [
          _verse(
            verseNumber: 1,
            pageNumber: 1,
            verseKey: '1:1',
            text: 'الحمد لله رب العالمين',
          ),
        ],
        speechService: speech,
        onPlayback: (_) async {},
      );

      await provider.toggleMemorizationSession();
      await tester.pump();

      expect(provider.isMemorizationActive, isTrue);
      expect(provider.sessionStatus, EMemorizationSessionStatus.listening);
      expect(speech.startListeningCalls, 1);

      provider.dispose();
    });

    testWidgets('mic permission denial stops session with permission status', (
      WidgetTester tester,
    ) async {
      final speech = _FakeMemorizationSpeechService()
        ..isAvailable = false
        ..permissionGranted = false;
      final provider = await _buildProvider(
        tester,
        verses: [
          _verse(
            verseNumber: 1,
            pageNumber: 1,
            verseKey: '1:1',
            text: 'الحمد لله رب العالمين',
          ),
        ],
        speechService: speech,
        onPlayback: (_) async {},
      );

      await provider.toggleMemorizationSession();

      expect(provider.isMemorizationActive, isFalse);
      expect(
        provider.sessionStatus,
        EMemorizationSessionStatus.permissionDenied,
      );
      expect(provider.memorizationStatusLabel, 'Mic permission needed');
      expect(speech.stopListeningCalls, greaterThan(0));

      provider.dispose();
    });
  });
}

Future<SurahDetailsProvider> _buildProvider(
  WidgetTester tester, {
  required List<VerseModel> verses,
  required _FakeMemorizationSpeechService speechService,
  required Future<void> Function(VerseModel verse) onPlayback,
}) async {
  final fakeQuranProvider = _FakeQuranProvider([
    SurahModel(
      id: 1,
      nameSimple: 'Al-Fatiha',
      nameArabic: 'الفاتحة',
      nameTranslated: 'Al-Fatiha',
      nameComplex: 'Al-Fatiha',
      revelationPlace: 'Mecca',
    )..verses = verses,
  ]);

  late SurahDetailsProvider provider;
  await tester.pumpWidget(
    ChangeNotifierProvider<QuranProvider>.value(
      value: fakeQuranProvider,
      child: Builder(
        builder: (context) {
          provider = SurahDetailsProvider(
            context,
            ReadingSettingsModel(mushafPageNumber: 1),
            EQuranType.reading,
            memorizationSpeechService: speechService,
            memorizationPlaybackOverride: onPlayback,
          );
          return const SizedBox.shrink();
        },
      ),
    ),
  );
  return provider;
}

VerseModel _verse({
  required int verseNumber,
  required int pageNumber,
  required String verseKey,
  required String text,
}) {
  return VerseModel(
    verseNumber: verseNumber,
    pageNumber: pageNumber,
    verseKey: verseKey,
    text: text,
    surahId: 1,
    juzNumber: 1,
    hizbNumber: 1,
  );
}
