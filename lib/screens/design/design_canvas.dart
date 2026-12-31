import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../features/design/design_project.dart';
import '../../features/design/design_renderer.dart';
import '../../features/design/snapping.dart';

/// مساحة العمل: سحب العنصر المحدد وتغيير مقاسه من أركانه، وسحب الفراغ
/// للتنقل، وإصبعان للتكبير.
class DesignCanvas extends StatefulWidget {
  const DesignCanvas({
    super.key,
    required this.project,
    required this.pageIndex,
    required this.renderer,
    required this.version,
    required this.selectedId,
    required this.zoom,
    required this.pan,
    required this.readOnly,
    required this.snap,
    required this.onSelect,
    required this.onActivate,
    required this.onView,
    required this.onCommit,
    required this.onLink,
  });

  final DesignProject project;
  final int pageIndex;
  final DesignRenderer renderer;

  /// يتغير مع كل تعديل ليُعاد الرسم
  final int version;
  final String? selectedId;
  final double zoom;
  final Offset pan;
  final bool readOnly;
  final bool snap;
  final ValueChanged<String?> onSelect;

  /// ضغطة ثانية على العنصر المحدد
  final ValueChanged<DesignElement> onActivate;
  final void Function(double zoom, Offset pan) onView;

  /// انتهاء السحب أو تغيير المقاس
  final VoidCallback onCommit;
  final ValueChanged<String> onLink;

  @override
  State<DesignCanvas> createState() => DesignCanvasState();
}

class DesignCanvasState extends State<DesignCanvas> {
  static const double _handle = 18;

  Size _size = Size.zero;
  Offset _down = Offset.zero;
  double _startZoom = 1;
  Rect? _startRect;

  /// الركن المسحوب (-1 أو 1 لكل محور)، أو null للتحريك
  Offset? _corner;
  bool _changed = false;
  Snap? _guides;

  DesignPage get _page => widget.project.pages[widget.pageIndex];

  DesignElement? get _selected {
    for (final e in _page.elements) {
      if (e.id == widget.selectedId) return e;
    }
    return null;
  }

  double get scale {
    final fit = math.min(
      (_size.width - 24) / widget.project.width,
      (_size.height - 24) / widget.project.height,
    );
    return math.max(0.05, fit) * widget.zoom;
  }

  Offset get origin =>
      _size.center(Offset.zero) -
      Offset(widget.project.width, widget.project.height) * scale / 2 +
      widget.pan;

  Offset _toPage(Offset local) => (local - origin) / scale;

  static Rect _rect(DesignElement e) => Rect.fromLTWH(e.x, e.y, e.w, e.h);

  DesignElement? _hit(Offset point) {
    for (final e in _page.elements.reversed) {
      // الخطوط الرفيعة تحتاج مساحة لمس أوسع
      if (_rect(e).inflate(6 / scale).contains(point)) return e;
    }
    return null;
  }

  void _onStart(ScaleStartDetails details) {
    _startZoom = widget.zoom;
    _startRect = null;
    _corner = null;
    _changed = false;
    if (details.pointerCount > 1 || widget.readOnly) return;
    final point = _toPage(_down);
    final selected = _selected;
    if (selected != null && !selected.locked) {
      final r = _rect(selected);
      for (final corner in const [
        Offset(-1, -1),
        Offset(1, -1),
        Offset(-1, 1),
        Offset(1, 1),
      ]) {
        final at = r.center +
            Offset(corner.dx * r.width / 2, corner.dy * r.height / 2);
        if ((at - point).distance <= _handle / scale) {
          _corner = corner;
          _startRect = r;
          return;
        }
      }
    }
    final hit = _hit(point);
    if (hit == null) return;
    widget.onSelect(hit.id);
    if (!hit.locked) _startRect = _rect(hit);
  }

  void _onUpdate(ScaleUpdateDetails details) {
    if (details.pointerCount > 1) {
      _startRect = null;
      widget.onView(
        (_startZoom * details.scale).clamp(0.5, 6),
        widget.pan + details.focalPointDelta,
      );
      return;
    }
    final start = _startRect;
    final element = _selected;
    if (start == null || element == null) {
      widget.onView(widget.zoom, widget.pan + details.focalPointDelta);
      return;
    }
    final delta = (details.localFocalPoint - _down) / scale;
    final corner = _corner;
    setState(() {
      _changed = true;
      if (corner == null) {
        var target = start.shift(delta);
        if (widget.snap) {
          final m = widget.project.margin;
          final w = widget.project.width, h = widget.project.height;
          final others = _page.elements.where((e) => e.id != element.id);
          _guides = snapRect(
            target,
            [
              0, m, w / 2, w - m, w,
              for (final e in others) ...[e.x, e.x + e.w / 2, e.x + e.w],
            ],
            [
              0, m, h / 2, h - m, h,
              for (final e in others) ...[e.y, e.y + e.h / 2, e.y + e.h],
            ],
            6 / scale,
          );
          target = _guides!.offset & target.size;
        }
        element
          ..x = target.left
          ..y = target.top;
      } else {
        final dx = delta.dx * corner.dx, dy = delta.dy * corner.dy;
        final w = math.max(16.0, start.width + dx);
        final h = math.max(8.0, start.height + dy);
        element
          ..w = w
          ..h = h
          ..x = corner.dx < 0 ? start.right - w : start.left
          ..y = corner.dy < 0 ? start.bottom - h : start.top;
      }
    });
  }

  void _onEnd(ScaleEndDetails details) {
    setState(() => _guides = null);
    _startRect = null;
    if (_changed) {
      _changed = false;
      widget.onCommit();
    }
  }

  void _onTap(TapUpDetails details) {
    final point = _toPage(details.localPosition);
    if (widget.readOnly) {
      for (final (rect, url) in widget.renderer.links(_page)) {
        if (rect.contains(point)) return widget.onLink(url);
      }
      return;
    }
    final hit = _hit(point);
    if (hit != null && hit.id == widget.selectedId) {
      widget.onActivate(hit);
    } else {
      widget.onSelect(hit?.id);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          _size = constraints.biggest;
          return Listener(
            onPointerDown: (e) => _down = e.localPosition,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onScaleStart: _onStart,
              onScaleUpdate: _onUpdate,
              onScaleEnd: _onEnd,
              onTapUp: _onTap,
              child: ClipRect(
                child: CustomPaint(
                  size: _size,
                  painter: _CanvasPainter(this),
                ),
              ),
            ),
          );
        },
      );
}

class _CanvasPainter extends CustomPainter {
  _CanvasPainter(this.state);

  final DesignCanvasState state;

  @override
  void paint(Canvas canvas, Size size) {
    final widget = state.widget;
    final project = widget.project;
    final scale = state.scale;
    final page = Offset.zero & Size(project.width, project.height);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFDDE2DF),
    );
    canvas.save();
    canvas.translate(state.origin.dx, state.origin.dy);
    canvas.scale(scale);
    canvas.save();
    canvas.clipRect(page);
    widget.renderer.paintPage(canvas, project, widget.pageIndex);
    canvas.restore();

    if (!widget.readOnly) {
      Paint line(Color color, [double width = 1]) => Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width / scale
        ..color = color;
      // الهوامش، ثم حدّ قصّ الأطراف
      canvas.drawRect(
        page.deflate(project.margin),
        line(const Color(0x551B5E4A)),
      );
      canvas.drawRect(page.deflate(9), line(const Color(0x44B9382C)));
      for (final e in state._page.elements) {
        final rect = DesignCanvasState._rect(e);
        if (e.comment.isNotEmpty) {
          canvas.drawCircle(
            rect.topLeft,
            5 / scale,
            Paint()..color = AppConstants.goldAccent,
          );
        }
        // نص أطول من إطاره: لا يظهر الزائد في التصدير
        if (widget.renderer.overflows(e)) {
          canvas.drawRect(rect, line(const Color(0xFFB9382C), 2));
        }
      }
      final selected = state._selected;
      if (selected != null) {
        final rect = DesignCanvasState._rect(selected);
        final color =
            selected.locked ? AppConstants.mutedInkColor : const Color(0xFF1565C0);
        canvas.drawRect(rect, line(color, 1.5));
        if (!selected.locked) {
          for (final at in [
            rect.topLeft,
            rect.topRight,
            rect.bottomLeft,
            rect.bottomRight,
          ]) {
            canvas.drawCircle(at, 6 / scale, Paint()..color = color);
          }
        }
      }
      final guides = state._guides;
      if (guides != null) {
        final paint = line(const Color(0xFFE91E63));
        if (guides.x case final x?) {
          canvas.drawLine(Offset(x, 0), Offset(x, project.height), paint);
        }
        if (guides.y case final y?) {
          canvas.drawLine(Offset(0, y), Offset(project.width, y), paint);
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CanvasPainter old) => true;
}
