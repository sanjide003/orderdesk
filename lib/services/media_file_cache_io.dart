import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class MediaFileCachePlatform {
  static final Map<String, String> _cachedPaths = {};

  static String _sanitize(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    return cleaned.isEmpty ? 'media' : cleaned;
  }

  static Future<Directory> _cacheDir() async {
    final tmp = await getTemporaryDirectory();
    final dir = Directory('${tmp.path}${Platform.pathSeparator}orderdesk_media');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Writes and remembers a real temporary file on disk so Share Sheet / WhatsApp
  /// receives an authentic FileProvider URI immediately without encoding lag.
  static Future<String?> warmFile({
    required Uint8List bytes,
    required String cacheKey,
    required String filename,
  }) async {
    if (bytes.isEmpty) return null;
    try {
      final dir = await _cacheDir();
      final safeKey = _sanitize(cacheKey);
      final safeName = _sanitize(filename);
      final filePath =
          '${dir.path}${Platform.pathSeparator}${safeKey}_$safeName';
      final file = File(filePath);
      if (await file.exists()) {
        final len = await file.length();
        if (len == bytes.lengthInBytes) {
          _cachedPaths[cacheKey] = filePath;
          return filePath;
        }
      }
      await file.writeAsBytes(bytes, flush: true);
      _cachedPaths[cacheKey] = filePath;
      return filePath;
    } catch (_) {
      return null;
    }
  }

  /// Materializes a real on-disk XFile when possible, falling back to XFile.fromData.
  static Future<XFile> materializeXFile({
    required Uint8List bytes,
    required String cacheKey,
    required String filename,
    required String mimeType,
  }) async {
    try {
      final cached = _cachedPaths[cacheKey];
      if (cached != null && cached.isNotEmpty) {
        final existing = File(cached);
        if (await existing.exists() &&
            (await existing.length()) == bytes.lengthInBytes) {
          return XFile(cached, name: filename, mimeType: mimeType);
        }
      }
      final written = await warmFile(
        bytes: bytes,
        cacheKey: cacheKey,
        filename: filename,
      );
      if (written != null && written.isNotEmpty) {
        return XFile(written, name: filename, mimeType: mimeType);
      }
    } catch (_) {}
    return XFile.fromData(
      bytes,
      name: filename,
      mimeType: mimeType,
    );
  }
}
