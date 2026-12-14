import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/business_profile.dart';
import '../models/customer_model.dart';
import '../models/enterprise_models.dart';
import '../models/order_model.dart';
import '../models/purchase_models.dart';
import '../models/voucher_models.dart';
import '../services/accounting_service.dart';
import '../services/app_strings.dart';
import '../services/excel_export_service.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/pdf_document_service.dart';
import '../services/template_engine.dart';
import '../services/whatsapp_service.dart';
import '../widgets/compact_ui.dart';

class PartyLedgerScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final List<OrderModel> orders;
  final AppStrings s;
  final bool isCustomerMode;
  final bool embedded;

  const PartyLedgerScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.orders,
    required this.s,
    this.isCustomerMode = true,
    this.embedded = false,
  });

  @override
  State<PartyLedgerScreen> createState() => _PartyLedgerScreenState();
}

class _PartyLedgerScreenState extends State<PartyLedgerScreen> {
  final _searchCtrl = TextEditingController();
  String _search = '';
  DateFilterSelection _dateFilter = DateFilterSelection.today;
  String _selectedPartyId = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final df = DateFormat('dd MMM yy');
    final isWide = MediaQuery.sizeOf(context).width >= 820;
    final title = widget.isCustomerMode
        ? s.t('tile_customer_ledger')
        : s.t('tile_supplier_ledger');
    final range = _dateFilter.resolveBounds();

    return StreamBuilder<List<CustomerModel>>(
      stream: widget.service.watchCustomers(),
      builder: (context, custSnap) {
        final customers = custSnap.data ?? [];
        return StreamBuilder<List<SupplierModel>>(
          stream: widget.service.watchSuppliers(),
          builder: (context, supSnap) {
            final suppliers = supSnap.data ?? [];
            return StreamBuilder<List<PurchaseModel>>(
              stream: widget.service.watchPurchases(),
              builder: (context, purSnap) {
                final purchases = purSnap.data ?? [];
                return StreamBuilder<List<CreditDebitNoteModel>>(
                  stream: widget.service.watchCreditDebitNotes(),
                  builder: (context, noteSnap) {
                    final notes = noteSnap.data ?? [];
                    return StreamBuilder<List<PaymentVoucherModel>>(
                      stream: widget.service.watchPaymentVouchers(),
                      builder: (context, pvSnap) {
                        final vouchers = pvSnap.data ?? [];

                        // Build unified party summaries
                        final parties = <({
                          String id,
                          String name,
                          String phone,
                          String gstin,
                          double closingBalance,
                          List<PartyStatementRow> rows,
                        })>[];

                        final q = _search.toLowerCase();
                        if (widget.isCustomerMode) {
                          for (final c in customers) {
                            if (q.isNotEmpty &&
                                !c.name.toLowerCase().contains(q) &&
                                !c.phone.toLowerCase().contains(q)) {
                              continue;
                            }
                            final rows =
                                AccountingService.buildCustomerStatementMovements(
                              customer: c,
                              orders: widget.orders,
                              creditNotes: notes,
                              paymentVouchers: vouchers,
                              start: range.$1,
                              end: range.$2,
                            );
                            final closing =
                                rows.isNotEmpty ? rows.last.runningBalance : 0.0;
                            parties.add((
                              id: c.id,
                              name: c.name,
                              phone: c.phone,
                              gstin: c.customerGstin,
                              closingBalance: closing,
                              rows: rows,
                            ));
                          }
                        } else {
                          for (final sup in suppliers) {
                            if (q.isNotEmpty &&
                                !sup.name.toLowerCase().contains(q) &&
                                !sup.phone.toLowerCase().contains(q)) {
                              continue;
                            }
                            final rows =
                                AccountingService.buildSupplierStatementMovements(
                              supplier: sup,
                              purchases: purchases,
                              debitNotes: notes,
                              paymentVouchers: vouchers,
                              start: range.$1,
                              end: range.$2,
                            );
                            final closing =
                                rows.isNotEmpty ? rows.last.runningBalance : 0.0;
                            parties.add((
                              id: sup.id,
                              name: sup.name,
                              phone: sup.phone,
                              gstin: sup.gstin,
                              closingBalance: closing,
                              rows: rows,
                            ));
                          }
                        }

                        parties.sort((a, b) =>
                            b.closingBalance.compareTo(a.closingBalance));

                        final selected = parties
                                .where((p) => p.id == _selectedPartyId)
                                .firstOrNull ??
                            (parties.isNotEmpty ? parties.first : null);

                        final totalDr = selected == null
                            ? 0.0
                            : selected.rows
                                .fold<double>(0, (sum, r) => sum + r.debit);
                        final totalCr = selected == null
                            ? 0.0
                            : selected.rows
                                .fold<double>(0, (sum, r) => sum + r.credit);

                        Widget buildDetailPanel() {
                          if (selected == null) {
                            return Center(
                              child: Text(
                                s.t('select_party_hint'),
                                style: TextStyle(color: Colors.grey.shade600),
                              ),
                            );
                          }
                          return Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  border: Border(
                                      bottom: BorderSide(color: Colors.black12)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            selected.name,
                                            style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w800),
                                          ),
                                        ),
                                        Text(
                                          'Bal: ${TemplateEngine.formatMoney(selected.closingBalance)}',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w900,
                                            color: selected.closingBalance > 0
                                                ? (widget.isCustomerMode
                                                    ? Colors.orange.shade800
                                                    : Colors.red.shade700)
                                                : Colors.green.shade700,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        _metricPill('Total Dr', totalDr),
                                        const SizedBox(width: 8),
                                        _metricPill('Total Cr', totalCr),
                                        const Spacer(),
                                        OutlinedButton.icon(
                                          style: CompactButtonStyles.outlined(
                                              fg: const Color(0xFF15803D)),
                                          onPressed: () {
                                            final fallbackMsg =
                                                '*LEDGER SUMMARY (${selected.name})*\n'
                                                'Total Billed: ${TemplateEngine.formatMoney(totalDr)}\n'
                                                'Total Settled: ${TemplateEngine.formatMoney(totalCr)}\n'
                                                '*Closing Balance: ${TemplateEngine.formatMoney(selected.closingBalance)}*\n'
                                                '— ${widget.profile.brandName}';
                                            final built = TemplateEngine
                                                .buildModuleMessage(
                                              templates: widget
                                                  .service.currentTemplates,
                                              stage: 'ledger_summary',
                                              fallbackBody: fallbackMsg,
                                              profile: widget.profile,
                                              totalAmount:
                                                  selected.closingBalance,
                                              balanceDue:
                                                  selected.closingBalance,
                                              customerName: selected.name,
                                              customerPhone: selected.phone,
                                              extraTokens: {
                                                '{{party_name}}': selected.name,
                                                '{{total_billed}}':
                                                    TemplateEngine.formatMoney(
                                                        totalDr),
                                                '{{total_settled}}':
                                                    TemplateEngine.formatMoney(
                                                        totalCr),
                                                '{{closing_balance}}':
                                                    TemplateEngine.formatMoney(
                                                        selected
                                                            .closingBalance),
                                              },
                                            );
                                            WhatsAppService.sendOrderMessage(
                                              phone: selected.phone,
                                              message: built.message,
                                              profile: widget.profile,
                                              attachPaymentQr:
                                                  built.includePaymentQr,
                                              attachBrandLogo:
                                                  built.includeBrandLogo,
                                              qrAmount:
                                                  selected.closingBalance > 0
                                                      ? selected.closingBalance
                                                      : null,
                                              qrNote:
                                                  'Ledger ${selected.name}',
                                              qrTrRef: selected.name,
                                              logMeta: WhatsAppLogMeta(
                                                recipientName: selected.name,
                                                templateId:
                                                    built.template?.id ?? '',
                                                templateTitle:
                                                    built.template?.title ??
                                                        'Ledger Summary',
                                                stage: 'ledger_summary',
                                                lang: widget
                                                    .profile.appLanguage,
                                                mode: 'ledger_summary',
                                              ),
                                            );
                                          },
                                          icon: const Icon(Icons.chat_outlined,
                                              size: 15),
                                          label: CompactButtonStyles
                                              .singleLineLabel(
                                                  s.t('remind_balance_whatsapp')),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: selected.rows.isEmpty
                                    ? Center(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              s.t('no_records_for_date'),
                                              style: TextStyle(
                                                  color: Colors.grey.shade600),
                                            ),
                                            CompactDateEmptyHint(
                                              s: s,
                                              selection: _dateFilter,
                                              primaryColor: primary,
                                              onShowAllDates: () => setState(
                                                () => _dateFilter =
                                                    DateFilterSelection.all,
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    : ListView.builder(
                                        padding: const EdgeInsets.all(10),
                                        itemCount: selected.rows.length,
                                        itemBuilder: (_, i) {
                                          final r = selected.rows[i];
                                          return Card(
                                            margin:
                                                const EdgeInsets.only(bottom: 6),
                                            child: ListTile(
                                              dense: true,
                                              title: Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      '${r.refNo.isNotEmpty ? "${r.refNo} · " : ""}${r.description}',
                                                      style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          fontSize: 12.5),
                                                    ),
                                                  ),
                                                  Text(
                                                    TemplateEngine.formatMoney(
                                                        r.runningBalance),
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      fontSize: 13,
                                                      color: primary,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              subtitle: Text(
                                                '${df.format(r.date)} · ${r.description}'
                                                '${r.debit > 0 ? " · Dr ${TemplateEngine.formatMoney(r.debit)}" : ""}'
                                                '${r.credit > 0 ? " · Cr ${TemplateEngine.formatMoney(r.credit)}" : ""}',
                                                style: const TextStyle(
                                                    fontSize: 11),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                              ),
                            ],
                          );
                        }

                        final body = Column(
                          children: [
                            CompactHeaderBar(
                              line1Left: Text(
                                '$title (${parties.length})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5),
                              ),
                              line1Trailing: [
                                if (selected != null)
                                  CompactExportMenu<String>(
                                    primaryColor: primary,
                                    label: s.t('export_menu'),
                                    tooltip: s.t('export_menu'),
                                    items: [
                                      CompactExportEntry(
                                        value: 'pdf',
                                        icon: Icons.picture_as_pdf_outlined,
                                        label: s.t('party_statement_pdf'),
                                      ),
                                      CompactExportEntry(
                                        value: 'xlsx',
                                        icon: Icons.table_view_outlined,
                                        label: s.t('export_excel'),
                                      ),
                                    ],
                                    onSelected: (choice) async {
                                      final pType = widget.isCustomerMode
                                          ? 'Customer'
                                          : 'Supplier';
                                      if (choice == 'pdf') {
                                        final bytes = await PdfDocumentService
                                            .buildPartyStatementPdf(
                                          partyName: selected.name,
                                          partyPhone: selected.phone,
                                          partyGstin: selected.gstin,
                                          partyType: pType,
                                          rows: selected.rows,
                                          profile: widget.profile,
                                        );
                                        if (!context.mounted) return;
                                        await FileExportBridge.presentPdfActions(
                                          context,
                                          bytes: bytes,
                                          filename:
                                              '${pType.toLowerCase()}_ledger_${selected.name.replaceAll(' ', '_')}.pdf',
                                          title: '${selected.name} Ledger',
                                          s: s,
                                        );
                                      } else if (choice == 'xlsx') {
                                        final bytes = ExcelExportService
                                            .buildPartyLedgerXlsx(
                                          partyName: selected.name,
                                          partyType: pType,
                                          rows: selected.rows,
                                        );
                                        await FileExportBridge.saveOrShareExport(
                                          context,
                                          bytes: bytes,
                                          filename:
                                              '${pType.toLowerCase()}_ledger_${selected.name.replaceAll(' ', '_')}.xlsx',
                                          mimeType: FileExportBridge.xlsxMime,
                                          title: '${selected.name} Ledger',
                                          s: s,
                                        );
                                      }
                                    },
                                  ),
                              ],
                              searchField: CompactSearchField(
                                controller: _searchCtrl,
                                hintText: s.isMl
                                    ? 'പാർട്ടി പേര് / ഫോൺ...'
                                    : 'Search party name / phone...',
                                hasText: _search.isNotEmpty,
                                onChanged: (v) =>
                                    setState(() => _search = v.trim()),
                                onClear: () {
                                  _searchCtrl.clear();
                                  setState(() => _search = '');
                                },
                              ),
                              line2Trailing: CompactDateFilterButton(
                                selection: _dateFilter,
                                onChanged: (sel) =>
                                    setState(() => _dateFilter = sel),
                                s: s,
                                primaryColor: primary,
                              ),
                            ),
                            if (!isWide && parties.isNotEmpty)
                              Container(
                                color: Colors.white,
                                padding:
                                    const EdgeInsets.fromLTRB(12, 6, 12, 8),
                                child: DropdownButtonFormField<String>(
                                  initialValue: selected?.id,
                                  isDense: true,
                                  decoration: InputDecoration(
                                    labelText: widget.isCustomerMode
                                        ? s.t('tile_customers')
                                        : s.t('tab_suppliers'),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(10)),
                                  ),
                                  items: parties
                                      .map((p) => DropdownMenuItem(
                                            value: p.id,
                                            child: Text(
                                              '${p.name} (${TemplateEngine.formatMoney(p.closingBalance)})',
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ))
                                      .toList(),
                                  onChanged: (id) {
                                    if (id != null) {
                                      setState(() => _selectedPartyId = id);
                                    }
                                  },
                                ),
                              ),
                            Expanded(
                              child: isWide
                                  ? Row(
                                      children: [
                                        SizedBox(
                                          width: 300,
                                          child: Container(
                                            color: Colors.white,
                                            child: ListView.builder(
                                              itemCount: parties.length,
                                              itemBuilder: (_, i) {
                                                final p = parties[i];
                                                final isSel =
                                                    selected?.id == p.id;
                                                return ListTile(
                                                  selected: isSel,
                                                  selectedTileColor: primary
                                                      .withValues(alpha: 0.08),
                                                  title: Text(
                                                    p.name,
                                                    style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 13),
                                                  ),
                                                  subtitle: Text(p.phone,
                                                      style: const TextStyle(
                                                          fontSize: 11)),
                                                  trailing: Text(
                                                    TemplateEngine.formatMoney(
                                                        p.closingBalance),
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: p.closingBalance > 0
                                                          ? Colors.orange.shade800
                                                          : Colors.green.shade700,
                                                    ),
                                                  ),
                                                  onTap: () => setState(() =>
                                                      _selectedPartyId = p.id),
                                                );
                                              },
                                            ),
                                          ),
                                        ),
                                        const VerticalDivider(width: 1),
                                        Expanded(child: buildDetailPanel()),
                                      ],
                                    )
                                  : buildDetailPanel(),
                            ),
                          ],
                        );

                        if (widget.embedded) return body;
                        return Scaffold(
                          backgroundColor: const Color(0xFFF4F7F6),
                          appBar: AppBar(
                            title: Text(title),
                            backgroundColor: primary,
                            foregroundColor: Colors.white,
                          ),
                          body: body,
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _metricPill(String label, double amt) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label: ${TemplateEngine.formatMoney(amt)}',
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}
