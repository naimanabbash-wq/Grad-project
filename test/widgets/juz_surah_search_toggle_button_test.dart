import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran/constants/enums.dart';
import 'package:quran/l10n/app_localizations.dart';
import 'package:quran/widgets/buttons/juz_surah_search_toggle_button.dart';

void main() {
  testWidgets(
    'does not throw when MediaQuery width is zero during warm-up frame',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery(
            data: const MediaQueryData(size: Size(0, 0)),
            child: Scaffold(
              body: JuzSurahSearchToggleButton(
                toggleListType: EJuzSurahToggleOptions.juz,
                onChanged: (_) {},
                toggleSearchButtonIndex: 0,
                onTapSearchButton: (_) {},
              ),
            ),
          ),
        ),
      );

      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(
        JuzSurahSearchToggleButton.resolveControlWidthForTest(0),
        280,
      );
      expect(
        JuzSurahSearchToggleButton.resolveControlWidthForTest(400),
        closeTo(332, 0.01),
      );
    },
  );
}
