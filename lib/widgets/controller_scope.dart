import 'package:flutter/material.dart';

/// يتخلّص من المتحكمات عند إزالة النافذة من الشجرة فعلياً، لا عند إغلاقها؛
/// لأن حقولها تبقى مرسومة أثناء حركة الإغلاق.
class ControllerScope extends StatefulWidget {
  const ControllerScope({
    super.key,
    required this.controllers,
    required this.child,
  });

  final List<TextEditingController> controllers;
  final Widget child;

  @override
  State<ControllerScope> createState() => _ControllerScopeState();
}

class _ControllerScopeState extends State<ControllerScope> {
  @override
  void dispose() {
    for (final controller in widget.controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
