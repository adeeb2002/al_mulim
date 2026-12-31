import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../writing/embeds.dart';
import '../writing/pdf_exporter.dart';
import 'design_project.dart';
import 'design_renderer.dart';

typedef _Raw = ({Uint8List rgba, int width, int height, bool jpg});

Uint8List _encode(_Raw raw) {
  final image = img.Image.fromBytes(
    width: raw.width,
    height: raw.height,
    bytes: raw.rgba.buffer,
    numChannels: 4,
  );
  return raw.jpg ? img.encodeJpg(image, quality: 92) : img.encodePng(image);
}

Future<Uint8List> _pageImage(ui.Image image, {required bool jpg}) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final raw = (
    rgba: data!.buffer.asUint8List(),
    width: image.width,
    height: image.height,
    jpg: jpg,
  );
  image.dispose();
  return compute(_encode, raw);
}

/// PDF بكل الصفحات مع الروابط الخارجية وروابط الصفحات
Future<Uint8List> exportDesignPdf(
  DesignProject project,
  Directory imagesDir, {
  PdfQuality quality = PdfQuality.standard,
  void Function(int done, int total)? onProgress,
}) async {
  final renderer = DesignRenderer(imagesDir);
  try {
    final pages = <PdfPageData>[];
    for (var i = 0; i < project.pages.length; i++) {
      final jpeg = await _pageImage(
        await renderer.rasterize(project, i, quality.ratio),
        jpg: true,
      );
      final page = project.pages[i];
      pages.add((
        jpeg: jpeg,
        anchors: [(page.id, 0.0)],
        links: [
          for (final (r, url) in renderer.links(page))
            (
              [r.left, r.top, r.width, r.height],
              url.startsWith('page:')
                  ? '$bookmarkLinkPrefix${url.substring(5)}'
                  : url,
            ),
        ],
      ));
      onProgress?.call(i + 1, project.pages.length);
    }
    return await compute(assemblePdf, (
      pages: pages,
      width: project.width,
      height: project.height,
      title: project.title,
    ));
  } finally {
    renderer.dispose();
  }
}

Uint8List zipFiles(Map<String, List<int>> files) {
  final archive = Archive();
  for (final e in files.entries) {
    archive.addFile(ArchiveFile(e.key, e.value.length, e.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

/// صور الصفحات المختارة
Future<Map<String, List<int>>> exportDesignImages(
  DesignProject project,
  Directory imagesDir,
  List<int> indexes, {
  bool jpg = false,
}) async {
  final renderer = DesignRenderer(imagesDir);
  try {
    return {
      for (final i in indexes)
        'page-${i + 1}.${jpg ? 'jpg' : 'png'}': await _pageImage(
          await renderer.rasterize(project, i, 3),
          jpg: jpg,
        ),
    };
  } finally {
    renderer.dispose();
  }
}

/// حزمة قابلة للنقل: المشروع وصوره
Future<Uint8List> exportDesignPackage(
  DesignProject project,
  Directory imagesDir,
) async {
  final files = <String, List<int>>{
    'project.json': utf8.encode(jsonEncode(project.toJson())),
  };
  for (final name in project.assets) {
    final file = File(p.join(imagesDir.path, p.basename(name)));
    if (await file.exists()) {
      files['assets/${p.basename(name)}'] = await file.readAsBytes();
    }
  }
  return zipFiles(files);
}

/// يقرأ الحزمة وينسخ صورها بأسماء جديدة، فلا تُكتب فوق ملف موجود
Future<DesignProject> importDesignPackage(
  Uint8List bytes,
  Directory imagesDir,
) async {
  const limit = 25 * 1024 * 1024;
  final archive = ZipDecoder().decodeBytes(bytes);
  final manifest = archive.findFile('project.json');
  if (manifest == null || manifest.size > limit) {
    throw const FormatException('not a design package');
  }
  final project = DesignProject.fromJson(
    jsonDecode(utf8.decode(manifest.content as List<int>))
        as Map<String, dynamic>,
  );
  await imagesDir.create(recursive: true);
  final renamed = <String, String>{};
  for (final name in project.assets) {
    final entry = archive.findFile('assets/$name');
    if (entry == null || entry.size > limit) continue;
    final fresh = '${newId()}${p.extension(p.basename(name))}';
    await File(p.join(imagesDir.path, fresh))
        .writeAsBytes(entry.content as List<int>);
    renamed[name] = fresh;
  }
  for (final page in project.pages) {
    for (final e in page.elements) {
      final file = e.props['file'];
      if (file != null) e.props['file'] = renamed[file] ?? p.basename('$file');
    }
  }
  return project;
}
