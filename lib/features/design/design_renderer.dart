import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';
import '../writing/embeds.dart';
import '../writing/page_renderer.dart';
import '../writing/writing_document.dart';
import '../writing/writing_fonts.dart';
import 'design_project.dart';

class _Prepared {
  _Prepared(this.paint, {this.links = const [], this.overflow = false, this.dispose});

  /// يرسم العنصر في إحداثياته المحلية
  final void Function(Canvas) paint;
  final List<(Rect, String)> links;

  /// نص أطول من إطاره
  final bool overflow;
  final VoidCallback? dispose;
}

/// يجهّز العناصر (تخطيط النص وفك الصور) ثم يرسم الصفحة، على الشاشة وفي
/// التصدير بالطريقة نفسها.
class DesignRenderer {
  DesignRenderer(this.imagesDir);

  final Directory imagesDir;
  final Map<String, _Prepared> _cache = {};
  final Map<String, ui.Image?> _images = {};

  /// آخر ما جُهّز لكل عنصر مع مقاسه، يُرسم ممطوطاً ريثما يُجهَّز المقاس الجديد
  final Map<String, (_Prepared, double, double)> _latest = {};

  static String _key(DesignElement e) =>
      '${e.type.name}|${e.w}|${e.h}|${jsonEncode(e.props)}';

  bool overflows(DesignElement e) => _cache[_key(e)]?.overflow ?? false;

  Future<void> prepare(DesignPage page) async {
    for (final e in List.of(page.elements)) {
      final key = _key(e);
      final (w, h) = (e.w, e.h);
      final prepared = _cache[key] ??= await _prepare(e);
      _latest[e.id] = (prepared, w, h);
    }
  }

  Future<ui.Image?> _image(String name) async {
    if (_images.containsKey(name)) return _images[name];
    final file = File(p.join(imagesDir.path, p.basename(name)));
    ui.Image? image;
    try {
      final codec = await ui.instantiateImageCodec(await file.readAsBytes());
      image = (await codec.getNextFrame()).image;
      codec.dispose();
    } catch (_) {
      image = null;
    }
    return _images[name] = image;
  }

  Future<_Prepared> _prepare(DesignElement e) async {
    final size = Size(e.w, e.h);
    final props = Map<String, dynamic>.from(e.props);
    switch (e.type) {
      case ElementType.shape:
        return _Prepared((c) => paintShape(c, size, props));
      case ElementType.table:
        return _table(size, props);
      case ElementType.image:
        final image = await _image('${props['file']}');
        return _Prepared((c) => _paintImage(c, size, props, image));
      case ElementType.text:
        return _text(size, props);
    }
  }

  Future<_Prepared> _text(Size size, Map<String, dynamic> props) async {
    final padding = (props['padding'] as num?)?.toDouble() ?? 4;
    final box = Size(
      math.max(20, size.width - padding * 2),
      math.max(20, size.height - padding * 2),
    );
    final layout = await PageLayout.build(
      WritingDocument(
        id: '',
        title: '',
        ops: (props['ops'] as List?) ?? const [],
        createdAt: DateTime(2000),
        updatedAt: DateTime(2000),
      ),
      imagesDir,
      box: box,
    );
    final page = layout.pages.first;
    void text(Canvas c) {
      c.save();
      c.translate(padding, padding);
      for (final paint in page.paint) {
        paint(c);
      }
      c.restore();
    }

    return _Prepared(
      (c) {
        _paintBox(c, size, props);
        if (props['shadow'] == true) {
          c.saveLayer(
            null,
            Paint()
              ..colorFilter = const ColorFilter.mode(
                Color(0x66000000),
                BlendMode.srcIn,
              )
              ..imageFilter = ui.ImageFilter.blur(sigmaX: 1.2, sigmaY: 1.2),
          );
          c.translate(1.5, 1.5);
          text(c);
          c.restore();
        }
        text(c);
      },
      links: [
        for (final (r, url) in page.links)
          (r.shift(Offset(padding, padding)), url),
      ],
      overflow: layout.pages.length > 1,
      dispose: layout.dispose,
    );
  }

  _Prepared _table(Size size, Map<String, dynamic> props) {
    final table = TableData.parse(props['data']);
    final cw = size.width / table.columns;
    final rh = size.height / table.rows.length;
    final cells = [
      for (final row in table.rows)
        [
          for (final cell in row)
            TextPainter(
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.center,
              text: TextSpan(
                text: cell.text,
                style: TextStyle(
                  fontFamily: AppConstants.fontFamily,
                  fontFamilyFallback: writingFontFallback,
                  fontSize: (props['size'] as num?)?.toDouble() ?? 13,
                  height: 1.6,
                  color: AppConstants.inkColor,
                ),
              ),
            )..layout(
                minWidth: math.max(1, cw - 8),
                maxWidth: math.max(1, cw - 8),
              ),
        ],
    ];
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (props['strokeWidth'] as num?)?.toDouble() ?? 0.8
      ..color = parseColor(props['stroke']) ?? AppConstants.mutedInkColor;
    return _Prepared(
      (c) {
        for (var r = 0; r < table.rows.length; r++) {
          for (var i = 0; i < table.columns && i < table.rows[r].length; i++) {
            // العمود الأول عن اليمين
            final rect = Rect.fromLTWH(size.width - (i + 1) * cw, r * rh, cw, rh);
            final fill = parseColor(table.rows[r][i].color);
            if (fill != null) c.drawRect(rect, Paint()..color = fill);
            c.drawRect(rect, border);
            c.save();
            c.clipRect(rect);
            final text = cells[r][i];
            text.paint(
              c,
              Offset(rect.left + 4, rect.top + math.max(0, (rh - text.height) / 2)),
            );
            c.restore();
          }
        }
      },
      dispose: () {
        for (final cell in cells.expand((r) => r)) {
          cell.dispose();
        }
      },
    );
  }

  static void _paintBox(Canvas c, Size size, Map<String, dynamic> props) {
    final rect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular((props['radius'] as num?)?.toDouble() ?? 0),
    );
    final fill = parseColor(props['fill']);
    if (fill != null) c.drawRRect(rect, Paint()..color = fill);
    final stroke = parseColor(props['stroke']);
    if (stroke != null) {
      c.drawRRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (props['strokeWidth'] as num?)?.toDouble() ?? 1.5
          ..color = stroke,
      );
    }
  }

  static void _paintImage(
    Canvas c,
    Size size,
    Map<String, dynamic> props,
    ui.Image? image,
  ) {
    final rect = Offset.zero & size;
    c.save();
    switch (props['frame']) {
      case 'circle':
        c.clipPath(Path()..addOval(rect));
      case 'rounded':
        c.clipRRect(RRect.fromRectAndRadius(rect, const Radius.circular(18)));
      case 'arch':
        c.clipPath(shapePath('arch', size));
      default:
        c.clipRect(rect);
    }
    if (image == null) {
      c.drawRect(rect, Paint()..color = const Color(0xFFE5EAE7));
      c.restore();
      return;
    }
    // ملء الإطار مع قصّ الزائد، وتكبير وإزاحة داخل الإطار
    final zoom = math.max(1.0, (props['zoom'] as num?)?.toDouble() ?? 1);
    final fit = math.max(size.width / image.width, size.height / image.height) * zoom;
    final sw = size.width / fit, sh = size.height / fit;
    final ax = ((props['cropX'] as num?)?.toDouble() ?? 0).clamp(-1.0, 1.0);
    final ay = ((props['cropY'] as num?)?.toDouble() ?? 0).clamp(-1.0, 1.0);
    final source = Rect.fromLTWH(
      (image.width - sw) * (ax + 1) / 2,
      (image.height - sh) * (ay + 1) / 2,
      sw,
      sh,
    );
    final k = (props['contrast'] as num?)?.toDouble() ?? 1;
    final b = ((props['brightness'] as num?)?.toDouble() ?? 0) * 255;
    final t = 128 * (1 - k) + b;
    c.drawImageRect(
      image,
      source,
      rect,
      Paint()
        ..filterQuality = FilterQuality.high
        ..colorFilter = ColorFilter.matrix([
          k, 0, 0, 0, t, //
          0, k, 0, 0, t,
          0, 0, k, 0, t,
          0, 0, 0, 1, 0,
        ]),
    );
    c.restore();
  }

  void paintPage(Canvas c, DesignProject project, int index) {
    final page = project.pages[index];
    final size = Size(project.width, project.height);
    paintBackground(c, size, page.background);
    for (final e in page.elements) {
      var prepared = _cache[_key(e)];
      var (sx, sy) = (1.0, 1.0);
      if (prepared == null) {
        final last = _latest[e.id];
        if (last == null) continue;
        prepared = last.$1;
        (sx, sy) = (e.w / last.$2, e.h / last.$3);
      }
      c.save();
      c.translate(e.x, e.y);
      c.scale(sx, sy);
      if (e.opacity < 1) {
        c.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, e.opacity));
        prepared.paint(c);
        c.restore();
      } else {
        prepared.paint(c);
      }
      c.restore();
    }
    _paintNumber(c, project, index);
  }

  /// روابط الصفحة: روابط العناصر وروابط النص داخلها
  List<(Rect, String)> links(DesignPage page) => [
        for (final e in page.elements) ...[
          if (e.link.isNotEmpty) (Rect.fromLTWH(e.x, e.y, e.w, e.h), e.link),
          for (final (r, url) in _cache[_key(e)]?.links ?? const <(Rect, String)>[])
            (r.shift(Offset(e.x, e.y)), url),
        ],
      ];

  /// رقم الصفحة بين الصفحات المرقّمة، أو null للمستثناة
  static int? pageNumber(DesignProject project, int index) {
    if (!project.pageNumbers || project.pages[index].noNumber) return null;
    return project.pages.take(index + 1).where((p) => !p.noNumber).length;
  }

  static void _paintNumber(Canvas c, DesignProject project, int index) {
    final number = pageNumber(project, index);
    if (number == null) return;
    final text = TextPainter(
      textDirection: TextDirection.rtl,
      text: TextSpan(
        text: '$number',
        style: const TextStyle(
          fontFamily: AppConstants.fontFamily,
          fontSize: 11,
          color: AppConstants.mutedInkColor,
        ),
      ),
    )..layout();
    final edge = math.max(8.0, project.margin / 2);
    final position = project.numberPosition;
    final x = position.endsWith('Right')
        ? project.width - project.margin - text.width
        : position.endsWith('Left')
            ? project.margin
            : (project.width - text.width) / 2;
    final y = position.startsWith('top')
        ? edge - text.height / 2
        : project.height - edge - text.height / 2;
    text.paint(c, Offset(x, y));
    text.dispose();
  }

  Future<ui.Image> rasterize(DesignProject project, int index, double ratio) async {
    await prepare(project.pages[index]);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(ratio);
    canvas.clipRect(Rect.fromLTWH(0, 0, project.width, project.height));
    paintPage(canvas, project, index);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (project.width * ratio).round(),
      (project.height * ratio).round(),
    );
    picture.dispose();
    return image;
  }

  void dispose() {
    for (final p in _cache.values) {
      p.dispose?.call();
    }
    for (final image in _images.values) {
      image?.dispose();
    }
    _cache.clear();
    _latest.clear();
    _images.clear();
  }
}

void paintBackground(Canvas c, Size size, Map<String, dynamic> background) {
  final rect = Offset.zero & size;
  final color = parseColor(background['color']) ?? const Color(0xFFFFFFFF);
  final second = parseColor(background['color2']);
  c.drawRect(
    rect,
    second == null
        ? (Paint()..color = color)
        : (Paint()
          ..shader = ui.Gradient.linear(
            rect.topCenter,
            rect.bottomCenter,
            [color, second],
          )),
  );
  final pattern = background['pattern'];
  if (pattern == null) return;
  final opacity = (background['patternOpacity'] as num?)?.toDouble() ?? 0.15;
  final paint = Paint()
    ..color = AppConstants.goldAccent.withValues(alpha: opacity)
    ..strokeWidth = 0.8
    ..style = pattern == 'dots' ? PaintingStyle.fill : PaintingStyle.stroke;
  c.save();
  c.clipRect(rect);
  const step = 32.0;
  if (pattern == 'lattice') {
    for (var x = -size.height; x < size.width + size.height; x += step) {
      c.drawLine(Offset(x, 0), Offset(x + size.height, size.height), paint);
      c.drawLine(Offset(x, 0), Offset(x - size.height, size.height), paint);
    }
  } else {
    for (var y = step / 2; y < size.height; y += step) {
      for (var x = step / 2; x < size.width; x += step) {
        if (pattern == 'dots') {
          c.drawCircle(Offset(x, y), 1.6, paint);
        } else {
          c.save();
          c.translate(x - 7, y - 7);
          c.drawPath(shapePath('star', const Size(14, 14)), paint);
          c.restore();
        }
      }
    }
  }
  c.restore();
}

const Map<String, String> designShapes = {
  'rect': 'مستطيل',
  'rounded': 'مستطيل مدوّر',
  'circle': 'دائرة',
  'line': 'خط',
  'diamond': 'معيّن',
  'star': 'نجمة ثمانية',
  'arch': 'محراب',
  'frame': 'إطار مزخرف',
  'ornament': 'فاصل زخرفي',
};

Path shapePath(String shape, Size size) {
  final w = size.width, h = size.height;
  final rect = Offset.zero & size;
  final path = Path();
  switch (shape) {
    case 'rounded':
      path.addRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(math.min(w, h) / 5)),
      );
    case 'circle':
      path.addOval(rect);
    case 'diamond':
      path.addPolygon(
        [Offset(w / 2, 0), Offset(w, h / 2), Offset(w / 2, h), Offset(0, h / 2)],
        true,
      );
    case 'star':
      path.addPolygon([
        for (var i = 0; i < 16; i++)
          Offset(
            w / 2 + math.cos(i * math.pi / 8) * w / 2 * (i.isEven ? 1 : .72),
            h / 2 + math.sin(i * math.pi / 8) * h / 2 * (i.isEven ? 1 : .72),
          ),
      ], true);
    case 'arch':
      path
        ..moveTo(0, h)
        ..lineTo(0, h * .35)
        ..quadraticBezierTo(0, h * .08, w / 2, 0)
        ..quadraticBezierTo(w, h * .08, w, h * .35)
        ..lineTo(w, h)
        ..close();
    default:
      path.addRect(rect);
  }
  return path;
}

/// العناصر المتجهة: تُرسم بأي مقاس وأي لون دون صور
void paintShape(Canvas c, Size size, Map<String, dynamic> props) {
  final color = parseColor(props['color']) ?? AppConstants.primaryColor;
  final shape = '${props['shape']}';
  final fill = Paint()..color = color;
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = (props['strokeWidth'] as num?)?.toDouble() ?? 1.5
    ..color = color;
  final w = size.width, h = size.height;
  switch (shape) {
    case 'line':
      c.drawLine(Offset(0, h / 2), Offset(w, h / 2), stroke);
    case 'frame':
      c.drawRect(Offset.zero & size, stroke);
      c.drawRect((Offset.zero & size).deflate(5), stroke..strokeWidth = .7);
      for (final corner in [Offset.zero, Offset(w, 0), Offset(0, h), Offset(w, h)]) {
        c.save();
        c.translate(corner.dx - 8, corner.dy - 8);
        c.drawPath(shapePath('star', const Size(16, 16)), fill);
        c.restore();
      }
    case 'ornament':
      final mid = Offset(w / 2, h / 2);
      final half = math.min(h / 2, 10.0);
      c.drawLine(Offset(0, mid.dy), Offset(mid.dx - half * 2, mid.dy), stroke);
      c.drawLine(Offset(mid.dx + half * 2, mid.dy), Offset(w, mid.dy), stroke);
      c.save();
      c.translate(mid.dx - half, mid.dy - half);
      c.drawPath(shapePath('star', Size(half * 2, half * 2)), fill);
      c.restore();
    default:
      c.drawPath(shapePath(shape, size), props['outline'] == true ? stroke : fill);
  }
}
