import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:quran/constants/constants.dart';
import 'package:quran/providers/player_provider.dart';
import 'package:quran/providers/quran_provider.dart';
import 'package:quran/providers/search_provider.dart';
import 'package:quran/services/memorization_speech_service.dart';
import 'package:quran/utils/fuzzy_similarity.dart';

import '../database/local_db.dart';
import '../managers/surah_detail_navigation_manager.dart';
import '../models/reading_settings_model.dart';
import '../models/surah_model.dart';
import '../models/verse_model.dart';
import 'app_settings_provider.dart';
import 'bookmark_provider.dart';

class SurahDetailsProvider extends ChangeNotifier {
  /// Class Constructor
  SurahDetailsProvider(
    this._context,
    this.readingSettings,
    EQuranType quranType, {
    MemorizationSpeechService? memorizationSpeechService,
    Future<void> Function(VerseModel verse)? memorizationPlaybackOverride,
  }) : _memorizationSpeechService =
           memorizationSpeechService ??
           ManualSttMemorizationSpeechService(_context),
       _memorizationPlaybackOverride = memorizationPlaybackOverride {
    quranProvider.changeQuranType(quranType.index);
    getDisplayedSurahs();
    getDisplayedVerses();
    getMushafPageList();
    _initMemorizationListeners();
  }

  /// Detail Screen Context
  final BuildContext _context;

  /// Reading settings model
  late ReadingSettingsModel readingSettings;

  final MemorizationSpeechService _memorizationSpeechService;
  final Future<void> Function(VerseModel verse)? _memorizationPlaybackOverride;

  StreamSubscription<String>? _transcriptSubscription;
  StreamSubscription<bool>? _availabilitySubscription;
  Timer? silenceTimer;
  Timer? retryTimer;
  bool _isPlaybackRunning = false;
  bool _isStartingListening = false;

  static const double _memorizationThreshold = 0.65;
  static const Duration _silenceDuration = Duration(seconds: 10);
  static const Duration _retryDuration = Duration(seconds: 5);

  /// [bool] checking if latin numbers are displayed in ayah
  bool isLatinNumber = false;

  /// Surah Details page - juz and surah toggle buttons
  EJuzSurahToggleOptions juzSurahToggleOptionType = EJuzSurahToggleOptions.juz;

  /// Juz List Type [EJuzListType]
  EJuzListType juzListType = EJuzListType.list;

  /// Get [QuranProvider]
  QuranProvider get quranProvider => _context.read<QuranProvider>();

  /// Get [AppSettingsProvider]
  AppSettingsProvider get appSettingsProvider =>
      _context.read<AppSettingsProvider>();

  /// List of surahs which are displayed in the [SurahDetailsScreen] in [TranslationScreen]
  List<SurahModel> displayedSurahs = [];

  /// List of verses which are displayed in the [SurahDetailsScreen] in [TranslationScreen]
  List<VerseModel> displayedVerses = [];

  /// List of verses which are displayed in the [SurahDetailsScreen] in [ReadingScreen]
  List<List<SurahModel>> mushafPageList = [];

  /// Key of selected verse which long pressed for showMenu
  String? selectedVerseKey;

  /// Current memorization state.
  bool isMemorizationActive = false;
  String? expectedVerseKey;
  int expectedVerseIndex = 0;
  int currentPageSequenceIndex = 0;
  int? memorizationScrollTargetIndex;
  String? lastMemorizationTranscript;
  EMemorizationSessionStatus sessionStatus = EMemorizationSessionStatus.idle;

  /// Change selectedVerseKey with another selected verse key or null
  void changeSelectedVerseKey(String? selectedVerseKey) {
    this.selectedVerseKey = selectedVerseKey;
    notifyListeners();
  }

  bool get isMemorizationSupported {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android &&
        quranProvider.localSetting.quranType == EQuranType.reading;
  }

  String get memorizationStatusLabel {
    switch (sessionStatus) {
      case EMemorizationSessionStatus.idle:
        return "";
      case EMemorizationSessionStatus.listening:
        return "Listening";
      case EMemorizationSessionStatus.retrying:
        return "Retrying";
      case EMemorizationSessionStatus.permissionDenied:
        return "Mic permission needed";
      case EMemorizationSessionStatus.correcting:
        return "Playing";
      case EMemorizationSessionStatus.completed:
        return "Done";
    }
  }

  /// Change ayat number from latin to arabic
  void changeAyahNumberStyle() {
    isLatinNumber = !isLatinNumber;
    notifyListeners();
  }

  /// Navigation to the specific verse
  int get jumpToVerseIndex {
    int value = displayedVerses.indexWhere((element) {
      return element.surahId == readingSettings.surahId &&
          element.verseNumber == readingSettings.verseId;
    });
    return value == -1 ? 0 : value;
  }

  /// Navigation to the specific page
  int get jumpToMushafPageListIndex {
    int value = mushafPageList.indexWhere((element) {
      return element.first.verses.first.pageNumber ==
          readingSettings.mushafPageNumber;
    });
    return value == -1 ? 0 : value;
  }

  /// Filters surahs which are going to be displayed in the page
  void getDisplayedSurahs() {
    displayedSurahs = [];
    switch (quranProvider.localSetting.quranType) {
      case EQuranType.translation:
        switch (readingSettings.surahDetailScreenMode) {
          case ESurahDetailScreenMode.surah:
            displayedSurahs.add(
              quranProvider.surahs[readingSettings.surahIndex],
            );
            break;
          case ESurahDetailScreenMode.juz:
            List<SurahModel> list = [];
            for (var element in quranProvider.surahs) {
              var surah = element.juzSurahs(readingSettings.juzId);
              if (surah != null) list.add(surah);
            }
            displayedSurahs = list;
        }
        break;
      case EQuranType.reading:
        for (var surah in quranProvider.surahs) {
          for (var verse in surah.verses) {
            if (verse.pageNumber == readingSettings.mushafPageNumber) {
              displayedSurahs.add(quranProvider.surahs[verse.surahId! - 1]);
              return;
            }
          }
        }
    }
  }

  /// Filters verses which are going to be displayed in the page
  void getDisplayedVerses() {
    List<VerseModel> verses = [];
    for (var element in displayedSurahs) {
      verses = verses + element.verses;
    }
    displayedVerses = verses;
  }

  /// Filters verses which are going to be displayed in the mushaf page
  void getMushafPageList() {
    List<List<SurahModel>> list = [];
    int pageNo = displayedVerses.first.pageNumber!;
    list.add(getSurahOfMushafPage(pageNo));
    for (var verse in displayedVerses) {
      if (verse.pageNumber != pageNo) {
        pageNo = verse.pageNumber!;
        list.add(getSurahOfMushafPage(pageNo));
      }
    }
    mushafPageList = list;
  }

  /// Filters surahs which are going to be displayed in mushaf page
  List<SurahModel> getSurahOfMushafPage(int pageNo) {
    List<SurahModel> list = [];
    for (var surah in displayedSurahs) {
      var newSurah = surah.surahOfMushafPage(pageNo);
      if (newSurah != null) list.add(newSurah);
    }
    return list;
  }

  /// Listens for the scroll list of the surah details screen
  /// Declares scroll position when it stops on specific surah and ayat
  listenToTranslationScreenList(int index) {
    var verse = displayedVerses[index];
    if (verse.verseNumber == readingSettings.verseId &&
        verse.surahId == readingSettings.surahId) {
      return;
    }
    readingSettings.surahId = verse.surahId ?? 1;
    readingSettings.verseId = verse.verseNumber ?? 1;
    notifyListeners();
  }

  /// Listens for the scroll position of the surah details screen mushaf page
  /// Declares scroll position when it stops on specific surah and ayat
  listenToReadingScreenList(int index) {
    var pageNumber = mushafPageList[index].first.verses.first.pageNumber;
    if (pageNumber == readingSettings.mushafPageNumber) {
      if (isMemorizationActive && currentPageSequenceIndex != index) {
        _moveToPageSequence(index, resetVerseIndex: true);
      }
      return;
    }
    readingSettings.mushafPageNumber = pageNumber ?? 1;
    if (isMemorizationActive && currentPageSequenceIndex != index) {
      _moveToPageSequence(index, resetVerseIndex: true);
      _restartSilenceTimer();
    }
    notifyListeners();
  }

  /// [SurahDetailsScreen] app bar title
  String get appBarTitle {
    switch (quranProvider.localSetting.quranType) {
      case EQuranType.translation:
        return quranProvider.surahs[readingSettings.surahIndex].nameSimple ??
            "";
      case EQuranType.reading:
        var index = displayedVerses.indexWhere(
          (element) => element.pageNumber == readingSettings.mushafPageNumber,
        );
        if (index == -1) return "";
        return quranProvider
                .surahs[displayedVerses[index].surahId! - 1]
                .nameSimple ??
            "";
    }
  }

  /// [SurahDetailsScreen] app bar description
  String get appBarDescription {
    VerseModel verse;
    switch (quranProvider.localSetting.quranType) {
      case EQuranType.translation:
        verse = quranProvider
            .surahs[readingSettings.surahIndex]
            .verses[readingSettings.verseIndex];
        break;
      case EQuranType.reading:
        var index = displayedVerses.indexWhere(
          (element) => element.pageNumber == readingSettings.mushafPageNumber,
        );
        if (index == -1) return "";
        verse = displayedVerses[index];
    }
    return "${_context.translate.juz} ${verse.juzNumber} | ${_context.translate.hizb} ${verse.hizbNumber} - ${_context.translate.page} ${verse.pageNumber}";
  }

  /// [SurahDetailsScreen] app Bar Bookmark is Active
  bool get appBarBookmarkActive {
    int? surahId;
    switch (quranProvider.localSetting.quranType) {
      case EQuranType.translation:
        surahId = quranProvider.surahs[readingSettings.surahIndex].id;
        break;
      case EQuranType.reading:
        var index = displayedVerses.indexWhere(
          (element) => element.pageNumber == readingSettings.mushafPageNumber,
        );
        if (index == -1) surahId = null;
        surahId = quranProvider.surahs[displayedVerses[index].surahId! - 1].id;
    }
    if (surahId == null) return false;
    var bookMarks = LocalDb.getBookmarks;
    var list = bookMarks
        .where((element) => element.bookmarkType == EBookMarkType.surah)
        .toList();
    var index = list.indexWhere(
      (element) => element.verseModel.surahId == surahId,
    );
    return index == -1 ? false : true;
  }

  /// Change App Bar BookMark Icon State
  Future<void> onTapAppBarBookmarkIcon(bool isActive) async {
    VerseModel? verse;
    switch (quranProvider.localSetting.quranType) {
      case EQuranType.translation:
        verse = quranProvider
            .surahs[readingSettings.surahIndex]
            .verses[readingSettings.verseIndex];
        break;
      case EQuranType.reading:
        var index = displayedVerses.indexWhere(
          (element) => element.pageNumber == readingSettings.mushafPageNumber,
        );
        if (index != -1) verse = displayedVerses[index];
        break;
    }
    if (verse == null) return;
    if (isActive) {
      await _context.read<BookmarkProvider>().deleteBookmark(
        verse,
        EBookMarkType.surah,
      );
    } else {
      await _context.read<BookmarkProvider>().addBookmark(
        verse,
        EBookMarkType.surah,
      );
    }
    notifyListeners();
  }

  onTapSoundIcon(bool isPlaying) {
    if (isMemorizationActive) {
      unawaited(_stopMemorizationSession(resetToIdle: true));
    }
    onTapVerseCardPlayOrPause(0, isPlaying);
  }

  /// Play or Pause The Verses
  void onTapVerseCardPlayOrPause(int index, bool isPlaying) {
    if (isMemorizationActive) {
      unawaited(_stopMemorizationSession(resetToIdle: true));
    }
    _context.read<PlayerProvider>().onTapPlayOrPause(
      index,
      isPlaying,
      displayedVerses,
    );
  }

  /// Play The Mushaf Page
  void playTheMushafPage(bool isPlaying, int surahId) {
    if (isMemorizationActive) {
      unawaited(_stopMemorizationSession(resetToIdle: true));
    }
    var index = displayedSurahs.indexWhere((element) => element.id == surahId);
    List<VerseModel> selectedVerses = index == -1
        ? []
        : displayedSurahs[index].verses;
    _context.read<PlayerProvider>().onTapPlayOrPause(
      0,
      isPlaying,
      selectedVerses,
    );
  }

  /// Changing reading style in the home page
  /// EX: [Translation] or [Reading]
  void changeQuranType(int index) {
    if (isMemorizationActive) {
      unawaited(_stopMemorizationSession(resetToIdle: true));
    }
    quranProvider.localSetting.quranType = EQuranType.values.elementAt(index);
    switch (quranProvider.localSetting.quranType) {
      case EQuranType.translation:
        int index = displayedVerses.indexWhere(
          (element) => element.pageNumber == readingSettings.mushafPageNumber,
        );
        if (index != -1) {
          readingSettings.surahId = displayedVerses[index].surahId ?? 1;
          readingSettings.verseId = displayedVerses[index].verseNumber ?? 1;
        }
        break;
      case EQuranType.reading:
        readingSettings.mushafPageNumber = quranProvider
            .surahs[readingSettings.surahIndex]
            .verses[readingSettings.verseIndex]
            .pageNumber!;
    }
    notifyListeners();
  }

  /// Changing reading mode
  void changeReadingMode() {
    readingSettings.isReadingMode = !readingSettings.isReadingMode;
    if (readingSettings.isReadingMode == true) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: []);
    } else {
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      );
    }
    notifyListeners();
  }

  /// Change type juz, surah or search
  changeJuzOrSurahToggleOptionType(EJuzSurahToggleOptions newOptionType) {
    juzSurahToggleOptionType = newOptionType;
    notifyListeners();
  }

  /// Change list type in [HomeScreen]
  /// Grid view or list view
  changeJuzListType(EJuzListType newListType) {
    juzListType = newListType;
    notifyListeners();
  }

  /// Changing between toggle buttons and search bar
  changeToggleSearchOptions(EToggleSearchOptions newOptionType) {
    _context.read<SearchProvider>().toggleSearchOptions = newOptionType;
    notifyListeners();
  }

  /// Share verse
  Future shareVerse(VerseModel verseModel, int index) async {
    String verseText = verseModel.text!;
    if (_context.read<QuranProvider>().localSetting.readOptions ==
        EReadOptions.translation) {
      verseText = _context
          .read<QuranProvider>()
          .translationService
          .translationsOfVerse(verseModel.id!)[index]
          .text!;
    } else if (_context.read<QuranProvider>().localSetting.readOptions ==
        EReadOptions.surahAndTranslation) {
      verseText =
          "${verseModel.text!}\n${_context.read<QuranProvider>().translationService.translationsOfVerse(verseModel.id!)[index].text!}";
    }
    await Share.share(verseText);
  }

  /// Clears pending memorization scroll target after UI consumption.
  void clearMemorizationScrollTarget() {
    memorizationScrollTargetIndex = null;
  }

  Future<void> toggleMemorizationSession() async {
    if (!isMemorizationSupported) return;
    if (isMemorizationActive) {
      await _stopMemorizationSession(resetToIdle: true);
    } else {
      await _startMemorizationSession();
    }
  }

  @visibleForTesting
  Future<void> handleMemorizationTranscriptForTest(String text) =>
      _handleTranscript(text);

  @visibleForTesting
  Future<void> handleMemorizationSilenceForTest() => _handleSilenceTimeout();

  void _initMemorizationListeners() {
    _transcriptSubscription = _memorizationSpeechService.transcriptStream
        .listen((text) {
          if (!isMemorizationActive || _isPlaybackRunning) return;
          unawaited(_handleTranscript(text));
        });

    _availabilitySubscription = _memorizationSpeechService.availabilityStream
        .listen((isAvailable) {
          if (!isMemorizationActive) return;
          if (_isStartingListening) return;
          if (!isAvailable) {
            _enterRetryMode();
          } else if (sessionStatus == EMemorizationSessionStatus.retrying) {
            unawaited(_startListeningIfAvailable());
          }
        });
  }

  Future<void> _startMemorizationSession() async {
    if (mushafPageList.isEmpty) return;
    isMemorizationActive = true;
    _isPlaybackRunning = false;
    sessionStatus = EMemorizationSessionStatus.listening;
    _cancelSilenceTimer();
    _cancelRetryTimer();
    currentPageSequenceIndex = _currentSequenceIndexFromPage();
    expectedVerseIndex = 0;
    expectedVerseKey = _currentExpectedVerse?.verseKey;
    lastMemorizationTranscript = null;
    notifyListeners();
    await _startListeningIfAvailable();
  }

  Future<void> _startListeningIfAvailable() async {
    if (!isMemorizationActive) return;
    _isStartingListening = true;
    try {
      final isAvailable = await _memorizationSpeechService.initialize();
      if (!isAvailable) {
        final hasPermission = await _memorizationSpeechService.hasPermission();
        if (!hasPermission) {
          await _enterPermissionDeniedMode();
          return;
        }
        _enterRetryMode();
        return;
      }
      _cancelRetryTimer();
      await _memorizationSpeechService.startListening();
      sessionStatus = EMemorizationSessionStatus.listening;
      _restartSilenceTimer();
      notifyListeners();
    } finally {
      _isStartingListening = false;
    }
  }

  Future<void> _enterPermissionDeniedMode() async {
    isMemorizationActive = false;
    _isPlaybackRunning = false;
    sessionStatus = EMemorizationSessionStatus.permissionDenied;
    _cancelSilenceTimer();
    _cancelRetryTimer();
    await _memorizationSpeechService.stopListening();
    notifyListeners();
  }

  Future<void> _stopMemorizationSession({required bool resetToIdle}) async {
    isMemorizationActive = false;
    _isPlaybackRunning = false;
    _isStartingListening = false;
    _cancelSilenceTimer();
    _cancelRetryTimer();
    await _memorizationSpeechService.stopListening();
    if (resetToIdle) {
      sessionStatus = EMemorizationSessionStatus.idle;
      expectedVerseKey = null;
      expectedVerseIndex = 0;
      memorizationScrollTargetIndex = null;
      lastMemorizationTranscript = null;
    }
    notifyListeners();
  }

  Future<void> _completeMemorizationSession() async {
    await _stopMemorizationSession(resetToIdle: false);
    sessionStatus = EMemorizationSessionStatus.completed;
    notifyListeners();
  }

  Future<void> _handleTranscript(String finalText) async {
    if (!isMemorizationActive) return;
    lastMemorizationTranscript = finalText;
    debugPrint("Memorization transcript: $finalText");
    notifyListeners();

    final expectedVerse = _currentExpectedVerse;
    if (expectedVerse == null) {
      await _completeMemorizationSession();
      return;
    }
    _restartSilenceTimer();
    final isMatch = FuzzySimilarity.isMatch(
      finalText,
      expectedVerse.text ?? "",
      threshold: _memorizationThreshold,
    );
    if (isMatch) {
      _advanceExpectedVerse();
      return;
    }
    await _playVerseAndResume(expectedVerse, isCorrection: true);
  }

  Future<void> _handleSilenceTimeout() async {
    if (!isMemorizationActive || _isPlaybackRunning) return;

    final verses = _versesOfPageSequence(currentPageSequenceIndex);
    if (verses.isEmpty) {
      await _completeMemorizationSession();
      return;
    }

    final currentVerse = verses[expectedVerseIndex];
    final versesToPlay = <VerseModel>[currentVerse];

    if (expectedVerseIndex < verses.length - 1) {
      expectedVerseIndex++;
      final nextVerse = verses[expectedVerseIndex];
      expectedVerseKey = nextVerse.verseKey;
      versesToPlay.add(nextVerse);
      notifyListeners();
    } else {
      final nextPageIndex = currentPageSequenceIndex + 1;
      if (nextPageIndex >= mushafPageList.length) {
        await _playVersesAndResume(versesToPlay, resumeListening: false);
        if (isMemorizationActive) {
          await _completeMemorizationSession();
        }
        return;
      }
      _moveToPageSequence(
        nextPageIndex,
        resetVerseIndex: true,
        requestScroll: true,
      );
      final nextVerse = _currentExpectedVerse;
      if (nextVerse != null) {
        versesToPlay.add(nextVerse);
      }
      notifyListeners();
    }

    await _playVersesAndResume(versesToPlay);
  }

  void _advanceExpectedVerse() {
    final verses = _versesOfPageSequence(currentPageSequenceIndex);
    if (verses.isEmpty) {
      unawaited(_completeMemorizationSession());
      return;
    }

    if (expectedVerseIndex < verses.length - 1) {
      expectedVerseIndex++;
      expectedVerseKey = verses[expectedVerseIndex].verseKey;
      sessionStatus = EMemorizationSessionStatus.listening;
      _restartSilenceTimer();
      notifyListeners();
      return;
    }

    final nextSequenceIndex = currentPageSequenceIndex + 1;
    if (nextSequenceIndex >= mushafPageList.length) {
      unawaited(_completeMemorizationSession());
      return;
    }

    _moveToPageSequence(
      nextSequenceIndex,
      resetVerseIndex: true,
      requestScroll: true,
    );
    sessionStatus = EMemorizationSessionStatus.listening;
    _restartSilenceTimer();
    notifyListeners();
  }

  Future<void> _playVersesAndResume(
    List<VerseModel> verses, {
    bool resumeListening = true,
  }) async {
    if (!isMemorizationActive || verses.isEmpty) return;
    final playbackOverride = _memorizationPlaybackOverride;
    final playerProvider = playbackOverride == null
        ? _context.read<PlayerProvider>()
        : null;
    _isPlaybackRunning = true;
    sessionStatus = EMemorizationSessionStatus.correcting;
    _cancelSilenceTimer();
    notifyListeners();

    try {
      await _memorizationSpeechService.stopListening();
      for (final verse in verses) {
        if (!isMemorizationActive) break;
        if (playbackOverride != null) {
          await playbackOverride(verse);
        } else {
          await playerProvider!.playSingleVerseAndWait(verse);
        }
      }
    } finally {
      _isPlaybackRunning = false;
    }

    if (!isMemorizationActive) return;
    if (resumeListening) {
      await _startListeningIfAvailable();
    }
  }

  Future<void> _playVerseAndResume(
    VerseModel verse, {
    required bool isCorrection,
  }) async {
    await _playVersesAndResume([verse]);
    if (!isMemorizationActive) return;
    if (isCorrection) {
      expectedVerseKey = _currentExpectedVerse?.verseKey;
      notifyListeners();
    }
  }

  int _currentSequenceIndexFromPage() {
    final index = mushafPageList.indexWhere((element) {
      return element.first.verses.first.pageNumber ==
          readingSettings.mushafPageNumber;
    });
    return index == -1 ? 0 : index;
  }

  VerseModel? get _currentExpectedVerse {
    final verses = _versesOfPageSequence(currentPageSequenceIndex);
    if (verses.isEmpty) return null;
    if (expectedVerseIndex < 0 || expectedVerseIndex >= verses.length) {
      return null;
    }
    return verses[expectedVerseIndex];
  }

  List<VerseModel> _versesOfPageSequence(int sequenceIndex) {
    if (sequenceIndex < 0 || sequenceIndex >= mushafPageList.length) {
      return [];
    }
    final list = <VerseModel>[];
    for (final surah in mushafPageList[sequenceIndex]) {
      list.addAll(surah.verses);
    }
    return list;
  }

  void _moveToPageSequence(
    int sequenceIndex, {
    required bool resetVerseIndex,
    bool requestScroll = false,
  }) {
    if (sequenceIndex < 0 || sequenceIndex >= mushafPageList.length) return;
    currentPageSequenceIndex = sequenceIndex;
    if (resetVerseIndex) {
      expectedVerseIndex = 0;
    }
    expectedVerseKey = _currentExpectedVerse?.verseKey;
    final pageNumber =
        mushafPageList[sequenceIndex].first.verses.first.pageNumber;
    if (pageNumber != null) {
      readingSettings.mushafPageNumber = pageNumber;
    }
    if (requestScroll) {
      memorizationScrollTargetIndex = sequenceIndex;
    }
  }

  void _restartSilenceTimer() {
    if (!isMemorizationActive ||
        sessionStatus != EMemorizationSessionStatus.listening) {
      return;
    }
    _cancelSilenceTimer();
    silenceTimer = Timer(_silenceDuration, () {
      unawaited(_handleSilenceTimeout());
    });
  }

  void _cancelSilenceTimer() {
    silenceTimer?.cancel();
    silenceTimer = null;
  }

  void _cancelRetryTimer() {
    retryTimer?.cancel();
    retryTimer = null;
  }

  void _enterRetryMode() {
    if (!isMemorizationActive) return;
    if (sessionStatus != EMemorizationSessionStatus.retrying) {
      sessionStatus = EMemorizationSessionStatus.retrying;
      notifyListeners();
    }
    _cancelSilenceTimer();
    unawaited(_memorizationSpeechService.stopListening());
    retryTimer ??= Timer.periodic(_retryDuration, (_) {
      unawaited(_startListeningIfAvailable());
    });
  }

  /// Bottom bar previous function
  void previousButtonOnTap() {
    if (readingSettings.surahId > 1) {
      Navigator.pop(_context);
      SurahDetailNavigationManager.goToSurah(
        _context,
        readingSettings.surahId - 1,
      );
    }
    notifyListeners();
  }

  /// Bottom bar up arrow function
  void beggingOfSurahButtonOnTap() {
    Navigator.pop(_context);
    SurahDetailNavigationManager.goToSurah(_context, readingSettings.surahId);
    notifyListeners();
  }

  /// Bottom bar next function
  void nextButtonOnTap() {
    if (readingSettings.surahId < 114) {
      Navigator.pop(_context);
      SurahDetailNavigationManager.goToSurah(
        _context,
        readingSettings.surahId + 1,
      );
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _cancelSilenceTimer();
    _cancelRetryTimer();
    _transcriptSubscription?.cancel();
    _availabilitySubscription?.cancel();
    unawaited(_memorizationSpeechService.dispose());
    super.dispose();
  }
}
