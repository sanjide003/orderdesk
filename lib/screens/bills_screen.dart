import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/business_profile.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../services/app_strings.dart';
import '../services/firestore_service.dart';
import '../services/pdf_document_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';

class BillsScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final List<ProductModel> products;
  final List<OrderModel> orders;
  final AppStrings s;
  final bool embedded;

  const BillsScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.products,
    required this.orders,
    required this.s,
    this.embedded = false,
  });

  @override
  State<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends State<BillsScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final Set<String> _selectedIds = {};
  String _searchQuery = '';
  String _filterMode = 'all'; // all, ready, dispatched, unpaid
  bool _twoSlipsPerPage = true;
  bool _busy = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<OrderModel> _filteredOrders(List<OrderModel> orders) {
    return orders.where((o) {
      if (_filterMode == 'ready' &&
          o.status != 'Address Received' &&
          o.status != 'Confirmed') {
        return false;
      }
      if (_filterMode == 'dispatched' && o.status != 'Dispatched') {
        return false;
      }
      if (_filterMode == 'unpaid' && !o.isPaymentPending) {
        return false;
      }
      if (_filterMode == 'promo' && !o.isPromotional) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final match = o.customerName.toLowerCase().contains(q) ||
            o.phone.toLowerCase().contains(q) ||
            o.displayInvoiceNumber.toLowerCase().contains(q) ||
            o.trackingId.toLowerCase().contains(q) ||
            o.itemsSummary.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();
  }

  Future<void> _exportPdf({
    required Future<Uint8List> Function() buildBytes,
    required String filename,
    required bool downloadDirect,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await buildBytes();
      if (downloadDirect) {
        await PdfDocumentService.downloadOrSharePdf(bytes, filename);
      } else {
        await PdfDocumentService.printOrPreviewA4(bytes, filename);
      }
    } catch (e) {
      if (mounted) {
        UiHelpers.showFeedback(
          context,
          '${widget.s.t('action_failed')}: $e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showDocActionDialog({
    required String title,
    required String filename,
    required Future<Uint8List> Function() buildBytes,
  }) async {
    final s = widget.s;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, 'download'),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: Text(s.t('download_pdf')),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, 'print'),
                icon: const Icon(Icons.print_rounded, size: 18),
                label: Text(s.t('print_preview_a4')),
              ),
            ],
          ),
        ),
      ),
    );
    if (action == null) return;
    await _exportPdf(
      buildBytes: buildBytes,
      filename: filename,
      downloadDirect: action == 'download',
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final orders = _filteredOrders(widget.orders);
    final selectedOrders =
        widget.orders.where((o) => _selectedIds.contains(o.id)).toList();
    final df = DateFormat('dd MMM yy');

    final bodyContent = Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (v) =>
                          setState(() => _searchQuery = v.trim()),
                      decoration: InputDecoration(
                        hintText: s.t('search_orders'),
                        prefixIcon: const Icon(Icons.search, size: 18),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close, size: 17),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterChip('all', s.t('all'), primary),
                    const SizedBox(width: 6),
                    _filterChip('ready', s.t('filter_ready_dispatch'), primary),
                    const SizedBox(width: 6),
                    _filterChip('dispatched', 'Dispatched', primary),
                    const SizedBox(width: 6),
                    _filterChip('unpaid', s.t('pending_pay'), primary),
                    const SizedBox(width: 6),
                    _filterChip(
                      'promo',
                      s.t('filter_promotion'),
                      Colors.purple.shade700,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            avatar: const Icon(Icons.checklist_rounded, size: 15),
                            label: Text(s.t('select_ready_orders'),
                                style: const TextStyle(fontSize: 11.5)),
                            onPressed: () {
                              setState(() {
                                _selectedIds.clear();
                                for (final o in orders) {
                                  if (o.status == 'Address Received' ||
                                      o.status == 'Confirmed') {
                                    _selectedIds.add(o.id);
                                  }
                                }
                              });
                            },
                          ),
                          const SizedBox(width: 6),
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            avatar: const Icon(Icons.select_all, size: 15),
                            label: Text(s.t('select_all'),
                                style: const TextStyle(fontSize: 11.5)),
                            onPressed: () {
                              setState(() {
                                _selectedIds.addAll(orders.map((o) => o.id));
                              });
                            },
                          ),
                          if (_selectedIds.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            ActionChip(
                              visualDensity: VisualDensity.compact,
                              avatar: const Icon(Icons.clear, size: 15),
                              label: Text(s.t('clear_selection'),
                                  style: const TextStyle(fontSize: 11.5)),
                              onPressed: () =>
                                  setState(() => _selectedIds.clear()),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  SegmentedButton<bool>(
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(s.t('slip_layout_1'),
                            style: const TextStyle(fontSize: 10.5)),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(s.t('slip_layout_2'),
                            style: const TextStyle(fontSize: 10.5)),
                      ),
                    ],
                    selected: {_twoSlipsPerPage},
                    onSelectionChanged: (set) =>
                        setState(() => _twoSlipsPerPage = set.first),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_busy) const LinearProgressIndicator(minHeight: 2),
        if (selectedOrders.isNotEmpty)
          Container(
            width: double.infinity,
            color: primary.withValues(alpha: 0.08),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${selectedOrders.length} ${s.t('selected_orders_count')}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                    color: primary,
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: primary,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: _busy
                            ? null
                            : () => _showDocActionDialog(
                                  title: s.t('pick_list_pdf'),
                                  filename:
                                      'pick_list_${selectedOrders.length}_orders.pdf',
                                  buildBytes: () =>
                                      PdfDocumentService.buildPickListPdf(
                                    orders: selectedOrders,
                                    profile: widget.profile,
                                  ),
                                ),
                        icon: const Icon(Icons.fact_check_outlined, size: 16),
                        label: Text(s.t('pick_list_pdf'),
                            style: const TextStyle(fontSize: 12)),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.indigo.shade700,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: _busy
                            ? null
                            : () => _showDocActionDialog(
                                  title:
                                      '${s.t("packing_slip_pdf")} (${_twoSlipsPerPage ? s.t("slip_layout_2") : s.t("slip_layout_1")})',
                                  filename:
                                      'packing_slips_${selectedOrders.length}_orders.pdf',
                                  buildBytes: () =>
                                      PdfDocumentService.buildPackingSlipsPdf(
                                    orders: selectedOrders,
                                    profile: widget.profile,
                                    twoPerPage: _twoSlipsPerPage,
                                  ),
                                ),
                        icon: const Icon(Icons.local_shipping_outlined, size: 16),
                        label: Text(s.t('packing_slip_pdf'),
                            style: const TextStyle(fontSize: 12)),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: _busy
                            ? null
                            : () {
                                final billable = selectedOrders
                                    .where((o) => !o.isPromotional)
                                    .toList();
                                if (billable.isEmpty) {
                                  UiHelpers.showFeedback(
                                    context,
                                    s.t('promo_no_gst_bill_msg'),
                                    isError: true,
                                  );
                                  return;
                                }
                                _showDocActionDialog(
                                  title: s.t('gst_invoice_pdf'),
                                  filename:
                                      'gst_invoices_${billable.length}_orders.pdf',
                                  buildBytes: () =>
                                      PdfDocumentService.buildGstTaxInvoicesPdf(
                                    orders: billable,
                                    profile: widget.profile,
                                    products: widget.products,
                                  ),
                                );
                              },
                        icon: const Icon(Icons.picture_as_pdf_outlined,
                            size: 16),
                        label: Text(s.t('gst_invoice_pdf'),
                            style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: orders.isEmpty
              ? Center(
                  child: Text(
                    s.t('no_orders_yet'),
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),
                )
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1000),
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                      itemCount: orders.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (ctx, i) {
                        final o = orders[i];
                        final checked = _selectedIds.contains(o.id);
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: checked ? primary : Colors.black12,
                              width: checked ? 1.5 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Checkbox(
                                    value: checked,
                                    visualDensity: VisualDensity.compact,
                                    onChanged: (v) {
                                      setState(() {
                                        if (v == true) {
                                          _selectedIds.add(o.id);
                                        } else {
                                          _selectedIds.remove(o.id);
                                        }
                                      });
                                    },
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '${o.customerName}  ·  ${o.displayInvoiceNumber}',
                                                style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 13.5),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            Text(
                                              o.isPromotional
                                                  ? '₹0 · ${s.t("btn_free")}'
                                                  : TemplateEngine.formatMoney(
                                                      o.totalAmount),
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 14,
                                                color: o.isPromotional
                                                    ? Colors.purple.shade700
                                                    : primary,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          o.isPromotional
                                              ? '${o.phone}  ·  ${df.format(o.createdAt)}  ·  ${s.t("promo_badge")}${o.pincode.isNotEmpty ? "  ·  PIN: ${o.pincode}" : ""}'
                                              : '${o.phone}  ·  ${df.format(o.createdAt)}  ·  ${o.paymentStatus}${o.paymentMode.isNotEmpty ? " (${o.paymentMode})" : ""}${o.pincode.isNotEmpty ? "  ·  PIN: ${o.pincode}" : ""}',
                                          style: TextStyle(
                                              fontSize: 11.5,
                                              color: o.isPromotional
                                                  ? Colors.purple.shade700
                                                  : Colors.grey.shade700),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (o.itemsSummary.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(
                                      left: 36, top: 2, bottom: 6),
                                  child: Text(
                                    o.itemsSummary,
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey.shade800),
                                  ),
                                ),
                              Padding(
                                padding: const EdgeInsets.only(left: 36),
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    if (!o.isPromotional)
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        onPressed: _busy
                                            ? null
                                            : () => _showDocActionDialog(
                                                  title:
                                                      '${s.t("gst_invoice_pdf")} (${o.displayInvoiceNumber})',
                                                  filename:
                                                      '${o.displayInvoiceNumber}_invoice.pdf',
                                                  buildBytes: () =>
                                                      PdfDocumentService
                                                          .buildGstTaxInvoicesPdf(
                                                    orders: [o],
                                                    profile: widget.profile,
                                                    products: widget.products,
                                                  ),
                                                ),
                                        icon: const Icon(
                                            Icons.picture_as_pdf_outlined,
                                            size: 15),
                                        label: Text(s.t('gst_invoice_pdf'),
                                            style: const TextStyle(
                                                fontSize: 11.5)),
                                      ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: _busy
                                          ? null
                                          : () => _showDocActionDialog(
                                                title:
                                                    '${s.t("packing_slip_pdf")} (${o.displayInvoiceNumber})',
                                                filename:
                                                    '${o.displayInvoiceNumber}_packing_slip.pdf',
                                                buildBytes: () =>
                                                    PdfDocumentService
                                                        .buildPackingSlipsPdf(
                                                  orders: [o],
                                                  profile: widget.profile,
                                                  twoPerPage: _twoSlipsPerPage,
                                                ),
                                              ),
                                      icon: const Icon(
                                          Icons.local_shipping_outlined,
                                          size: 15),
                                      label: Text(s.t('packing_slip_pdf'),
                                          style:
                                              const TextStyle(fontSize: 11.5)),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
        ),
      ],
    );

    if (widget.embedded) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: bodyContent,
      );
    }
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F6),
      appBar: AppBar(
        title: Text(s.t('bills_print_title')),
        backgroundColor: primary,
        foregroundColor: Colors.white,
      ),
      body: bodyContent,
    );
  }

  Widget _filterChip(String value, String label, Color primary) {
    final selected = _filterMode == value;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          color: selected ? Colors.white : Colors.black87,
        ),
      ),
      selected: selected,
      selectedColor: primary,
      backgroundColor: Colors.grey.shade200,
      visualDensity: VisualDensity.compact,
      onSelected: (_) => setState(() => _filterMode = value),
    );
  }
}
