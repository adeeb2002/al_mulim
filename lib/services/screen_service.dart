import 'package:flutter/services.dart';

import '../models/reader_settings_model.dart';

/// سطوع الشاشة وإبقاؤها مضاءة داخل القارئ (أندرويد، عبر MainActivity)
abstract final class ScreenService {
  static const MethodChannel _channel = MethodChannel('al_mulim/screen');

  static (double?, bool) _last = (null, false);

  static Future<void> apply(ReaderSettingsModel settings) => _send(
        settings.useSystemBrightness ? null : settings.brightness,
        settings.keepScreenAwake,
      );

  /// يعيد الشاشة إلى إعدادات الجهاز عند مغادرة القارئ
  static Future<void> release() => _send(null, false);

  /// اهتزاز قوي عند إتمام عدد التكرار. يُرجع false إن لم يتوفر.
  static Future<bool> vibrateCompletion() async {
    try {
      return await _channel.invokeMethod<bool>('vibrateCompletion') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> _send(double? brightness, bool keepOn) async {
    if (_last == (brightness, keepOn)) return;
    _last = (brightness, keepOn);
    try {
      await _channel.invokeMethod<void>('apply', {
        'brightness': brightness,
        'keepOn': keepOn,
      });
    } on MissingPluginException {
      // منصة غير مدعومة
    }
  }
}
