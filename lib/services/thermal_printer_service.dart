import 'package:flutter/material.dart';
import '../models/business_profile.dart';
import '../models/order_model.dart';
import '../models/voucher_models.dart';
import 'app_strings.dart';
import 'esc_pos_builder.dart';
import 'file_export_bridge.dart';
import 'pdf_document_service.dart';
import 'thermal_printer_web.dart'
    if (dart.library.io) 'thermal_printer_io.dart';
import 'ui_helpers.dart';

export 'thermal_printer_web.dart'
    if (dart.library.io) 'thermal_printer_io.dart'
    show BluetoothPrinterDevice;

class ThermalPrinterService {
  static bool get supportsDirectBluetooth => supportsDirectBluetoothThermal;

  static Future<List<BluetoothPrinterDevice>> getBondedPrinters() =>
      getBondedPrintersPlatform();

  static Future<bool> printRawEscPos({
    required String address,
    required List<int> bytes,
  }) =>
      printRawEscPosPlatform(address: address, bytes: bytes);

  /// Sends directly to the saved Bluetooth ESC/POS thermal printer on Android
  /// when configured, or falls back smoothly to 58mm/80mm thermal PDF actions.
  static Future<void> printOrderReceipt(
    BuildContext context, {
    required OrderModel order,
    required BusinessProfile profile,
    required AppStrings s,
    bool forcePdfFallback = false,
  }) async {
    final paperMm = profile.thermalPaperWidthMm == 58 ? 58 : 80;
    if (!forcePdfFallback &&
        supportsDirectBluetooth &&
        profile.thermalPrinterAddress.trim().isNotEmpty) {
      final raw = EscPosReceiptBuilder.buildOrderReceipt(
        order: order,
        profile: profile,
        paperWidthMm: paperMm,
      );
      final printed = await printRawEscPos(
        address: profile.thermalPrinterAddress.trim(),
        bytes: raw,
      );
      if (printed) {
        if (context.mounted) {
          UiHelpers.showFeedback(context, s.t('thermal_print_sent'));
        }
        return;
      }
      if (context.mounted) {
        UiHelpers.showFeedback(
          context,
          s.t('thermal_bt_fallback_pdf'),
          isError: true,
        );
      }
    }

    final bytes = await PdfDocumentService.buildThermalPosReceiptPdf(
      order: order,
      profile: profile,
      paperWidthMm: paperMm,
    );
    if (!context.mounted) return;
    await FileExportBridge.presentPdfActions(
      context,
      bytes: bytes,
      filename: '${order.displayInvoiceNumber}_${paperMm}mm.pdf',
      title: '${order.displayInvoiceNumber} (${paperMm}mm)',
      s: s,
    );
  }

  static Future<void> printPaymentVoucherReceipt(
    BuildContext context, {
    required PaymentVoucherModel voucher,
    required BusinessProfile profile,
    required AppStrings s,
    bool forcePdfFallback = false,
  }) async {
    final paperMm = profile.thermalPaperWidthMm == 58 ? 58 : 80;
    if (!forcePdfFallback &&
        supportsDirectBluetooth &&
        profile.thermalPrinterAddress.trim().isNotEmpty) {
      final raw = EscPosReceiptBuilder.buildPaymentReceipt(
        voucher: voucher,
        profile: profile,
        paperWidthMm: paperMm,
      );
      final printed = await printRawEscPos(
        address: profile.thermalPrinterAddress.trim(),
        bytes: raw,
      );
      if (printed) {
        if (context.mounted) {
          UiHelpers.showFeedback(context, s.t('thermal_print_sent'));
        }
        return;
      }
    }

    final bytes = await PdfDocumentService.buildThermalPaymentVoucherPdf(
      voucher: voucher,
      profile: profile,
      paperWidthMm: paperMm,
    );
    if (!context.mounted) return;
    await FileExportBridge.presentPdfActions(
      context,
      bytes: bytes,
      filename: '${voucher.displayVoucherNumber}_${paperMm}mm.pdf',
      title: '${voucher.displayVoucherNumber} (${paperMm}mm)',
      s: s,
    );
  }
}
