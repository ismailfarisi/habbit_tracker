import 'dart:math';
import 'dart:typed_data';
import 'memory_weights.dart';

/// Compact latent semantic analysis. Unknown vocabulary is left to exact
/// search rather than manufacturing a vector for an unrelated query.
class LocalEncoder {
  static final _terms = <String, List<int>>{
    for (final doc in memoryTopics)
      for (final term in doc.split(' '))
        term: [
          for (final (j, row) in memoryTopics.indexed)
            if (row.split(' ').contains(term)) j,
        ],
  };

  static final _words = RegExp(r'[\p{L}\p{N}]+', unicode: true);
  static final _marks = RegExp(r'[\u0640\u064B-\u065F\u0670]');
  static final _alef = RegExp('[أإآ]');
  static Float32List encode(String text) {
    final vector = Float32List(memoryProjection.first.length);
    final tokens = _words
        .allMatches(
          text.toLowerCase().replaceAll(_marks, '').replaceAll(_alef, 'ا'),
        )
        .take(256)
        .map((m) => m[0]!)
        .toSet();
    for (final token in tokens) {
      final topics = _terms[token];
      if (topics == null) continue;
      final w = 1.0 / topics.length;
      for (final topic in topics) {
        final row = memoryProjection[topic];
        for (var i = 0; i < row.length; i++) {
          vector[i] += row[i] * w;
        }
      }
    }
    final length = sqrt(vector.fold<double>(0, (s, x) => s + x * x));
    if (length > 0) {
      for (var i = 0; i < vector.length; i++) {
        vector[i] /= length;
      }
    }
    return vector;
  }

  static double cosine(Float32List a, Float32List b) {
    if (a.length != b.length) return 0;
    double result = 0;
    for (var i = 0; i < a.length; i++) {
      result += a[i] * b[i];
    }
    return result;
  }
}
