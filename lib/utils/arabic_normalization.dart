class ArabicNormalization {
  ArabicNormalization._();

  static final RegExp _diacritics = RegExp(
    r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED]',
  );
  static final RegExp _tatweel = RegExp(r'[\u0640]');
  static final RegExp _punctuationAndSymbols = RegExp(
    r'[^\u0621-\u063A\u0641-\u064A0-9\s]',
  );
  static final RegExp _multiSpace = RegExp(r'\s+');

  /// Normalizes Arabic text for fuzzy ayah-level matching.
  static String normalize(String input) {
    if (input.isEmpty) return '';
    var value = input;

    value = value
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ٱ', 'ا')
        .replaceAll('ٰ', 'ا')
        .replaceAll('ؤ', 'و')
        .replaceAll('ئ', 'ي')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه');

    value = value.replaceAll(_diacritics, '');
    value = value.replaceAll(_tatweel, '');
    value = value.replaceAll(_punctuationAndSymbols, ' ');
    value = value.replaceAll(_multiSpace, ' ').trim();

    return value;
  }
}
