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

  static Future<void> updateCountdownWidget() => _call('updateCountdownWidget');

  /// يطلب من النظام إضافة ودجت العداد. false إن لم يدعم الجهاز ذلك.
  static Future<bool> pinCountdownWidget() async =>
      await _call('pinCountdownWidget') == true;

  static Future<Object?> _call(String method) async {
    try {
      return await _channel.invokeMethod<Object?>(method);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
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

  /// يفتح الرابط بتطبيق الجهاز. false إن تعذّر أو كانت المنصة لا تدعمه.
  static Future<bool> openUrl(String url) async {
    try {
      return await const MethodChannel('al_mulim/screen')
              .invokeMethod<bool>('openUrl', {'url': url}) ??
          false;
    } catch (_) {
      return false;
    }
  }
}
