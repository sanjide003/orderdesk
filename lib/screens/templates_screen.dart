import 'package:flutter/material.dart';
import '../models/business_profile.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/template_model.dart';
import '../services/app_strings.dart';
import '../services/firestore_service.dart';
import '../services/lakfa_seed_data.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../services/whatsapp_formatter.dart';
import '../services/whatsapp_service.dart';
import '../widgets/compact_ui.dart';
import '../widgets/whatsapp_rich_text.dart';

class TemplatesScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final List<ProductModel> products;
  final List<TemplateModel> templates;
  final AppStrings s;

  const TemplatesScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.products,
    required this.templates,
    required this.s,
  });

  @override
  State<TemplatesScreen> createState() => _TemplatesScreenState();
}

class _TemplatesScreenState extends State<TemplatesScreen> {
  final _phoneCtrl = TextEditingController();
  String _selectedProductId = ''; // empty = All Products
  String _linkFilter = 'starred'; // 'starred' | 'all' | 'linked' | 'custom'
  final Map<String, String> _cardLang = {}; // tplId -> 'ml' | 'en' | 'manglish'

  @override
  void initState() {
    super.initState();
    WhatsAppService.preloadProfileMedia(widget.profile);
  }

  @override
  void didUpdateWidget(covariant TemplatesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    WhatsAppService.preloadProfileMedia(widget.profile);
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  TemplateModel? _matchingSystemDefault(String templateId) {
    for (final d in LakfaSeedData.templates) {
      if (d.id == templateId) return d;
    }
    return null;
  }

  Future<void> _syncDefaultTemplates() async {
    final s = widget.s;
    final ok = await UiHelpers.confirmDialog(
      context,
      title: s.t('sync_default_templates'),
      message: s.t('sync_defaults_confirm'),
      confirmLabel: s.t('confirm'),
      cancelLabel: s.t('cancel'),
    );
    if (!ok) return;
    try {
      final added = await widget.service
          .syncMissingDefaultTemplates(restoreDeleted: true);
      if (mounted) {
        UiHelpers.showFeedback(
          context,
          added > 0
              ? '${s.t("defaults_synced_msg")} ($added)'
              : s.t('defaults_synced_msg'),
        );
      }
    } catch (_) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    }
  }

  Future<void> _openEditor([TemplateModel? existing]) async {
    final s = widget.s;
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final mlCtrl = TextEditingController(text: existing?.bodyMl ?? '');
    final enCtrl = TextEditingController(text: existing?.bodyEn ?? '');
    final manglishCtrl =
        TextEditingController(text: existing?.bodyManglish ?? '');
    String targetProductId = widget.products.any((p) => p.id == (existing?.productId ?? _selectedProductId))
        ? (existing?.productId ?? _selectedProductId)
        : '';
    String selectedStage = TemplateEngine.normalizeStageForEditor(
      existing?.stage ?? 'custom',
    );
    final systemDefault =
        existing != null ? _matchingSystemDefault(existing.id) : null;
    int activeLangTab = 0; // 0=ML, 1=EN, 2=Manglish

    final bodyFocus = FocusNode();
    final varSearchCtrl = TextEditingController();
    String varSearchQuery = '';
    final Map<int, String> prevBodies = {
      0: mlCtrl.text,
      1: enCtrl.text,
      2: manglishCtrl.text,
    };
    bool showPreview = false;
    bool isStarred = existing?.isStarred ?? false;
    bool saving = false;

    final vars = TemplateEngine.allAvailableVariables(widget.profile);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          TextEditingController currentBodyCtrl() {
            if (activeLangTab == 1) return enCtrl;
            if (activeLangTab == 2) return manglishCtrl;
            return mlCtrl;
          }

          void applyInlineFormat(WhatsAppInlineFormat fmt) {
            final c = currentBodyCtrl();
            WhatsAppFormatter.toggleInline(c, fmt);
            prevBodies[activeLangTab] = c.text;
            bodyFocus.requestFocus();
            if (showPreview) setModalState(() {});
          }

          void applyLineFormat(WhatsAppLineFormat fmt) {
            final c = currentBodyCtrl();
            WhatsAppFormatter.toggleLinePrefix(c, fmt);
            prevBodies[activeLangTab] = c.text;
            bodyFocus.requestFocus();
            if (showPreview) setModalState(() {});
          }

          final targetProd = targetProductId.isEmpty
              ? null
              : widget.products.cast<ProductModel?>().firstWhere(
                    (p) => p?.id == targetProductId,
                    orElse: () => null,
                  );

          final previewRaw = _renderWithSample(
            body: currentBodyCtrl().text,
            selectedProduct: targetProd,
          );

          return Padding(
            padding: EdgeInsets.only(
              left: 14,
              right: 14,
              top: 14,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 14,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          existing == null
                              ? s.t('add_template')
                              : s.t('edit_template'),
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: isStarred
                            ? s.t('unstar_template')
                            : s.t('star_template'),
                        onPressed: () =>
                            setModalState(() => isStarred = !isStarred),
                        icon: Icon(
                          isStarred
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color: isStarred
                              ? const Color(0xFFF59E0B)
                              : Colors.grey.shade600,
                          size: 22,
                        ),
                      ),
                      if (systemDefault != null)
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            foregroundColor: Colors.indigo.shade700,
                          ),
                          onPressed: () {
                            setModalState(() {
                              titleCtrl.text = systemDefault.title;
                              mlCtrl.text = systemDefault.bodyMl;
                              enCtrl.text = systemDefault.bodyEn;
                              manglishCtrl.text = systemDefault.bodyManglish;
                              selectedStage =
                                  TemplateEngine.normalizeStageForEditor(
                                systemDefault.stage,
                              );
                              prevBodies[0] = mlCtrl.text;
                              prevBodies[1] = enCtrl.text;
                              prevBodies[2] = manglishCtrl.text;
                            });
                          },
                          icon: const Icon(Icons.restore_rounded, size: 16),
                          label: Text(
                            s.t('restore_default_tpl'),
                            style: const TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: showPreview
                              ? const Color(0xFF0F766E)
                              : Colors.grey.shade700,
                        ),
                        onPressed: () =>
                            setModalState(() => showPreview = !showPreview),
                        icon: Icon(
                          showPreview
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 17,
                        ),
                        label: Text(
                          s.t('preview_live'),
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      labelText: s.t('template_title'),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: selectedStage,
                    isDense: true,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: s.t('link_to_stage'),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    items: TemplateEngine.stageOptions
                        .map(
                          (opt) => DropdownMenuItem(
                            value: opt.stage,
                            child: Text(
                              opt.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: opt.stage == 'custom'
                                    ? FontWeight.w500
                                    : FontWeight.w700,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setModalState(() => selectedStage = v);
                      }
                    },
                  ),
                  Builder(
                    builder: (_) {
                      if (selectedStage == 'custom') {
                        return const SizedBox.shrink();
                      }
                      final conflicts = widget.templates
                          .where(
                            (t) =>
                                t.id != (existing?.id ?? '') &&
                                t.stage == selectedStage &&
                                t.productId == targetProductId,
                          )
                          .toList();
                      if (conflicts.isEmpty) return const SizedBox.shrink();
                      return Container(
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.amber.shade300),
                        ),
                        child: Text(
                          '${s.t("replace_link_notice")} ${conflicts.map((c) => c.title).join(", ")}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.amber.shade900,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: targetProductId,
                    isDense: true,
                    decoration: InputDecoration(
                      labelText: s.t('active_product'),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    items: [
                      DropdownMenuItem(
                          value: '', child: Text(s.t('all_products'))),
                      ...widget.products.map((p) => DropdownMenuItem(
                            value: p.id,
                            child: Text(p.name),
                          )),
                    ],
                    onChanged: (v) =>
                        setModalState(() => targetProductId = v ?? ''),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<int>(
                    segments: [
                      ButtonSegment(value: 0, label: Text(s.t('lang_ml'))),
                      ButtonSegment(value: 1, label: Text(s.t('lang_en'))),
                      ButtonSegment(
                          value: 2, label: Text(s.t('lang_manglish'))),
                    ],
                    selected: {activeLangTab},
                    onSelectionChanged: (set) =>
                        setModalState(() => activeLangTab = set.first),
                  ),
                  const SizedBox(height: 8),
                  // 8-Format WhatsApp Rich Text Toolbar (>= 44x44 touch targets)
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(10),
                      ),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _FormatToolButton(
                            tooltip: s.t('fmt_bold'),
                            icon: Icons.format_bold_rounded,
                            onPressed: () =>
                                applyInlineFormat(WhatsAppInlineFormat.bold),
                          ),
                          _FormatToolButton(
                            tooltip: s.t('fmt_italic'),
                            icon: Icons.format_italic_rounded,
                            onPressed: () =>
                                applyInlineFormat(WhatsAppInlineFormat.italic),
                          ),
                          _FormatToolButton(
                            tooltip: s.t('fmt_strike'),
                            icon: Icons.format_strikethrough_rounded,
                            onPressed: () => applyInlineFormat(
                                WhatsAppInlineFormat.strikethrough),
                          ),
                          _FormatToolButton(
                            tooltip: s.t('fmt_mono'),
                            icon: Icons.data_object_rounded,
                            onPressed: () => applyInlineFormat(
                                WhatsAppInlineFormat.monospace),
                          ),
                          _FormatToolButton(
                            tooltip: s.t('fmt_code'),
                            icon: Icons.code_rounded,
                            onPressed: () => applyInlineFormat(
                                WhatsAppInlineFormat.inlineCode),
                          ),
                          Container(
                            width: 1,
                            height: 22,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            color: Colors.grey.shade300,
                          ),
                          _FormatToolButton(
                            tooltip: s.t('fmt_bullet'),
                            icon: Icons.format_list_bulleted_rounded,
                            onPressed: () => applyLineFormat(
                                WhatsAppLineFormat.bulletedList),
                          ),
                          _FormatToolButton(
                            tooltip: s.t('fmt_number'),
                            icon: Icons.format_list_numbered_rounded,
                            onPressed: () => applyLineFormat(
                                WhatsAppLineFormat.numberedList),
                          ),
                          _FormatToolButton(
                            tooltip: s.t('fmt_quote'),
                            icon: Icons.format_quote_rounded,
                            onPressed: () =>
                                applyLineFormat(WhatsAppLineFormat.blockQuote),
                          ),
                        ],
                      ),
                    ),
                  ),
                  TextField(
                    key: ValueKey('tpl_body_$activeLangTab'),
                    focusNode: bodyFocus,
                    controller: currentBodyCtrl(),
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    minLines: 6,
                    maxLines: 10,
                    style: const TextStyle(fontSize: 13, height: 1.4),
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.all(12),
                      border: OutlineInputBorder(
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(10),
                        ),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(10),
                        ),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                    ),
                    onChanged: (_) {
                      final c = currentBodyCtrl();
                      final prev = prevBodies[activeLangTab] ?? '';
                      final nextText =
                          WhatsAppFormatter.handleEnterAutoContinue(c, prev);
                      prevBodies[activeLangTab] = nextText;
                      if (showPreview) {
                        setModalState(() {});
                      }
                    },
                  ),
                  if (showPreview) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE7FFDB),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFF16A34A).withValues(alpha: 0.2),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (TemplateEngine.hasBrandLogoPlaceholder(
                                  currentBodyCtrl().text) ||
                              TemplateEngine.hasPaymentQrPlaceholder(
                                  currentBodyCtrl().text)) ...[
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                if (TemplateEngine.hasBrandLogoPlaceholder(
                                    currentBodyCtrl().text))
                                  _MediaAttachmentBadge(
                                    icon: Icons.image_outlined,
                                    label: s.t('attached_media_logo'),
                                  ),
                                if (TemplateEngine.hasPaymentQrPlaceholder(
                                    currentBodyCtrl().text))
                                  _MediaAttachmentBadge(
                                    icon: Icons.qr_code_2_rounded,
                                    label: s.t('attached_media_qr'),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                          ],
                          previewRaw.trim().isEmpty
                              ? Text(
                                  s.t('preview_empty'),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: Colors.grey.shade600,
                                    fontStyle: FontStyle.italic,
                                  ),
                                )
                              : WhatsAppRichText(text: previewRaw),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(s.t('insert_variable'),
                      style:
                          TextStyle(fontSize: 11, color: Colors.grey.shade700)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: varSearchCtrl,
                    onChanged: (v) => setModalState(() => varSearchQuery = v),
                    style: const TextStyle(fontSize: 12.5),
                    decoration: InputDecoration(
                      hintText: s.t('search_variables_hint'),
                      hintStyle: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 17,
                        color: Colors.grey.shade600,
                      ),
                      suffixIcon: varSearchQuery.isNotEmpty
                          ? IconButton(
                              tooltip: s.t('clear_search'),
                              icon: const Icon(Icons.close_rounded, size: 16),
                              onPressed: () {
                                varSearchCtrl.clear();
                                setModalState(() => varSearchQuery = '');
                              },
                            )
                          : null,
                      isDense: true,
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Builder(
                    builder: (context) {
                      final filteredVars = TemplateEngine.filterVariables(
                        vars,
                        varSearchQuery,
                      );
                      if (filteredVars.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            s.t('no_matching_variables'),
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        );
                      }
                      final rows = [<String>[], <String>[], <String>[]];
                      for (int i = 0; i < filteredVars.length; i++) {
                        rows[i % 3].add(filteredVars[i]);
                      }
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (int r = 0; r < 3; r++)
                              if (rows[r].isNotEmpty)
                                Padding(
                                  padding:
                                      EdgeInsets.only(bottom: r < 2 ? 5 : 0),
                                  child: Row(
                                    children: [
                                      for (final v in rows[r])
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(right: 6),
                                          child: ActionChip(
                                            avatar: v == '{{brand_logo}}'
                                                ? const Icon(
                                                    Icons.image_outlined,
                                                    size: 14,
                                                    color: Color(0xFF0F766E),
                                                  )
                                                : (v == '{{payment_qr}}'
                                                    ? const Icon(
                                                        Icons.qr_code_2_rounded,
                                                        size: 14,
                                                        color:
                                                            Color(0xFF0F766E),
                                                      )
                                                    : null),
                                            backgroundColor:
                                                (v == '{{brand_logo}}' ||
                                                        v == '{{payment_qr}}')
                                                    ? const Color(0xFFE6F4F1)
                                                    : const Color(0xFFF1F5F9),
                                            side: BorderSide(
                                              color: (v == '{{brand_logo}}' ||
                                                      v == '{{payment_qr}}')
                                                  ? const Color(0xFF0F766E)
                                                      .withValues(alpha: 0.35)
                                                  : const Color(0xFFCBD5E1),
                                            ),
                                            label: Text(v,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color:
                                                      const Color(0xFF0F172A),
                                                  fontWeight:
                                                      (v == '{{brand_logo}}' ||
                                                              v ==
                                                                  '{{payment_qr}}')
                                                          ? FontWeight.w700
                                                          : FontWeight.w600,
                                                )),
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: () {
                                              final c = currentBodyCtrl();
                                              WhatsAppFormatter.insertAtCursor(
                                                  c, v);
                                              prevBodies[activeLangTab] =
                                                  c.text;
                                              bodyFocus.requestFocus();
                                              if (showPreview) {
                                                setModalState(() {});
                                              }
                                            },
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
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (existing != null)
                        TextButton(
                          onPressed: saving
                              ? null
                              : () async {
                                  if (saving) return;
                                  final ok = await UiHelpers.confirmDialog(
                                    ctx,
                                    title: s.t('confirm_delete'),
                                    message: s.t('delete_template_q'),
                                    confirmLabel: s.t('delete'),
                                    cancelLabel: s.t('cancel'),
                                    isDestructive: true,
                                  );
                                  if (!ok || saving) return;
                                  setModalState(() => saving = true);
                                  try {
                                    await widget.service
                                        .softDeleteTemplate(existing);
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    if (mounted) {
                                      UiHelpers.showFeedback(
                                          context, s.t('template_moved_bin'));
                                    }
                                  } catch (_) {
                                    if (ctx.mounted) {
                                      setModalState(() => saving = false);
                                    }
                                    if (mounted) {
                                      UiHelpers.showFeedback(
                                          context, s.t('action_failed'),
                                          isError: true);
                                    }
                                  }
                                },
                          child: Text(s.t('delete'),
                              style: const TextStyle(color: Colors.red)),
                        ),
                      const Spacer(),
                      OutlinedButton(
                        onPressed: saving ? null : () => Navigator.pop(ctx),
                        child: Text(s.t('cancel')),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: saving
                            ? null
                            : () async {
                                if (saving) return;
                                if (titleCtrl.text.trim().isEmpty) return;
                                if (existing != null) {
                                  final ok = await UiHelpers.confirmDialog(
                                    ctx,
                                    title: s.t('confirm_save'),
                                    message: s.t('save_changes_q'),
                                    confirmLabel: s.t('save'),
                                    cancelLabel: s.t('cancel'),
                                  );
                                  if (!ok || saving) return;
                                }
                                setModalState(() => saving = true);
                                try {
                                  final unlinkList = selectedStage == 'custom'
                                      ? const <TemplateModel>[]
                                      : widget.templates
                                          .where(
                                            (t) =>
                                                t.id != (existing?.id ?? '') &&
                                                t.stage == selectedStage &&
                                                t.productId == targetProductId,
                                          )
                                          .toList();
                                  await widget.service.saveTemplate(
                                    TemplateModel(
                                      id: existing?.id ?? '',
                                      order: existing?.order ??
                                          (widget.templates.length + 1),
                                      title: titleCtrl.text.trim(),
                                      stage: selectedStage,
                                      bodyMl: mlCtrl.text,
                                      bodyEn: enCtrl.text,
                                      bodyManglish: manglishCtrl.text,
                                      productId: targetProductId,
                                      isStarred: isStarred,
                                    ),
                                    unlinkTemplates: unlinkList,
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('template_saved'));
                                  }
                                } catch (_) {
                                  if (ctx.mounted) {
                                    setModalState(() => saving = false);
                                  }
                                  if (mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('action_failed'),
                                        isError: true);
                                  }
                                }
                              },
                        child: UiHelpers.savingButtonChild(
                          saving,
                          s.t('save'),
                          spinnerColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    bodyFocus.dispose();
    varSearchCtrl.dispose();
    titleCtrl.dispose();
    mlCtrl.dispose();
    enCtrl.dispose();
    manglishCtrl.dispose();
  }

  String _renderWithSample({
    required String body,
    ProductModel? selectedProduct,
  }) {
    final sampleProduct = selectedProduct ??
        (widget.products.isNotEmpty ? widget.products.first : null);
    final samplePack = sampleProduct != null && sampleProduct.packs.isNotEmpty
        ? sampleProduct.packs.first
        : null;
    final sampleItems = sampleProduct != null && samplePack != null
        ? [
            OrderItem(
              productId: sampleProduct.id,
              productName: sampleProduct.name,
              packLabel: samplePack.label,
              unitPrice: samplePack.price,
              packDeliveryCharge: samplePack.deliveryCharge,
              quantity: 1,
            )
          ]
        : const <OrderItem>[];
    final sampleSub = samplePack?.price ?? 0;
    final sampleDel = samplePack?.deliveryCharge ?? 0;
    return TemplateEngine.render(
      templateBody: body,
      profile: widget.profile,
      products: widget.products,
      selectedProduct: selectedProduct,
      orderItems: sampleItems,
      subtotal: sampleSub,
      deliveryCharge: sampleDel,
      totalAmount: sampleSub + sampleDel,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final activeProducts = widget.products.where((p) => p.active).toList();
    final safeSelectedId = activeProducts.any((p) => p.id == _selectedProductId)
        ? _selectedProductId
        : '';

    final selectedProduct = safeSelectedId.isEmpty
        ? null
        : activeProducts.cast<ProductModel?>().firstWhere(
              (p) => p?.id == safeSelectedId,
              orElse: () => null,
            );

    final visibleTemplates = widget.templates.where((t) {
      if (t.productId.isNotEmpty &&
          safeSelectedId.isNotEmpty &&
          t.productId != safeSelectedId) {
        return false;
      }
      if (_linkFilter == 'starred' && !t.isStarred) return false;
      final isLinked = TemplateEngine.isLinkedStage(t.stage);
      if (_linkFilter == 'linked' && !isLinked) return false;
      if (_linkFilter == 'custom' && isLinked) return false;
      return true;
    }).toList()
      ..sort((a, b) {
        if (a.isStarred != b.isStarred) {
          return a.isStarred ? -1 : 1;
        }
        final cmp = a.order.compareTo(b.order);
        return cmp != 0 ? cmp : a.title.compareTo(b.title);
      });

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F6),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                bottom: BorderSide(color: Color(0x14000000), width: 1),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: CompactButtonStyles.searchHeight,
                  child: Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: SizedBox(
                          height: CompactButtonStyles.searchHeight,
                          child: TextField(
                            controller: _phoneCtrl,
                            keyboardType: TextInputType.phone,
                            style: const TextStyle(fontSize: 12.5),
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText: s.t('quick_phone'),
                              hintStyle: TextStyle(
                                  fontSize: 12, color: Colors.grey.shade500),
                              prefixIcon:
                                  const Icon(Icons.phone_outlined, size: 17),
                              prefixIconConstraints: const BoxConstraints(
                                  minWidth: 34, minHeight: 34),
                              suffixIcon: _phoneCtrl.text.isNotEmpty
                                  ? IconButton(
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                          minWidth: 28, minHeight: 28),
                                      icon: const Icon(Icons.close, size: 15),
                                      onPressed: () {
                                        _phoneCtrl.clear();
                                        setState(() {});
                                      },
                                    )
                                  : null,
                              isDense: true,
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 8),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(9),
                                borderSide:
                                    const BorderSide(color: Colors.black12),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(9),
                                borderSide: BorderSide(
                                  color: Theme.of(context).colorScheme.primary,
                                  width: 1.3,
                                ),
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(9),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 6,
                        child: CompactDropdownBox<String>(
                          value: safeSelectedId,
                          isExpanded: true,
                          items: [
                            DropdownMenuItem(
                              value: '',
                              child: Text(
                                s.t('all_products'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            ...activeProducts.map(
                              (p) => DropdownMenuItem(
                                value: p.id,
                                child: Text(
                                  p.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                          onChanged: (v) =>
                              setState(() => _selectedProductId = v ?? ''),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SegmentedButton<String>(
                          showSelectedIcon: false,
                          style: ButtonStyle(
                            minimumSize: const WidgetStatePropertyAll(
                                Size(0, CompactButtonStyles.controlHeight)),
                            maximumSize: const WidgetStatePropertyAll(
                                Size.fromHeight(
                                    CompactButtonStyles.controlHeight)),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                            padding: const WidgetStatePropertyAll(
                              EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                            ),
                            textStyle: const WidgetStatePropertyAll(
                              TextStyle(
                                  fontSize: 11.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                          segments: [
                            ButtonSegment(
                              value: 'starred',
                              label: CompactButtonStyles.singleLineLabel(
                                '★ ${s.t('filter_starred_templates')}',
                              ),
                            ),
                            ButtonSegment(
                              value: 'all',
                              label: CompactButtonStyles.singleLineLabel(
                                s.t('filter_all_templates'),
                              ),
                            ),
                            ButtonSegment(
                              value: 'linked',
                              label: CompactButtonStyles.singleLineLabel(
                                s.t('filter_linked_templates'),
                              ),
                            ),
                            ButtonSegment(
                              value: 'custom',
                              label: CompactButtonStyles.singleLineLabel(
                                s.t('filter_custom_templates'),
                              ),
                            ),
                          ],
                          selected: {_linkFilter},
                          onSelectionChanged: (sel) =>
                              setState(() => _linkFilter = sel.first),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton.outlined(
                      style: CompactButtonStyles.iconBox(fg: primary),
                      tooltip: s.t('sync_default_templates'),
                      onPressed: _syncDefaultTemplates,
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
                    ),
                    const SizedBox(width: 6),
                    FilledButton.icon(
                      style: CompactButtonStyles.filled(primary),
                      onPressed: () => _openEditor(),
                      icon: const Icon(Icons.add, size: 16),
                      label: CompactButtonStyles.singleLineLabel(
                        s.t('add_template'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: visibleTemplates.isEmpty && _linkFilter == 'starred'
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.star_outline_rounded,
                              size: 42, color: Colors.amber.shade700),
                          const SizedBox(height: 8),
                          Text(
                            s.t('no_starred_templates'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey.shade700,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            style: CompactButtonStyles.outlined(fg: primary),
                            onPressed: () =>
                                setState(() => _linkFilter = 'all'),
                            child: CompactButtonStyles.singleLineLabel(
                              s.t('show_all_templates'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
              itemCount: visibleTemplates.length,
              itemBuilder: (ctx, i) {
                final tpl = visibleTemplates[i];
                final idxLabel = (i + 1).toString().padLeft(2, '0');
                final lang = _cardLang[tpl.id] ??
                    (widget.profile.appLanguage == 'en' ? 'en' : 'ml');
                final rendered = _renderWithSample(
                  body: tpl.bodyForLang(lang),
                  selectedProduct: selectedProduct,
                );
                final isLinked = TemplateEngine.isLinkedStage(tpl.stage);
                final isSystemDefault = _matchingSystemDefault(tpl.id) != null;

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: tpl.isStarred
                          ? const Color(0xFFF59E0B).withValues(alpha: 0.55)
                          : Colors.black12,
                    ),
                  ),
                  child: Theme(
                    data: Theme.of(context)
                        .copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 2),
                      childrenPadding:
                          const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      leading: Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tpl.isStarred
                              ? const Color(0xFFFEF3C7)
                              : primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          idxLabel,
                          style: TextStyle(
                            color: tpl.isStarred
                                ? const Color(0xFFB45309)
                                : primary,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              tpl.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 34,
                              minHeight: 34,
                            ),
                            tooltip: tpl.isStarred
                                ? s.t('unstar_template')
                                : s.t('star_template'),
                            onPressed: () async {
                              try {
                                await widget.service.toggleTemplateStar(tpl);
                              } catch (_) {
                                if (context.mounted) {
                                  UiHelpers.showFeedback(
                                    context,
                                    s.t('action_failed'),
                                    isError: true,
                                  );
                                }
                              }
                            },
                            icon: Icon(
                              tpl.isStarred
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 20,
                              color: tpl.isStarred
                                  ? const Color(0xFFF59E0B)
                                  : Colors.grey.shade400,
                            ),
                          ),
                        ],
                      ),
                      subtitle: (isLinked ||
                              isSystemDefault ||
                              tpl.productId.isNotEmpty)
                          ? Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Wrap(
                                spacing: 4,
                                runSpacing: 3,
                                children: [
                                  if (isLinked)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: primary.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: Text(
                                        '${s.t("linked_badge")}: ${TemplateEngine.stageOptionLabel(tpl.stage)}',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: primary,
                                        ),
                                      ),
                                    ),
                                  if (isSystemDefault)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.blueGrey.shade50,
                                        borderRadius: BorderRadius.circular(5),
                                        border: Border.all(
                                            color: Colors.blueGrey.shade200),
                                      ),
                                      child: Text(
                                        s.t('default_tpl_badge'),
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.blueGrey.shade700,
                                        ),
                                      ),
                                    ),
                                  if (tpl.productId.isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.orange.shade50,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: Text(
                                        s.t('product_specific_badge'),
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.orange.shade800,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            )
                          : null,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<String>(
                            style: const ButtonStyle(
                              visualDensity: VisualDensity.compact,
                            ),
                            segments: [
                              ButtonSegment(
                                  value: 'ml',
                                  label: Text(s.t('lang_ml'),
                                      style: const TextStyle(fontSize: 11))),
                              ButtonSegment(
                                  value: 'en',
                                  label: Text(s.t('lang_en'),
                                      style: const TextStyle(fontSize: 11))),
                              ButtonSegment(
                                  value: 'manglish',
                                  label: Text(s.t('lang_manglish'),
                                      style: const TextStyle(fontSize: 11))),
                            ],
                            selected: {lang},
                            onSelectionChanged: (set) =>
                                setState(() => _cardLang[tpl.id] = set.first),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE7FFDB),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (TemplateEngine.hasBrandLogoPlaceholder(
                                      tpl.bodyForLang(lang)) ||
                                  TemplateEngine.hasPaymentQrPlaceholder(
                                      tpl.bodyForLang(lang))) ...[
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    if (TemplateEngine.hasBrandLogoPlaceholder(
                                        tpl.bodyForLang(lang)))
                                      _MediaAttachmentBadge(
                                        icon: Icons.image_outlined,
                                        label: s.t('attached_media_logo'),
                                      ),
                                    if (TemplateEngine.hasPaymentQrPlaceholder(
                                        tpl.bodyForLang(lang)))
                                      _MediaAttachmentBadge(
                                        icon: Icons.qr_code_2_rounded,
                                        label: s.t('attached_media_qr'),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                              ],
                              WhatsAppRichText(
                                text: rendered,
                                baseStyle: const TextStyle(
                                  fontSize: 12.5,
                                  height: 1.4,
                                  color: Color(0xFF111B21),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                style: CompactButtonStyles.filled(
                                  const Color(0xFF16A34A),
                                ),
                                onPressed: () {
                                  final rawBody = tpl.bodyForLang(lang);
                                  final wantsQr =
                                      TemplateEngine.hasPaymentQrPlaceholder(
                                              rawBody) &&
                                          widget.profile.hasAnyPaymentQr;
                                  final wantsLogo =
                                      TemplateEngine.hasBrandLogoPlaceholder(
                                          rawBody);
                                  WhatsAppService.sendOrderMessage(
                                    phone: _phoneCtrl.text,
                                    message: rendered,
                                    profile: widget.profile,
                                    attachPaymentQr: wantsQr,
                                    attachBrandLogo: wantsLogo,
                                    qrNote: tpl.title,
                                    logMeta: WhatsAppLogMeta(
                                      templateId: tpl.id,
                                      templateTitle: tpl.title,
                                      stage: tpl.stage,
                                      lang: lang,
                                      mode: 'template',
                                    ),
                                  );
                                },
                                icon:
                                    const Icon(Icons.send_rounded, size: 15),
                                label: Text(
                                    (TemplateEngine.hasPaymentQrPlaceholder(
                                                    tpl.bodyForLang(lang)) &&
                                                widget.profile
                                                    .hasAnyPaymentQr) ||
                                            TemplateEngine
                                                .hasBrandLogoPlaceholder(
                                                    tpl.bodyForLang(lang))
                                        ? s.t('send_whatsapp_with_qr')
                                        : s.t('send_whatsapp'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12)),
                              ),
                            ),
                            const SizedBox(width: 6),
                            OutlinedButton.icon(
                              style: CompactButtonStyles.outlined(),
                              onPressed: () async {
                                await WhatsAppService.copyMessage(rendered);
                                if (context.mounted) {
                                  UiHelpers.showFeedback(context, s.t('copied'));
                                }
                              },
                              icon: const Icon(Icons.copy_rounded, size: 14),
                              label: Text(s.t('copy'),
                                  style: const TextStyle(fontSize: 12)),
                            ),
                            const SizedBox(width: 4),
                            IconButton.outlined(
                              visualDensity: VisualDensity.compact,
                              tooltip: s.t('share'),
                              onPressed: () {
                                final rawBody = tpl.bodyForLang(lang);
                                final wantsQr =
                                    TemplateEngine.hasPaymentQrPlaceholder(
                                            rawBody) &&
                                        widget.profile.hasAnyPaymentQr;
                                final wantsLogo =
                                    TemplateEngine.hasBrandLogoPlaceholder(
                                        rawBody);
                                if (wantsQr || wantsLogo) {
                                  WhatsAppService.sendOrderMessage(
                                    phone: '',
                                    message: rendered,
                                    profile: widget.profile,
                                    attachPaymentQr: wantsQr,
                                    attachBrandLogo: wantsLogo,
                                    qrNote: tpl.title,
                                  );
                                } else {
                                  WhatsAppService.shareMessage(rendered);
                                }
                              },
                              icon: const Icon(Icons.share_rounded, size: 16),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: s.t('edit'),
                              onPressed: () => _openEditor(tpl),
                              icon: const Icon(Icons.edit_outlined, size: 17),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MediaAttachmentBadge extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MediaAttachmentBadge({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF0F766E).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: const Color(0xFF0F766E).withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: const Color(0xFF0F766E)),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F766E),
            ),
          ),
        ],
      ),
    );
  }
}

class _FormatToolButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  const _FormatToolButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        canRequestFocus: false,
        borderRadius: BorderRadius.circular(8),
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          child: Icon(
            icon,
            size: 19,
            color: const Color(0xFF1E293B),
          ),
        ),
      ),
    );
  }
}
