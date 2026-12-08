import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/business_profile.dart';
import '../models/message_log_model.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/template_model.dart';
import '../services/app_strings.dart';
import '../services/firestore_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../services/whatsapp_service.dart';
import 'compact_ui.dart';
import 'whatsapp_rich_text.dart';

enum MessageTimePreset { all, today, yesterday, last7Days, custom }

class MessageHistoryView extends StatefulWidget {
  final FirestoreService service;
  final AppStrings s;
  final Color primaryColor;
  final String? filterOrderId;
  final String? filterCustomerPhone;
  final String? headerSubtitle;
  final bool compact;
  final Widget? topBanner;

  const MessageHistoryView({
    super.key,
    required this.service,
    required this.s,
    required this.primaryColor,
    this.filterOrderId,
    this.filterCustomerPhone,
    this.headerSubtitle,
    this.compact = false,
    this.topBanner,
  });

  @override
  State<MessageHistoryView> createState() => _MessageHistoryViewState();
}

class _MessageHistoryViewState extends State<MessageHistoryView> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  MessageTimePreset _preset = MessageTimePreset.all;
  String _modeFilter = '';
  DateTime? _customStart;
  DateTime? _customEnd;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCustomDateTimeRange() async {
    final now = DateTime.now();
    final initialStart =
        _customStart ?? DateTime(now.year, now.month, now.day);
    final initialEnd = _customEnd ?? now;

    final pickedRange = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2023),
      lastDate: DateTime(now.year + 2),
      initialDateRange: DateTimeRange(
        start: DateTime(initialStart.year, initialStart.month, initialStart.day),
        end: DateTime(initialEnd.year, initialEnd.month, initialEnd.day),
      ),
    );
    if (pickedRange == null || !mounted) return;

    final startTime = await showTimePicker(
      context: context,
      helpText: widget.s.t('from_time'),
      initialTime: TimeOfDay(
        hour: _customStart?.hour ?? 0,
        minute: _customStart?.minute ?? 0,
      ),
    );
    if (!mounted) return;

    final endTime = await showTimePicker(
      context: context,
      helpText: widget.s.t('to_time'),
      initialTime: TimeOfDay(
        hour: _customEnd?.hour ?? 23,
        minute: _customEnd?.minute ?? 59,
      ),
    );
    if (!mounted) return;

    final sTime = startTime ?? const TimeOfDay(hour: 0, minute: 0);
    final eTime = endTime ?? const TimeOfDay(hour: 23, minute: 59);

    var startDt = DateTime(
      pickedRange.start.year,
      pickedRange.start.month,
      pickedRange.start.day,
      sTime.hour,
      sTime.minute,
      0,
    );
    var endDt = DateTime(
      pickedRange.end.year,
      pickedRange.end.month,
      pickedRange.end.day,
      eTime.hour,
      eTime.minute,
      59,
    );
    if (endDt.isBefore(startDt)) {
      final tmp = startDt;
      startDt = endDt;
      endDt = tmp;
    }

    setState(() {
      _preset = MessageTimePreset.custom;
      _customStart = startDt;
      _customEnd = endDt;
    });
  }

  bool _matchesTime(MessageLogModel log) {
    final local = log.sentAt.toLocal();
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    switch (_preset) {
      case MessageTimePreset.all:
        return true;
      case MessageTimePreset.today:
        return !local.isBefore(todayStart);
      case MessageTimePreset.yesterday:
        final yStart = todayStart.subtract(const Duration(days: 1));
        return !local.isBefore(yStart) && local.isBefore(todayStart);
      case MessageTimePreset.last7Days:
        final wStart = todayStart.subtract(const Duration(days: 6));
        return !local.isBefore(wStart);
      case MessageTimePreset.custom:
        if (_customStart != null && local.isBefore(_customStart!)) return false;
        if (_customEnd != null && local.isAfter(_customEnd!)) return false;
        return true;
    }
  }

  String _modeLabel(String mode) {
    final s = widget.s;
    switch (mode) {
      case 'bulk_queue':
        return s.t('mode_bulk');
      case 'order_stage':
        return s.t('mode_order');
      case 'template':
        return s.t('mode_template');
      default:
        return s.t('mode_direct');
    }
  }

  Widget _messageActionRow({
    required String message,
    required String phone,
    required String recipientName,
    String orderId = '',
    String customerId = '',
    String templateId = '',
    String templateTitle = '',
    String stage = '',
    String lang = '',
    String mode = 'direct',
  }) {
    final s = widget.s;
    final compactOutlinedStyle = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 30),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );
    final compactFilledStyle = FilledButton.styleFrom(
      backgroundColor: const Color(0xFF16A34A),
      foregroundColor: Colors.white,
      minimumSize: const Size(0, 30),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        OutlinedButton.icon(
          style: compactOutlinedStyle,
          onPressed: () async {
            await WhatsAppService.copyMessage(message);
            if (mounted) {
              UiHelpers.showFeedback(context, s.t('copied'));
            }
          },
          icon: const Icon(Icons.copy_rounded, size: 13),
          label: Text(s.t('copy'), style: const TextStyle(fontSize: 11)),
        ),
        OutlinedButton.icon(
          style: compactOutlinedStyle,
          onPressed: () => WhatsAppService.shareMessage(message),
          icon: const Icon(Icons.share_outlined, size: 13),
          label: Text(s.t('share'), style: const TextStyle(fontSize: 11)),
        ),
        if (phone.trim().isNotEmpty)
          FilledButton.icon(
            style: compactFilledStyle,
            onPressed: () => WhatsAppService.openDirectChat(
              phone: phone,
              message: message,
              logMeta: WhatsAppLogMeta(
                recipientName: recipientName,
                orderId: orderId,
                customerId: customerId,
                templateId: templateId,
                templateTitle: templateTitle,
                stage: stage,
                lang: lang,
                mode: mode,
              ),
            ),
            icon: const Icon(Icons.send_rounded, size: 13),
            label: Text(s.t('send_whatsapp'),
                style: const TextStyle(fontSize: 11)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = widget.primaryColor;
    final filterNormPhone = widget.filterCustomerPhone != null &&
            widget.filterCustomerPhone!.trim().isNotEmpty
        ? FirestoreService.normalizePhoneKey(widget.filterCustomerPhone!)
        : '';

    final timeLabel = _preset == MessageTimePreset.custom &&
            _customStart != null &&
            _customEnd != null
        ? '${DateFormat('dd MMM').format(_customStart!)}–${DateFormat('dd MMM').format(_customEnd!)}'
        : switch (_preset) {
            MessageTimePreset.all => s.t('filter_time_all'),
            MessageTimePreset.today => s.t('filter_time_today'),
            MessageTimePreset.yesterday => s.t('filter_time_yesterday'),
            MessageTimePreset.last7Days => s.t('filter_time_7days'),
            MessageTimePreset.custom => s.t('filter_time_custom'),
          };

    return Column(
      children: [
        CompactHeaderBar(
          padding: EdgeInsets.fromLTRB(
            widget.compact ? 12 : 14,
            8,
            widget.compact ? 12 : 14,
            8,
          ),
          line1Left: Text(
            widget.headerSubtitle != null && widget.headerSubtitle!.isNotEmpty
                ? widget.headerSubtitle!
                : s.t('message_history_title'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: widget.headerSubtitle != null &&
                      widget.headerSubtitle!.isNotEmpty
                  ? primary
                  : const Color(0xFF0F172A),
            ),
          ),
          line1Trailing: [
            PopupMenuButton<MessageTimePreset>(
              tooltip: timeLabel,
              onSelected: (preset) {
                if (preset == MessageTimePreset.custom) {
                  _pickCustomDateTimeRange();
                } else {
                  setState(() => _preset = preset);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: MessageTimePreset.all,
                  height: 36,
                  child: Text(s.t('filter_time_all')),
                ),
                PopupMenuItem(
                  value: MessageTimePreset.today,
                  height: 36,
                  child: Text(s.t('filter_time_today')),
                ),
                PopupMenuItem(
                  value: MessageTimePreset.yesterday,
                  height: 36,
                  child: Text(s.t('filter_time_yesterday')),
                ),
                PopupMenuItem(
                  value: MessageTimePreset.last7Days,
                  height: 36,
                  child: Text(s.t('filter_time_7days')),
                ),
                PopupMenuItem(
                  value: MessageTimePreset.custom,
                  height: 36,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.date_range_rounded, size: 16, color: primary),
                      const SizedBox(width: 6),
                      Text(s.t('filter_time_custom')),
                    ],
                  ),
                ),
              ],
              child: Container(
                height: CompactButtonStyles.controlHeight,
                padding: const EdgeInsets.symmetric(horizontal: 9),
                decoration: BoxDecoration(
                  color: _preset != MessageTimePreset.all
                      ? primary.withValues(alpha: 0.1)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: _preset != MessageTimePreset.all
                        ? primary
                        : Colors.black26,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 15,
                      color: _preset != MessageTimePreset.all
                          ? primary
                          : Colors.grey.shade700,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      timeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _preset != MessageTimePreset.all
                            ? primary
                            : const Color(0xFF0F172A),
                      ),
                    ),
                    Icon(
                      Icons.arrow_drop_down_rounded,
                      size: 16,
                      color: _preset != MessageTimePreset.all
                          ? primary
                          : Colors.grey.shade700,
                    ),
                  ],
                ),
              ),
            ),
            if (widget.filterOrderId == null)
              CompactDropdownBox<String>(
                value: _modeFilter,
                accentColor: primary,
                items: [
                  DropdownMenuItem(value: '', child: Text(s.t('all'))),
                  DropdownMenuItem(
                      value: 'order_stage', child: Text(s.t('mode_order'))),
                  DropdownMenuItem(
                      value: 'bulk_queue', child: Text(s.t('mode_bulk'))),
                  DropdownMenuItem(
                      value: 'template', child: Text(s.t('mode_template'))),
                  DropdownMenuItem(
                      value: 'direct', child: Text(s.t('mode_direct'))),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _modeFilter = v);
                },
              ),
          ],
          searchField: CompactSearchField(
            controller: _searchCtrl,
            hintText: s.t('search_logs_hint'),
            hasText: _query.isNotEmpty,
            onChanged: (v) => setState(() => _query = v.trim()),
            onClear: () {
              _searchCtrl.clear();
              setState(() => _query = '');
            },
          ),
        ),
        Expanded(
          child: StreamBuilder<List<MessageLogModel>>(
            stream: widget.service.watchMessageLogs(),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting &&
                  !snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final allLogs = snap.data ?? [];
              final filtered = allLogs.where((log) {
                if (widget.filterOrderId != null &&
                    widget.filterOrderId!.isNotEmpty) {
                  final matchOrder = log.orderId == widget.filterOrderId;
                  final matchPhone = filterNormPhone.isNotEmpty &&
                      log.normalizedPhone == filterNormPhone;
                  if (!matchOrder && !matchPhone) return false;
                } else if (filterNormPhone.isNotEmpty) {
                  if (log.normalizedPhone != filterNormPhone) return false;
                }

                if (_modeFilter.isNotEmpty && log.mode != _modeFilter) {
                  return false;
                }
                if (!_matchesTime(log)) return false;

                if (_query.isNotEmpty) {
                  final q = _query.toLowerCase();
                  final match = log.recipientName.toLowerCase().contains(q) ||
                      log.phone.contains(q) ||
                      log.templateTitle.toLowerCase().contains(q) ||
                      log.messagePreview.toLowerCase().contains(q);
                  if (!match) return false;
                }
                return true;
              }).toList();

              if (filtered.isEmpty && widget.topBanner == null) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.history_toggle_off_rounded,
                            size: 46, color: Colors.grey.shade400),
                        const SizedBox(height: 10),
                        Text(
                          s.t('no_messages_logged'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return ListView(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                children: [
                  if (widget.topBanner != null) ...[
                    widget.topBanner!,
                    const SizedBox(height: 10),
                  ],
                  if (filtered.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Column(
                        children: [
                          Icon(Icons.history_toggle_off_rounded,
                              size: 40, color: Colors.grey.shade400),
                          const SizedBox(height: 8),
                          Text(
                            s.t('no_messages_logged'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  for (int i = 0; i < filtered.length; i++) ...[
                    Builder(
                      builder: (ctx) {
                        final log = filtered[i];
                        final localTime = log.sentAt.toLocal();
                        final formattedTime =
                            DateFormat('dd MMM yyyy · hh:mm:ss a')
                                .format(localTime);
                        final title = log.recipientName.isNotEmpty
                            ? '${log.recipientName} · ${log.phone}'
                            : (log.phone.isNotEmpty ? log.phone : 'WhatsApp');
                        final subtitleParts = <String>[
                          _modeLabel(log.mode),
                          if (log.templateTitle.isNotEmpty) log.templateTitle,
                          formattedTime,
                        ];
                        final targetPhone = log.phone.trim().isNotEmpty
                            ? log.phone
                            : (widget.filterCustomerPhone ?? '');

                        return Container(
                          margin: EdgeInsets.only(
                              bottom: i < filtered.length - 1 ? 8 : 0),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.black12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          subtitleParts.join(' · '),
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: Colors.grey.shade700,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures()
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    DateFormat('hh:mm a').format(localTime),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: primary,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (log.messagePreview.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(9),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE7FFDB),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: WhatsAppRichText(
                                    text: log.messagePreview,
                                    baseStyle: const TextStyle(
                                      fontSize: 12,
                                      height: 1.35,
                                      color: Color(0xFF111B21),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                _messageActionRow(
                                  message: log.messagePreview,
                                  phone: targetPhone,
                                  recipientName: log.recipientName,
                                  orderId: log.orderId,
                                  customerId: log.customerId,
                                  templateId: log.templateId,
                                  templateTitle: log.templateTitle,
                                  stage: log.stage,
                                  lang: log.lang,
                                  mode: log.mode,
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }

}

class _OrderReadyMessageBanner extends StatelessWidget {
  final OrderModel order;
  final BusinessProfile profile;
  final List<ProductModel> products;
  final List<TemplateModel> templates;
  final AppStrings s;
  final Color primaryColor;

  const _OrderReadyMessageBanner({
    required this.order,
    required this.profile,
    required this.products,
    required this.templates,
    required this.s,
    required this.primaryColor,
  });

  @override
  Widget build(BuildContext context) {
    final built = TemplateEngine.buildOrderStatusMessage(
      profile: profile,
      products: products,
      templates: templates,
      lang: profile.appLanguage,
      orderStatus: order.status,
      paymentStatus: order.paymentStatus,
      paymentMode: order.paymentMode,
      orderItems: order.items,
      subtotal: order.subtotal,
      discountAmount: order.discountAmount,
      discountPercent: order.discountPercent,
      taxAmount: order.totalTax,
      deliveryCharge: order.deliveryCharge,
      totalAmount: order.totalAmount,
      paidAmount: order.effectivePaidAmount,
      balanceDue: order.balanceDue,
      customerName: order.customerName,
      customerPhone: order.phone,
      customerAddress: order.address,
      invoiceNumber: order.displayInvoiceNumber,
      packSummary: order.itemsSummary,
      trackingId: order.trackingId,
      isPromotional: order.isPromotional,
    );

    final compactOutlinedStyle = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 30),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );
    final compactFilledStyle = FilledButton.styleFrom(
      backgroundColor: const Color(0xFF16A34A),
      foregroundColor: Colors.white,
      minimumSize: const Size(0, 30),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: primaryColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.mark_chat_unread_outlined,
                  size: 16, color: primaryColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  s.t('ready_order_message'),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                    color: primaryColor,
                  ),
                ),
              ),
              Text(
                order.isPromotional
                    ? '${order.status} · PROMO'
                    : '${order.status} · ${order.paymentStatus}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: order.isPromotional
                      ? Colors.purple.shade700
                      : Colors.grey.shade700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            s.t('not_sent_yet_hint'),
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: const Color(0xFFE7FFDB),
              borderRadius: BorderRadius.circular(8),
            ),
            child: WhatsAppRichText(
              text: built.message,
              baseStyle: const TextStyle(
                fontSize: 12,
                height: 1.35,
                color: Color(0xFF111B21),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                style: compactOutlinedStyle,
                onPressed: () async {
                  await WhatsAppService.copyMessage(built.message);
                  if (context.mounted) {
                    UiHelpers.showFeedback(context, s.t('copied'));
                  }
                },
                icon: const Icon(Icons.copy_rounded, size: 13),
                label: Text(s.t('copy'), style: const TextStyle(fontSize: 11)),
              ),
              OutlinedButton.icon(
                style: compactOutlinedStyle,
                onPressed: () => WhatsAppService.shareMessage(built.message),
                icon: const Icon(Icons.share_outlined, size: 13),
                label: Text(s.t('share'), style: const TextStyle(fontSize: 11)),
              ),
              if (order.phone.trim().isNotEmpty)
                FilledButton.icon(
                  style: compactFilledStyle,
                  onPressed: () => WhatsAppService.openDirectChat(
                    phone: order.phone,
                    message: built.message,
                    logMeta: WhatsAppLogMeta(
                      recipientName: order.customerName,
                      orderId: order.id,
                      templateId: built.template?.id ??
                          (built.stage == 'promotion'
                              ? 'promo_confirm'
                              : 'cod_confirm'),
                      templateTitle: built.template?.title ??
                          (built.stage == 'promotion'
                              ? 'Promotion Dispatch'
                              : 'COD Confirmation'),
                      stage: built.stage,
                      lang: profile.appLanguage,
                      mode: 'order_stage',
                    ),
                  ),
                  icon: const Icon(Icons.send_rounded, size: 13),
                  label: Text(s.t('send_whatsapp'),
                      style: const TextStyle(fontSize: 11)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> showOrderMessageHistorySheet({
  required BuildContext context,
  required FirestoreService service,
  required AppStrings s,
  required Color primaryColor,
  required String orderId,
  required String customerName,
  required String phone,
  OrderModel? order,
  BusinessProfile? profile,
  List<ProductModel> products = const [],
  List<TemplateModel> templates = const [],
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.85,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${s.t("message_history_title")} · $customerName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: MessageHistoryView(
              service: service,
              s: s,
              primaryColor: primaryColor,
              filterOrderId: orderId,
              filterCustomerPhone: phone,
              compact: true,
              topBanner: (order != null && profile != null)
                  ? _OrderReadyMessageBanner(
                      order: order,
                      profile: profile,
                      products: products,
                      templates: templates,
                      s: s,
                      primaryColor: primaryColor,
                    )
                  : null,
            ),
          ),
        ],
      ),
    ),
  );
}

Future<void> showCustomerMessageHistorySheet({
  required BuildContext context,
  required FirestoreService service,
  required AppStrings s,
  required Color primaryColor,
  required String customerName,
  required String phone,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.85,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${s.t("message_history_title")} · $customerName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: MessageHistoryView(
              service: service,
              s: s,
              primaryColor: primaryColor,
              filterCustomerPhone: phone,
              headerSubtitle: phone,
              compact: true,
            ),
          ),
        ],
      ),
    ),
  );
}
