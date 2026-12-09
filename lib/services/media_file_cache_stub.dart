import 'dart:typed_data';
import 'package:share_plus/share_plus.dart';

class MediaFileCachePlatform {
  static Future<void> warmFile({
    required Uint8List bytes,
    required String cacheKey,
    required String filename,
  }) async {}

  static Future<XFile> materializeXFile({
    required Uint8List bytes,
    required String cacheKey,
    required String filename,
    required String mimeType,
  }) async {
    return XFile.fromData(
      bytes,
      name: filename,
      mimeType: mimeType,
    );
  }
}
