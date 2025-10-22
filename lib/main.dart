import 'dart:async';
import 'package:flutter/material.dart';
import 'dart:math';
import 'package:file_selector/file_selector.dart';
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';

import 'pdf_indexer.dart';
import 'embedder_native.dart';
import 'storage.dart';
import 'pdf_viewer_page.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return const MaterialApp(home: HomePage());
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String? _pdfPath;
  bool _indexing = false;
  final List<StorageChunkResult> _results = [];
  final List<String> _logs = [];
  int _totalChunks = 0;
  int _processedChunks = 0;

  void _appendLog(String s) {
    final t = '${DateTime.now().toIso8601String()} $s';
    _logs.add(t);
    if (_logs.length > 500) _logs.removeAt(0);
    debugPrint(t);
    setState(() {});
  }

  String _preview(List<double> a, int n) {
    return a.take(n).map((v) => v.toStringAsFixed(5)).join(', ');
  }

  Future<void> pickAndIndex() async {
    final XTypeGroup typeGroup = XTypeGroup(label: 'pdf', extensions: ['pdf']);
    final file = await openFile(acceptedTypeGroups: [typeGroup]);
    if (file == null) return;
    final path = file.path;

    setState(() {
      _pdfPath = path;
      _indexing = true;
      _logs.clear();
      _totalChunks = 0;
      _processedChunks = 0;
    });

    try {
      _appendLog('Starting extraction for $path');
      final pages = await PdfIndexer.extractPages(path);
      _appendLog('Extracted ${pages.length} pages');

      final allChunks = <Map<String, dynamic>>[];
      for (var p = 0; p < pages.length; p++) {
        final chunks = PdfIndexer.chunkDocument([pages[p]], chunkSize: 175, overlap: 25);
        for (var c in chunks) {
          allChunks.add({'page': p + 1, 'text': c['text'] as String});
        }
      }

      _totalChunks = allChunks.length;
      _appendLog('Found $_totalChunks chunks');
      await Storage.clearAll();

      for (var i = 0; i < allChunks.length; i++) {
        final item = allChunks[i];
        final text = item['text'] as String;
        final page = item['page'] as int;
        _appendLog('Chunk ${i + 1}/$_totalChunks page=$page len=${text.length} snippet="${_safeSnippet(text)}"');
        try {
          final embedding = await EmbedderNative.embed(text);
          _appendLog('Embedding produced len=${embedding.length} preview=[${_preview(embedding, 6)}]');
          await Storage.insertChunk(text, page, embedding, path);
        } catch (e, st) {
          _appendLog('Embedding error for chunk ${i + 1}: $e');
          debugPrint('Embedding error: $e\n$st');
        }
        _processedChunks = i + 1;
        setState(() {});
      }

      _appendLog('Indexing complete');
    } catch (e, st) {
      _appendLog('Indexing failed: $e');
      debugPrint('Indexing failed: $e\n$st');
    } finally {
      setState(() {
        _indexing = false;
      });
    }
  }

  String _safeSnippet(String s, [int max = 120]) {
    final cleaned = s.replaceAll(RegExp(r'[^\\x20-\\x7E\\n\\r]'), ' ');
    final oneLine = cleaned.replaceAll(RegExp(r'\\s+'), ' ').trim();
    if (oneLine.length <= max) return oneLine;
    return oneLine.substring(0, max) + '…';
  }

  static double _cosine(List<double> a, List<double> b) {
    if (a.isEmpty || b.isEmpty) return 0.0;
    final n = a.length < b.length ? a.length : b.length;
    double dot = 0, na = 0, nb = 0;
    for (var i = 0; i < n; i++) {
      dot += a[i] * b[i];
      na += a[i] * a[i];
      nb += b[i] * b[i];
    }
    final denom = (na == 0 || nb == 0) ? 1.0 : (sqrt(na) * sqrt(nb));
    return denom == 0 ? 0.0 : dot / denom;
  }

  Future<void> doSearch(String q) async {
    if (_indexing) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Indexing in progress — wait until complete')));
      return;
    }
    _appendLog('Searching for: ${_safeSnippet(q, 60)}');
    final qemb = await EmbedderNative.embed(q);
    final all = await Storage.getAllChunks();
    final scored = <Map<String, dynamic>>[];
    for (var c in all) {
      final score = _cosine(qemb, c.embedding);
      scored.add({'rec': c, 'score': score});
    }
    scored.sort((a, b) => (b['score'] as double).compareTo(a['score'] as double));
    final top = scored.take(10).map((s) => StorageChunkResult(record: s['rec'] as dynamic, score: s['score'] as double)).toList();
    setState(() {
      _results.clear();
      _results.addAll(top);
    });
    _appendLog('Search complete — ${top.length} results');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('PDF Semantic Search')),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            Row(children: [
              ElevatedButton(onPressed: pickAndIndex, child: const Text('Pick & Index PDF')),
              const SizedBox(width: 12),
              if (_indexing) Row(children: const [CircularProgressIndicator(), SizedBox(width: 8), Text('Indexing...')]),
              if (!_indexing && _totalChunks > 0) Text('$_processedChunks / $_totalChunks processed'),
            ]),
            const SizedBox(height: 12),
            Text('Indexed PDF: ${_pdfPath ?? 'None'}', overflow: TextOverflow.ellipsis),
            const SizedBox(height: 12),
            TextField(
              enabled: !_indexing && _pdfPath != null,
              decoration: const InputDecoration(labelText: 'Query', border: OutlineInputBorder()),
              onSubmitted: doSearch,
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.builder(
                itemCount: _results.length,
                itemBuilder: (context, i) {
                  final r = _results[i];
                  final snippet = (r.record.text as String);
                  final display = snippet.length > 80 ? snippet.substring(0, 80) + '…' : snippet;
                  return ListTile(
                    title: Text('Page ${r.record.page}: $display'),
                    subtitle: Text('Score: ${r.score.toStringAsFixed(4)}'),
                    onTap: () {
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => PdfViewerPage(path: r.record.pdfPath, initialPage: r.record.page - 1)));
                    },
                  );
                },
              ),
            ),
            const Divider(),
            ExpansionTile(
              title: const Text('Debug log (latest)'),
              children: [
                SizedBox(height: 160, child: SingleChildScrollView(child: Text(_logs.reversed.join('\n')))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class StorageChunkResult {
  final dynamic record;
  final double score;
  StorageChunkResult({required this.record, required this.score});
}
