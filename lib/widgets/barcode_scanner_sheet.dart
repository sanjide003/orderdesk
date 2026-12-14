import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../models/product_model.dart';
import '../services/app_strings.dart';
import '../widgets/compact_ui.dart';

class BarcodePackMatch {
  final ProductModel product;
  final ProductPack pack;

  const BarcodePackMatch({
    required this.product,
    required this.pack,
  });
}

BarcodePackMatch? findPackByBarcode(
  List<ProductModel> products,
  String rawCode,
) {
  final code = rawCode.trim().toLowerCase();
  if (code.isEmpty) return null;

  // Pass 1: exact pack barcode match
  for (final p in products) {
    if (p.isDeleted || !p.active) continue;
    for (final pk in p.packs) {
      if (pk.barcode.trim().isNotEmpty &&
          pk.barcode.trim().toLowerCase() == code) {
        return BarcodePackMatch(product: p, pack: pk);
      }
    }
  }

  // Pass 2: HSN-Pack composite SKU match (generated in Barcode Labels PDF)
  for (final p in products) {
    if (p.isDeleted || !p.active) continue;
    final prefix = p.hsnCode.trim().isNotEmpty
        ? p.hsnCode.trim().toLowerCase()
        : p.id.substring(0, p.id.length.clamp(0, 6)).toLowerCase();
    for (final pk in p.packs) {
      final generatedSku =
          '$prefix-${pk.label.replaceAll(' ', '').toLowerCase()}';
      if (generatedSku == code) {
        return BarcodePackMatch(product: p, pack: pk);
      }
    }
  }

  // Pass 3: direct single-pack HSN / product name fallback
  for (final p in products) {
    if (p.isDeleted || !p.active || p.packs.isEmpty) continue;
    if (p.hsnCode.trim().toLowerCase() == code ||
        p.name.trim().toLowerCase() == code) {
      return BarcodePackMatch(product: p, pack: p.packs.first);
    }
  }
  return null;
}

class BarcodeScannerSheet extends StatefulWidget {
  final AppStrings s;
  final Color primaryColor;
  final String? title;

  const BarcodeScannerSheet({
    super.key,
    required this.s,
    required this.primaryColor,
    this.title,
  });

  static Future<String?> scanCode(
    BuildContext context, {
    required AppStrings s,
    required Color primaryColor,
    String? title,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => BarcodeScannerSheet(
        s: s,
        primaryColor: primaryColor,
        title: title,
      ),
    );
  }

  @override
  State<BarcodeScannerSheet> createState() => _BarcodeScannerSheetState();
}

class _BarcodeScannerSheetState extends State<BarcodeScannerSheet> {
  final TextEditingController _manualCtrl = TextEditingController();
  late final MobileScannerController _cameraCtrl;
  bool _torchOn = false;
  bool _popped = false;
  bool _cameraEnabled = true;

  @override
  void initState() {
    super.initState();
    _cameraCtrl = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      autoStart: true,
    );
  }

  @override
  void dispose() {
    _manualCtrl.dispose();
    _cameraCtrl.dispose();
    super.dispose();
  }

  void _submitCode(String raw) {
    final code = raw.trim();
    if (code.isEmpty || _popped) return;
    _popped = true;
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = widget.primaryColor;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 6,
        bottom: MediaQuery.of(context).viewInsets.bottom + 18,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.qr_code_scanner_rounded, color: primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.title ?? s.t('scan_barcode_title'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: s.t('toggle_torch'),
                onPressed: () async {
                  try {
                    await _cameraCtrl.toggleTorch();
                    if (mounted) {
                      setState(() => _torchOn = !_torchOn);
                    }
                  } catch (_) {}
                },
                icon: Icon(
                  _torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                  color: _torchOn ? Colors.amber.shade700 : Colors.grey.shade700,
                ),
              ),
              IconButton(
                tooltip: s.t('switch_camera'),
                onPressed: () async {
                  try {
                    await _cameraCtrl.switchCamera();
                  } catch (_) {}
                },
                icon: const Icon(Icons.cameraswitch_outlined),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_cameraEnabled)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 220,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MobileScanner(
                      controller: _cameraCtrl,
                      onDetect: (capture) {
                        for (final barcode in capture.barcodes) {
                          final val = barcode.rawValue;
                          if (val != null && val.trim().isNotEmpty) {
                            _submitCode(val);
                            return;
                          }
                        }
                      },
                      errorBuilder: (ctx, error, _) {
                        return Container(
                          color: const Color(0xFF0F172A),
                          padding: const EdgeInsets.all(16),
                          alignment: Alignment.center,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.videocam_off_outlined,
                                color: Colors.white70,
                                size: 32,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                s.t('camera_unavailable_hint'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    IgnorePointer(
                      child: Center(
                        child: Container(
                          width: 210,
                          height: 110,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: primary.withValues(alpha: 0.9),
                              width: 2.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _manualCtrl,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: _submitCode,
                  decoration: InputDecoration(
                    labelText: s.t('barcode_usb_manual_hint'),
                    prefixIcon: const Icon(Icons.barcode_reader, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: CompactButtonStyles.filled(primary),
                onPressed: () => _submitCode(_manualCtrl.text),
                child: Text(s.t('apply')),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: () => setState(() => _cameraEnabled = !_cameraEnabled),
                icon: Icon(
                  _cameraEnabled
                      ? Icons.videocam_off_outlined
                      : Icons.videocam_outlined,
                  size: 16,
                ),
                label: Text(
                  _cameraEnabled ? s.t('hide_camera') : s.t('show_camera'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(s.t('cancel')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
