import 'package:flutter/widgets.dart';

/// يعيد بناء الشاشة عند العودة للتطبيق، لتتجدد علامات «اليوم» بعد منتصف الليل
mixin DayRefresh<T extends StatefulWidget> on State<T> {
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(onResume: () => setState(() {}));
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }
}
