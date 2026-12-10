/// Turkish-aware string normalization helpers.
class TurkishTextUtils {
  TurkishTextUtils._();

  /// Turkish-aware 1-to-1 character lowercasing so `'İstanbul'` matches
  /// `'istanbul'` and `'Işık'` / `'IĞDIR'` match `'ışık'` / `'ığdır'`
  /// without shifting character offsets.
  static String toLowerCase(String input) {
    if (input.isEmpty) return input;
    final buffer = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (ch == 'İ') {
        buffer.write('i');
      } else if (ch == 'I') {
        buffer.write('ı');
      } else {
        buffer.write(ch.toLowerCase());
      }
    }
    return buffer.toString();
  }
}
