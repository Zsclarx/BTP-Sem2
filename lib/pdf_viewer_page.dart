import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';

class PdfViewerPage extends StatefulWidget {
  final String path;
  final int initialPage;
  const PdfViewerPage({super.key, required this.path, this.initialPage = 0});

  @override
  State<PdfViewerPage> createState() => _PdfViewerPageState();
}

class _PdfViewerPageState extends State<PdfViewerPage> {
  int _pages = 0;
  late PDFViewController _controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('PDF Viewer')),
      body: PDFView(
        filePath: widget.path,
        defaultPage: widget.initialPage,
        onRender: (pages) {
          setState(() { _pages = pages ?? 0; });
        },
        onViewCreated: (c) { _controller = c; },
      ),
    );
  }
}
