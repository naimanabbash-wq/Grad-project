import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quran/constants/constants.dart';
import 'package:quran/screens/surah_details/reading_screen.dart';
import 'package:quran/screens/surah_details/translation_screen.dart';

import '../../providers/player_provider.dart';
import '../../providers/quran_provider.dart';
import '../../providers/surah_details_provider.dart';
import '../../widgets/animation/fade_indexed_stack.dart';
import '../../widgets/app_bars/secondary_app_bar.dart';
import '../../widgets/bars/play_bar.dart';
import '../../widgets/buttons/translation_reading_segmented_button.dart';

class SurahDetailsScreen extends StatefulWidget {
  const SurahDetailsScreen({Key? key}) : super(key: key);

  @override
  State<SurahDetailsScreen> createState() => _SurahDetailsScreenState();
}

class _SurahDetailsScreenState extends State<SurahDetailsScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar:
          context.watch<SurahDetailsProvider>().readingSettings.isReadingMode
          ? const PreferredSize(preferredSize: Size.zero, child: SizedBox())
          : buildAppBar(),
      body: buildBody,
      floatingActionButton: _isMemorizationVisible
          ? buildMemorizationFloatingActionButton
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      backgroundColor: context
          .watch<QuranProvider>()
          .surahDetailsPageThemeColor
          .backgroundColor,
    );
  }

  PreferredSizeWidget buildAppBar() => SecondaryAppBar(
    title: context.watch<SurahDetailsProvider>().appBarTitle,
    subTitle: context.watch<SurahDetailsProvider>().appBarDescription,
    isActiveSoundIcon: context.watch<PlayerProvider>().player.playing,
    onTapSound: context.read<SurahDetailsProvider>().onTapSoundIcon,
    isBookmarked: context.watch<SurahDetailsProvider>().appBarBookmarkActive,
    onTapBookmark: context.read<SurahDetailsProvider>().onTapAppBarBookmarkIcon,
    memorizationStatus:
        _isMemorizationVisible &&
            context.watch<SurahDetailsProvider>().isMemorizationActive
        ? context.watch<SurahDetailsProvider>().memorizationStatusLabel
        : null,
  );

  Widget get buildMemorizationFloatingActionButton {
    final provider = context.watch<SurahDetailsProvider>();
    final isActive = provider.isMemorizationActive;
    final status = provider.memorizationStatusLabel;
    final hasStatus =
        status.isNotEmpty &&
        provider.sessionStatus != EMemorizationSessionStatus.idle;
    return Padding(
      padding: const EdgeInsets.only(bottom: 72),
      child: FloatingActionButton.extended(
        onPressed: context
            .read<SurahDetailsProvider>()
            .toggleMemorizationSession,
        icon: Icon(isActive ? Icons.stop_rounded : Icons.mic_none_rounded),
        label: Text(hasStatus ? status : "Record"),
      ),
    );
  }

  bool get _isMemorizationVisible {
    return Platform.isAndroid &&
        context.watch<QuranProvider>().localSetting.quranType ==
            EQuranType.reading;
  }

  Widget get buildBody {
    return Padding(
      padding: EdgeInsets.only(
        top:
            context
                    .watch<SurahDetailsProvider>()
                    .readingSettings
                    .isReadingMode &&
                Platform.isIOS
            ? 40
            : 0,
      ),
      child: Column(
        children: [
          buildTranslationOrReadingSwitch,
          Expanded(child: buildTranslationOrReading),
          buildMemorizationTranscriptText,
          const PlayBar(padding: EdgeInsets.only(bottom: kSizeXL)),
        ],
      ),
    );
  }

  Widget get buildMemorizationTranscriptText {
    final provider = context.watch<SurahDetailsProvider>();
    final transcript = provider.lastMemorizationTranscript?.trim();
    if (!_isMemorizationVisible ||
        !provider.isMemorizationActive ||
        transcript == null ||
        transcript.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(kSizeXL, 0, kSizeXL, kSizeM),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: kSizeL,
          vertical: kSizeM,
        ),
        decoration: BoxDecoration(
          color: AppColors.black3,
          borderRadius: BorderRadius.circular(kSizeM),
        ),
        child: Text(
          transcript,
          textAlign: TextAlign.center,
          textDirection: TextDirection.rtl,
          style: context.theme.textTheme.bodyLarge?.copyWith(
            color: AppColors.grey,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }

  /// Switch [translation] or [reading]
  Widget get buildTranslationOrReadingSwitch {
    return Visibility(
      visible: !context
          .watch<SurahDetailsProvider>()
          .readingSettings
          .isReadingMode,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: kSizeXXL,
          horizontal: kSizeXL,
        ),
        child: TranslationReadingSegmentedButton(
          initialIndex: context
              .watch<QuranProvider>()
              .localSetting
              .quranType
              .index,
          onValueChanged: context.read<SurahDetailsProvider>().changeQuranType,
        ),
      ),
    );
  }

  /// Switch toggles
  /// [EQuranType.translation] and [EQuranType.reading]
  Widget get buildTranslationOrReading {
    return FadeIndexedStack(
      index: context.watch<QuranProvider>().localSetting.quranType.index,
      children: const [TranslationScreen(), ReadingScreen()],
    );
  }
}
