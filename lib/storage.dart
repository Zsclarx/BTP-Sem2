import 'dart:typed_data';

import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

class ChunkRecord {
  final int id;
  final String text;
  final int page;
  final List<double> embedding;
  final String pdfPath;

  ChunkRecord({required this.id, required this.text, required this.page, required this.embedding, required this.pdfPath});
}

class Storage {
  static Database? _db;

  static Future<Database> _open() async {
    if (_db != null) return _db!;
    final doc = await getApplicationDocumentsDirectory();
    final dbPath = join(doc.path, 'embeddings.db');
    _db = await openDatabase(dbPath, version: 1, onCreate: (db, v) async {
      await db.execute('''
        CREATE TABLE chunks (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          text TEXT NOT NULL,
          page INTEGER NOT NULL,
          embedding BLOB NOT NULL,
          pdfPath TEXT NOT NULL
        )
      ''');
    });
    return _db!;
  }

  static Uint8List _doublesToBytes(List<double> values) {
    final b = ByteData(values.length * 8);
    for (var i = 0; i < values.length; i++) {
      b.setFloat64(i * 8, values[i], Endian.little);
    }
    return b.buffer.asUint8List();
  }

  static List<double> _bytesToDoubles(Uint8List bytes) {
    final bd = ByteData.sublistView(bytes);
    final res = <double>[];
    for (var i = 0; i < bytes.length ~/ 8; i++) {
      res.add(bd.getFloat64(i * 8, Endian.little));
    }
    return res;
  }

  static Future<void> insertChunk(String text, int page, List<double> embedding, String pdfPath) async {
    final db = await _open();
    final id = await db.insert('chunks', {
      'text': text,
      'page': page,
      'embedding': _doublesToBytes(embedding),
      'pdfPath': pdfPath,
    });
    // Log a short preview for debugging
    final preview = embedding.take(6).map((v) => v.toStringAsFixed(5)).join(', ');
    final wordCount = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    print('[STORAGE] inserted id=$id page=$page chars=${text.length} words=$wordCount preview=[$preview]');
  }

  static Future<List<ChunkRecord>> getAllChunks() async {
    final db = await _open();
    final rows = await db.query('chunks');
    final out = rows.map((r) => ChunkRecord(
      id: r['id'] as int,
      text: r['text'] as String,
      page: r['page'] as int,
      embedding: _bytesToDoubles(r['embedding'] as Uint8List),
      pdfPath: r['pdfPath'] as String,
    )).toList();
    print('[STORAGE] loaded ${out.length} chunks');
    return out;
  }

  static Future<void> clearAll() async {
    final db = await _open();
    await db.delete('chunks');
  }
}
