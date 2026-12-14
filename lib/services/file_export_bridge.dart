import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'app_strings.dart';
import 'media_file_cache_stub.dart'
    if (dart.library.io) 'media_file_cache_io.dart';
import 'pdf_document_service.dart';
import 'ui_helpers.dart';
import 'web_pwa_bridge_stub.dart'
    if (dart.library.js_interop) 'web_pwa_bridge_web.dart';

class ShareMediaAttachment {
  final Uint8List bytes;
  final String filename;
  final String mimeType;
  final String? cacheKey;

  const ShareMediaAttachment({
    required this.bytes,
    required this.filename,
    this.mimeType = 'image/png',
    this.cacheKey,
  });
}

class FileExportBridge {
  static const String xlsxMime =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  static const String csvMime = 'text/csv';
  static const String jsonMime = 'application/json';
  static const String pdfMime = 'application/pdf';

  /// Downloads bytes directly on Web (Blob download) or opens Save dialog on Android/Desktop,
  /// and falls back gracefully to system Share sheet if Save returns null.
  static Future<bool> saveFileBytes({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
  }) async {
    if (bytes.isEmpty) return false;
    if (kIsWeb) {
      final ok = WebPwaBridge.downloadBytes(
        bytes: bytes,
        filename: filename,
        mimeType: mimeType,
      );
      if (ok) return true;
    }
    try {
      final uri = await FilePicker.saveFile(
        dialogTitle: 'Save $filename',
        fileName: filename,
        bytes: bytes,
        mimeType: mimeType,
      );
      if (uri != null) return true;
    } catch (_) {
      // Fallback to share sheet below
    }
    return false;
  }

  /// Shares bytes as a real file attachment on Android/Desktop/supported Web browsers.
  static Future<void> shareFileBytes({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
    String? textPreview,
    String? cacheKey,
  }) async {
    if (bytes.isEmpty) return;
    final caption = (textPreview != null && textPreview.trim().isNotEmpty)
        ? textPreview.trim()
        : filename;
    try {
      final xfile = await MediaFileCachePlatform.materializeXFile(
        bytes: bytes,
        cacheKey: cacheKey ?? 'file_${bytes.length}_${filename.hashCode}',
        filename: filename,
        mimeType: mimeType,
      );
      await SharePlus.instance.share(
        ShareParams(
          files: [xfile],
          text: caption,
          title: filename,
        ),
      );
    } catch (_) {
      if (textPreview != null && textPreview.isNotEmpty) {
        await SharePlus.instance.share(
          ShareParams(text: textPreview, title: filename),
        );
      } else if (kIsWeb) {
        WebPwaBridge.downloadBytes(
          bytes: bytes,
          filename: filename,
          mimeType: mimeType,
        );
      }
    }
  }

  /// Shares one or more PNG/JPEG media attachments alongside a formatted text caption via OS Share Sheet.
  static Future<bool> shareMultipleFilesWithText({
    required List<ShareMediaAttachment> attachments,
    required String message,
    String? title,
  }) async {
    final validFiles = attachments.where((a) => a.bytes.isNotEmpty).toList();
    if (validFiles.isEmpty) {
      if (message.trim().isNotEmpty) {
        await SharePlus.instance.share(
          ShareParams(text: message, title: title),
        );
        return true;
      }
      return false;
    }

    try {
      final xfiles = <XFile>[];
      for (final a in validFiles) {
        xfiles.add(
          await MediaFileCachePlatform.materializeXFile(
            bytes: a.bytes,
            cacheKey:
                a.cacheKey ?? 'media_${a.bytes.length}_${a.filename.hashCode}',
            filename: a.filename,
            mimeType: a.mimeType,
          ),
        );
      }
      await SharePlus.instance.share(
        ShareParams(
          files: xfiles,
          text: message.trim().isNotEmpty ? message : null,
          title: title ?? validFiles.first.filename,
        ),
      );
      return true;
    } catch (_) {
      try {
        if (kIsWeb) {
          WebPwaBridge.downloadBytes(
            bytes: validFiles.first.bytes,
            filename: validFiles.first.filename,
            mimeType: validFiles.first.mimeType,
          );
        }
        if (message.trim().isNotEmpty) {
          await SharePlus.instance.share(
            ShareParams(text: message, title: title),
          );
          return true;
        }
      } catch (_) {}
      return false;
    }
  }

  /// Presents a clean Save/Download vs Share action modal for Excel, CSV, or JSON files,
  /// ensuring both real file saving and instant sharing on Web & Android.
  static Future<void> saveOrShareExport(
    BuildContext context, {
    required Uint8List bytes,
    required String filename,
    required String mimeType,
    String? title,
    String? copyableText,
    AppStrings? s,
  }) async {
    if (bytes.isEmpty) return;

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title ?? filename,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                filename,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, 'download'),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: Text(s?.t('download_file') ?? 'Download / Save File'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, 'share'),
                icon: const Icon(Icons.share_rounded, size: 18),
                label: Text(s?.t('share_file') ?? 'Share File'),
              ),
              if (copyableText != null && copyableText.isNotEmpty) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'copy'),
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  label: Text(s?.t('copy_text') ?? 'Copy Raw Text'),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (action == null) return;
    if (action == 'download') {
      final saved = await saveFileBytes(
        bytes: bytes,
        filename: filename,
        mimeType: mimeType,
      );
      if (saved) {
        if (context.mounted) {
          UiHelpers.showFeedback(context, '$filename saved');
        }
      } else {
        await shareFileBytes(
          bytes: bytes,
          filename: filename,
          mimeType: mimeType,
          textPreview: copyableText,
        );
      }
    } else if (action == 'share') {
      await shareFileBytes(
        bytes: bytes,
        filename: filename,
        mimeType: mimeType,
        textPreview: copyableText,
      );
    } else if (action == 'copy' && copyableText != null) {
      await Clipboard.setData(ClipboardData(text: copyableText));
      if (context.mounted) {
        UiHelpers.showFeedback(context, '$filename copied');
      }
    }
  }

  static Future<void> saveOrShareTextFile(
    BuildContext context, {
    required String content,
    required String filename,
    required String mimeType,
    String? title,
    AppStrings? s,
  }) {
    final bytes = Uint8List.fromList(utf8.encode(content));
    return saveOrShareExport(
      context,
      bytes: bytes,
      filename: filename,
      mimeType: mimeType,
      title: title,
      copyableText: content,
      s: s,
    );
  }

  /// Unified PDF download/print sheet usable across every module.
  static Future<void> presentPdfActions(
    BuildContext context, {
    required Uint8List bytes,
    required String filename,
    String? title,
    AppStrings? s,
  }) async {
    if (bytes.isEmpty) return;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title ?? filename,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, 'download'),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: Text(s?.t('download_pdf') ?? 'Download PDF'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, 'print'),
                icon: const Icon(Icons.print_rounded, size: 18),
                label: Text(s?.t('print_preview_a4') ?? 'Print / Preview A4'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, 'share'),
                icon: const Icon(Icons.share_rounded, size: 18),
                label: Text(s?.t('share_file') ?? 'Share PDF'),
              ),
            ],
          ),
        ),
      ),
    );
    if (action == null) return;
    if (action == 'download') {
      if (kIsWeb) {
        final ok = WebPwaBridge.downloadBytes(
          bytes: bytes,
          filename: filename,
          mimeType: pdfMime,
        );
        if (ok && context.mounted) {
          UiHelpers.showFeedback(context, '$filename downloaded');
          return;
        }
      }
      await PdfDocumentService.downloadOrSharePdf(bytes, filename);
    } else if (action == 'print') {
      await PdfDocumentService.printOrPreviewA4(bytes, filename);
    } else if (action == 'share') {
      await PdfDocumentService.downloadOrSharePdf(bytes, filename);
    }
  }
}
