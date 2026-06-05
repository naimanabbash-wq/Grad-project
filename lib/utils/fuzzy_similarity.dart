import 'arabic_normalization.dart';

class FuzzySimilarity {
  FuzzySimilarity._();

  /// Returns normalized similarity in [0, 1], where 1 means exact match.
  static double score(String left, String right) {
    final normalizedLeft = ArabicNormalization.normalize(left);
    final normalizedRight = ArabicNormalization.normalize(right);

    if (normalizedLeft.isEmpty && normalizedRight.isEmpty) return 1;
    if (normalizedLeft.isEmpty || normalizedRight.isEmpty) return 0;

    final distance = _levenshteinDistance(normalizedLeft, normalizedRight);
    final maxLength = normalizedLeft.length > normalizedRight.length
        ? normalizedLeft.length
        : normalizedRight.length;
    if (maxLength == 0) return 1;
    final similarity = 1 - (distance / maxLength);
    return similarity.clamp(0, 1);
  }

  static bool isMatch(String left, String right, {double threshold = 0.65}) {
    return score(left, right) >= threshold;
  }

  static int _levenshteinDistance(String source, String target) {
    if (source == target) return 0;
    if (source.isEmpty) return target.length;
    if (target.isEmpty) return source.length;

    final previousRow = List<int>.generate(target.length + 1, (index) => index);
    final currentRow = List<int>.filled(target.length + 1, 0);

    for (var i = 1; i <= source.length; i++) {
      currentRow[0] = i;
      final sourceChar = source.codeUnitAt(i - 1);
      for (var j = 1; j <= target.length; j++) {
        final cost = sourceChar == target.codeUnitAt(j - 1) ? 0 : 1;
        final deletion = previousRow[j] + 1;
        final insertion = currentRow[j - 1] + 1;
        final substitution = previousRow[j - 1] + cost;
        currentRow[j] = _min3(deletion, insertion, substitution);
      }
      for (var j = 0; j <= target.length; j++) {
        previousRow[j] = currentRow[j];
      }
    }

    return previousRow[target.length];
  }

  static int _min3(int a, int b, int c) {
    var min = a;
    if (b < min) min = b;
    if (c < min) min = c;
    return min;
  }
}
