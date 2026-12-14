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

class CenteredRowDialogAction<T> {
  final T value;
  final IconData icon;
  final String label;
  final bool filled;
  final Color? color;

  const CenteredRowDialogAction({
    required this.value,
    required this.icon,
    required this.label,
    this.filled = false,
    this.color,
  });
}

class FileExportBridge {
  static const String xlsxMime =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  static const String csvMime = 'text/csv';
  static const String jsonMime = 'application/json';
  static const String pdfMime = 'application/pdf';

  /// Centered dialog with all action buttons arranged in a single horizontal row
  /// on both mobile phones and desktop viewports.
  static Future<T?> showCenteredActionDialog<T>(
    BuildContext context, {
    required String title,
    String? subtitle,
    String? closeTooltip,
    required List<CenteredRowDialogAction<T>> actions,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    return showDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            if (subtitle != null &&
                                subtitle.trim().isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                subtitle.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: closeTooltip ?? 'Close',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    for (int i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: _buildCenteredRowButton<T>(
                          ctx,
                          action: actions[i],
                          defaultPrimary: primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _buildCenteredRowButton<T>(
    BuildContext ctx, {
    required CenteredRowDialogAction<T> action,
    required Color defaultPrimary,
  }) {
    final accent = action.color ?? defaultPrimary;
    final content = FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(action.icon, size: 16),
          const SizedBox(width: 5),
          Text(
            action.label,
            maxLines: 1,
            softWrap: false,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
    if (action.filled) {
      return FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        onPressed: () => Navigator.pop(ctx, action.value),
        child: content,
      );
    }
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: accent,
        side: BorderSide(color: accent.withValues(alpha: 0.45)),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: () => Navigator.pop(ctx, action.value),
      child: content,
    );
  }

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

  /// Presents a centered single-row Save/Download, Share, and Copy dialog for Excel, CSV, or JSON files.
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

    final action = await showCenteredActionDialog<String>(
      context,
      title: title ?? filename,
      subtitle: title != null ? filename : null,
      closeTooltip: s?.t('close') ?? 'Close',
      actions: [
        CenteredRowDialogAction<String>(
          value: 'download',
          icon: Icons.download_rounded,
          label: s?.t('btn_download') ?? 'Download',
          filled: true,
        ),
        CenteredRowDialogAction<String>(
          value: 'share',
          icon: Icons.share_rounded,
          label: s?.t('btn_share') ?? 'Share',
        ),
        if (copyableText != null && copyableText.isNotEmpty)
          CenteredRowDialogAction<String>(
            value: 'copy',
            icon: Icons.copy_rounded,
            label: s?.t('btn_copy') ?? 'Copy',
          ),
      ],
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

  /// Centered single-row PDF download/print/share dialog usable across every module.
  static Future<void> presentPdfActions(
    BuildContext context, {
    required Uint8List bytes,
    required String filename,
    String? title,
    AppStrings? s,
  }) async {
    if (bytes.isEmpty) return;
    final action = await showCenteredActionDialog<String>(
      context,
      title: title ?? filename,
      subtitle: title != null ? filename : null,
      closeTooltip: s?.t('close') ?? 'Close',
      actions: [
        CenteredRowDialogAction<String>(
          value: 'download',
          icon: Icons.download_rounded,
          label: s?.t('btn_download') ?? 'Download',
          filled: true,
        ),
        CenteredRowDialogAction<String>(
          value: 'print',
          icon: Icons.print_rounded,
          label: s?.t('btn_print') ?? 'Print',
        ),
        CenteredRowDialogAction<String>(
          value: 'share',
          icon: Icons.share_rounded,
          label: s?.t('btn_share') ?? 'Share',
        ),
      ],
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
