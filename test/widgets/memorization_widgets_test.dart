import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran/constants/constants.dart';
import 'package:quran/l10n/app_localizations.dart';
import 'package:quran/models/surah_model.dart';
import 'package:quran/models/verse_model.dart';
import 'package:quran/widgets/app_bars/secondary_app_bar.dart';
import 'package:quran/widgets/quran/quran_page_widget.dart';

void main() {
  group('SecondaryAppBar memorization UI', () {
    testWidgets('shows mic toggle and status chip when configured', (
      WidgetTester tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            appBar: SecondaryAppBar(
              title: 'Al-Fatiha',
              subTitle: 'Page 1',
              onTapBookmark: (_) {},
              onTapSound: (_) {},
              onTapMemorization: () {
                tapped = true;
              },
              memorizationStatus: 'listening',
              isMemorizationActive: false,
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);
      expect(find.text('listening'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.mic_none_rounded));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('hides mic controls when not configured', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            appBar: SecondaryAppBar(
              title: 'Al-Fatiha',
              subTitle: 'Page 1',
              onTapBookmark: (_) {},
              onTapSound: (_) {},
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.mic_none_rounded), findsNothing);
      expect(find.byIcon(Icons.mic), findsNothing);
    });
  });

  group('QuranPageWidget highlight', () {
    testWidgets('applies highlight for highlightedVerseKey', (
      WidgetTester tester,
    ) async {
      final verse1 = VerseModel(
        verseKey: '1:1',
        verseNumber: 1,
        pageNumber: 1,
        juzNumber: 1,
        hizbNumber: 1,
        text: 'بسم الله الرحمن الرحيم',
      );
      final verse2 = VerseModel(
        verseKey: '1:2',
        verseNumber: 2,
        pageNumber: 1,
        juzNumber: 1,
        hizbNumber: 1,
        text: 'الحمد لله رب العالمين',
      );
      final surah = SurahModel(id: 1, nameSimple: 'Al-Fatiha')
        ..verses = [verse1, verse2];

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: QuranPageWidget(
              versesOfPage: [surah],
              fontTypeArabic: Fonts.uthmanic,
              layoutOptions: ELayoutOptions.right,
              surahDetailsPageTheme: AppColors.mushafColors.first,
              highlightedVerseKey: '1:2',
              showBasmalaTitle: false,
            ),
          ),
        ),
      );

      final richTextFinder = find.byWidgetPredicate((widget) {
        if (widget is! RichText) return false;
        final textSpan = widget.text;
        return textSpan is TextSpan &&
            _flattenSpans(
              textSpan,
            ).any((span) => (span.text ?? '').contains('الحمد'));
      });
      expect(richTextFinder, findsOneWidget);
      final richText = tester.widget<RichText>(richTextFinder);
      final rootSpan = richText.text as TextSpan;
      final flattened = _flattenSpans(rootSpan);

      final highlighted = flattened.where((span) {
        final text = span.text ?? '';
        return text.contains('الحمد') && span.style?.backgroundColor != null;
      });

      expect(highlighted.isNotEmpty, isTrue);
    });
  });
}

List<TextSpan> _flattenSpans(TextSpan span) {
  final list = <TextSpan>[span];
  for (final child in span.children ?? const <InlineSpan>[]) {
    if (child is TextSpan) {
      list.addAll(_flattenSpans(child));
    }
  }
  return list;
}
