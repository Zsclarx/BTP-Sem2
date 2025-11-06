import 'package:flutter/services.dart';

class EmbedderNative {
  static const _channel = MethodChannel('pdf_semantic_app/embedder');

  /// Generate embeddings for a given text using native Android TFLite implementation.
  static Future<List<double>> embed(String text) async {
    final result = await _channel.invokeMethod('embed', {'text': text});
    if (result == null) return [];
    final list = result as List<dynamic>;
    return list.map((e) => (e as num).toDouble()).toList();
  }

  /// Tokenize text using native tokenizer (debug)
  /// Returns a map with keys: 'tokens' -> List<String>, 'ids' -> List<int>
  static Future<Map<String, dynamic>> tokenize(String text) async {
    final result = await _channel.invokeMethod('tokenize', {'text': text});
    if (result == null) return {};
    final map = Map<String, dynamic>.from(result as Map);
    final tokens = (map['tokens'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? <String>[];
    final ids = (map['ids'] as List<dynamic>?)?.map((e) => (e as num).toInt()).toList() ?? <int>[];
    return {'tokens': tokens, 'ids': ids};
  }

  /// Compare similarity between two texts using native embedding + cosine
  static Future<double> compare(String a, String b) async {
    final result = await _channel.invokeMethod('compare', {'a': a, 'b': b});
    if (result == null) return 0.0;
    if (result is num) return result.toDouble();
    if (result is Map && result['similarity'] is num) {
      return (result['similarity'] as num).toDouble();
    }
    throw PlatformException(code: 'INVALID_RESULT', message: 'Unexpected compare result from native code');
  }
}
