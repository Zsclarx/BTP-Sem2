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

  Future<void> pickAndIndex() async {
    if (_indexing) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Indexing already in progress')));
      return;
    }

    try {
      // Let the user pick a PDF file
      final typeGroup = XTypeGroup(label: 'pdf', extensions: ['pdf']);
      final file = await openFile(acceptedTypeGroups: [typeGroup]);
      if (file == null || file.path.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No file selected')));
        return;
      }

      setState(() {
        _indexing = true;
        _pdfPath = file.path;
        _results.clear();
        _logs.clear();
        _totalChunks = 0;
        _processedChunks = 0;
      });

  _appendLog('Picked PDF: ${file.name} at ${file.path}');
  _appendLog('Chunking settings: chunkSize=100 overlap=5 (words)');

      // Extract pages and chunk the document
      final pages = await PdfIndexer.extractPages(file.path);
      final chunks = PdfIndexer.chunkDocument(pages);
      _appendLog('Document chunked into ${chunks.length} chunks across ${pages.length} pages');

      // Store total and iterate
      setState(() {
        _totalChunks = chunks.length;
      });

      await Storage.clearAll();

      for (var i = 0; i < chunks.length; i++) {
        final c = chunks[i];
        final text = c['text'] as String;
        final pagesList = c['pages'] as List<int>;
        final page = pagesList.isNotEmpty ? pagesList.first : 1;
        try {
          final emb = await EmbedderNative.embed(text);
          await Storage.insertChunk(text, page, emb, file.path);
          _appendLog('Indexed chunk ${i + 1}/${chunks.length} page=$page len=${text.length} embLen=${emb.length}');
        } catch (e, st) {
          _appendLog('Failed to embed/insert chunk ${i + 1}: $e');
          debugPrint('Chunk embed error: $e\n$st');
        }
        setState(() {
          _processedChunks = i + 1;
        });
      }

      _appendLog('Indexing complete — inserted ${chunks.length} chunks');
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Indexing complete')));
      // Show an on-screen diagnostics summary so users can verify chunking immediately
      try {
        final stored = await Storage.getAllChunks();
        final wordCounts = stored.map((c) => c.embedding.isNotEmpty ? c.text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length : 0).toList();
        final totalChunks = stored.length;
        final minWords = wordCounts.isEmpty ? 0 : wordCounts.reduce((a, b) => a < b ? a : b);
        final maxWords = wordCounts.isEmpty ? 0 : wordCounts.reduce((a, b) => a > b ? a : b);
        final avgWords = wordCounts.isEmpty ? 0 : (wordCounts.reduce((a, b) => a + b) / wordCounts.length).round();
        final buf = StringBuffer();
        buf.writeln('Indexed PDF: ${file.name}');
        buf.writeln('Chunks: $totalChunks  minWords=$minWords  avgWords=$avgWords  maxWords=$maxWords');
        buf.writeln('\nFirst ${totalChunks < 10 ? totalChunks : 10} chunks:');
        for (var i = 0; i < stored.length && i < 10; i++) {
          final c = stored[i];
          final wc = c.text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
          final snippet = c.text.replaceAll(RegExp(r'\s+'), ' ').trim();
          buf.writeln('Page ${c.page} words=$wc snippet="${snippet.length > 180 ? snippet.substring(0, 180) + '…' : snippet}"');
        }
        showDialog(context: context, builder: (_) => AlertDialog(title: const Text('Index Diagnostics'), content: SizedBox(width: 600, height: 420, child: SingleChildScrollView(child: Text(buf.toString()))), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))]));
      } catch (e, st) {
        _appendLog('Diagnostics generation failed: $e');
        debugPrint('Diagnostics error: $e\n$st');
      }
    } catch (e, st) {
      _appendLog('Pick & Index failed: $e');
      debugPrint('pickAndIndex error: $e\n$st');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Indexing failed: $e')));
    } finally {
      setState(() {
        _indexing = false;
      });
    }
  }

  String _safeSnippet(String s, [int max = 120]) {
    final cleaned = s.replaceAll(RegExp(r'[^\x20-\x7E\n\r]'), ' ');
    final oneLine = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (oneLine.length <= max) return oneLine;
    return oneLine.substring(0, max) + '…';
  }

  String _preview(List<double> a, int n) {
    return a.take(n).map((v) => v.toStringAsFixed(5)).join(', ');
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

  Future<void> _runHardcodedTest() async {
    if (_indexing) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Indexing in progress — wait until complete')));
      return;
    }
    _appendLog('Running hardcoded embedding test');

    // Hardcoded chunks with two clear topics: pets vs installation/quantum
    final hardcoded = <Map<String, dynamic>>[
      {'page': 1, 'text': 'The cat sat on the mat. It was a sunny day and the cat purred.'},
      {'page': 2, 'text': 'My dog loves to play fetch. Dogs need walks and training.'},
      {'page': 3, 'text': 'To install the package, run: flutter pub get and then flutter run.'},
      {'page': 4, 'text': 'Quantum mechanics studies particles, wavefunctions, and probabilities.'},
      {'page': 5, 'text': 'Caring for a cat includes feeding, grooming, and regular vet checkups.'},
      {'page': 6, 'text': 'Installation requires a working internet connection and correct SDK versions.'},
    ];

    await Storage.clearAll();
    _appendLog('Cleared storage — inserting ${hardcoded.length} test chunks');

    for (var i = 0; i < hardcoded.length; i++) {
      final item = hardcoded[i];
      final text = item['text'] as String;
      final page = item['page'] as int;
      try {
        final emb = await EmbedderNative.embed(text);
        await Storage.insertChunk(text, page, emb, 'hardcoded://test');
        _appendLog('Inserted test chunk page=$page len=${text.length} embLen=${emb.length}');
      } catch (e, st) {
        _appendLog('Embedding failed for hardcoded chunk page=$page: $e');
        debugPrint('Hardcoded embed error: $e\n$st');
      }
    }

    // Define a query where we expect pet-related chunks to rank highest
    final query = 'How do I take care of my cat?';
    _appendLog('Running test query: $query');
    final qemb = await EmbedderNative.embed(query);
    final all = await Storage.getAllChunks();
    final scored = <Map<String, dynamic>>[];
    for (var c in all) {
      final score = _cosine(qemb, c.embedding);
      scored.add({'rec': c, 'score': score});
    }
    scored.sort((a, b) => (b['score'] as double).compareTo(a['score'] as double));

    final buf = StringBuffer();
    buf.writeln('Hardcoded test results for query: "$query"');
    buf.writeln('Expected: pages 1 and 5 (cat care) to rank highest.');
    buf.writeln('\nStored-based Top results:');
    for (var i = 0; i < scored.length; i++) {
      final s = scored[i];
      final rec = s['rec'];
      final score = s['score'] as double;
      final t = (rec.text as String).replaceAll(RegExp(r'\s+'), ' ').trim();
      buf.writeln('${i + 1}. Page ${rec.page} — score=${score.toStringAsFixed(4)} — ${t.length > 120 ? t.substring(0, 120) + "…" : t}');
    }

    // Recompute embeddings live for each stored chunk and compare to stored embedding
    final liveEmbeddings = <List<double>>[];
    final storedVsLiveSims = <double>[];
    for (var i = 0; i < all.length; i++) {
      final rec = all[i];
      try {
        final live = await EmbedderNative.embed(rec.text);
        liveEmbeddings.add(live);
        final sim = _cosine(rec.embedding, live);
        storedVsLiveSims.add(sim);
      } catch (e, st) {
        liveEmbeddings.add(<double>[]);
        storedVsLiveSims.add(0.0);
        _appendLog('Re-embed failed for id=${rec.id} page=${rec.page}: $e');
        debugPrint('Re-embed error: $e\n$st');
      }
    }

    double svlMean = 0.0;
    double svlMin = storedVsLiveSims.isEmpty ? 0.0 : storedVsLiveSims.first;
    double svlMax = storedVsLiveSims.isEmpty ? 0.0 : storedVsLiveSims.first;
    for (var v in storedVsLiveSims) {
      svlMean += v;
      if (v < svlMin) svlMin = v;
      if (v > svlMax) svlMax = v;
    }
    svlMean = storedVsLiveSims.isEmpty ? 0.0 : svlMean / storedVsLiveSims.length;

    buf.writeln('\nStored vs Live embedding similarity: min=${svlMin.toStringAsFixed(4)} mean=${svlMean.toStringAsFixed(4)} max=${svlMax.toStringAsFixed(4)}');

    // Compute live-based ranking (query vs live embeddings)
    final liveScored = <Map<String, dynamic>>[];
    for (var i = 0; i < all.length; i++) {
      final rec = all[i];
      final live = liveEmbeddings[i];
      final score = live.isEmpty ? 0.0 : _cosine(qemb, live);
      liveScored.add({'rec': rec, 'score': score});
    }
    liveScored.sort((a, b) => (b['score'] as double).compareTo(a['score'] as double));

    buf.writeln('\nLive-based Top results:');
    for (var i = 0; i < liveScored.length; i++) {
      final s = liveScored[i];
      final rec = s['rec'];
      final score = s['score'] as double;
      final t = (rec.text as String).replaceAll(RegExp(r'\s+'), ' ').trim();
      buf.writeln('${i + 1}. Page ${rec.page} — score=${score.toStringAsFixed(4)} — ${t.length > 120 ? t.substring(0, 120) + "…" : t}');
    }

    buf.writeln('\nPer-chunk stored vs live similarity (first 6):');
    for (var i = 0; i < all.length && i < 6; i++) {
      final rec = all[i];
      buf.writeln('Page ${rec.page}: sim=${storedVsLiveSims[i].toStringAsFixed(4)}');
      final sp = rec.embedding.take(6).map((v) => v.toStringAsFixed(5)).join(', ');
      final lp = liveEmbeddings[i].isEmpty ? 'N/A' : liveEmbeddings[i].take(6).map((v) => v.toStringAsFixed(5)).join(', ');
      buf.writeln('  stored_preview=[$sp]');
      buf.writeln('  live_preview=[$lp]');
    }

    // Tokenization debug: get tokens/ids from native tokenizer for the query and each chunk
    buf.writeln('\nTokenization (native)');
    try {
      final qtok = await EmbedderNative.tokenize(query);
      buf.writeln('Query tokens: ${qtok['tokens']}');
      buf.writeln('Query ids: ${qtok['ids']}');
    } catch (e) {
      buf.writeln('Query tokenize failed: $e');
    }

    for (var i = 0; i < all.length; i++) {
      final rec = all[i];
      try {
        final t = await EmbedderNative.tokenize(rec.text);
        buf.writeln('Page ${rec.page} tokens: ${t['tokens']}');
        buf.writeln('Page ${rec.page} ids: ${t['ids']}');
      } catch (e) {
        buf.writeln('Page ${rec.page} tokenize failed: $e');
      }
    }

    final report = buf.toString();
    _appendLog('Hardcoded test complete — stored-vs-live mean=${svlMean.toStringAsFixed(4)}');
    // Also get native compare() scores (query vs chunk) directly from native side
    final compBuf = StringBuffer();
    compBuf.writeln('\nNative compare() scores (query vs chunk):');
    for (var i = 0; i < all.length; i++) {
      final rec = all[i];
      try {
        final cs = await EmbedderNative.compare(query, rec.text);
        compBuf.writeln('Page ${rec.page}: ${cs.toStringAsFixed(6)}');
      } catch (e, st) {
        compBuf.writeln('Page ${rec.page}: compare failed: $e');
        debugPrint('Compare error: $e\n$st');
      }
    }

    final finalReport = report + '\n' + compBuf.toString();
    showDialog(context: context, builder: (_) => AlertDialog(title: const Text('Hardcoded test'), content: SizedBox(width: 600, height: 520, child: SingleChildScrollView(child: Text(finalReport))), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))]));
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
              ElevatedButton(onPressed: _runHardcodedTest, child: const Text('Hardcoded Test')),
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
