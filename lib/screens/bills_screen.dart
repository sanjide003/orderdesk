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
import '../services/thermal_printer_service.dart';
import '../services/ui_helpers.dart';
import '../widgets/compact_ui.dart';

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
  DateFilterSelection _dateFilter = DateFilterSelection.today;
  bool _twoSlipsPerPage = true;
  bool _busy = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<OrderModel> _filteredOrders(List<OrderModel> orders) {
    return orders.where((o) {
      if (!_dateFilter.matches(o.createdAt)) {
        return false;
      }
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
        CompactHeaderBar(
          line1Left: Row(
            children: [
              PopupMenuButton<String>(
                tooltip: s.t('select_all'),
                onSelected: (act) {
                  setState(() {
                    if (act == 'ready') {
                      _selectedIds.clear();
                      for (final o in orders) {
                        if (o.status == 'Address Received' ||
                            o.status == 'Confirmed') {
                          _selectedIds.add(o.id);
                        }
                      }
                    } else if (act == 'all') {
                      _selectedIds.addAll(orders.map((o) => o.id));
                    } else if (act == 'clear') {
                      _selectedIds.clear();
                    }
                  });
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'ready',
                    height: 36,
                    child: Row(
                      children: [
                        const Icon(Icons.checklist_rounded, size: 16),
                        const SizedBox(width: 8),
                        Text(s.t('select_ready_orders'),
                            style: const TextStyle(fontSize: 12.5)),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'all',
                    height: 36,
                    child: Row(
                      children: [
                        const Icon(Icons.select_all, size: 16),
                        const SizedBox(width: 8),
                        Text(s.t('select_all'),
                            style: const TextStyle(fontSize: 12.5)),
                      ],
                    ),
                  ),
                  if (_selectedIds.isNotEmpty)
                    PopupMenuItem(
                      value: 'clear',
                      height: 36,
                      child: Row(
                        children: [
                          const Icon(Icons.clear, size: 16, color: Colors.red),
                          const SizedBox(width: 8),
                          Text(s.t('clear_selection'),
                              style: const TextStyle(
                                  fontSize: 12.5, color: Colors.red)),
                        ],
                      ),
                    ),
                ],
                child: Container(
                  height: CompactButtonStyles.controlHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  decoration: BoxDecoration(
                    color: selectedOrders.isNotEmpty
                        ? primary.withValues(alpha: 0.1)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color:
                          selectedOrders.isNotEmpty ? primary : Colors.black26,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.checklist_rounded, size: 15, color: primary),
                      const SizedBox(width: 4),
                      Text(
                        selectedOrders.isNotEmpty
                            ? '${selectedOrders.length} ${s.t("selected_orders_count")}'
                            : s.t('select_ready_orders'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: primary,
                        ),
                      ),
                      Icon(Icons.arrow_drop_down_rounded,
                          size: 16, color: primary),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              SegmentedButton<bool>(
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
          line1Trailing: [
            CompactExportMenu<String>(
              primaryColor: primary,
              icon: Icons.print_outlined,
              label: selectedOrders.isEmpty
                  ? s.t('print_menu')
                  : '${s.t("print_menu")} (${selectedOrders.length})',
              tooltip: s.t('print_menu'),
              items: [
                CompactExportEntry(
                  value: 'pick',
                  icon: Icons.fact_check_outlined,
                  label: s.t('pick_list_pdf'),
                ),
                CompactExportEntry(
                  value: 'slip',
                  icon: Icons.local_shipping_outlined,
                  label:
                      '${s.t("packing_slip_pdf")} (${_twoSlipsPerPage ? s.t("slip_layout_2") : s.t("slip_layout_1")})',
                ),
                CompactExportEntry(
                  value: 'gst',
                  icon: Icons.picture_as_pdf_outlined,
                  label: s.t('gst_invoice_pdf'),
                ),
              ],
              onSelected: (choice) {
                final targets = selectedOrders.isNotEmpty
                    ? selectedOrders
                    : orders;
                if (targets.isEmpty) {
                  UiHelpers.showFeedback(context, s.t('no_orders_found'));
                  return;
                }
                if (choice == 'pick') {
                  _showDocActionDialog(
                    title: s.t('pick_list_pdf'),
                    filename: 'pick_list_${targets.length}_orders.pdf',
                    buildBytes: () => PdfDocumentService.buildPickListPdf(
                      orders: targets,
                      profile: widget.profile,
                    ),
                  );
                } else if (choice == 'slip') {
                  _showDocActionDialog(
                    title:
                        '${s.t("packing_slip_pdf")} (${_twoSlipsPerPage ? s.t("slip_layout_2") : s.t("slip_layout_1")})',
                    filename: 'packing_slips_${targets.length}_orders.pdf',
                    buildBytes: () => PdfDocumentService.buildPackingSlipsPdf(
                      orders: targets,
                      profile: widget.profile,
                      twoPerPage: _twoSlipsPerPage,
                    ),
                  );
                } else if (choice == 'gst') {
                  final billable =
                      targets.where((o) => !o.isPromotional).toList();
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
                    filename: 'gst_invoices_${billable.length}_orders.pdf',
                    buildBytes: () => PdfDocumentService.buildGstTaxInvoicesPdf(
                      orders: billable,
                      profile: widget.profile,
                      products: widget.products,
                    ),
                  );
                }
              },
            ),
          ],
          searchField: CompactSearchField(
            controller: _searchCtrl,
            hintText: s.t('search_orders'),
            hasText: _searchQuery.isNotEmpty,
            onChanged: (v) => setState(() => _searchQuery = v.trim()),
            onClear: () {
              _searchCtrl.clear();
              setState(() => _searchQuery = '');
            },
          ),
          line2Trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CompactDateFilterButton(
                selection: _dateFilter,
                onChanged: (sel) => setState(() => _dateFilter = sel),
                s: s,
                primaryColor: primary,
                maxWidth: 112,
              ),
              const SizedBox(width: 6),
              CompactDropdownBox<String>(
                value: _filterMode,
                accentColor: primary,
                maxWidth: 112,
                items: [
                  DropdownMenuItem(value: 'all', child: Text(s.t('all'))),
                  DropdownMenuItem(
                      value: 'ready', child: Text(s.t('filter_ready_dispatch'))),
                  const DropdownMenuItem(
                      value: 'dispatched', child: Text('Dispatched')),
                  DropdownMenuItem(
                      value: 'unpaid', child: Text(s.t('pending_pay'))),
                  DropdownMenuItem(
                      value: 'promo', child: Text(s.t('filter_promotion'))),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _filterMode = v);
                },
              ),
            ],
          ),
        ),
        if (_busy) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: orders.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        s.t('no_orders_yet'),
                        style: TextStyle(
                            color: Colors.grey.shade600, fontSize: 13),
                      ),
                      CompactDateEmptyHint(
                        s: s,
                        selection: _dateFilter,
                        primaryColor: primary,
                        onShowAllDates: () => setState(
                          () => _dateFilter = DateFilterSelection.all,
                        ),
                      ),
                    ],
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
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        foregroundColor: primary,
                                      ),
                                      onPressed: _busy
                                          ? null
                                          : () => ThermalPrinterService
                                                  .printOrderReceipt(
                                                context,
                                                order: o,
                                                profile: widget.profile,
                                                s: s,
                                              ),
                                      icon: const Icon(
                                          Icons.receipt_long_outlined,
                                          size: 15),
                                      label: Text(
                                        '${s.t("thermal_print_direct")} (${widget.profile.thermalPaperWidthMm}mm)',
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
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
}
