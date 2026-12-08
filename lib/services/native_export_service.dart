import 'package:flutter/services.dart';

class NativeExportService {
  static const _channel = MethodChannel('tarjuman/file_export');

  static Future<bool> saveToDevice({
    required String path,
    required String fileName,
    required String mimeType,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('saveToDevice', {
        'path': path,
        'fileName': fileName,
        'mimeType': mimeType,
      }) ?? false;
    } on MissingPluginException {
      return false;
    }
  }
}
