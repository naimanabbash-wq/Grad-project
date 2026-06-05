import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../constants/padding.dart';
import '../../providers/quran_provider.dart';
import '../../providers/surah_details_provider.dart';
import '../../widgets/bars/reading_page_bottom_bar.dart';
import '../../widgets/quran/quran_page_widget.dart';

class ReadingScreen extends StatefulWidget {
  const ReadingScreen({Key? key}) : super(key: key);

  @override
  State<ReadingScreen> createState() => _ReadingScreenState();
}

class _ReadingScreenState extends State<ReadingScreen> {
  /// Scroll Controller for Verse List
  final ItemScrollController itemScrollController = ItemScrollController();

  /// Item position listener of Verse list
  final ItemPositionsListener itemPositionsListener =
      ItemPositionsListener.create();
  int? _lastHandledMemorizationScrollTarget;
  SurahDetailsProvider? _surahDetailsProvider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
      _surahDetailsProvider = context.read<SurahDetailsProvider>();
      itemScrollController.jumpTo(
        index: context.read<SurahDetailsProvider>().jumpToMushafPageListIndex,
      );
      itemPositionsListener.itemPositions.addListener(scrollListener);
      _surahDetailsProvider?.addListener(_memorizationScrollListener);
    });
  }

  /// Scroll Listener
  void scrollListener() {
    if (itemPositionsListener.itemPositions.value.isEmpty) return;
    var first = itemPositionsListener.itemPositions.value.first.index;
    var last = itemPositionsListener.itemPositions.value.last.index;
    var index = first <= last ? first : last;
    context.read<SurahDetailsProvider>().listenToReadingScreenList(index);
  }

  void _memorizationScrollListener() {
    if (!mounted) return;
    final provider = context.read<SurahDetailsProvider>();
    final targetIndex = provider.memorizationScrollTargetIndex;
    if (targetIndex == null ||
        targetIndex == _lastHandledMemorizationScrollTarget)
      return;
    _lastHandledMemorizationScrollTarget = targetIndex;

    void performScroll() {
      if (!mounted || !itemScrollController.isAttached) return;
      itemScrollController.scrollTo(
        index: targetIndex,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeInOut,
      );
      provider.clearMemorizationScrollTarget();
    }

    if (!itemScrollController.isAttached) {
      WidgetsBinding.instance.addPostFrameCallback((_) => performScroll());
      return;
    }
    performScroll();
  }

  @override
  void dispose() {
    itemPositionsListener.itemPositions.removeListener(scrollListener);
    _surahDetailsProvider?.removeListener(_memorizationScrollListener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ScrollablePositionedList.separated(
        itemCount: context.watch<SurahDetailsProvider>().mushafPageList.length,
        itemScrollController: itemScrollController,
        itemPositionsListener: itemPositionsListener,
        padding: const EdgeInsets.symmetric(horizontal: kSizeXXL),
        physics: const ClampingScrollPhysics(),
        itemBuilder: (context, index) {
          var versesOfPage = context
              .watch<SurahDetailsProvider>()
              .mushafPageList[index];
          return Column(
            children: [
              QuranPageWidget(
                versesOfPage: versesOfPage,
                layoutOptions: context
                    .watch<QuranProvider>()
                    .localSetting
                    .layoutOptions,
                fontTypeArabic: context
                    .watch<QuranProvider>()
                    .localSetting
                    .fontTypeArabic,
                textScaleFactor: context
                    .watch<QuranProvider>()
                    .localSetting
                    .textScaleFactor,
                onTap: context.read<SurahDetailsProvider>().changeReadingMode,
                surahDetailsPageTheme: context
                    .watch<QuranProvider>()
                    .surahDetailsPageThemeColor,
                highlightedVerseKey:
                    context
                            .watch<SurahDetailsProvider>()
                            .currentPageSequenceIndex ==
                        index
                    ? context.watch<SurahDetailsProvider>().expectedVerseKey
                    : null,
              ),
              Visibility(
                visible:
                    index ==
                    context.read<SurahDetailsProvider>().mushafPageList.length -
                        1,
                child: const ReadingPageBottomBar(),
              ),
            ],
          );
        },
        separatorBuilder: (context, index) => const SizedBox(height: kSizeXL),
      ),
    );
  }
}
