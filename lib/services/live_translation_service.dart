import 'package:flutter/services.dart';

/// جسر آمن مع Android للتحكم في واجهة الترجمة الحية.
/// لا يقرأ محتوى التطبيقات الأخرى؛ يطلب من المستخدم تفعيل الإذن والنظام.
class LiveTranslationService {
  static const _channel = MethodChannel('tarjuman/live_translation');

  static Future<bool> isOverlayAvailable() async {
    try {
      return await _channel.invokeMethod<bool>('isOverlayAvailable') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> requestOverlayPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestOverlayPermission') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> setLiveTranslationEnabled(bool enabled) async {
    try {
      return await _channel.invokeMethod<bool>('setLiveTranslationEnabled', {
        'enabled': enabled,
      }) ?? false;
    } on MissingPluginException {
      return false;
    }
  }
}
