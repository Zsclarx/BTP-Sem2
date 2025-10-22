import 'dart:math';

double cosineSimilarity(List<double> a, List<double> b) {
  if (a.isEmpty || b.isEmpty) return 0.0;
  final len = min(a.length, b.length);
  double dot = 0, normA = 0, normB = 0;
  for (int i = 0; i < len; i++) {
    dot += a[i] * b[i];
    normA += a[i] * a[i];
    normB += b[i] * b[i];
  }
  final denom = sqrt(normA) * sqrt(normB);
  if (denom == 0) return 0.0;
  return dot / denom;
}
