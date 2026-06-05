import 'package:flutter_test/flutter_test.dart';
import 'package:quran/utils/arabic_normalization.dart';
import 'package:quran/utils/fuzzy_similarity.dart';

void main() {
  group('ArabicNormalization', () {
    test('treats diacritics and non-diacritics equally', () {
      final withDiacritics = "ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَٰلَمِينَ";
      final plain = "الحمد لله رب العالمين";

      expect(
        ArabicNormalization.normalize(withDiacritics),
        ArabicNormalization.normalize(plain),
      );
    });

    test('normalizes alef and hamza variants', () {
      final variant = "إِنَّ ٱللَّهَ عَلَىٰ كُلِّ شَيْءٍ قَدِيرٌ";
      final normalized = ArabicNormalization.normalize(variant);

      expect(normalized.contains('إ'), isFalse);
      expect(normalized.contains('ٱ'), isFalse);
      expect(normalized.contains('أ'), isFalse);
      expect(normalized.contains('آ'), isFalse);
    });

    test('removes punctuation and tatweel', () {
      final input = "قَـالَ: (الحَقُّ)، وَالْبَيَانُ!";
      final normalized = ArabicNormalization.normalize(input);

      expect(normalized.contains('ـ'), isFalse);
      expect(normalized.contains('('), isFalse);
      expect(normalized.contains(')'), isFalse);
      expect(normalized.contains(':'), isFalse);
      expect(normalized.contains('!'), isFalse);
    });
  });

  group('FuzzySimilarity', () {
    test('passes matching text at threshold boundary', () {
      const source = "الحمد لله رب العالمين";
      const close = "الحمد لله رب العلمين";
      final similarity = FuzzySimilarity.score(source, close);

      expect(similarity, greaterThanOrEqualTo(0.65));
      expect(FuzzySimilarity.isMatch(source, close, threshold: 0.65), isTrue);
    });

    test('fails clearly different text', () {
      const source = "الحمد لله رب العالمين";
      const different = "تبت يدا ابي لهب وتب";
      final similarity = FuzzySimilarity.score(source, different);

      expect(similarity, lessThan(0.65));
      expect(
        FuzzySimilarity.isMatch(source, different, threshold: 0.65),
        isFalse,
      );
    });
  });
}
