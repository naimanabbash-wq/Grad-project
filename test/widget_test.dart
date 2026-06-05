import 'package:flutter_test/flutter_test.dart';
import 'package:quran/constants/fonts.dart';

void main() {
  test('Arabic font resolver returns configured font names', () {
    expect(Fonts.getArabicFont('Uthmanic Bold'), Fonts.uthmanicBold);
    expect(Fonts.getArabicFont('Quran Font'), Fonts.quranFont);
    expect(Fonts.getArabicFont('unknown'), Fonts.uthmanic);
  });
}
