import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../features/writing/page_renderer.dart';
import '../../features/writing/writing_document.dart';

/// معاينة الصفحات كما ستظهر في ملف PDF
class PagePreviewScreen extends StatefulWidget {
  const PagePreviewScreen({
    super.key,
    required this.document,
    required this.imagesDir,
  });

  final WritingDocument document;
  final Directory imagesDir;

  @override
  State<PagePreviewScreen> createState() => _PagePreviewScreenState();
}

class _PagePreviewScreenState extends State<PagePreviewScreen> {
  PageLayout? _layout;
  final Map<int, Future<ui.Image>> _images = {};
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    PageLayout.build(widget.document, widget.imagesDir).then(
      (layout) {
        if (!mounted) return layout.dispose();
        setState(() => _layout = layout);
      },
      onError: (Object _) {
        if (mounted) setState(() => _failed = true);
      },
    );
  }

  @override
  void dispose() {
    for (final image in _images.values) {
      image.then((i) => i.dispose(), onError: (Object _) {});
    }
    _layout?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = _layout;
    return Scaffold(
      appBar: AppBar(title: const Text('معاينة الصفحات')),
      backgroundColor: const Color(0xFFE5EAE7),
      body: layout == null
          ? Center(
              child: _failed
                  ? const Text('تعذّرت المعاينة.')
                  : const CircularProgressIndicator(),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: layout.pages.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, i) => AspectRatio(
                aspectRatio: layout.setup.width / layout.setup.height,
                child: ColoredBox(
                  color: Colors.white,
                  child: FutureBuilder<ui.Image>(
                    future: _images[i] ??= layout.rasterize(i, 2),
                    builder: (_, snapshot) => RawImage(
                      image: snapshot.data,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
