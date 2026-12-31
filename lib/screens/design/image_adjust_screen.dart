import 'package:flutter/material.dart';

import '../../features/design/design_project.dart';
import '../../features/design/design_renderer.dart';

const _frames = {
  'rect': 'مستطيل',
  'rounded': 'مدوّر',
  'circle': 'دائرة',
  'arch': 'محراب',
};

/// قصّ الصورة داخل إطارها وتعديل سطوعها وتباينها. يعيد خصائصها الجديدة
class ImageAdjustScreen extends StatefulWidget {
  const ImageAdjustScreen({
    super.key,
    required this.element,
    required this.renderer,
  });

  final DesignElement element;
  final DesignRenderer renderer;

  @override
  State<ImageAdjustScreen> createState() => _ImageAdjustScreenState();
}

class _ImageAdjustScreenState extends State<ImageAdjustScreen> {
  late final DesignElement _preview = widget.element.duplicate()
    ..x = 0
    ..y = 0
    ..opacity = 1;
  int _ready = 0;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    await widget.renderer.prepare(DesignPage(elements: [_preview]));
    if (mounted) setState(() => _ready++);
  }

  void _set(String key, Object value) {
    setState(() => _preview.props[key] = value);
    _prepare();
  }

  Widget _slider(String label, String key, double min, double max, double base) =>
      ListTile(
        title: Text(label),
        subtitle: Slider(
          value: ((_preview.props[key] as num?)?.toDouble() ?? base)
              .clamp(min, max),
          min: min,
          max: max,
          onChanged: (v) => _set(key, double.parse(v.toStringAsFixed(2))),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('قصّ الصورة وتعديلها'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, _preview.props),
              child: const Text('تم'),
            ),
          ],
        ),
        body: Column(
          children: [
            SizedBox(
              height: 240,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: FittedBox(
                    child: SizedBox(
                      width: _preview.w,
                      height: _preview.h,
                      child: CustomPaint(
                        painter: _ElementPainter(
                          widget.renderer,
                          _preview,
                          _ready,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: [
                      for (final f in _frames.entries)
                        ChoiceChip(
                          label: Text(f.value),
                          selected: (_preview.props['frame'] ?? 'rect') == f.key,
                          onSelected: (_) => _set('frame', f.key),
                        ),
                    ],
                  ),
                  _slider('تكبير داخل الإطار', 'zoom', 1, 4, 1),
                  _slider('الإزاحة الأفقية', 'cropX', -1, 1, 0),
                  _slider('الإزاحة الرأسية', 'cropY', -1, 1, 0),
                  _slider('السطوع', 'brightness', -0.6, 0.6, 0),
                  _slider('التباين', 'contrast', 0.4, 1.8, 1),
                ],
              ),
            ),
          ],
        ),
      );
}

class _ElementPainter extends CustomPainter {
  _ElementPainter(this.renderer, this.element, this.version);

  final DesignRenderer renderer;
  final DesignElement element;
  final int version;

  @override
  void paint(Canvas canvas, Size size) {
    renderer.paintPage(
      canvas,
      DesignProject(
        id: '',
        title: '',
        width: size.width,
        height: size.height,
        pages: [
          DesignPage(elements: [element], background: {'color': '#FFFFFF'}),
        ],
        createdAt: DateTime(2000),
        updatedAt: DateTime(2000),
      ),
      0,
    );
  }

  @override
  bool shouldRepaint(_ElementPainter old) => true;
}
