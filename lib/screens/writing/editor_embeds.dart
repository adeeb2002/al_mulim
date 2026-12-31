import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';

class ImageEmbed extends EmbedBuilder {
  const ImageEmbed(this.directory);
  final Directory directory;

  @override
  String get key => 'image';

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final name = p.basename('${embedContext.node.value.data}');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Center(
        child: Image.file(
          File(p.join(directory.path, name)),
          errorBuilder: (_, _, _) => const Padding(
            padding: EdgeInsets.all(16),
            child: Text('الصورة غير موجودة على هذا الجهاز'),
          ),
        ),
      ),
    );
  }
}

class DividerEmbed extends EmbedBuilder {
  const DividerEmbed();

  @override
  String get key => 'divider';

  @override
  Widget build(BuildContext context, EmbedContext embedContext) => const Row(
        children: [
          Expanded(child: Divider(color: AppConstants.goldAccent)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Icon(Icons.diamond_outlined,
                size: 16, color: AppConstants.goldAccent),
          ),
          Expanded(child: Divider(color: AppConstants.goldAccent)),
        ],
      );
}

class PageBreakEmbed extends EmbedBuilder {
  const PageBreakEmbed();

  @override
  String get key => 'pagebreak';

  @override
  Widget build(BuildContext context, EmbedContext embedContext) =>
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(child: Divider()),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                'فاصل صفحة',
                style:
                    TextStyle(fontSize: 12, color: AppConstants.mutedInkColor),
              ),
            ),
            Expanded(child: Divider()),
          ],
        ),
      );
}
