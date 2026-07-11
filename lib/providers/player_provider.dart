import 'package:audio_service/audio_service.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:rxdart/rxdart.dart';

import '../constants/enums.dart';
import '../constants/restful.dart';
import '../handlers/audio_player_handler.dart';
import '../models/position_data.dart';
import '../models/verse_model.dart';

class PlayerProvider extends ChangeNotifier {
  /// Audio Player
  final player = AudioPlayer();

  /// Background audio handler
  late AudioHandler _audioHandler;

  /// BuildContext
  late BuildContext _context;

  /// Verses to play
  List<VerseModel> verseListToPlay = [];

  /// Index of the playing verse
  int playerIndex = 0;

  /// Player Speed title
  String playerSpeedTitle = "Normal";

  /// Reciter Title
  String reciterTitle = "Mohmoud Al Husary";

  /// EPlayerState [EPlayerState]
  EPlayerState playerState = EPlayerState.stop;

  /// Are there any processes in the background?
  bool isPlayedFromBackground = true;

  /// Prevents duplicate [ProcessingState.completed] events from stopping playback.
  bool _isHandlingCompletion = false;

  /// Cancels in-flight [play] calls when a new playback session starts.
  int _playSessionId = 0;

  /// Serializes background handler sync to avoid play/stop races.
  Future<void> _backgroundOperation = Future.value();

  /// Tracks whether the last pause was user initiated.
  bool _isUserPauseRequested = false;

  /// Guards against overlapping auto-resume attempts.
  bool _isAutoResuming = false;

  DateTime? _lastAutoResumeAt;
  static const Duration _autoResumeCooldown = Duration(seconds: 2);

  final StreamController<void> _playbackCompletedController =
      StreamController<void>.broadcast();

  PlayerProvider() {
    player.playerStateStream.listen(checkIfCompleted);
  }

  /// Stream that emits whenever the current queue completes playback.
  Stream<void> get playbackCompletedStream =>
      _playbackCompletedController.stream;

  /// Listens the Player's Position
  Stream<PositionData> get positionDataStream =>
      Rx.combineLatest3<Duration, Duration, Duration?, PositionData>(
        player.positionStream,
        player.bufferedPositionStream,
        player.durationStream,
        (position, bufferPosition, duration) => PositionData(
          position: position,
          bufferPosition: bufferPosition,
          duration: duration,
        ),
      );

  /// Creating Audio Handler
  createAudioHandler(BuildContext context) async {
    _context = context;
    _audioHandler = await AudioService.init(
      builder: () => MyAudioHandler(_context),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.open.quran',
        androidNotificationChannelName: 'Fabrikod Quran',
      ),
    );
  }

  /// Checking player for the next ayat audio
  /// if there is no ayat stop player if there are ayats play
  void checkIfCompleted(PlayerState event) {
    if (event.processingState != ProcessingState.completed) {
      _syncUiStateWithPlayer(event);
      return;
    }
    if (_isHandlingCompletion) return;
    if (verseListToPlay.isEmpty || playerState != EPlayerState.playing) return;
    _isHandlingCompletion = true;
    unawaited(_handlePlaybackCompleted());
  }

  void _syncUiStateWithPlayer(PlayerState event) {
    if (verseListToPlay.isEmpty) return;
    if (event.playing && playerState == EPlayerState.pause) {
      _isAutoResuming = false;
      _isUserPauseRequested = false;
      playerState = EPlayerState.playing;
      notifyListeners();
      return;
    }
    if (!event.playing && playerState == EPlayerState.playing) {
      playerState = EPlayerState.pause;
      notifyListeners();
      _maybeAutoResumeAfterFocusLoss(event);
    }
  }

  void _maybeAutoResumeAfterFocusLoss(PlayerState event) {
    if (_isUserPauseRequested || _isAutoResuming) {
      return;
    }
    if (event.processingState == ProcessingState.idle ||
        event.processingState == ProcessingState.loading) {
      return;
    }

    final now = DateTime.now();
    if (_lastAutoResumeAt != null &&
        now.difference(_lastAutoResumeAt!) < _autoResumeCooldown) {
      return;
    }
    _lastAutoResumeAt = now;
    _isAutoResuming = true;
    unawaited(_resumePlayback(isRunBackGround: true));
  }

  Future<void> _handlePlaybackCompleted() async {
    try {
      if (verseListToPlay.isEmpty || playerState != EPlayerState.playing) return;
      if (playerIndex >= verseListToPlay.length - 1) {
        if (!_playbackCompletedController.isClosed) {
          _playbackCompletedController.add(null);
        }
        stop();
        return;
      }
      playerIndex++;
      await play();
    } finally {
      _isHandlingCompletion = false;
    }
  }

  Future<void> _enqueueBackgroundOperation(
    Future<void> Function() operation,
  ) {
    _backgroundOperation = _backgroundOperation
        .catchError((_) {})
        .then((_) => operation());
    return _backgroundOperation;
  }

  /// Change Player's Playing Speed
  Future<void> setPlaybackRate(String value) async {
    playerSpeedTitle = value;
    if (value == "Normal") value = "1.0";
    await player.setSpeed(double.tryParse(value) ?? 1.0);
    notifyListeners();
  }

  /// Change Reciter
  Future<void> setReciter(String value) async {
    reciterTitle = value;
    if (value == "Mohmoud Al Husary") value = "Mohmoud Al Husary";
    notifyListeners();
  }

  /// Checking if previous ayat exists
  bool get isPrevious => playerIndex > 0;

  /// Play previous Ayat
  void previous() {
    if (!isPrevious) return;
    playerIndex--;
    unawaited(play());
  }

  /// Checking if next ayat exists
  bool get isNext => playerIndex < verseListToPlay.length - 1;

  /// Play Next Player
  void next() {
    if (!isNext) return;
    playerIndex++;
    unawaited(play());
  }

  /// Is selected verse playing?
  bool isPlayingVerse(String verseKey) {
    if (playerState == EPlayerState.stop || verseListToPlay.isEmpty)
      return false;
    return verseKey == verseListToPlay[playerIndex].verseKey;
  }

  /// Is the chosen mushaf page playing?
  bool isPlayingMushaf({int? pageNumber, int? surahId}) {
    if (!player.playing || verseListToPlay.isEmpty) return false;
    return verseListToPlay.first.surahId == surahId &&
        verseListToPlay.first.pageNumber == pageNumber;
  }

  /// OnTap to play or pause
  void onTapPlayOrPause(int index, bool isPlaying, List<VerseModel> verses) {
    _isUserPauseRequested = isPlaying;
    verseListToPlay = verses;
    playerIndex = index;
    if (isPlaying) {
      pause();
    } else {
      unawaited(play());
    }
  }

  /// Starts playback for a verse list from the provided [startIndex].
  Future<void> playVerses(
    List<VerseModel> verses, {
    int startIndex = 0,
  }) async {
    _isUserPauseRequested = false;
    verseListToPlay = verses;
    playerIndex = startIndex;
    await play();
  }

  /// Plays a single verse and waits until playback completes.
  Future<void> playSingleVerseAndWait(
    VerseModel verse, {
    Duration timeout = const Duration(seconds: 60),
  }) async {
    await _playVerseAndWait(
      verse,
      timeout: timeout,
    );
  }

  /// Plays a single verse for memorization and keeps the player visible.
  Future<void> playMemorizationVerseAndWait(
    VerseModel verse, {
    Duration timeout = const Duration(seconds: 60),
  }) async {
    await _playVerseAndWait(
      verse,
      timeout: timeout,
    );
  }

  Future<void> _playVerseAndWait(
    VerseModel verse, {
    required Duration timeout,
  }) async {
    final completion = Completer<void>();
    final subscription = playbackCompletedStream.listen((_) {
      if (!completion.isCompleted) {
        completion.complete();
      }
    });
    try {
      await playVerses(
        [verse],
        startIndex: 0,
      );
      await completion.future.timeout(timeout, onTimeout: () {});
    } finally {
      await subscription.cancel();
    }
  }

  /// Play verse
  Future<void> play() async {
    if (verseListToPlay.isEmpty) return;
    final audioUrl = verseListToPlay[playerIndex].audioUrl;
    if (audioUrl == null) return;

    final sessionId = ++_playSessionId;
    final url = RestfulConstants.getAudioUrlOfVerse(audioUrl);

    try {
      if (player.processingState == ProcessingState.completed) {
        await player.seek(Duration.zero);
      }

      await player.setUrl(url);
      if (sessionId != _playSessionId) return;

      _isUserPauseRequested = false;
      playerState = EPlayerState.playing;
      notifyListeners();

      await player.play();
      if (sessionId != _playSessionId) return;

      await _enqueueBackgroundOperation(() => playOnBackground());
      notifyListeners();
    } on PlayerException {
      if (sessionId != _playSessionId) return;
      stop();
    }
  }

  /// Pause verse
  void pause({bool isRunBackGround = true}) {
    _playSessionId++;
    _isUserPauseRequested = true;
    _isAutoResuming = false;
    player.pause();
    playerState = EPlayerState.pause;
    if (isRunBackGround) {
      unawaited(_enqueueBackgroundOperation(() => pauseOnBackground()));
    }
    notifyListeners();
  }

  /// Resume verse
  void resume({bool isRunBackGround = true}) {
    _isUserPauseRequested = false;
    playerState = EPlayerState.playing;
    notifyListeners();
    unawaited(_resumePlayback(isRunBackGround: isRunBackGround));
  }

  Future<void> _resumePlayback({required bool isRunBackGround}) async {
    final sessionId = ++_playSessionId;
    try {
      _isUserPauseRequested = false;
      await player.play();
      if (sessionId != _playSessionId) return;
      _isAutoResuming = false;
      if (isRunBackGround) {
        await _enqueueBackgroundOperation(() => playOnBackground());
      }
      notifyListeners();
    } on PlayerException {
      _isAutoResuming = false;
      if (sessionId != _playSessionId) return;
      stop();
    }
  }

  /// Stop verse
  void stop({bool isRunBackGround = true}) {
    _playSessionId++;
    _isUserPauseRequested = false;
    _isAutoResuming = false;
    _isHandlingCompletion = false;
    verseListToPlay = [];
    player.stop();
    playerState = EPlayerState.stop;
    if (isRunBackGround) {
      unawaited(_enqueueBackgroundOperation(() => stopOnBackground()));
    }
    notifyListeners();
  }

  /// Play when app in background
  Future<void> playOnBackground() async {
    isPlayedFromBackground = false;
    await _audioHandler.play();
    isPlayedFromBackground = true;
  }

  /// Pause app in background
  Future<void> pauseOnBackground() async {
    isPlayedFromBackground = false;
    await _audioHandler.pause();
    isPlayedFromBackground = true;
  }

  /// Stop app in background
  Future<void> stopOnBackground() async {
    isPlayedFromBackground = false;
    await _audioHandler.stop();
    isPlayedFromBackground = true;
  }

  @override
  void dispose() {
    _playbackCompletedController.close();
    player.dispose();
    super.dispose();
  }
}
