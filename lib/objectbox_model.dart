import 'dart:typed_data';

// Simple data class used by the example. ObjectBox annotations removed so the
// example can run without the objectbox dependency. Replace with @Entity and
// @Property when enabling ObjectBox in your project.
class PdfChunk {
  int id;
  String text;
  int pageNumber;
  Uint8List embedding;

  PdfChunk({
    this.id = 0,
    required this.text,
    required this.pageNumber,
    required this.embedding,
  });
}

Uint8List doublesToBytes(List<double> input) {
  final byteData = ByteData(input.length * 8);
  for (int i = 0; i < input.length; i++) {
    byteData.setFloat64(i * 8, input[i], Endian.little);
  }
  return byteData.buffer.asUint8List();
}

List<double> bytesToDoubles(Uint8List bytes) {
  final byteData = ByteData.sublistView(bytes);
  final result = <double>[];
  for (int i = 0; i < bytes.length ~/ 8; i++) {
    result.add(byteData.getFloat64(i * 8, Endian.little));
  }
  return result;
}
