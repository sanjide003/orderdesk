import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/business_profile.dart';
import '../models/customer_model.dart';
import '../models/enterprise_models.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/template_model.dart';
import '../services/app_strings.dart';
import '../services/firestore_service.dart';
import '../services/lakfa_seed_data.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../widgets/compact_ui.dart';

class BinScreen extends StatefulWidget {
  final FirestoreService service;
  final bool embedded;
  final String currentRole;

  const BinScreen({
    super.key,
    required this.service,
    this.embedded = false,
    this.currentRole = 'owner',
  });

  @override
  State<BinScreen> createState() => _BinScreenState();
}

class _BinScreenState extends State<BinScreen> {
  int _categoryIndex = 0; // 0=Orders, 1=Products, 2=Templates, 3=Customers
  DateFilterSelection _dateFilter = DateFilterSelection.today;
  final TextEditingController _searchCtrl = TextEditingController();
  String _search = '';
  bool _busy = false;
  String _busyActionKey = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: widget.service.languageNotifier,
      builder: (context, langOverride, _) {
        return StreamBuilder<BusinessProfile>(
          stream: widget.service.watchBusinessProfile(),
          builder: (context, profSnap) {
            final profile = profSnap.data ?? LakfaSeedData.profile;
            final s = AppStrings(langOverride ?? profile.appLanguage);
            final primary = Color(
                widget.service.colorNotifier.value ?? profile.primaryColorHex);

            return StreamBuilder<List<OrderModel>>(
              stream: widget.service.watchDeletedOrders(),
              builder: (context, ordSnap) {
                final orders = ordSnap.data ?? [];
                return StreamBuilder<List<ProductModel>>(
                  stream: widget.service.watchDeletedProducts(),
                  builder: (context, prodSnap) {
                    final products = prodSnap.data ?? [];
                    return StreamBuilder<List<TemplateModel>>(
                      stream: widget.service.watchDeletedTemplates(),
                      builder: (context, tplSnap) {
                        final templates = tplSnap.data ?? [];
                        return StreamBuilder<List<CustomerModel>>(
                          stream: widget.service.watchDeletedCustomers(),
                          builder: (context, custSnap) {
                            final customers = custSnap.data ?? [];
                            final totalCount = orders.length +
                                products.length +
                                templates.length +
                                customers.length;
                            final canDeletePermanent =
                                RolePermissionMatrix.canDeletePermanent(
                                    widget.currentRole);

                            Future<void> handleEmptyBin() async {
                              if (_busy) return;
                              final ok = await UiHelpers.confirmDialog(
                                context,
                                title: s.t('empty_bin'),
                                message: s.t('empty_bin_q'),
                                confirmLabel: s.t('delete_forever'),
                                cancelLabel: s.t('cancel'),
                                isDestructive: true,
                              );
                              if (!ok || _busy) return;
                              setState(() {
                                _busy = true;
                                _busyActionKey = 'empty_bin';
                              });
                              try {
                                await widget.service.emptyBin(
                                  orders: orders,
                                  products: products,
                                  templates: templates,
                                  customers: customers,
                                );
                                if (context.mounted) {
                                  UiHelpers.showFeedback(
                                      context, s.t('bin_emptied'));
                                }
                              } catch (_) {
                                if (context.mounted) {
                                  UiHelpers.showFeedback(
                                      context, s.t('action_failed'),
                                      isError: true);
                                }
                              } finally {
                                if (mounted) {
                                  setState(() {
                                    _busy = false;
                                    _busyActionKey = '';
                                  });
                                }
                              }
                            }

                            return Scaffold(
                              backgroundColor: widget.embedded
                                  ? Colors.transparent
                                  : const Color(0xFFF4F7F6),
                              appBar: widget.embedded
                                  ? null
                                  : AppBar(
                                      title: Text(s.t('bin_title')),
                                      backgroundColor: primary,
                                      foregroundColor: Colors.white,
                                      actions: [
                                        if (canDeletePermanent &&
                                            totalCount > 0)
                                          TextButton.icon(
                                            onPressed:
                                                _busy ? null : handleEmptyBin,
                                            icon: _busyActionKey == 'empty_bin'
                                                ? UiHelpers.buttonSpinner(
                                                    color: Colors.white)
                                                : const Icon(
                                                    Icons.delete_sweep_outlined,
                                                    color: Colors.white,
                                                    size: 18),
                                            label: Text(
                                              s.t('empty_bin'),
                                              style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12),
                                            ),
                                          ),
                                      ],
                                    ),
                              body: Center(
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 1200),
                                  child: Column(
                                    children: [
                                      CompactHeaderBar(
                                        line1Left: SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          child: Row(
                                            children: [
                                              CompactFilterChipButton(
                                                label:
                                                    '${s.t('bin_orders')} (${orders.length})',
                                                selected: _categoryIndex == 0,
                                                color: primary,
                                                onTap: () => setState(
                                                    () => _categoryIndex = 0),
                                              ),
                                              const SizedBox(width: 6),
                                              CompactFilterChipButton(
                                                label:
                                                    '${s.t('bin_products')} (${products.length})',
                                                selected: _categoryIndex == 1,
                                                color: primary,
                                                onTap: () => setState(
                                                    () => _categoryIndex = 1),
                                              ),
                                              const SizedBox(width: 6),
                                              CompactFilterChipButton(
                                                label:
                                                    '${s.t('bin_templates')} (${templates.length})',
                                                selected: _categoryIndex == 2,
                                                color: primary,
                                                onTap: () => setState(
                                                    () => _categoryIndex = 2),
                                              ),
                                              const SizedBox(width: 6),
                                              CompactFilterChipButton(
                                                label:
                                                    '${s.t('bin_customers')} (${customers.length})',
                                                selected: _categoryIndex == 3,
                                                color: primary,
                                                onTap: () => setState(
                                                    () => _categoryIndex = 3),
                                              ),
                                            ],
                                          ),
                                        ),
                                        line1Trailing: [
                                          if (widget.embedded &&
                                              canDeletePermanent &&
                                              totalCount > 0)
                                            OutlinedButton.icon(
                                              style:
                                                  CompactButtonStyles.outlined(
                                                fg: Colors.red.shade700,
                                                borderColor:
                                                    Colors.red.shade200,
                                              ),
                                              onPressed:
                                                  _busy ? null : handleEmptyBin,
                                              icon: _busyActionKey ==
                                                      'empty_bin'
                                                  ? UiHelpers.buttonSpinner(
                                                      color:
                                                          Colors.red.shade700)
                                                  : const Icon(
                                                      Icons
                                                          .delete_sweep_outlined,
                                                      size: 16),
                                              label: Text(
                                                s.t('empty_bin'),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                        ],
                                        searchField: CompactSearchField(
                                          controller: _searchCtrl,
                                          hintText: s.t('search'),
                                          hasText: _search.isNotEmpty,
                                          onChanged: (v) =>
                                              setState(() => _search = v),
                                          onClear: () {
                                            _searchCtrl.clear();
                                            setState(() => _search = '');
                                          },
                                        ),
                                        line2Trailing: CompactDateFilterButton(
                                          selection: _dateFilter,
                                          onChanged: (sel) => setState(
                                              () => _dateFilter = sel),
                                          s: s,
                                          primaryColor: primary,
                                          maxWidth: 132,
                                        ),
                                      ),
                                      Expanded(
                                        child: _buildList(
                                          context,
                                          s: s,
                                          primary: primary,
                                          profile: profile,
                                          orders: orders,
                                          products: products,
                                          templates: templates,
                                          customers: customers,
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
                  },
                );
              },
            );
          },
        );
      },
    );
  }


  Widget _buildList(
    BuildContext context, {
    required AppStrings s,
    required Color primary,
    required BusinessProfile profile,
    required List<OrderModel> orders,
    required List<ProductModel> products,
    required List<TemplateModel> templates,
    required List<CustomerModel> customers,
  }) {
    final q = _search.trim().toLowerCase();
    bool matchesDeleted(DateTime? dt) =>
        dt == null || _dateFilter.matches(dt.toLocal());

    if (_categoryIndex == 0) {
      final filteredOrders = orders.where((o) {
        if (!matchesDeleted(o.deletedAt)) return false;
        if (q.isEmpty) return true;
        return o.customerName.toLowerCase().contains(q) ||
            o.phone.toLowerCase().contains(q) ||
            o.invoiceNumber.toLowerCase().contains(q);
      }).toList();
      if (filteredOrders.isEmpty) return _emptyView(s, primary);
      return ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: filteredOrders.length,
        itemBuilder: (ctx, i) {
          final o = filteredOrders[i];
          return _binCard(
            context,
            itemKey: 'ord_${o.id}',
            s: s,
            primary: primary,
            title: o.customerName,
            subtitle:
                '${o.phone} • ${TemplateEngine.formatMoney(o.totalAmount)} • ${o.status}',
            deletedAt: o.deletedAt,
            onRestore: () async {
              await widget.service.restoreOrder(o.id);
              await widget.service.syncOrderFinishedStock(
                orderId: o.id,
                autoDeductEnabled: profile.autoDeductStockOnOrderConfirm,
              );
            },
            onDeleteForever: () => widget.service.permanentlyDeleteOrder(o.id),
          );
        },
      );
    }
    if (_categoryIndex == 1) {
      final filteredProducts = products.where((p) {
        if (!matchesDeleted(p.deletedAt)) return false;
        if (q.isEmpty) return true;
        return p.name.toLowerCase().contains(q);
      }).toList();
      if (filteredProducts.isEmpty) return _emptyView(s, primary);
      return ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: filteredProducts.length,
        itemBuilder: (ctx, i) {
          final p = filteredProducts[i];
          return _binCard(
            context,
            itemKey: 'prd_${p.id}',
            s: s,
            primary: primary,
            title: p.name,
            subtitle: p.packs.map((e) => e.label).join(', '),
            deletedAt: p.deletedAt,
            onRestore: () => widget.service.restoreProduct(p.id),
            onDeleteForever: () =>
                widget.service.permanentlyDeleteProduct(p.id),
          );
        },
      );
    }
    if (_categoryIndex == 2) {
      final filteredTemplates = templates.where((t) {
        if (!matchesDeleted(t.deletedAt)) return false;
        if (q.isEmpty) return true;
        return t.title.toLowerCase().contains(q) ||
            t.bodyMl.toLowerCase().contains(q);
      }).toList();
      if (filteredTemplates.isEmpty) return _emptyView(s, primary);
      return ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: filteredTemplates.length,
        itemBuilder: (ctx, i) {
          final t = filteredTemplates[i];
          return _binCard(
            context,
            itemKey: 'tpl_${t.id}',
            s: s,
            primary: primary,
            title: t.title,
            subtitle: t.bodyMl,
            deletedAt: t.deletedAt,
            onRestore: () => widget.service.restoreTemplate(t.id),
            onDeleteForever: () =>
                widget.service.permanentlyDeleteTemplate(t.id),
          );
        },
      );
    }

    final filteredCustomers = customers.where((c) {
      if (!matchesDeleted(c.deletedAt)) return false;
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) ||
          c.phone.toLowerCase().contains(q);
    }).toList();
    if (filteredCustomers.isEmpty) return _emptyView(s, primary);
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: filteredCustomers.length,
      itemBuilder: (ctx, i) {
        final c = filteredCustomers[i];
        return _binCard(
          context,
          itemKey: 'cst_${c.id}',
          s: s,
          primary: primary,
          title: c.name,
          subtitle: '${c.phone}${c.address.isNotEmpty ? " • ${c.address}" : ""}',
          deletedAt: c.deletedAt,
          onRestore: () => widget.service.restoreCustomer(c.id),
          onDeleteForever: () =>
              widget.service.permanentlyDeleteCustomer(c.id),
        );
      },
    );
  }

  Widget _emptyView(AppStrings s, Color primary) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.delete_outline_rounded,
                size: 52, color: Colors.grey.shade400),
            const SizedBox(height: 10),
            Text(
              _dateFilter.isAll ? s.t('bin_empty') : s.t('no_records_for_date'),
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: Colors.grey.shade600, fontWeight: FontWeight.w600),
            ),
            CompactDateEmptyHint(
              s: s,
              selection: _dateFilter,
              primaryColor: primary,
              onShowAllDates: () =>
                  setState(() => _dateFilter = DateFilterSelection.all),
            ),
          ],
        ),
      ),
    );
  }

  Widget _binCard(
    BuildContext context, {
    required String itemKey,
    required AppStrings s,
    required Color primary,
    required String title,
    required String subtitle,
    required DateTime? deletedAt,
    required Future<void> Function() onRestore,
    required Future<void> Function() onDeleteForever,
  }) {
    final deletedText = deletedAt != null
        ? '${s.t('deleted_on')}: ${DateFormat('dd MMM yyyy, hh:mm a').format(deletedAt.toLocal())}'
        : '';
    final restoreKey = 'restore_$itemKey';
    final deleteKey = 'delete_$itemKey';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
          ],
          if (deletedText.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              deletedText,
              style: TextStyle(fontSize: 10.5, color: Colors.grey.shade500),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () async {
                          if (_busy) return;
                          final ok = await UiHelpers.confirmDialog(
                            context,
                            title: s.t('restore'),
                            message: s.t('restore_q'),
                            confirmLabel: s.t('restore'),
                            cancelLabel: s.t('cancel'),
                          );
                          if (!ok || _busy) return;
                          setState(() {
                            _busy = true;
                            _busyActionKey = restoreKey;
                          });
                          try {
                            await onRestore();
                            if (context.mounted) {
                              UiHelpers.showFeedback(
                                  context, s.t('restored_msg'));
                            }
                          } catch (_) {
                            if (context.mounted) {
                              UiHelpers.showFeedback(
                                  context, s.t('action_failed'),
                                  isError: true);
                            }
                          } finally {
                            if (mounted) {
                              setState(() {
                                _busy = false;
                                _busyActionKey = '';
                              });
                            }
                          }
                        },
                  icon: _busyActionKey == restoreKey
                      ? UiHelpers.buttonSpinner(color: primary)
                      : Icon(Icons.restore_rounded, size: 16, color: primary),
                  label: Text(s.t('restore'),
                      style: TextStyle(color: primary, fontSize: 12)),
                ),
              ),
              if (RolePermissionMatrix.canDeletePermanent(widget.currentRole)) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.red.shade600,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _busy
                        ? null
                        : () async {
                            if (_busy) return;
                            final ok = await UiHelpers.confirmDialog(
                              context,
                              title: s.t('delete_forever'),
                              message: s.t('delete_forever_q'),
                              confirmLabel: s.t('delete_forever'),
                              cancelLabel: s.t('cancel'),
                              isDestructive: true,
                            );
                            if (!ok || _busy) return;
                            setState(() {
                              _busy = true;
                              _busyActionKey = deleteKey;
                            });
                            try {
                              await onDeleteForever();
                              if (context.mounted) {
                                UiHelpers.showFeedback(
                                    context, s.t('deleted_forever_msg'));
                              }
                            } catch (_) {
                              if (context.mounted) {
                                UiHelpers.showFeedback(
                                    context, s.t('action_failed'),
                                    isError: true);
                              }
                            } finally {
                              if (mounted) {
                                setState(() {
                                  _busy = false;
                                  _busyActionKey = '';
                                });
                              }
                            }
                          },
                    icon: _busyActionKey == deleteKey
                        ? UiHelpers.buttonSpinner(color: Colors.white)
                        : const Icon(Icons.delete_forever_outlined, size: 16),
                    label: Text(s.t('delete_forever'),
                        style: const TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
