import 'dart:ui';

typedef Snap = ({Offset offset, double? x, double? y});

/// يقرّب العنصر المسحوب من أقرب خط محاذاة (حافته أو وسطه) ضمن [threshold]،
/// ويعيد الخطين اللذين التصق بهما لرسمهما.
Snap snapRect(
  Rect moving,
  Iterable<double> xs,
  Iterable<double> ys,
  double threshold,
) {
  (double, double?) axis(List<double> edges, Iterable<double> targets) {
    var best = threshold;
    var delta = 0.0;
    double? line;
    for (final target in targets) {
      for (final edge in edges) {
        final d = target - edge;
        if (d.abs() <= best) {
          best = d.abs();
          delta = d;
          line = target;
        }
      }
    }
    return (delta, line);
  }

  final (dx, x) = axis([moving.left, moving.center.dx, moving.right], xs);
  final (dy, y) = axis([moving.top, moving.center.dy, moving.bottom], ys);
  return (offset: moving.topLeft + Offset(dx, dy), x: x, y: y);
}
