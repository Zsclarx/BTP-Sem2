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
