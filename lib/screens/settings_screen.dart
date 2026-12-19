import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/accounting_models.dart';
import '../models/business_profile.dart';
import '../models/delivery_rules.dart';
import '../models/order_model.dart';
import '../models/purchase_models.dart';
import '../models/voucher_models.dart';
import '../services/app_strings.dart';
import '../services/esc_pos_builder.dart';
import '../services/firestore_service.dart';
import '../services/pincode_service.dart';
import '../services/thermal_printer_service.dart';
import '../services/ui_helpers.dart';
import '../widgets/brand_media_widgets.dart';

class SettingsScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final DeliveryRules rules;
  final AppStrings s;
  final bool embedded;

  const SettingsScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.rules,
    required this.s,
    this.embedded = false,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _activeSettingsTab = 0;
  late TextEditingController _brandCtrl;
  late TextEditingController _legalNameCtrl;
  late TextEditingController _taglineCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _gstinCtrl;
  late TextEditingController _bizAddressCtrl;
  late TextEditingController _bizPincodeCtrl;
  late TextEditingController _bizStateCtrl;
  late TextEditingController _bizStateCodeCtrl;
  late TextEditingController _invoicePrefixCtrl;
  late TextEditingController _invoiceTermsCtrl;
  late TextEditingController _websiteCtrl;
  late TextEditingController _instaCtrl;
  late TextEditingController _instaUrlCtrl;
  late TextEditingController _reviewCtrl;
  late TextEditingController _courierCtrl;
  late TextEditingController _trackingUrlCtrl;
  late TextEditingController _bankCtrl;
  late TextEditingController _upiIdCtrl;
  late TextEditingController _upiPayeeCtrl;
  late TextEditingController _flatCtrl;
  late TextEditingController _thresholdCtrl;
  late TextEditingController _belowCtrl;
  late DeliveryMode _mode;
  late int _colorHex;
  late List<CustomProfileField> _customFields;
  final List<TextEditingController> _customValueCtrls = [];
  late String _brandLogoBase64;
  late String _paymentQrBase64;
  late String _paymentQrMode;
  late bool _showPaymentQrOnBills;
  bool _saving = false;
  bool _lookingUpBizPin = false;

  // ERP, Purchase & GST settings
  late String _gstRegime;
  late String _defaultPurchaseGstMode;
  late bool _defaultPurchaseTaxInclusive;
  late bool _autoLinkPurchaseToCashBank;
  late bool _autoIncludePurchaseItcInGstr3b;
  late String _defaultPurchaseAccountId;
  late String _defaultPurchasePaymentMode;

  // Manufacturing & Inventory settings (Phase 4)
  late bool _autoUpdateRawStockFromPurchases;
  late bool _autoDeductStockOnOrderConfirm;
  late bool _blockInsufficientStock;

  // Staff & Payroll settings (Phase 5)
  late bool _autoLinkPayrollToCashBank;
  late String _defaultPayrollAccountId;
  late String _defaultPayrollPaymentMode;

  // Phase 7 & 8 Enterprise Controls
  late bool _blockCreditLimitExceeded;
  late TextEditingController _lockedPeriodMonthCtrl;

  // Phase 11 Document Number Series
  late Map<String, DocumentSeriesConfig> _documentSeries;
  late bool _includeDateInSeries;
  final Map<String, TextEditingController> _seriesPrefixCtrls = {};
  final Map<String, TextEditingController> _seriesNextCtrls = {};
  final Map<String, TextEditingController> _seriesPadCtrls = {};

  // Phase 11+ Thermal Printer, UPI Verification & Commissions
  late String _thermalPrinterName;
  late String _thermalPrinterAddress;
  late int _thermalPaperWidthMm;
  late bool _autoPrintReceiptOnPos;
  List<BluetoothPrinterDevice> _bondedPrinters = [];
  bool _loadingPrinters = false;
  late String _upiGatewayMode;
  late TextEditingController _upiVerifyApiUrlCtrl;
  late TextEditingController _upiMerchantIdCtrl;
  late TextEditingController _defaultCommissionPctCtrl;
  late bool _autoPostCommissionToPayroll;

  // Phase 12 Commercial Invoice Identity, Bank, Due Days & Authorised Signature
  late TextEditingController _panNumberCtrl;
  late TextEditingController _businessEmailCtrl;
  late TextEditingController _defaultDueDaysCtrl;
  late TextEditingController _bankAccountNameCtrl;
  late TextEditingController _bankAccountNumberCtrl;
  late TextEditingController _bankIfscCodeCtrl;
  late TextEditingController _bankNameBranchCtrl;
  late String _signatureBase64;

  static const List<int> _presetColors = [
    0xFF0F766E,
    0xFF1D4ED8,
    0xFF15803D,
    0xFFB45309,
    0xFF7C3AED,
    0xFFBE123C,
  ];

  @override
  void initState() {
    super.initState();
    _brandCtrl = TextEditingController();
    _legalNameCtrl = TextEditingController();
    _taglineCtrl = TextEditingController();
    _phoneCtrl = TextEditingController();
    _gstinCtrl = TextEditingController();
    _bizAddressCtrl = TextEditingController();
    _bizPincodeCtrl = TextEditingController();
    _bizStateCtrl = TextEditingController();
    _bizStateCodeCtrl = TextEditingController();
    _invoicePrefixCtrl = TextEditingController();
    _invoiceTermsCtrl = TextEditingController();
    _websiteCtrl = TextEditingController();
    _instaCtrl = TextEditingController();
    _instaUrlCtrl = TextEditingController();
    _reviewCtrl = TextEditingController();
    _courierCtrl = TextEditingController();
    _trackingUrlCtrl = TextEditingController();
    _bankCtrl = TextEditingController();
    _upiIdCtrl = TextEditingController();
    _upiPayeeCtrl = TextEditingController();
    _flatCtrl = TextEditingController();
    _thresholdCtrl = TextEditingController();
    _belowCtrl = TextEditingController();
    _lockedPeriodMonthCtrl = TextEditingController();
    _upiVerifyApiUrlCtrl = TextEditingController();
    _upiMerchantIdCtrl = TextEditingController();
    _defaultCommissionPctCtrl = TextEditingController();
    _panNumberCtrl = TextEditingController();
    _businessEmailCtrl = TextEditingController();
    _defaultDueDaysCtrl = TextEditingController();
    _bankAccountNameCtrl = TextEditingController();
    _bankAccountNumberCtrl = TextEditingController();
    _bankIfscCodeCtrl = TextEditingController();
    _bankNameBranchCtrl = TextEditingController();
    _applyFromData(widget.profile, widget.rules);
  }

  void _applyFromData(BusinessProfile profile, DeliveryRules rules) {
    _brandCtrl.text = profile.brandName;
    _legalNameCtrl.text = profile.legalName;
    _taglineCtrl.text = profile.tagline;
    _phoneCtrl.text = profile.phone;
    _gstinCtrl.text = profile.gstin;
    _bizAddressCtrl.text = profile.businessAddress;
    _bizPincodeCtrl.text = profile.businessPincode;
    _bizStateCtrl.text = profile.businessState;
    _bizStateCodeCtrl.text = profile.businessStateCode;
    _invoicePrefixCtrl.text = profile.invoicePrefix;
    _invoiceTermsCtrl.text = profile.invoiceTerms;
    _websiteCtrl.text = profile.website;
    _instaCtrl.text = profile.instagramHandle;
    _instaUrlCtrl.text = profile.instagramUrl;
    _reviewCtrl.text = profile.reviewUrl;
    _courierCtrl.text = profile.courierName;
    _trackingUrlCtrl.text = profile.trackingUrl;
    _bankCtrl.text = profile.paymentBankLabel;
    _upiIdCtrl.text = profile.upiId;
    _upiPayeeCtrl.text = profile.upiPayeeName;
    _brandLogoBase64 = profile.brandLogoBase64;
    _paymentQrBase64 = profile.paymentQrBase64;
    _paymentQrMode =
        profile.paymentQrMode == 'custom_image' ? 'custom_image' : 'auto_upi';
    _showPaymentQrOnBills = profile.showPaymentQrOnBills;
    _flatCtrl.text = '${rules.flatCharge.toInt()}';
    _thresholdCtrl.text = '${rules.freeThresholdAmount.toInt()}';
    _belowCtrl.text = '${rules.belowThresholdCharge.toInt()}';
    _mode = rules.mode;
    _colorHex = widget.service.colorNotifier.value ?? profile.primaryColorHex;
    _customFields = List<CustomProfileField>.from(profile.customFields);
    for (final c in _customValueCtrls) {
      c.dispose();
    }
    _customValueCtrls.clear();
    for (final cf in _customFields) {
      _customValueCtrls.add(TextEditingController(text: cf.value));
    }
    _gstRegime = profile.gstRegime;
    _defaultPurchaseGstMode = profile.defaultPurchaseGstMode;
    _defaultPurchaseTaxInclusive = profile.defaultPurchaseTaxInclusive;
    _autoLinkPurchaseToCashBank = profile.autoLinkPurchaseToCashBank;
    _autoIncludePurchaseItcInGstr3b = profile.autoIncludePurchaseItcInGstr3b;
    _defaultPurchaseAccountId = profile.defaultPurchaseAccountId;
    _defaultPurchasePaymentMode = profile.defaultPurchasePaymentMode;
    _autoUpdateRawStockFromPurchases = profile.autoUpdateRawStockFromPurchases;
    _autoDeductStockOnOrderConfirm = profile.autoDeductStockOnOrderConfirm;
    _blockInsufficientStock = profile.blockInsufficientStock;
    _autoLinkPayrollToCashBank = profile.autoLinkPayrollToCashBank;
    _defaultPayrollAccountId = profile.defaultPayrollAccountId;
    _defaultPayrollPaymentMode = profile.defaultPayrollPaymentMode;
    _blockCreditLimitExceeded = profile.blockCreditLimitExceeded;
    _lockedPeriodMonthCtrl.text = profile.lockedPeriodMonth;
    _includeDateInSeries = profile.includeDateInSeries;
    _documentSeries =
        Map<String, DocumentSeriesConfig>.from(profile.effectiveDocumentSeries);
    for (final c in _seriesPrefixCtrls.values) {
      c.dispose();
    }
    for (final c in _seriesNextCtrls.values) {
      c.dispose();
    }
    for (final c in _seriesPadCtrls.values) {
      c.dispose();
    }
    _seriesPrefixCtrls.clear();
    _seriesNextCtrls.clear();
    _seriesPadCtrls.clear();
    for (final key in VoucherTypeKey.allKeys) {
      final cfg =
          _documentSeries[key] ?? const DocumentSeriesConfig(prefix: 'DOC-');
      _seriesPrefixCtrls[key] = TextEditingController(text: cfg.prefix);
      _seriesNextCtrls[key] = TextEditingController(text: '${cfg.nextNumber}');
      _seriesPadCtrls[key] = TextEditingController(text: '${cfg.padding}');
    }
    _thermalPrinterName = profile.thermalPrinterName;
    _thermalPrinterAddress = profile.thermalPrinterAddress;
    _thermalPaperWidthMm = profile.thermalPaperWidthMm == 80 ? 80 : 58;
    _autoPrintReceiptOnPos = profile.autoPrintReceiptOnPos;
    _upiGatewayMode = profile.upiGatewayMode == 'webhook_proxy'
        ? 'webhook_proxy'
        : 'manual_utr';
    _upiVerifyApiUrlCtrl.text = profile.upiVerifyApiUrl;
    _upiMerchantIdCtrl.text = profile.upiMerchantId;
    _defaultCommissionPctCtrl.text =
        profile.defaultSalesCommissionPercent.toStringAsFixed(1);
    _autoPostCommissionToPayroll = profile.autoPostCommissionToPayroll;
    _panNumberCtrl.text = profile.panNumber;
    _businessEmailCtrl.text = profile.businessEmail;
    _defaultDueDaysCtrl.text = '${profile.defaultDueDays}';
    _bankAccountNameCtrl.text = profile.bankAccountName;
    _bankAccountNumberCtrl.text = profile.bankAccountNumber;
    _bankIfscCodeCtrl.text = profile.bankIfscCode;
    _bankNameBranchCtrl.text = profile.bankNameBranch;
    _signatureBase64 = profile.signatureBase64;
  }

  @override
  void dispose() {
    _brandCtrl.dispose();
    _legalNameCtrl.dispose();
    _taglineCtrl.dispose();
    _phoneCtrl.dispose();
    _gstinCtrl.dispose();
    _bizAddressCtrl.dispose();
    _bizPincodeCtrl.dispose();
    _bizStateCtrl.dispose();
    _bizStateCodeCtrl.dispose();
    _invoicePrefixCtrl.dispose();
    _invoiceTermsCtrl.dispose();
    _websiteCtrl.dispose();
    _instaCtrl.dispose();
    _instaUrlCtrl.dispose();
    _reviewCtrl.dispose();
    _courierCtrl.dispose();
    _trackingUrlCtrl.dispose();
    _bankCtrl.dispose();
    _upiIdCtrl.dispose();
    _upiPayeeCtrl.dispose();
    _flatCtrl.dispose();
    _thresholdCtrl.dispose();
    _belowCtrl.dispose();
    _lockedPeriodMonthCtrl.dispose();
    _upiVerifyApiUrlCtrl.dispose();
    _upiMerchantIdCtrl.dispose();
    _defaultCommissionPctCtrl.dispose();
    _panNumberCtrl.dispose();
    _businessEmailCtrl.dispose();
    _defaultDueDaysCtrl.dispose();
    _bankAccountNameCtrl.dispose();
    _bankAccountNumberCtrl.dispose();
    _bankIfscCodeCtrl.dispose();
    _bankNameBranchCtrl.dispose();
    for (final c in _customValueCtrls) {
      c.dispose();
    }
    for (final c in _seriesPrefixCtrls.values) {
      c.dispose();
    }
    for (final c in _seriesNextCtrls.values) {
      c.dispose();
    }
    for (final c in _seriesPadCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _scanThermalPrinters(AppStrings s) async {
    setState(() => _loadingPrinters = true);
    try {
      final list = await ThermalPrinterService.getBondedPrinters();
      if (!mounted) return;
      setState(() {
        _bondedPrinters = list;
        _loadingPrinters = false;
      });
      if (list.isEmpty) {
        UiHelpers.showFeedback(
          context,
          ThermalPrinterService.supportsDirectBluetooth
              ? s.t('no_bt_printers_found')
              : s.t('bt_android_only_note'),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loadingPrinters = false);
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    }
  }

  Future<void> _sendThermalTestPrint(
      BusinessProfile liveProfile, AppStrings s) async {
    if (!ThermalPrinterService.supportsDirectBluetooth ||
        _thermalPrinterAddress.trim().isEmpty) {
      UiHelpers.showFeedback(
        context,
        s.t('select_bt_printer_first'),
        isError: true,
      );
      return;
    }
    final previewProf = liveProfile.copyWith(
      brandName: _brandCtrl.text.trim().isEmpty
          ? liveProfile.brandName
          : _brandCtrl.text.trim(),
      thermalPrinterName: _thermalPrinterName,
      thermalPrinterAddress: _thermalPrinterAddress,
      thermalPaperWidthMm: _thermalPaperWidthMm,
    );
    final raw = EscPosReceiptBuilder.buildTestPage(
      profile: previewProf,
      paperWidthMm: _thermalPaperWidthMm,
    );
    final ok = await ThermalPrinterService.printRawEscPos(
      address: _thermalPrinterAddress.trim(),
      bytes: raw,
    );
    if (!mounted) return;
    UiHelpers.showFeedback(
      context,
      ok ? s.t('thermal_print_sent') : s.t('action_failed'),
      isError: !ok,
    );
  }

  Future<void> _lookupBusinessPincode(String raw, AppStrings s) async {
    final pin = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (pin.length != 6) return;
    setState(() => _lookingUpBizPin = true);
    final res = await PincodeService.lookup(pin);
    if (!mounted) return;
    setState(() {
      _lookingUpBizPin = false;
      if (res != null) {
        _bizStateCtrl.text = res.state;
        if (res.stateCode.isNotEmpty) {
          _bizStateCodeCtrl.text = res.stateCode;
        }
      }
    });
    if (res == null && mounted) {
      UiHelpers.showFeedback(context, s.t('pincode_not_found'), isError: true);
    }
  }

  Future<void> _pickBrandLogo(AppStrings s) async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final raw = await files.first.readAsBytes();
    if (raw.isEmpty) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('image_decode_failed'),
            isError: true);
      }
      return;
    }
    final resized = BrandMediaHelper.encodeAndResizeImage(
      raw,
      maxDimension: 260,
      preferPng: true,
    );
    if (resized == null) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('image_decode_failed'),
            isError: true);
      }
      return;
    }
    setState(() {
      _brandLogoBase64 = BrandMediaHelper.encodeBase64(resized);
    });
    if (mounted) {
      UiHelpers.showFeedback(context, s.t('logo_updated_msg'));
    }
  }

  Future<void> _pickPaymentQrImage(AppStrings s) async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final raw = await files.first.readAsBytes();
    if (raw.isEmpty) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('image_decode_failed'),
            isError: true);
      }
      return;
    }
    final resized = BrandMediaHelper.encodeAndResizeImage(
      raw,
      maxDimension: 360,
      preferPng: true,
    );
    if (resized == null) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('image_decode_failed'),
            isError: true);
      }
      return;
    }
    setState(() {
      _paymentQrBase64 = BrandMediaHelper.encodeBase64(resized);
      if (_upiIdCtrl.text.trim().isEmpty) {
        _paymentQrMode = 'custom_image';
      }
    });
  }

  Future<void> _pickSignatureImage(AppStrings s) async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final raw = await files.first.readAsBytes();
    if (raw.isEmpty) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('image_decode_failed'),
            isError: true);
      }
      return;
    }
    final resized = BrandMediaHelper.encodeAndResizeImage(
      raw,
      maxDimension: 360,
      preferPng: true,
    );
    if (resized == null) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('image_decode_failed'),
            isError: true);
      }
      return;
    }
    setState(() {
      _signatureBase64 = BrandMediaHelper.encodeBase64(resized);
    });
    if (mounted) {
      UiHelpers.showFeedback(context, s.t('signature_updated_msg'));
    }
  }

  BusinessProfile _draftPreviewProfile(BusinessProfile base) => base.copyWith(
        brandName: _brandCtrl.text.trim().isEmpty
            ? base.brandName
            : _brandCtrl.text.trim(),
        legalName: _legalNameCtrl.text.trim(),
        brandLogoBase64: _brandLogoBase64,
        signatureBase64: _signatureBase64,
        upiId: _upiIdCtrl.text.trim(),
        upiPayeeName: _upiPayeeCtrl.text.trim(),
        paymentQrBase64: _paymentQrBase64,
        paymentQrMode: _paymentQrMode,
        showPaymentQrOnBills: _showPaymentQrOnBills,
      );

  Future<void> _openCustomFieldDialog(AppStrings s, {int? editIndex}) async {
    final existing = editIndex != null ? _customFields[editIndex] : null;
    final currentVal = editIndex != null
        ? _customValueCtrls[editIndex].text
        : '';
    final labelCtrl = TextEditingController(text: existing?.label ?? '');
    final valueCtrl = TextEditingController(text: currentVal);
    String? nameError;
    final result = await showDialog<CustomProfileField>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null
              ? s.t('add_custom_field')
              : s.t('edit_custom_field')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: valueCtrl,
                autofocus: true,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: s.t('field_value'),
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: labelCtrl,
                onChanged: (_) {
                  if (nameError != null) {
                    setDialogState(() => nameError = null);
                  }
                },
                decoration: InputDecoration(
                  labelText: s.t('field_label'),
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  errorText: nameError,
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(s.t('cancel'))),
            FilledButton(
              onPressed: () {
                final lbl = labelCtrl.text.trim();
                if (lbl.isEmpty) {
                  setDialogState(
                      () => nameError = s.t('field_name_required'));
                  return;
                }
                Navigator.pop(
                  ctx,
                  CustomProfileField(
                    key: CustomProfileField.normalizeKey(lbl),
                    label: lbl,
                    value: valueCtrl.text.trim(),
                  ),
                );
              },
              child: Text(s.t('save')),
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      setState(() {
        if (editIndex != null) {
          _customFields[editIndex] = result;
          _customValueCtrls[editIndex].text = result.value;
        } else {
          _customFields.add(result);
          _customValueCtrls.add(TextEditingController(text: result.value));
        }
      });
    }
  }

  Future<void> _saveSettings(
      BusinessProfile latestProfile, AppStrings s) async {
    if (_saving) return;
    final ok = await UiHelpers.confirmDialog(
      context,
      title: s.t('confirm_save'),
      message: s.t('save_changes_q'),
      confirmLabel: s.t('save'),
      cancelLabel: s.t('cancel'),
    );
    if (!ok || _saving) return;

    setState(() => _saving = true);
    try {
      final syncedCustomFields = [
        for (int i = 0; i < _customFields.length; i++)
          CustomProfileField(
            key: _customFields[i].key,
            label: _customFields[i].label,
            value: i < _customValueCtrls.length
                ? _customValueCtrls[i].text.trim()
                : _customFields[i].value,
          ),
      ];
      await widget.service.saveBusinessProfile(
        latestProfile.copyWith(
          brandName: _brandCtrl.text.trim(),
          legalName: _legalNameCtrl.text.trim(),
          tagline: _taglineCtrl.text.trim(),
          phone: _phoneCtrl.text.trim(),
          gstin: _gstinCtrl.text.trim().toUpperCase(),
          businessAddress: _bizAddressCtrl.text.trim(),
          businessPincode: _bizPincodeCtrl.text.trim(),
          businessState: _bizStateCtrl.text.trim(),
          businessStateCode: _bizStateCodeCtrl.text.trim(),
          invoicePrefix: _invoicePrefixCtrl.text.trim().isEmpty
              ? 'INV-'
              : _invoicePrefixCtrl.text.trim(),
          invoiceTerms: _invoiceTermsCtrl.text.trim(),
          website: _websiteCtrl.text.trim(),
          instagramHandle: _instaCtrl.text.trim(),
          instagramUrl: _instaUrlCtrl.text.trim(),
          reviewUrl: _reviewCtrl.text.trim(),
          courierName: _courierCtrl.text.trim(),
          trackingUrl: _trackingUrlCtrl.text.trim(),
          paymentBankLabel: _bankCtrl.text.trim(),
          appLanguage:
              widget.service.languageNotifier.value ?? latestProfile.appLanguage,
          primaryColorHex: _colorHex,
          customFields: syncedCustomFields,
          brandLogoBase64: _brandLogoBase64,
          upiId: _upiIdCtrl.text.trim(),
          upiPayeeName: _upiPayeeCtrl.text.trim(),
          paymentQrBase64: _paymentQrBase64,
          paymentQrMode: _paymentQrMode,
          showPaymentQrOnBills: _showPaymentQrOnBills,
          gstRegime: _gstRegime,
          defaultPurchaseGstMode: _defaultPurchaseGstMode,
          defaultPurchaseTaxInclusive: _defaultPurchaseTaxInclusive,
          autoLinkPurchaseToCashBank: _autoLinkPurchaseToCashBank,
          autoIncludePurchaseItcInGstr3b: _autoIncludePurchaseItcInGstr3b,
          defaultPurchaseAccountId: _defaultPurchaseAccountId,
          defaultPurchasePaymentMode: _defaultPurchasePaymentMode,
          autoUpdateRawStockFromPurchases: _autoUpdateRawStockFromPurchases,
          autoDeductStockOnOrderConfirm: _autoDeductStockOnOrderConfirm,
          blockInsufficientStock: _blockInsufficientStock,
          autoLinkPayrollToCashBank: _autoLinkPayrollToCashBank,
          defaultPayrollAccountId: _defaultPayrollAccountId,
          defaultPayrollPaymentMode: _defaultPayrollPaymentMode,
          blockCreditLimitExceeded: _blockCreditLimitExceeded,
          lockedPeriodMonth: _lockedPeriodMonthCtrl.text.trim(),
          includeDateInSeries: _includeDateInSeries,
          documentSeries: {
            for (final key in VoucherTypeKey.allKeys)
              key: (_documentSeries[key] ??
                      const DocumentSeriesConfig(prefix: 'DOC-'))
                  .copyWith(
                prefix: _seriesPrefixCtrls[key]?.text.trim().isNotEmpty == true
                    ? _seriesPrefixCtrls[key]!.text.trim()
                    : (_documentSeries[key]?.prefix ?? 'DOC-'),
                nextNumber: (int.tryParse(
                            _seriesNextCtrls[key]?.text.trim() ?? '') ??
                        _documentSeries[key]?.nextNumber ??
                        1)
                    .clamp(1, 9999999),
                padding: (int.tryParse(
                            _seriesPadCtrls[key]?.text.trim() ?? '') ??
                        _documentSeries[key]?.padding ??
                        4)
                    .clamp(2, 8),
              ),
          },
          thermalPrinterName: _thermalPrinterName.trim(),
          thermalPrinterAddress: _thermalPrinterAddress.trim(),
          thermalPaperWidthMm: _thermalPaperWidthMm,
          autoPrintReceiptOnPos: _autoPrintReceiptOnPos,
          upiGatewayMode: _upiGatewayMode,
          upiVerifyApiUrl: _upiVerifyApiUrlCtrl.text.trim(),
          upiMerchantId: _upiMerchantIdCtrl.text.trim(),
          defaultSalesCommissionPercent:
              (double.tryParse(_defaultCommissionPctCtrl.text.trim()) ?? 2.0)
                  .clamp(0.0, 50.0),
          autoPostCommissionToPayroll: _autoPostCommissionToPayroll,
          panNumber: _panNumberCtrl.text.trim().toUpperCase(),
          businessEmail: _businessEmailCtrl.text.trim(),
          bankAccountName: _bankAccountNameCtrl.text.trim(),
          bankAccountNumber: _bankAccountNumberCtrl.text.trim(),
          bankIfscCode: _bankIfscCodeCtrl.text.trim().toUpperCase(),
          bankNameBranch: _bankNameBranchCtrl.text.trim(),
          signatureBase64: _signatureBase64,
          defaultDueDays:
              (int.tryParse(_defaultDueDaysCtrl.text.trim()) ?? 7).clamp(0, 365),
        ),
      );
      await widget.service.saveDeliveryRules(
        DeliveryRules(
          mode: _mode,
          flatCharge: double.tryParse(_flatCtrl.text) ?? 50,
          freeThresholdAmount: double.tryParse(_thresholdCtrl.text) ?? 1000,
          belowThresholdCharge: double.tryParse(_belowCtrl.text) ?? 50,
        ),
      );
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('settings_saved'));
      }
    } catch (_) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(TextEditingController ctrl, String label,
      {TextInputType? type, int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: ctrl,
        keyboardType: type,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    );
  }

  Widget _sectionSubhead(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: Colors.grey.shade700,
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  Widget _pairFields(bool wide, Widget first, Widget second) {
    if (!wide) {
      return Column(
        children: [first, second],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: first),
        const SizedBox(width: 10),
        Expanded(child: second),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: widget.service.languageNotifier,
      builder: (context, langOverride, _) {
        return StreamBuilder<BusinessProfile>(
          stream: widget.service.watchBusinessProfile(),
          initialData: widget.profile,
          builder: (context, profSnap) {
            final liveProfile = profSnap.data ?? widget.profile;
            final currentLang = langOverride ?? liveProfile.appLanguage;
            final s = AppStrings(currentLang);
            final primary = Color(_colorHex);

            return Scaffold(
              backgroundColor: widget.embedded
                  ? Colors.transparent
                  : const Color(0xFFF4F7F6),
              appBar: widget.embedded
                  ? null
                  : AppBar(
                      title: Text(s.t('tile_business_app')),
                      backgroundColor: primary,
                      foregroundColor: Colors.white,
                    ),
              body: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: Column(
                    children: [
                      Container(
                        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.black12),
                        ),
                        child: Row(
                          children: [
                            _CompactSettingsSubTab(
                              icon: Icons.storefront_outlined,
                              activeIcon: Icons.storefront_rounded,
                              label: s.t('settings_tab_brand'),
                              selected: _activeSettingsTab == 0,
                              primary: primary,
                              onTap: () =>
                                  setState(() => _activeSettingsTab = 0),
                            ),
                            _CompactSettingsSubTab(
                              icon: Icons.qr_code_2_outlined,
                              activeIcon: Icons.qr_code_2_rounded,
                              label: s.t('settings_tab_payment'),
                              selected: _activeSettingsTab == 1,
                              primary: primary,
                              onTap: () =>
                                  setState(() => _activeSettingsTab = 1),
                            ),
                            _CompactSettingsSubTab(
                              icon: Icons.tune_outlined,
                              activeIcon: Icons.tune_rounded,
                              label: s.t('settings_tab_erp'),
                              selected: _activeSettingsTab == 2,
                              primary: primary,
                              onTap: () =>
                                  setState(() => _activeSettingsTab = 2),
                            ),
                            _CompactSettingsSubTab(
                              icon: Icons.tag_outlined,
                              activeIcon: Icons.tag_rounded,
                              label: s.t('settings_tab_system'),
                              selected: _activeSettingsTab == 3,
                              primary: primary,
                              onTap: () =>
                                  setState(() => _activeSettingsTab = 3),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: IndexedStack(
                          index: _activeSettingsTab,
                          children: [
                            // TAB 0: Brand & Profile
                            ListView(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 12, 16, 28),
                              children: [
                      _CardBox(
                        title: s.t('app_language'),
                        child: SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(
                                  value: 'en', label: Text('English')),
                              ButtonSegment(
                                  value: 'ml', label: Text('മലയാളം')),
                            ],
                            selected: {currentLang},
                            onSelectionChanged: (set) async {
                              final nextLang = set.first;
                              try {
                                await widget.service
                                    .updateAppLanguage(nextLang);
                                if (context.mounted) {
                                  UiHelpers.showFeedback(
                                    context,
                                    AppStrings(nextLang).t('language_updated'),
                                  );
                                }
                              } catch (_) {
                                if (context.mounted) {
                                  UiHelpers.showFeedback(
                                      context, s.t('action_failed'),
                                      isError: true);
                                }
                              }
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _CardBox(
                        title: s.t('business_profile'),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final wide = constraints.maxWidth >= 560;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _sectionSubhead(s.t('profile_group_brand')),
                                Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                        color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Row(
                                    children: [
                                      BusinessLogoAvatar(
                                        profile:
                                            _draftPreviewProfile(liveProfile),
                                        size: 56,
                                        radius: 12,
                                        backgroundColor: Colors.white,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              s.t('brand_logo_section'),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              s.t('brand_logo_sub'),
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: Colors.grey.shade600,
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 6,
                                              children: [
                                                FilledButton.tonalIcon(
                                                  onPressed: () =>
                                                      _pickBrandLogo(s),
                                                  icon: const Icon(
                                                      Icons.upload_rounded,
                                                      size: 16),
                                                  label: Text(
                                                      s.t('upload_logo_btn')),
                                                ),
                                                if (_brandLogoBase64.isNotEmpty)
                                                  TextButton.icon(
                                                    onPressed: () {
                                                      setState(() =>
                                                          _brandLogoBase64 =
                                                              '');
                                                      UiHelpers.showFeedback(
                                                          context,
                                                          s.t('logo_removed_msg'));
                                                    },
                                                    icon: const Icon(
                                                        Icons.delete_outline,
                                                        size: 16,
                                                        color: Colors.red),
                                                    label: Text(
                                                      s.t('remove_logo_btn'),
                                                      style: const TextStyle(
                                                          color: Colors.red),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                _pairFields(
                                  wide,
                                  _field(_brandCtrl, s.t('brand_name')),
                                  _field(_phoneCtrl, s.t('business_phone'),
                                      type: TextInputType.phone),
                                ),
                                _pairFields(
                                  wide,
                                  _field(_taglineCtrl, s.t('tagline')),
                                  _field(_businessEmailCtrl,
                                      s.t('business_email'),
                                      type: TextInputType.emailAddress),
                                ),
                                const Divider(height: 14),
                                _sectionSubhead(s.t('profile_group_gst')),
                                _pairFields(
                                  wide,
                                  _field(_legalNameCtrl, s.t('legal_name')),
                                  _field(_gstinCtrl, s.t('gstin_label')),
                                ),
                                _pairFields(
                                  wide,
                                  _field(_panNumberCtrl, s.t('pan_number_label')),
                                  _field(_bizStateCodeCtrl,
                                      s.t('business_state_code')),
                                ),
                                _field(_bizAddressCtrl, s.t('business_address'),
                                    maxLines: 2),
                                _pairFields(
                                  wide,
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: TextField(
                                      controller: _bizPincodeCtrl,
                                      keyboardType: TextInputType.number,
                                      maxLength: 6,
                                      onChanged: (v) {
                                        if (v.replaceAll(RegExp(r'[^0-9]'), '').length == 6) {
                                          _lookupBusinessPincode(v, s);
                                        }
                                      },
                                      decoration: InputDecoration(
                                        labelText: s.t('business_pincode'),
                                        counterText: '',
                                        floatingLabelBehavior:
                                            FloatingLabelBehavior.always,
                                        isDense: true,
                                        border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(10)),
                                        suffixIcon: _lookingUpBizPin
                                            ? const Padding(
                                                padding: EdgeInsets.all(10),
                                                child: SizedBox(
                                                  width: 16,
                                                  height: 16,
                                                  child: CircularProgressIndicator(
                                                      strokeWidth: 2),
                                                ),
                                              )
                                            : IconButton(
                                                tooltip: s.t('lookup_pincode'),
                                                icon: const Icon(
                                                    Icons.search_rounded,
                                                    size: 18),
                                                onPressed: () =>
                                                    _lookupBusinessPincode(
                                                        _bizPincodeCtrl.text, s),
                                              ),
                                      ),
                                    ),
                                  ),
                                  _field(_bizStateCtrl, s.t('business_state')),
                                ),
                                _pairFields(
                                  wide,
                                  _field(_invoicePrefixCtrl,
                                      s.t('invoice_prefix')),
                                  _field(_defaultDueDaysCtrl,
                                      s.t('default_due_days_label'),
                                      type: TextInputType.number),
                                ),
                                _field(_invoiceTermsCtrl, s.t('invoice_terms'),
                                    maxLines: 3),
                                const Divider(height: 14),
                                _sectionSubhead(
                                    s.t('profile_group_shipping_payment')),
                                _pairFields(
                                  wide,
                                  _field(_courierCtrl, s.t('courier_name')),
                                  _field(_bankCtrl, s.t('payment_bank')),
                                ),
                                _pairFields(
                                  wide,
                                  _field(_bankAccountNameCtrl,
                                      s.t('bank_account_name_label')),
                                  _field(_bankAccountNumberCtrl,
                                      s.t('bank_account_number_label'),
                                      type: TextInputType.number),
                                ),
                                _pairFields(
                                  wide,
                                  _field(_bankIfscCodeCtrl,
                                      s.t('bank_ifsc_label')),
                                  _field(_bankNameBranchCtrl,
                                      s.t('bank_branch_label')),
                                ),
                                _field(_trackingUrlCtrl, s.t('tracking_url'),
                                    type: TextInputType.url),
                                Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                        color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 84,
                                        height: 52,
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                              color: const Color(0xFFCBD5E1)),
                                        ),
                                        alignment: Alignment.center,
                                        child: _signatureBase64.isNotEmpty &&
                                                BusinessProfile
                                                        .decodeBase64Image(
                                                            _signatureBase64) !=
                                                    null
                                            ? ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                                child: Image.memory(
                                                  BusinessProfile
                                                      .decodeBase64Image(
                                                          _signatureBase64)!,
                                                  fit: BoxFit.contain,
                                                  width: 80,
                                                  height: 48,
                                                ),
                                              )
                                            : Icon(
                                                Icons.draw_outlined,
                                                color: Colors.grey.shade400,
                                                size: 24,
                                              ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              s.t('authorised_signature_section'),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              s.t('authorised_signature_sub'),
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: Colors.grey.shade600,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 6,
                                              children: [
                                                FilledButton.tonalIcon(
                                                  onPressed: () =>
                                                      _pickSignatureImage(s),
                                                  icon: const Icon(
                                                      Icons.draw_rounded,
                                                      size: 16),
                                                  label: Text(s.t(
                                                      'upload_signature_btn')),
                                                ),
                                                if (_signatureBase64.isNotEmpty)
                                                  TextButton.icon(
                                                    onPressed: () {
                                                      setState(() =>
                                                          _signatureBase64 =
                                                              '');
                                                    },
                                                    icon: const Icon(
                                                        Icons.delete_outline,
                                                        size: 16,
                                                        color: Colors.red),
                                                    label: Text(
                                                      s.t(
                                                          'remove_signature_btn'),
                                                      style: const TextStyle(
                                                          color: Colors.red),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Divider(height: 14),
                                _sectionSubhead(s.t('profile_group_links')),
                                _pairFields(
                                  wide,
                                  _field(_websiteCtrl, s.t('website'),
                                      type: TextInputType.url),
                                  _field(_instaCtrl, s.t('instagram_handle')),
                                ),
                                _pairFields(
                                  wide,
                                  _field(_instaUrlCtrl, s.t('instagram_url'),
                                      type: TextInputType.url),
                                  _field(_reviewCtrl, s.t('review_url'),
                                      type: TextInputType.url),
                                ),
                                const SizedBox(height: 4),
                                Text(s.t('theme_color'),
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey.shade700)),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 8,
                                  children: _presetColors.map((hex) {
                                    final selected = _colorHex == hex;
                                    return InkWell(
                                      onTap: () {
                                        setState(() => _colorHex = hex);
                                        widget.service.colorNotifier.value =
                                            hex;
                                      },
                                      child: Container(
                                        width: 30,
                                        height: 30,
                                        decoration: BoxDecoration(
                                          color: Color(hex),
                                          shape: BoxShape.circle,
                                          border: selected
                                              ? Border.all(
                                                  color: Colors.black,
                                                  width: 2.5)
                                              : null,
                                        ),
                                        child: selected
                                            ? const Icon(Icons.check,
                                                size: 16, color: Colors.white)
                                            : null,
                                      ),
                                    );
                                  }).toList(),
                                ),
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: double.infinity,
                                  child: FilledButton.icon(
                                    onPressed: _saving
                                        ? null
                                        : () => _saveSettings(liveProfile, s),
                                    icon: _saving
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(Icons.save, size: 18),
                                    label: Text(s.t('save_settings')),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                            ],
                          ),
                          // TAB 1: Payment QR & Delivery
                          ListView(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                            children: [
                      _CardBox(
                        title: s.t('payment_qr_section'),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final wide = constraints.maxWidth >= 560;
                            final previewProf =
                                _draftPreviewProfile(liveProfile);
                            final customQrBytes = previewProf.paymentQrBytes;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.t('payment_qr_sub'),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                _pairFields(
                                  wide,
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: TextField(
                                      controller: _upiIdCtrl,
                                      onChanged: (_) => setState(() {}),
                                      decoration: InputDecoration(
                                        labelText: s.t('upi_id_label'),
                                        hintText: s.t('upi_id_hint'),
                                        floatingLabelBehavior:
                                            FloatingLabelBehavior.always,
                                        isDense: true,
                                        border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: TextField(
                                      controller: _upiPayeeCtrl,
                                      onChanged: (_) => setState(() {}),
                                      decoration: InputDecoration(
                                        labelText: s.t('upi_payee_label'),
                                        floatingLabelBehavior:
                                            FloatingLabelBehavior.always,
                                        isDense: true,
                                        border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  s.t('qr_mode_label'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.grey.shade700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                SizedBox(
                                  width: double.infinity,
                                  child: SegmentedButton<String>(
                                    segments: [
                                      ButtonSegment(
                                        value: 'auto_upi',
                                        icon: const Icon(
                                            Icons.qr_code_2_rounded,
                                            size: 16),
                                        label: Text(s.t('qr_mode_auto_upi')),
                                      ),
                                      ButtonSegment(
                                        value: 'custom_image',
                                        icon: const Icon(
                                            Icons.image_outlined,
                                            size: 16),
                                        label:
                                            Text(s.t('qr_mode_custom_image')),
                                      ),
                                    ],
                                    selected: {_paymentQrMode},
                                    onSelectionChanged: (sel) {
                                      setState(() => _paymentQrMode = sel.first);
                                    },
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    FilledButton.tonalIcon(
                                      onPressed: () =>
                                          _pickPaymentQrImage(s),
                                      icon: const Icon(
                                          Icons.qr_code_scanner_rounded,
                                          size: 17),
                                      label: Text(s.t('upload_qr_btn')),
                                    ),
                                    if (customQrBytes != null)
                                      TextButton.icon(
                                        onPressed: () {
                                          setState(() => _paymentQrBase64 = '');
                                        },
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 16,
                                          color: Colors.red,
                                        ),
                                        label: Text(
                                          s.t('remove_qr_btn'),
                                          style: const TextStyle(
                                              color: Colors.red),
                                        ),
                                      ),
                                  ],
                                ),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(
                                    s.t('show_qr_on_bills_label'),
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    s.t('show_qr_on_bills_sub'),
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  value: _showPaymentQrOnBills,
                                  onChanged: (v) {
                                    setState(() => _showPaymentQrOnBills = v);
                                  },
                                ),
                                if (previewProf.hasAnyPaymentQr) ...[
                                  const SizedBox(height: 8),
                                  PaymentQrCard(
                                    profile: previewProf,
                                    s: s,
                                    note: s.t('qr_preview_title'),
                                    qrSize: 132,
                                    compact: true,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    s.t('universal_qr_preview_note'),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey.shade600,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ],
                                  const SizedBox(height: 10),
                                SizedBox(
                                  width: double.infinity,
                                  child: FilledButton.icon(
                                    onPressed: _saving
                                        ? null
                                        : () => _saveSettings(liveProfile, s),
                                    icon: _saving
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(Icons.save, size: 18),
                                    label: Text(s.t('save_settings')),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 10),
                      _CardBox(
                        title: s.t('upi_verify_settings_title'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.t('upi_verify_settings_sub'),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.grey.shade600,
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: SegmentedButton<String>(
                                segments: [
                                  ButtonSegment(
                                    value: 'manual_utr',
                                    label: Text(s.t('upi_mode_manual_utr'),
                                        style: const TextStyle(fontSize: 11.5)),
                                  ),
                                  ButtonSegment(
                                    value: 'webhook_proxy',
                                    label: Text(s.t('upi_mode_webhook'),
                                        style: const TextStyle(fontSize: 11.5)),
                                  ),
                                ],
                                selected: {_upiGatewayMode},
                                onSelectionChanged: (sel) => setState(
                                    () => _upiGatewayMode = sel.first),
                              ),
                            ),
                            if (_upiGatewayMode == 'webhook_proxy') ...[
                              const SizedBox(height: 10),
                              _field(_upiVerifyApiUrlCtrl,
                                  s.t('upi_gateway_url_label')),
                              _field(_upiMerchantIdCtrl,
                                  s.t('upi_merchant_id_label')),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      _CardBox(
                        title: s.t('thermal_printer_settings'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ThermalPrinterService.supportsDirectBluetooth
                                  ? s.t('thermal_printer_sub')
                                  : s.t('bt_android_only_note'),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.grey.shade600,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: Colors.black12),
                                    ),
                                    child: Text(
                                      _thermalPrinterAddress.isEmpty
                                          ? s.t('no_printer_selected')
                                          : '${_thermalPrinterName.isNotEmpty ? _thermalPrinterName : "Printer"} ($_thermalPrinterAddress)',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton.tonalIcon(
                                  onPressed: _loadingPrinters
                                      ? null
                                      : () => _scanThermalPrinters(s),
                                  icon: _loadingPrinters
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2),
                                        )
                                      : const Icon(
                                          Icons.bluetooth_searching_rounded,
                                          size: 16),
                                  label: Text(s.t('scan_printers_btn')),
                                ),
                              ],
                            ),
                            if (_bondedPrinters.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              DropdownButtonFormField<String>(
                                initialValue: _bondedPrinters.any((d) =>
                                        d.address == _thermalPrinterAddress)
                                    ? _thermalPrinterAddress
                                    : null,
                                isDense: true,
                                decoration: InputDecoration(
                                  labelText: s.t('paired_bt_printers'),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                items: _bondedPrinters
                                    .map((d) => DropdownMenuItem(
                                          value: d.address,
                                          child:
                                              Text('${d.name} (${d.address})'),
                                        ))
                                    .toList(),
                                onChanged: (addr) {
                                  if (addr == null) return;
                                  final dev = _bondedPrinters
                                      .firstWhere((d) => d.address == addr);
                                  setState(() {
                                    _thermalPrinterAddress = dev.address;
                                    _thermalPrinterName = dev.name;
                                  });
                                },
                              ),
                            ],
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: SegmentedButton<int>(
                                    segments: const [
                                      ButtonSegment(
                                          value: 58, label: Text('58mm')),
                                      ButtonSegment(
                                          value: 80, label: Text('80mm')),
                                    ],
                                    selected: {_thermalPaperWidthMm},
                                    onSelectionChanged: (sel) => setState(
                                        () => _thermalPaperWidthMm = sel.first),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      _sendThermalTestPrint(liveProfile, s),
                                  icon: const Icon(Icons.print_outlined,
                                      size: 16),
                                  label: Text(s.t('test_print_btn')),
                                ),
                              ],
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              title: Text(
                                s.t('auto_print_pos_label'),
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                s.t('auto_print_pos_sub'),
                                style: const TextStyle(fontSize: 11),
                              ),
                              value: _autoPrintReceiptOnPos,
                              onChanged: (v) =>
                                  setState(() => _autoPrintReceiptOnPos = v),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      _CardBox(
                        title: s.t('custom_fields'),
                        trailing: TextButton.icon(
                          onPressed: () => _openCustomFieldDialog(s),
                          icon: const Icon(Icons.add, size: 16),
                          label: Text(s.t('add_custom_field'),
                              style: const TextStyle(fontSize: 12)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.t('custom_fields_sub'),
                                style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey.shade600)),
                            const SizedBox(height: 10),
                            ..._customFields.asMap().entries.map((entry) {
                              final i = entry.key;
                              final cf = entry.value;
                              final ctrl = _customValueCtrls[i];
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: ctrl,
                                        decoration: InputDecoration(
                                          labelText:
                                              '${cf.label} ({{${cf.key}}})',
                                          floatingLabelBehavior:
                                              FloatingLabelBehavior.always,
                                          isDense: true,
                                          border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      tooltip: s.t('edit'),
                                      icon: const Icon(Icons.edit_outlined,
                                          size: 18),
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => _openCustomFieldDialog(
                                          s,
                                          editIndex: i),
                                    ),
                                    IconButton(
                                      tooltip: s.t('delete'),
                                      icon: const Icon(Icons.delete_outline,
                                          size: 18, color: Colors.red),
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () async {
                                        final ok =
                                            await UiHelpers.confirmDialog(
                                          context,
                                          title: s.t('delete'),
                                          message: s.t('delete_field_q'),
                                          confirmLabel: s.t('delete'),
                                          cancelLabel: s.t('cancel'),
                                          isDestructive: true,
                                        );
                                        if (ok) {
                                          setState(() {
                                            _customFields.removeAt(i);
                                            _customValueCtrls
                                                .removeAt(i)
                                                .dispose();
                                          });
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      _CardBox(
                        title: s.t('delivery_rules'),
                        child: Column(
                          children: [
                            RadioGroup<DeliveryMode>(
                              groupValue: _mode,
                              onChanged: (v) {
                                if (v != null) setState(() => _mode = v);
                              },
                              child: Column(
                                children: [
                                  RadioListTile<DeliveryMode>(
                                    contentPadding: EdgeInsets.zero,
                                    dense: true,
                                    title: Text(s.t('mode_per_pack'),
                                        style: const TextStyle(fontSize: 13)),
                                    value: DeliveryMode.perPack,
                                  ),
                                  RadioListTile<DeliveryMode>(
                                    contentPadding: EdgeInsets.zero,
                                    dense: true,
                                    title: Text(s.t('mode_threshold'),
                                        style: const TextStyle(fontSize: 13)),
                                    value: DeliveryMode.cartThreshold,
                                  ),
                                  if (_mode == DeliveryMode.cartThreshold)
                                    Row(
                                      children: [
                                        Expanded(
                                            child: _field(_thresholdCtrl,
                                                s.t('free_above'),
                                                type: TextInputType.number)),
                                        const SizedBox(width: 8),
                                        Expanded(
                                            child: _field(_belowCtrl,
                                                s.t('below_charge'),
                                                type: TextInputType.number)),
                                      ],
                                    ),
                                  RadioListTile<DeliveryMode>(
                                    contentPadding: EdgeInsets.zero,
                                    dense: true,
                                    title: Text(s.t('mode_flat'),
                                        style: const TextStyle(fontSize: 13)),
                                    value: DeliveryMode.flatPerOrder,
                                  ),
                                  if (_mode == DeliveryMode.flatPerOrder)
                                    _field(_flatCtrl, s.t('flat_charge'),
                                        type: TextInputType.number),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: _saving
                                    ? null
                                    : () => _saveSettings(liveProfile, s),
                                icon: _saving
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white),
                                      )
                                    : const Icon(Icons.save, size: 18),
                                label: Text(s.t('save_settings')),
                              ),
                            ),
                          ],
                        ),
                      ),
                            ],
                          ),
                          // TAB 2: ERP & Automation
                          ListView(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                            children: [
                      _CardBox(
                        title: s.t('erp_settings_title'),
                        child: StreamBuilder<List<CashAccount>>(
                          stream: widget.service.watchCashAccounts(),
                          builder: (context, accSnap) {
                            final accounts =
                                accSnap.data ?? CashAccount.defaultAccounts();
                            final safeAccId = accounts
                                    .any((a) => a.id == _defaultPurchaseAccountId)
                                ? _defaultPurchaseAccountId
                                : accounts.first.id;
                            final payModes = OrderModel.paymentModes
                                .where((m) => m != 'COD' && m != 'Promotion')
                                .toList();
                            final safeMode =
                                payModes.contains(_defaultPurchasePaymentMode)
                                    ? _defaultPurchasePaymentMode
                                    : payModes.first;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.t('erp_settings_sub'),
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color: Colors.grey.shade600),
                                ),
                                const SizedBox(height: 10),
                                DropdownButtonFormField<String>(
                                  initialValue:
                                      _gstRegime == 'composition'
                                          ? 'composition'
                                          : 'regular',
                                  isDense: true,
                                  decoration: InputDecoration(
                                    labelText: s.t('gst_regime_label'),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(10)),
                                  ),
                                  items: [
                                    DropdownMenuItem(
                                      value: 'regular',
                                      child: Text(s.t('gst_regime_regular')),
                                    ),
                                    DropdownMenuItem(
                                      value: 'composition',
                                      child:
                                          Text(s.t('gst_regime_composition')),
                                    ),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => _gstRegime = v);
                                    }
                                  },
                                ),
                                const SizedBox(height: 10),
                                DropdownButtonFormField<String>(
                                  initialValue: PurchaseModel.gstModes
                                          .contains(_defaultPurchaseGstMode)
                                      ? _defaultPurchaseGstMode
                                      : 'item_wise',
                                  isDense: true,
                                  decoration: InputDecoration(
                                    labelText:
                                        s.t('default_purchase_gst_mode'),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(10)),
                                  ),
                                  items: [
                                    DropdownMenuItem(
                                      value: 'item_wise',
                                      child: Text(s.t('gst_mode_item_wise')),
                                    ),
                                    DropdownMenuItem(
                                      value: 'bill_level',
                                      child: Text(s.t('gst_mode_bill_level')),
                                    ),
                                    DropdownMenuItem(
                                      value: 'non_gst',
                                      child: Text(s.t('gst_mode_non_gst')),
                                    ),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(
                                          () => _defaultPurchaseGstMode = v);
                                    }
                                  },
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: DropdownButtonFormField<String>(
                                        initialValue: safeAccId,
                                        isDense: true,
                                        decoration: InputDecoration(
                                          labelText:
                                              s.t('default_purchase_account'),
                                          border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10)),
                                        ),
                                        items: accounts
                                            .map((a) => DropdownMenuItem(
                                                value: a.id,
                                                child: Text(a.name)))
                                            .toList(),
                                        onChanged: (v) {
                                          if (v != null) {
                                            setState(() =>
                                                _defaultPurchaseAccountId = v);
                                          }
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: DropdownButtonFormField<String>(
                                        initialValue: safeMode,
                                        isDense: true,
                                        decoration: InputDecoration(
                                          labelText:
                                              s.t('default_purchase_mode'),
                                          border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10)),
                                        ),
                                        items: payModes
                                            .map((m) => DropdownMenuItem(
                                                value: m, child: Text(m)))
                                            .toList(),
                                        onChanged: (v) {
                                          if (v != null) {
                                            setState(() =>
                                                _defaultPurchasePaymentMode =
                                                    v);
                                          }
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(
                                    s.t('default_purchase_tax_type'),
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600),
                                  ),
                                  subtitle: Text(
                                    _defaultPurchaseTaxInclusive
                                        ? s.t('gst_inclusive')
                                        : s.t('gst_exclusive'),
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  value: _defaultPurchaseTaxInclusive,
                                  onChanged: (v) => setState(
                                      () => _defaultPurchaseTaxInclusive = v),
                                ),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(
                                    s.t('auto_link_purchase_cash'),
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600),
                                  ),
                                  subtitle: Text(
                                    s.t('auto_link_purchase_cash_sub'),
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  value: _autoLinkPurchaseToCashBank,
                                  onChanged: (v) => setState(
                                      () => _autoLinkPurchaseToCashBank = v),
                                ),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(
                                    s.t('auto_include_itc_gstr3b'),
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600),
                                  ),
                                  subtitle: Text(
                                    s.t('auto_include_itc_gstr3b_sub'),
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  value: _autoIncludePurchaseItcInGstr3b,
                                  onChanged: (v) => setState(() =>
                                      _autoIncludePurchaseItcInGstr3b = v),
                                ),
                                const Divider(height: 16),
                                _sectionSubhead(s.t('erp_mfg_settings_sub')),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(
                                    s.t('auto_update_raw_purchase'),
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600),
                                  ),
                                  subtitle: Text(
                                    s.t('auto_update_raw_purchase_sub'),
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  value: _autoUpdateRawStockFromPurchases,
                                  onChanged: (v) => setState(() =>
                                      _autoUpdateRawStockFromPurchases = v),
                                ),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(
                                    s.t('auto_deduct_order_stock'),
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600),
                                  ),
                                  subtitle: Text(
                                    s.t('auto_deduct_order_stock_sub'),
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  value: _autoDeductStockOnOrderConfirm,
                                  onChanged: (v) => setState(() =>
                                      _autoDeductStockOnOrderConfirm = v),
                                ),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(
                                    s.t('block_insufficient_stock'),
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600),
                                  ),
                                  subtitle: Text(
                                    s.t('block_insufficient_stock_sub'),
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  value: _blockInsufficientStock,
                                  onChanged: (v) => setState(
                                      () => _blockInsufficientStock = v),
                                ),
                                const Divider(height: 16),
                                _sectionSubhead(s.t('erp_payroll_settings_sub')),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(
                                    s.t('auto_link_payroll_cash'),
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600),
                                  ),
                                  subtitle: Text(
                                    s.t('auto_link_payroll_cash_sub'),
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  value: _autoLinkPayrollToCashBank,
                                  onChanged: (v) => setState(
                                      () => _autoLinkPayrollToCashBank = v),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Expanded(
                                      child: DropdownButtonFormField<String>(
                                        initialValue: accounts.any((a) =>
                                                a.id ==
                                                _defaultPayrollAccountId)
                                            ? _defaultPayrollAccountId
                                            : accounts.first.id,
                                        isDense: true,
                                        decoration: InputDecoration(
                                          labelText:
                                              s.t('default_payroll_account'),
                                          border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10)),
                                        ),
                                        items: accounts
                                            .map((a) => DropdownMenuItem(
                                                value: a.id,
                                                child: Text(a.name)))
                                            .toList(),
                                        onChanged: (v) {
                                          if (v != null) {
                                            setState(() =>
                                                _defaultPayrollAccountId = v);
                                          }
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: DropdownButtonFormField<String>(
                                        initialValue: payModes.contains(
                                                _defaultPayrollPaymentMode)
                                            ? _defaultPayrollPaymentMode
                                            : payModes.first,
                                        isDense: true,
                                        decoration: InputDecoration(
                                          labelText:
                                              s.t('default_payroll_mode'),
                                          border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10)),
                                        ),
                                        items: payModes
                                            .map((m) => DropdownMenuItem(
                                                value: m, child: Text(m)))
                                            .toList(),
                                        onChanged: (v) {
                                          if (v != null) {
                                            setState(() =>
                                                _defaultPayrollPaymentMode = v);
                                          }
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                                const Divider(height: 16),
                                _sectionSubhead(s.t('tab_period_credit_policy')),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(
                                    s.t('block_credit_limit_setting'),
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600),
                                  ),
                                  subtitle: Text(
                                    s.t('block_credit_limit_sub'),
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  value: _blockCreditLimitExceeded,
                                  onChanged: (v) => setState(
                                      () => _blockCreditLimitExceeded = v),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: _lockedPeriodMonthCtrl,
                                  decoration: InputDecoration(
                                    labelText: s.t('period_lock_month'),
                                    hintText: 'YYYY-MM',
                                    helperText: s.t('period_lock_sub'),
                                    helperMaxLines: 2,
                                    isDense: true,
                                    border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                                const Divider(height: 16),
                                _sectionSubhead(s.t('erp_commission_settings')),
                                _field(
                                  _defaultCommissionPctCtrl,
                                  s.t('default_commission_pct'),
                                  type: const TextInputType.numberWithOptions(
                                      decimal: true),
                                ),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(
                                    s.t('auto_post_commission_payroll'),
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600),
                                  ),
                                  value: _autoPostCommissionToPayroll,
                                  onChanged: (v) => setState(() =>
                                      _autoPostCommissionToPayroll = v),
                                ),
                                const SizedBox(height: 10),
                                SizedBox(
                                  width: double.infinity,
                                  child: FilledButton.icon(
                                    onPressed: _saving
                                        ? null
                                        : () => _saveSettings(liveProfile, s),
                                    icon: _saving
                                        ? UiHelpers.buttonSpinner(
                                            color: Colors.white)
                                        : const Icon(Icons.save, size: 18),
                                    label: Text(s.t('save_settings')),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                            ],
                          ),
                          // TAB 3: Document Series & Account
                          ListView(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                            children: [
                      _CardBox(
                        title: s.t('doc_series_title'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.t('doc_series_sub'),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.grey.shade600,
                              ),
                            ),
                            const SizedBox(height: 10),
                            for (final typeKey in VoucherTypeKey.allKeys) ...[
                              _buildSeriesRow(
                                typeKey: typeKey,
                                s: s,
                                primary: primary,
                              ),
                              const Divider(height: 14),
                            ],
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: primary.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                    color: primary.withValues(alpha: 0.25)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    dense: true,
                                    title: Text(
                                      s.t('include_date_global_label'),
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: primary,
                                      ),
                                    ),
                                    subtitle: Text(
                                      s.t('include_date_global_sub'),
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    value: _includeDateInSeries,
                                    onChanged: (v) {
                                      setState(() {
                                        _includeDateInSeries = v;
                                        for (final k in VoucherTypeKey.allKeys) {
                                          final existing = _documentSeries[k] ??
                                              const DocumentSeriesConfig(
                                                  prefix: 'DOC-');
                                          _documentSeries[k] = existing.copyWith(
                                            clearIncludeDate: true,
                                          );
                                        }
                                      });
                                    },
                                  ),
                                  if (VoucherTypeKey.allKeys.any((k) =>
                                      _documentSeries[k]?.includeDate != null))
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: TextButton.icon(
                                        onPressed: () {
                                          setState(() {
                                            for (final k
                                                in VoucherTypeKey.allKeys) {
                                              final existing =
                                                  _documentSeries[k];
                                              if (existing != null) {
                                                _documentSeries[k] =
                                                    existing.copyWith(
                                                  clearIncludeDate: true,
                                                );
                                              }
                                            }
                                          });
                                        },
                                        icon: const Icon(Icons.sync, size: 15),
                                        label: Text(
                                            s.t('reset_date_follow_global')),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: _saving
                                    ? null
                                    : () => _saveSettings(liveProfile, s),
                                icon: _saving
                                    ? UiHelpers.buttonSpinner(
                                        color: Colors.white)
                                    : const Icon(Icons.save, size: 18),
                                label: Text(s.t('save_settings')),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red,
                            side: BorderSide(color: Colors.red.shade200),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () async {
                            final ok = await UiHelpers.confirmDialog(
                              context,
                              title: s.t('confirm_sign_out'),
                              message: s.t('sign_out_q'),
                              confirmLabel: s.t('sign_out'),
                              cancelLabel: s.t('cancel'),
                              isDestructive: true,
                            );
                            if (!ok) return;
                            if (!widget.embedded &&
                                context.mounted &&
                                Navigator.canPop(context)) {
                              Navigator.pop(context);
                            }
                            await FirebaseAuth.instance.signOut();
                          },
                          icon: const Icon(Icons.logout, size: 18),
                          label: Text(s.t('sign_out'),
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w600)),
                        ),
                      ),
                            ],
                          ),
                        ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _seriesLabel(AppStrings s, String typeKey) {
    switch (typeKey) {
      case VoucherTypeKey.saleInvoice:
        return s.t('tile_sale_invoice');
      case VoucherTypeKey.mobilePos:
        return s.t('tile_mobile_pos');
      case VoucherTypeKey.quotation:
        return s.t('tile_estimate_quotation');
      case VoucherTypeKey.proforma:
        return s.t('tile_proforma_invoice');
      case VoucherTypeKey.saleOrder:
        return s.t('tile_sale_order');
      case VoucherTypeKey.deliveryChallan:
        return s.t('tile_delivery_challan');
      case VoucherTypeKey.paymentIn:
        return s.t('tile_payment_in');
      case VoucherTypeKey.creditNote:
        return s.t('tile_sale_return');
      case VoucherTypeKey.purchaseOrder:
        return s.t('tile_purchase_order');
      case VoucherTypeKey.purchaseBill:
        return s.t('tile_purchase_bills');
      case VoucherTypeKey.paymentOut:
        return s.t('tile_payment_out');
      case VoucherTypeKey.debitNote:
        return s.t('tile_purchase_return');
      case VoucherTypeKey.stockTransfer:
        return s.t('tile_branch_transfers');
      case VoucherTypeKey.productionRequest:
        return s.t('tab_production_queue');
      default:
        return typeKey;
    }
  }

  Widget _buildSeriesRow({
    required String typeKey,
    required AppStrings s,
    required Color primary,
  }) {
    final cfg =
        _documentSeries[typeKey] ?? const DocumentSeriesConfig(prefix: 'DOC-');
    final pCtrl = _seriesPrefixCtrls[typeKey];
    final nCtrl = _seriesNextCtrls[typeKey];
    final dCtrl = _seriesPadCtrls[typeKey];
    final previewText = cfg
        .copyWith(
          prefix: pCtrl?.text.trim().isNotEmpty == true
              ? pCtrl!.text.trim()
              : cfg.prefix,
          nextNumber: (int.tryParse(nCtrl?.text.trim() ?? '') ?? cfg.nextNumber)
              .clamp(1, 9999999),
          padding: (int.tryParse(dCtrl?.text.trim() ?? '') ?? cfg.padding)
              .clamp(2, 8),
        )
        .preview(
          DateTime.now(),
          globalIncludeDate: _includeDateInSeries,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _seriesLabel(s, typeKey),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${s.t("preview_label")}: $previewText',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: primary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: TextField(
                controller: pCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: s.t('invoice_prefix'),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 2,
              child: TextField(
                controller: nCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: s.t('next_seq_label'),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 2,
              child: TextField(
                controller: dCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: s.t('padding_digits_label'),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  s.t('include_fy_label'),
                  style: const TextStyle(fontSize: 11.5),
                ),
                value: cfg.includeFy,
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _documentSeries[typeKey] = cfg.copyWith(includeFy: v);
                  });
                },
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  s.t('include_date_series_label'),
                  style: const TextStyle(fontSize: 11.5),
                ),
                value: cfg.effectiveIncludeDate(_includeDateInSeries),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _documentSeries[typeKey] = cfg.copyWith(
                      includeDate: v == _includeDateInSeries ? null : v,
                      clearIncludeDate: v == _includeDateInSeries,
                    );
                  });
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CardBox extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;

  const _CardBox({required this.title, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 14)),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _CompactSettingsSubTab extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final Color primary;
  final VoidCallback onTap;

  const _CompactSettingsSubTab({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.primary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: selected
            ? primary.withValues(alpha: 0.11)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: selected
                  ? Border(
                      bottom: BorderSide(color: primary, width: 2.2),
                    )
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  selected ? activeIcon : icon,
                  size: 17,
                  color: selected ? primary : const Color(0xFF475569),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? primary : const Color(0xFF334155),
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
