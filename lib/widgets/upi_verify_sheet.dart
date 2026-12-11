import 'package:flutter/material.dart';
import '../models/business_profile.dart';
import '../models/order_model.dart';
import '../services/app_strings.dart';
import '../services/firestore_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../services/upi_verification_service.dart';
import 'brand_media_widgets.dart';
import 'compact_ui.dart';

class UpiVerifySheet extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final OrderModel order;
  final AppStrings s;

  const UpiVerifySheet({
    super.key,
    required this.service,
    required this.profile,
    required this.order,
    required this.s,
  });

  static Future<void> open(
    BuildContext context, {
    required FirestoreService service,
    required BusinessProfile profile,
    required OrderModel order,
    required AppStrings s,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => UpiVerifySheet(
        service: service,
        profile: profile,
        order: order,
        s: s,
      ),
    );
  }

  @override
  State<UpiVerifySheet> createState() => _UpiVerifySheetState();
}

class _UpiVerifySheetState extends State<UpiVerifySheet> {
  late final TextEditingController _utrCtrl;
  late final TextEditingController _amountCtrl;
  late String _refId;
  bool _checkingGateway = false;
  bool _saving = false;
  String? _gatewayStatusMsg;

  @override
  void initState() {
    super.initState();
    _refId = widget.order.upiRefId.trim().isNotEmpty
        ? widget.order.upiRefId.trim()
        : UpiVerificationService.generateUpiRef(
            widget.order.displayInvoiceNumber,
            widget.order.createdAt,
          );
    _utrCtrl = TextEditingController(text: widget.order.upiTransactionUtr);
    final due = widget.order.balanceDue > 0.01
        ? widget.order.balanceDue
        : widget.order.totalAmount;
    _amountCtrl = TextEditingController(text: due.toStringAsFixed(0));
  }

  @override
  void dispose() {
    _utrCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _checkGatewayStatus() async {
    final s = widget.s;
    final expectedAmt =
        double.tryParse(_amountCtrl.text.trim()) ?? widget.order.balanceDue;
    setState(() {
      _checkingGateway = true;
      _gatewayStatusMsg = null;
    });
    final res = await UpiVerificationService.verifyViaGatewayProxy(
      apiUrl: widget.profile.upiVerifyApiUrl,
      merchantId: widget.profile.upiMerchantId,
      refId: _refId,
      expectedAmount: expectedAmt,
      utr: _utrCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _checkingGateway = false;
      if (res.utr.isNotEmpty) {
        _utrCtrl.text = res.utr;
      }
      _gatewayStatusMsg = res.verified
          ? '${s.t('upi_status_verified')}${res.utr.isNotEmpty ? " (${res.utr})" : ""}'
          : '${s.t('upi_gateway_not_confirmed')}${res.message.isNotEmpty ? " · ${res.message}" : ""}';
    });
    if (res.verified) {
      await _saveVerification(
        markPaid: true,
        method: 'gateway_verified',
      );
    }
  }

  Future<void> _saveVerification({
    required bool markPaid,
    String method = 'utr_verified',
  }) async {
    final s = widget.s;
    final utr = UpiVerificationService.normalizeUtr(_utrCtrl.text);
    if (markPaid && utr.isEmpty) {
      UiHelpers.showFeedback(context, s.t('enter_utr_required'), isError: true);
      return;
    }
    if (utr.isNotEmpty && !UpiVerificationService.isValidUtr(utr)) {
      UiHelpers.showFeedback(context, s.t('invalid_utr_hint'), isError: true);
      return;
    }
    final amountToMark = double.tryParse(_amountCtrl.text.trim());
    setState(() => _saving = true);
    try {
      await widget.service.verifyOrderUpiPayment(
        order: widget.order,
        utrNumber: utr,
        verificationMethod: markPaid ? method : 'pending',
        upiRefId: _refId,
        markOrderPaid: markPaid,
        paidAmount: amountToMark,
      );
      if (!mounted) return;
      Navigator.pop(context);
      UiHelpers.showFeedback(
        context,
        markPaid ? s.t('upi_verified_saved') : s.t('upi_ref_saved'),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final hasGateway = widget.profile.upiGatewayMode == 'webhook_proxy' &&
        widget.profile.upiVerifyApiUrl.trim().isNotEmpty;
    final qrAmount =
        double.tryParse(_amountCtrl.text.trim()) ?? widget.order.balanceDue;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 6,
        bottom: MediaQuery.of(context).viewInsets.bottom + 18,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.verified_outlined, color: primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${s.t('verify_upi_payment')} · ${widget.order.displayInvoiceNumber}',
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${widget.order.customerName} · ${TemplateEngine.formatMoney(widget.order.totalAmount)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Text(
                    '${s.t('upi_ref_label')}: ',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Expanded(
                    child: SelectableText(
                      _refId,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: primary,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: widget.order.upiVerificationStatus == 'verified'
                          ? Colors.green.shade50
                          : Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      widget.order.upiVerificationStatus.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: widget.order.upiVerificationStatus == 'verified'
                            ? Colors.green.shade800
                            : Colors.orange.shade900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.profile.hasAnyPaymentQr) ...[
              const SizedBox(height: 10),
              PaymentQrCard(
                profile: widget.profile,
                s: s,
                amount: qrAmount > 0 ? qrAmount : null,
                note: 'Bill ${widget.order.displayInvoiceNumber}',
                trRef: _refId,
                qrSize: 136,
                compact: true,
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _utrCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: s.t('upi_utr_label'),
                      hintText: '12-digit UTR / RRN',
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: s.t('amount'),
                      prefixText: '₹',
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (_gatewayStatusMsg != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade200),
                ),
                child: Text(
                  _gatewayStatusMsg!,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (hasGateway) ...[
              OutlinedButton.icon(
                style: CompactButtonStyles.outlined(fg: primary),
                onPressed: _checkingGateway || _saving
                    ? null
                    : _checkGatewayStatus,
                icon: _checkingGateway
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync_rounded, size: 17),
                label: Text(s.t('check_gateway_status')),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () => _saveVerification(markPaid: false),
                    child: Text(s.t('save_upi_ref')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    style: CompactButtonStyles.filled(Colors.green.shade700),
                    onPressed: _saving
                        ? null
                        : () => _saveVerification(markPaid: true),
                    icon: const Icon(Icons.check_circle_outline, size: 17),
                    label: Text(s.t('verify_mark_paid')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
