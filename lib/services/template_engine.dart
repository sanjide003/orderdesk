import '../models/business_profile.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/template_model.dart';

class TemplateStageOption {
  final String stage;
  final String label;
  final String group; // 'order_status' | 'order_payment' | 'module' | 'marketing' | 'custom'

  const TemplateStageOption({
    required this.stage,
    required this.label,
    required this.group,
  });
}

class TemplateEngine {
  static const List<TemplateStageOption> stageOptions = [
    TemplateStageOption(
      stage: 'custom',
      label: 'Custom / Unlinked',
      group: 'custom',
    ),
    TemplateStageOption(
      stage: 'inquiry',
      label: 'Order Status 1: New Inquiry',
      group: 'order_status',
    ),
    TemplateStageOption(
      stage: 'address',
      label: 'Order Status 2: Address Received',
      group: 'order_status',
    ),
    TemplateStageOption(
      stage: 'confirmed',
      label: 'Order Status 3: Confirmed',
      group: 'order_status',
    ),
    TemplateStageOption(
      stage: 'dispatched',
      label: 'Order Status 4: Dispatched',
      group: 'order_status',
    ),
    TemplateStageOption(
      stage: 'delivered',
      label: 'Order Status 5: Delivered',
      group: 'order_status',
    ),
    TemplateStageOption(
      stage: 'review',
      label: 'Order Status 6: Review Sent',
      group: 'order_status',
    ),
    TemplateStageOption(
      stage: 'rto',
      label: 'Order Status 7: RTO',
      group: 'order_status',
    ),
    TemplateStageOption(
      stage: 'payment',
      label: 'Order: Payment Request & QR',
      group: 'order_payment',
    ),
    TemplateStageOption(
      stage: 'paid',
      label: 'Order: Payment Received',
      group: 'order_payment',
    ),
    TemplateStageOption(
      stage: 'cod',
      label: 'Order: COD Confirmation',
      group: 'order_payment',
    ),
    TemplateStageOption(
      stage: 'promotion',
      label: 'Order: Promotion / Free Sample',
      group: 'order_payment',
    ),
    TemplateStageOption(
      stage: 'pos_receipt',
      label: 'Module: Mobile POS Receipt',
      group: 'module',
    ),
    TemplateStageOption(
      stage: 'sale_document',
      label: 'Module: Estimate / Proforma / Challan',
      group: 'module',
    ),
    TemplateStageOption(
      stage: 'due_reminder',
      label: 'Module: Customer Due Reminder',
      group: 'module',
    ),
    TemplateStageOption(
      stage: 'ledger_summary',
      label: 'Module: Party Ledger Balance',
      group: 'module',
    ),
    TemplateStageOption(
      stage: 'purchase_order',
      label: 'Module: Supplier Purchase Order',
      group: 'module',
    ),
    TemplateStageOption(
      stage: 'payment_voucher',
      label: 'Module: Payment Receipt / Advice',
      group: 'module',
    ),
    TemplateStageOption(
      stage: 'staff_payslip',
      label: 'Module: Staff Salary Payslip',
      group: 'module',
    ),
    TemplateStageOption(
      stage: 'welcome',
      label: 'Marketing: Welcome Intro',
      group: 'marketing',
    ),
    TemplateStageOption(
      stage: 'pricing',
      label: 'Marketing: Product List & Pricing',
      group: 'marketing',
    ),
    TemplateStageOption(
      stage: 'poster',
      label: 'Marketing: Promotional Poster',
      group: 'marketing',
    ),
  ];

  static String stageOptionLabel(String stage) {
    final clean = stage.trim();
    for (final opt in stageOptions) {
      if (opt.stage == clean) return opt.label;
    }
    return 'Custom / Unlinked';
  }

  static bool isLinkedStage(String stage) {
    final clean = stage.trim();
    return clean.isNotEmpty && clean != 'custom' && clean != 'general';
  }

  static String normalizeStageForEditor(String stage) {
    final clean = stage.trim();
    for (final opt in stageOptions) {
      if (opt.stage == clean) return clean;
    }
    return 'custom';
  }

  static String formatMoney(double amount) {
    if (amount == amount.roundToDouble()) {
      return '₹${amount.toInt()}';
    }
    return '₹${amount.toStringAsFixed(2)}';
  }

  static String formatDiscount(double discountAmount,
      {double discountPercent = 0}) {
    if (discountAmount <= 0) return '₹0';
    if (discountPercent > 0) {
      final pctText = discountPercent == discountPercent.roundToDouble()
          ? '${discountPercent.toInt()}%'
          : '${discountPercent.toStringAsFixed(1)}%';
      return '-${formatMoney(discountAmount)} ($pctText)';
    }
    return '-${formatMoney(discountAmount)}';
  }

  static String buildOrderItemsText(List<OrderItem> items) {
    if (items.isEmpty) return '';
    final buffer = StringBuffer();
    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      final rate = formatMoney(item.unitPrice);
      final lineTotal = formatMoney(item.lineSubtotal);
      buffer.writeln(
        '${i + 1}. ${item.productName} (${item.packLabel}) — $rate × ${item.quantity} = *$lineTotal*',
      );
    }
    return buffer.toString().trim();
  }

  static String buildOrderBillBlock({
    required List<OrderItem> items,
    required double subtotal,
    double discountAmount = 0,
    double discountPercent = 0,
    double taxAmount = 0,
    double exclusiveTaxAdded = 0,
    required double deliveryCharge,
    required double totalAmount,
    double paidAmount = 0,
    double balanceDue = 0,
    String paymentStatus = '',
    String paymentMode = '',
    String customerName = '',
    String packSummary = '',
  }) {
    final buffer = StringBuffer();
    buffer.writeln('*Order Summary*');
    if (customerName.trim().isNotEmpty) {
      buffer.writeln('• *Customer:* ${customerName.trim()}');
    }
    if (items.isNotEmpty) {
      buffer.writeln(buildOrderItemsText(items));
    } else if (packSummary.trim().isNotEmpty) {
      buffer.writeln('• $packSummary');
    }
    buffer.writeln();
    buffer.writeln('• Product Total: ${formatMoney(subtotal)}');
    if (discountAmount > 0) {
      buffer.writeln(
        '• Discount: ${formatDiscount(discountAmount, discountPercent: discountPercent)}',
      );
    }
    if (exclusiveTaxAdded > 0) {
      buffer.writeln('• GST (Extra): ${formatMoney(exclusiveTaxAdded)}');
    } else if (taxAmount > 0) {
      buffer.writeln('• GST (Incl.): ${formatMoney(taxAmount)}');
    }
    final deliveryLine =
        deliveryCharge <= 0 ? '*Free Delivery*' : formatMoney(deliveryCharge);
    buffer.writeln('• Delivery Charge: $deliveryLine');
    buffer.writeln('• *Grand Total: ${formatMoney(totalAmount)}*');

    final payStatusClean = paymentStatus.trim();
    final payModeClean = paymentMode.trim();
    if (payStatusClean == 'Paid') {
      buffer.writeln(
        '• *Payment Status:* Paid${payModeClean.isNotEmpty ? " ($payModeClean)" : ""}',
      );
    } else if (payStatusClean == 'Partial') {
      buffer.writeln(
        '• Paid Amount: ${formatMoney(paidAmount)}${payModeClean.isNotEmpty ? " ($payModeClean)" : ""}',
      );
      buffer.writeln('• *Balance Due: ${formatMoney(balanceDue)}*');
    } else if (payModeClean == 'COD') {
      final codDue = balanceDue > 0 ? balanceDue : totalAmount;
      buffer.writeln('• *Payment Mode:* Cash on Delivery (COD)');
      buffer.writeln('• *Payable on Delivery: ${formatMoney(codDue)}*');
    } else if (payModeClean.isNotEmpty) {
      buffer.writeln(
        '• Payment Mode: $payModeClean (${payStatusClean.isEmpty ? "Pending" : payStatusClean})',
      );
    }
    return buffer.toString().trim();
  }

  static String buildProductListText(List<ProductModel> products,
      {ProductModel? selectedProduct}) {
    final list = selectedProduct != null
        ? [selectedProduct]
        : products.where((p) => p.active).toList();
    if (list.isEmpty) return 'Products will be updated soon.';

    final buffer = StringBuffer();
    int idx = 1;
    for (final product in list) {
      for (final pack in product.packs) {
        final taxText = pack.taxNote.isNotEmpty ? ' *(${pack.taxNote})*' : '';
        final deliveryText = pack.deliveryCharge <= 0
            ? '• *Free Delivery*'
            : '• Delivery Charge: ${formatMoney(pack.deliveryCharge)}';

        buffer.writeln('*$idx. ${product.name} (${pack.label})*');
        if (pack.mrp > 0) {
          buffer.writeln('• MRP: ~${formatMoney(pack.mrp)}~');
        }
        buffer.writeln('• Retail Price: *${formatMoney(pack.price)}*$taxText');
        if (pack.wholesalePrice > 0) {
          final minQtyNote = pack.wholesaleMinQty > 1
              ? ' (Min ${pack.wholesaleMinQty} qty)'
              : '';
          buffer.writeln(
            '• Wholesale Price: *${formatMoney(pack.wholesalePrice)}*$minQtyNote',
          );
        }
        buffer.writeln(deliveryText);
        buffer.writeln();
        idx++;
      }
      if (product.highlights.isNotEmpty) {
        buffer.writeln('✨ *Highlights:*');
        for (final h in product.highlights) {
          buffer.writeln(h);
        }
        buffer.writeln();
      }
    }
    return buffer.toString().trim();
  }

  /// Resolves the exact WhatsApp template stage from Order Status, Payment Status,
  /// and Payment Mode so outgoing messages always match the selected order state
  /// across all 7 OrderModel.statuses.
  static String resolveOrderStage({
    required String orderStatus,
    required String paymentStatus,
    required String paymentMode,
    bool hasItems = true,
    bool isPromotional = false,
  }) {
    switch (orderStatus) {
      case 'RTO':
        return 'rto';
      case 'Review Sent':
        return 'review';
      case 'Delivered':
        return 'delivered';
      case 'Dispatched':
        return 'dispatched';
      case 'Confirmed':
        return 'confirmed';
      case 'New Inquiry':
        return 'inquiry';
      case 'Address Received':
      default:
        if (isPromotional) return 'promotion';
        if (paymentStatus == 'Paid') return 'paid';
        if (paymentMode == 'COD') return 'cod';
        if (!hasItems) return 'address';
        return 'payment';
    }
  }

  static ({String id, String title}) defaultStageMetadata(String stage) {
    switch (stage) {
      case 'inquiry':
        return (id: 'stage_inquiry', title: 'New Inquiry');
      case 'address':
        return (id: 'stage_address', title: 'Address Received');
      case 'confirmed':
        return (id: 'stage_confirmed', title: 'Order Confirmed');
      case 'dispatched':
        return (id: 'stage_dispatched', title: 'Order Dispatched');
      case 'delivered':
        return (id: 'stage_delivered', title: 'Order Delivered');
      case 'review':
        return (id: 'stage_review', title: 'Review Follow-up');
      case 'rto':
        return (id: 'stage_rto', title: 'RTO Return Notice');
      case 'paid':
        return (id: 'stage_paid', title: 'Payment Received');
      case 'cod':
        return (id: 'cod_confirm', title: 'COD Confirmation');
      case 'promotion':
        return (id: 'promo_confirm', title: 'Promotion Dispatch');
      case 'pos_receipt':
        return (id: '15_pos_receipt', title: 'POS Bill Receipt');
      case 'sale_document':
        return (id: '16_sale_document', title: 'Estimate / Proforma / Challan');
      case 'due_reminder':
        return (id: '17_due_reminder', title: 'Customer Pending Due Reminder');
      case 'ledger_summary':
        return (id: '18_ledger_summary', title: 'Party Ledger Balance Summary');
      case 'purchase_order':
        return (id: '19_purchase_order', title: 'Supplier Purchase Order');
      case 'payment_voucher':
        return (id: '20_payment_voucher', title: 'Payment Receipt / Advice Voucher');
      case 'staff_payslip':
        return (id: '21_staff_payslip', title: 'Staff Salary Payslip');
      case 'payment':
      default:
        return (id: 'stage_payment', title: 'Payment Details');
    }
  }

  static TemplateModel? findTemplateForStage(
    List<TemplateModel> templates,
    String stage, {
    String productId = '',
    bool allowFallbackToFirst = true,
  }) {
    if (templates.isEmpty) return null;
    if (productId.isNotEmpty) {
      for (final t in templates) {
        if (t.stage == stage && t.productId == productId) return t;
      }
    }
    for (final t in templates) {
      if (t.stage == stage && t.productId.isEmpty) return t;
    }
    for (final t in templates) {
      if (t.stage == stage) return t;
    }
    return allowFallbackToFirst ? templates.first : null;
  }

  static String _brandFooter(BusinessProfile profile) {
    final brand = profile.brandName.trim();
    final tagline = profile.tagline.trim();
    if (brand.isEmpty) return '';
    return tagline.isEmpty ? '*$brand*' : '*$brand*\n`$tagline`';
  }

  static String _buildInquiryBody({
    required String lang,
    required String customerName,
    required List<OrderItem> items,
    required String packSummary,
    required BusinessProfile profile,
  }) {
    final name = customerName.trim().isEmpty ? 'Customer' : customerName.trim();
    final footer = _brandFooter(profile);
    final itemsBlock = items.isNotEmpty
        ? buildOrderItemsText(items)
        : (packSummary.trim().isNotEmpty ? '• ${packSummary.trim()}' : '');

    switch (lang) {
      case 'en':
        return '👋 Hello *$name*,\n\n'
            'Thank you for reaching out to *${profile.brandName.trim()}*!'
            '${itemsBlock.isNotEmpty ? "\n\n*Inquiry Details:*\n$itemsBlock" : ""}\n\n'
            'To proceed with your order, please share:\n'
            '1. Full Name\n'
            '2. Contact Number\n'
            '3. Full Delivery Address with Pincode\n\n'
            'Feel free to reply here if you have any questions.'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
      case 'manglish':
        return '👋 Namaskaram *$name*,\n\n'
            '*${profile.brandName.trim()}*-lekku bandhappettathinu nandi!'
            '${itemsBlock.isNotEmpty ? "\n\n*Inquiry Details:*\n$itemsBlock" : ""}\n\n'
            'Order confirm cheyyan dayavayi ee details share cheyyuka:\n'
            '1. Full Name\n'
            '2. Contact Number\n'
            '3. Full Delivery Address with Pincode\n\n'
            'Enthokkeyankilum doubts undengil ee chat-il chodikkam.'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
      default:
        return '👋 നമസ്കാരം *$name*,\n\n'
            '*${profile.brandName.trim()}*-ലേക്ക് ബന്ധപ്പെട്ടതിന് നന്ദി!'
            '${itemsBlock.isNotEmpty ? "\n\n*അന്വേഷണ വിവരങ്ങൾ:*\n$itemsBlock" : ""}\n\n'
            'ഓർഡർ ഉറപ്പിക്കുന്നതിനായി താഴെ പറയുന്ന വിവരങ്ങൾ അയച്ചുതരിക:\n'
            '1. Full Name\n'
            '2. Contact Number\n'
            '3. Full Delivery Address with Pincode\n\n'
            'സംശയങ്ങൾ ഉണ്ടെങ്കിൽ ഇവിടെ ചോദിക്കാവുന്നതാണ്.'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
    }
  }

  static String _buildConfirmedBody({
    required String lang,
    required String customerName,
    required String invoiceNumber,
    required String billBlock,
    required String paymentStatus,
    required String paymentMode,
    required bool isPromotional,
    required BusinessProfile profile,
  }) {
    final name = customerName.trim().isEmpty ? 'Customer' : customerName.trim();
    final footer = _brandFooter(profile);
    final invLine =
        invoiceNumber.trim().isNotEmpty ? ' (${invoiceNumber.trim()})' : '';
    final payHintEn = isPromotional
        ? 'Promotional sample order is confirmed and being packed.'
        : (paymentStatus == 'Paid'
            ? 'Payment received. Your parcel is being packed for dispatch.'
            : (paymentMode == 'COD'
                ? 'Cash on Delivery confirmed. Please keep the total ready at delivery.'
                : 'Your order is confirmed and queued for packing.'));
    final payHintManglish = isPromotional
        ? 'Promotional sample order confirm cheythu, packing nadakkunnu.'
        : (paymentStatus == 'Paid'
            ? 'Payment labhichu. Parcel packing nadakkunnu.'
            : (paymentMode == 'COD'
                ? 'Cash on Delivery confirm cheythu. Delivery samayathu cash ready aakkuka.'
                : 'Thankalude order confirm cheythu, packing thudangiyittundu.'));
    final payHintMl = isPromotional
        ? 'പ്രൊമോഷൻ സാംപിൾ ഓർഡർ സ്ഥിരീകരിച്ചു, പാക്കിംഗ് നടക്കുകയാണ്.'
        : (paymentStatus == 'Paid'
            ? 'പേയ്മെന്റ് ലഭിച്ചു. പാർസൽ പാക്കിംഗ് നടക്കുകയാണ്.'
            : (paymentMode == 'COD'
                ? 'Cash on Delivery സ്ഥിരീകരിച്ചു. ഡെലിവറി സമയത്ത് തുക കയ്യിൽ കരുതുക.'
                : 'താങ്കളുടെ ഓർഡർ സ്ഥിരീകരിച്ചു, പാക്കിംഗ് ആരംഭിച്ചിട്ടുണ്ട്.'));

    switch (lang) {
      case 'en':
        return '👋 Hello *$name*,\n\n'
            '*Order Confirmed$invLine* ✅\n\n'
            '${billBlock.isNotEmpty ? "$billBlock\n\n" : ""}'
            '$payHintEn\n'
            'We will share your ${profile.courierName} tracking details once dispatched.'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
      case 'manglish':
        return '👋 Namaskaram *$name*,\n\n'
            '*Order Confirmed$invLine* ✅\n\n'
            '${billBlock.isNotEmpty ? "$billBlock\n\n" : ""}'
            '$payHintManglish\n'
            'Dispatch cheytha udan ${profile.courierName} Tracking ID share cheyyam.'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
      default:
        return '👋 നമസ്കാരം *$name*,\n\n'
            '*ഓർഡർ സ്ഥിരീകരിച്ചു$invLine* ✅\n\n'
            '${billBlock.isNotEmpty ? "$billBlock\n\n" : ""}'
            '$payHintMl\n'
            '${profile.courierName} വഴി ഡിസ്പാച്ച് ചെയ്ത ഉടൻ Tracking ID പങ്കുവെക്കുന്നതാണ്.'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
    }
  }

  static String _buildDeliveredBody({
    required String lang,
    required String customerName,
    required String invoiceNumber,
    required String packSummary,
    required String trackingId,
    required BusinessProfile profile,
  }) {
    final name = customerName.trim().isEmpty ? 'Customer' : customerName.trim();
    final footer = _brandFooter(profile);
    final invLine =
        invoiceNumber.trim().isNotEmpty ? ' (${invoiceNumber.trim()})' : '';
    final itemLabel =
        packSummary.trim().isEmpty ? 'your order' : packSummary.trim();
    final trackLine = trackingId.trim().isNotEmpty
        ? '\n*Tracking ID:* ${trackingId.trim()}'
        : '';
    final reviewLine = profile.reviewUrl.trim().isNotEmpty
        ? '\n\nGoogle Review:\n${profile.reviewUrl.trim()}'
        : '';

    switch (lang) {
      case 'en':
        return '🎉 Hello *$name*,\n\n'
            '*Order Delivered$invLine* 📦✅\n\n'
            'Your *$itemLabel* has been delivered via *${profile.courierName}*.$trackLine\n\n'
            'We hope you enjoy it! Reply here anytime if you need help or want to reorder.$reviewLine'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
      case 'manglish':
        return '🎉 Namaskaram *$name*,\n\n'
            '*Order Delivered$invLine* 📦✅\n\n'
            'Thankalude *$itemLabel* *${profile.courierName}* vazhi deliver aayirikkunnu.$trackLine\n\n'
            'Product ishtamayi ennu karuthunnu! Enthokkeyankilum sahayamo reorder-o venamengil message cheyyam.$reviewLine'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
      default:
        return '🎉 നമസ്കാരം *$name*,\n\n'
            '*ഓർഡർ ഡെലിവറി ചെയ്തു$invLine* 📦✅\n\n'
            'താങ്കളുടെ *$itemLabel* *${profile.courierName}* വഴി സുരക്ഷിതമായി ഡെലിവറി ചെയ്തിരിക്കുന്നു.$trackLine\n\n'
            'ഉൽപ്പന്നം ഇഷ്ടമായെന്ന് കരുതുന്നു! വീണ്ടും ഓർഡർ ചെയ്യാനോ സഹായത്തിനോ ഈ ചാറ്റിൽ ബന്ധപ്പെടാം.$reviewLine'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
    }
  }

  static String _buildRtoBody({
    required String lang,
    required String customerName,
    required String invoiceNumber,
    required String packSummary,
    required String trackingId,
    required BusinessProfile profile,
  }) {
    final name = customerName.trim().isEmpty ? 'Customer' : customerName.trim();
    final footer = _brandFooter(profile);
    final invLine =
        invoiceNumber.trim().isNotEmpty ? ' (${invoiceNumber.trim()})' : '';
    final itemLabel =
        packSummary.trim().isEmpty ? 'your parcel' : packSummary.trim();
    final trackLine = trackingId.trim().isNotEmpty
        ? '\n*Tracking ID:* ${trackingId.trim()}'
        : '';
    final phoneLine = profile.phone.trim().isNotEmpty
        ? ' or call ${profile.phone.trim()}'
        : '';

    switch (lang) {
      case 'en':
        return '⚠️ Hello *$name*,\n\n'
            '*Return to Origin (RTO) Update$invLine*\n\n'
            'Your parcel (*$itemLabel*) could not be delivered via *${profile.courierName}* and is marked as RTO (returned to us).$trackLine\n\n'
            'Please reply with your updated delivery address and available time$phoneLine so we can assist with re-dispatch or resolution.'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
      case 'manglish':
        return '⚠️ Namaskaram *$name*,\n\n'
            '*Parcel Return (RTO) Update$invLine*\n\n'
            'Thankalude parcel (*$itemLabel*) *${profile.courierName}* vazhi deliver cheyyan sadhikkathe thirichu vannirikkunnu (RTO).$trackLine\n\n'
            'Re-dispatch cheyyan dayavayi correct delivery address-um available time-um ivide share cheyyuka${profile.phone.trim().isNotEmpty ? " allenkil ${profile.phone.trim()} vilikkuka" : ""}.'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
      default:
        return '⚠️ നമസ്കാരം *$name*,\n\n'
            '*പാർസൽ തിരികെ എത്തിയ അറിയിപ്പ് (RTO)$invLine*\n\n'
            'താങ്കളുടെ പാർസൽ (*$itemLabel*) *${profile.courierName}* വഴി ഡെലിവറി ചെയ്യാൻ കഴിയാതെ തിരികെ അയച്ചിരിക്കുകയാണ് (RTO).$trackLine\n\n'
            'വീണ്ടും അയക്കുന്നതിനായി ദയവായി കൃത്യമായ വിലാസവും ലഭ്യമായ സമയവും ഇവിടെ പങ്കുവെക്കുക${profile.phone.trim().isNotEmpty ? " അല്ലെങ്കിൽ ${profile.phone.trim()}-ൽ വിളിക്കുക" : ""}.'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
    }
  }

  static String _buildCodConfirmationBody({
    required String lang,
    required String customerName,
    required String billBlock,
    required BusinessProfile profile,
  }) {
    final name = customerName.trim().isEmpty ? 'Customer' : customerName.trim();
    final footer = _brandFooter(profile);

    switch (lang) {
      case 'en':
        return '👋 Hello *$name*,\n\n'
            '*Order Confirmed (Cash on Delivery)* ✅\n\n'
            '$billBlock\n\n'
            'Please keep the total amount ready in cash at the time of delivery.\n'
            'We will share your ${profile.courierName} tracking details once dispatched.'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
      case 'manglish':
        return '👋 Namaskaram *$name*,\n\n'
            '*Order Confirmed (Cash on Delivery)* ✅\n\n'
            '$billBlock\n\n'
            'Parcel delivery samayathu thuka cash aayi kayyil karuthuka.\n'
            'Dispatch cheytha udan ${profile.courierName} Tracking ID share cheyyam.'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
      default:
        return '👋 നമസ്കാരം *$name*,\n\n'
            '*Cash on Delivery ഓർഡർ സ്ഥിരീകരിച്ചു* ✅\n\n'
            '$billBlock\n\n'
            'ഓർഡർ ഡെലിവറി ലഭിക്കുമ്പോൾ തുക ക്യാഷ് ആയി നൽകാവുന്നതാണ്.\n'
            '${profile.courierName} വഴി ഡിസ്പാച്ച് ചെയ്ത ഉടൻ Tracking ID പങ്കുവെക്കുന്നതാണ്.'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
    }
  }

  static String _buildPromotionConfirmationBody({
    required String lang,
    required String customerName,
    required List<OrderItem> items,
    required String packSummary,
    required BusinessProfile profile,
  }) {
    final name = customerName.trim().isEmpty ? 'Friend' : customerName.trim();
    final footer = _brandFooter(profile);

    final itemLines = StringBuffer();
    if (items.isNotEmpty) {
      for (int i = 0; i < items.length; i++) {
        final it = items[i];
        itemLines.writeln('${i + 1}. ${it.productName} (${it.packLabel}) × ${it.quantity}');
      }
    } else if (packSummary.trim().isNotEmpty) {
      itemLines.writeln('• ${packSummary.trim()}');
    }
    final itemsBlock = itemLines.toString().trim();

    switch (lang) {
      case 'en':
        return '👋 Hello *$name*,\n\n'
            '*Promotional / Complimentary Parcel Confirmed* 🎁\n'
            '${itemsBlock.isNotEmpty ? "\n$itemsBlock\n" : ""}\n'
            '• *Type:* Promotional Sample (No Payment Required)\n'
            'We will share your ${profile.courierName} tracking details once dispatched.'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
      case 'manglish':
        return '👋 Namaskaram *$name*,\n\n'
            '*Promotional / Free Sample Parcel Confirmed* 🎁\n'
            '${itemsBlock.isNotEmpty ? "\n$itemsBlock\n" : ""}\n'
            '• *Type:* Promotion Sample (Payment venda)\n'
            'Dispatch cheytha udan ${profile.courierName} Tracking ID share cheyyam.'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
      default:
        return '👋 നമസ്കാരം *$name*,\n\n'
            '*പ്രൊമോഷൻ / സൗജന്യ സാംപിൾ പാർസൽ തയ്യാറാണ്* 🎁\n'
            '${itemsBlock.isNotEmpty ? "\n$itemsBlock\n" : ""}\n'
            '• *വിഭാഗം:* പ്രൊമോഷൻ സാംപിൾ (പേയ്മെന്റ് ആവശ്യമില്ല)\n'
            '${profile.courierName} വഴി ഡിസ്പാച്ച് ചെയ്ത ഉടൻ Tracking ID പങ്കുവെക്കുന്നതാണ്.'
            '${footer.isNotEmpty ? "\n\n$footer" : ""}';
    }
  }

  /// Returns true when raw template text references the {{brand_logo}} token.
  static bool hasBrandLogoPlaceholder(String rawTemplate) =>
      rawTemplate.contains('{{brand_logo}}');

  /// Returns true when raw template text references the {{payment_qr}} token.
  static bool hasPaymentQrPlaceholder(String rawTemplate) =>
      rawTemplate.contains('{{payment_qr}}');

  /// Filters available template variable chips by text or common keywords.
  static List<String> filterVariables(List<String> vars, String rawQuery) {
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) return vars;
    const keywordAliases = <String, List<String>>{
      '{{brand_logo}}': ['logo', 'brand', 'image', 'photo', 'pic'],
      '{{payment_qr}}': ['qr', 'upi', 'pay', 'scan', 'gpay', 'phonepe'],
      '{{upi_pay_link}}': ['qr', 'upi', 'pay', 'link', 'gpay'],
      '{{upi_id}}': ['qr', 'upi', 'vpa', 'pay'],
      '{{payment_bank}}': ['bank', 'account', 'ifsc', 'pay'],
      '{{bank_details}}': ['bank', 'account', 'ifsc', 'pay'],
      '{{order_bill}}': ['bill', 'invoice', 'summary', 'items'],
      '{{invoice_number}}': ['bill', 'inv', 'number', 'no'],
      '{{due_date}}': ['due', 'date', 'validity', 'days'],
      '{{tracking_url}}': ['track', 'courier', 'dispatch', 'link'],
      '{{tracking_id}}': ['track', 'awb', 'courier', 'dispatch'],
      '{{gstin}}': ['gst', 'tax', 'gstin'],
      '{{pan_number}}': ['pan', 'tax', 'gst'],
      '{{business_email}}': ['email', 'mail', 'contact'],
      '{{tax_amount}}': ['gst', 'tax'],
      '{{balance_due}}': ['due', 'pending', 'balance'],
    };
    return vars.where((token) {
      final lower = token.toLowerCase();
      final stripped = lower.replaceAll(RegExp(r'[{}_]'), ' ');
      if (lower.contains(q) || stripped.contains(q)) return true;
      final aliases = keywordAliases[token];
      if (aliases != null && aliases.any((a) => a.contains(q) || q.contains(a))) {
        return true;
      }
      return false;
    }).toList();
  }

  /// Builds the exact status-matched WhatsApp message + metadata + media flags for an order.
  static ({
    String stage,
    TemplateModel? template,
    String message,
    bool includePaymentQr,
    bool includeBrandLogo,
  }) buildOrderStatusMessage({
    required BusinessProfile profile,
    required List<ProductModel> products,
    required List<TemplateModel> templates,
    required String lang,
    required String orderStatus,
    required String paymentStatus,
    required String paymentMode,
    required List<OrderItem> orderItems,
    required double subtotal,
    double discountAmount = 0,
    double discountPercent = 0,
    double taxAmount = 0,
    double exclusiveTaxAdded = 0,
    required double deliveryCharge,
    required double totalAmount,
    double paidAmount = 0,
    double balanceDue = 0,
    required String customerName,
    required String customerPhone,
    required String customerAddress,
    required String invoiceNumber,
    required String packSummary,
    String trackingId = '',
    DateTime? dueDate,
    String? stageOverride,
    bool isPromotional = false,
  }) {
    final stage = stageOverride ??
        resolveOrderStage(
          orderStatus: orderStatus,
          paymentStatus: paymentStatus,
          paymentMode: paymentMode,
          hasItems: orderItems.isNotEmpty,
          isPromotional: isPromotional,
        );

    final primaryProductId =
        orderItems.isNotEmpty ? orderItems.first.productId : '';
    final tpl = findTemplateForStage(
      templates,
      stage,
      productId: primaryProductId,
      allowFallbackToFirst: false,
    );

    if (tpl == null) {
      if (stage == 'promotion') {
        return (
          stage: 'promotion',
          template: null,
          message: _buildPromotionConfirmationBody(
            lang: lang,
            customerName: customerName,
            items: orderItems,
            packSummary: packSummary,
            profile: profile,
          ),
          includePaymentQr: false,
          includeBrandLogo: profile.hasCustomLogo,
        );
      }

      if (stage == 'cod') {
        final billBlock = buildOrderBillBlock(
          items: orderItems,
          subtotal: subtotal,
          discountAmount: discountAmount,
          discountPercent: discountPercent,
          taxAmount: taxAmount,
          exclusiveTaxAdded: exclusiveTaxAdded,
          deliveryCharge: deliveryCharge,
          totalAmount: totalAmount,
          paidAmount: paidAmount,
          balanceDue: balanceDue,
          paymentStatus: paymentStatus,
          paymentMode: paymentMode,
          customerName: customerName,
          packSummary: packSummary,
        );
        return (
          stage: 'cod',
          template: null,
          message: _buildCodConfirmationBody(
            lang: lang,
            customerName: customerName,
            billBlock: billBlock,
            profile: profile,
          ),
          includePaymentQr: false,
          includeBrandLogo: false,
        );
      }
      if (stage == 'inquiry') {
        return (
          stage: 'inquiry',
          template: null,
          message: _buildInquiryBody(
            lang: lang,
            customerName: customerName,
            items: orderItems,
            packSummary: packSummary,
            profile: profile,
          ),
          includePaymentQr: false,
          includeBrandLogo: false,
        );
      }
      if (stage == 'confirmed') {
        final billBlock = isPromotional
            ? ''
            : buildOrderBillBlock(
                items: orderItems,
                subtotal: subtotal,
                discountAmount: discountAmount,
                discountPercent: discountPercent,
                taxAmount: taxAmount,
                exclusiveTaxAdded: exclusiveTaxAdded,
                deliveryCharge: deliveryCharge,
                totalAmount: totalAmount,
                paidAmount: paidAmount,
                balanceDue: balanceDue,
                paymentStatus: paymentStatus,
                paymentMode: paymentMode,
                customerName: customerName,
                packSummary: packSummary,
              );
        return (
          stage: 'confirmed',
          template: null,
          message: _buildConfirmedBody(
            lang: lang,
            customerName: customerName,
            invoiceNumber: invoiceNumber,
            billBlock: billBlock,
            paymentStatus: paymentStatus,
            paymentMode: paymentMode,
            isPromotional: isPromotional,
            profile: profile,
          ),
          includePaymentQr: false,
          includeBrandLogo: false,
        );
      }
      if (stage == 'delivered') {
        return (
          stage: 'delivered',
          template: null,
          message: _buildDeliveredBody(
            lang: lang,
            customerName: customerName,
            invoiceNumber: invoiceNumber,
            packSummary: packSummary,
            trackingId: trackingId,
            profile: profile,
          ),
          includePaymentQr: false,
          includeBrandLogo: false,
        );
      }
      if (stage == 'rto') {
        return (
          stage: 'rto',
          template: null,
          message: _buildRtoBody(
            lang: lang,
            customerName: customerName,
            invoiceNumber: invoiceNumber,
            packSummary: packSummary,
            trackingId: trackingId,
            profile: profile,
          ),
          includePaymentQr: false,
          includeBrandLogo: false,
        );
      }
    }

    final effectiveBody = tpl != null ? tpl.bodyForLang(lang) : 'Order Update';
    return renderTemplateMessageForOrder(
      rawBody: effectiveBody,
      stage: stage,
      template: tpl,
      profile: profile,
      products: products,
      lang: lang,
      paymentStatus: paymentStatus,
      paymentMode: paymentMode,
      orderItems: orderItems,
      subtotal: subtotal,
      discountAmount: discountAmount,
      discountPercent: discountPercent,
      taxAmount: taxAmount,
      exclusiveTaxAdded: exclusiveTaxAdded,
      deliveryCharge: deliveryCharge,
      totalAmount: totalAmount,
      paidAmount: paidAmount,
      balanceDue: balanceDue,
      customerName: customerName,
      customerPhone: customerPhone,
      customerAddress: customerAddress,
      invoiceNumber: invoiceNumber,
      packSummary: packSummary,
      trackingId: trackingId,
      dueDate: dueDate,
    );
  }

  /// Renders any chosen template body directly against an order's live data.
  static ({
    String stage,
    TemplateModel? template,
    String message,
    bool includePaymentQr,
    bool includeBrandLogo,
  }) renderTemplateMessageForOrder({
    required String rawBody,
    required String stage,
    TemplateModel? template,
    required BusinessProfile profile,
    required List<ProductModel> products,
    required String lang,
    required String paymentStatus,
    required String paymentMode,
    required List<OrderItem> orderItems,
    required double subtotal,
    double discountAmount = 0,
    double discountPercent = 0,
    double taxAmount = 0,
    double exclusiveTaxAdded = 0,
    required double deliveryCharge,
    required double totalAmount,
    double paidAmount = 0,
    double balanceDue = 0,
    required String customerName,
    required String customerPhone,
    required String customerAddress,
    required String invoiceNumber,
    required String packSummary,
    String trackingId = '',
    DateTime? dueDate,
  }) {
    var body = rawBody;
    final wantsLogo = hasBrandLogoPlaceholder(body);
    final wantsQr =
        hasPaymentQrPlaceholder(body) || (stage == 'payment' && profile.hasAnyPaymentQr);

    if (stage == 'payment' &&
        paymentStatus == 'Partial' &&
        balanceDue > 0 &&
        !body.contains('{{balance_due}}')) {
      final dueNote = switch (lang) {
        'en' =>
          '\n\n*Paid:* ${formatMoney(paidAmount)}  ·  *Balance Due:* ${formatMoney(balanceDue)}',
        'manglish' =>
          '\n\n*Paid:* ${formatMoney(paidAmount)}  ·  *Balance Due:* ${formatMoney(balanceDue)}',
        _ =>
          '\n\n*ലഭിച്ച തുക:* ${formatMoney(paidAmount)}  ·  *ബാക്കി അടയ്ക്കേണ്ടത്:* ${formatMoney(balanceDue)}',
      };
      body = '$body$dueNote';
    }

    if (stage == 'payment' &&
        profile.hasValidUpiId &&
        !body.contains('{{upi_pay_link}}') &&
        !body.contains('{{payment_qr}}')) {
      final upiAmt = balanceDue > 0.01 ? balanceDue : totalAmount;
      final upiUri = profile.buildUpiUri(
        amount: upiAmt > 0 ? upiAmt : null,
        note: invoiceNumber.trim().isNotEmpty
            ? 'Bill ${invoiceNumber.trim()}'
            : profile.brandName,
        trRef: invoiceNumber.trim(),
      );
      if (upiUri.isNotEmpty) {
        final upiNote = switch (lang) {
          'en' =>
            '\n\n*UPI ID:* ${profile.upiId.trim()}\n*Pay directly via UPI:* $upiUri',
          'manglish' =>
            '\n\n*UPI ID:* ${profile.upiId.trim()}\n*Direct UPI Pay Link:* $upiUri',
          _ =>
            '\n\n*UPI ഐഡി:* ${profile.upiId.trim()}\n*UPI വഴി നേരിട്ട് പണമടയ്ക്കാൻ:* $upiUri',
        };
        body = '$body$upiNote';
      }
    }

    final msg = render(
      templateBody: body,
      profile: profile,
      products: products,
      orderItems: orderItems,
      subtotal: subtotal,
      discountAmount: discountAmount,
      discountPercent: discountPercent,
      taxAmount: taxAmount,
      exclusiveTaxAdded: exclusiveTaxAdded,
      deliveryCharge: deliveryCharge,
      totalAmount: totalAmount,
      paidAmount: paidAmount,
      balanceDue: balanceDue,
      paymentStatus: paymentStatus,
      paymentMode: paymentMode,
      customerName: customerName,
      customerPhone: customerPhone,
      customerAddress: customerAddress,
      invoiceNumber: invoiceNumber,
      packSummary: packSummary,
      trackingId:
          trackingId.trim().isEmpty ? 'Updating soon' : trackingId.trim(),
      dueDate: dueDate,
      includeOrderBillHeader: stage == 'payment' || stage == 'paid',
      includeCustomerNameIfMissing: true,
    );

    return (
      stage: stage,
      template: template,
      message: msg,
      includePaymentQr: wantsQr,
      includeBrandLogo: wantsLogo,
    );
  }

  /// Resolves a linked template for any non-order module (POS, Sale Docs, Due Reminder,
  /// Party Ledger, Purchase Orders, Payment Vouchers, Staff Payslip) and renders it.
  static ({
    String stage,
    TemplateModel? template,
    String message,
    bool includePaymentQr,
    bool includeBrandLogo,
  }) buildModuleMessage({
    required List<TemplateModel> templates,
    required String stage,
    required String fallbackBody,
    required BusinessProfile profile,
    List<ProductModel> products = const [],
    List<OrderItem> orderItems = const [],
    double subtotal = 0,
    double discountAmount = 0,
    double discountPercent = 0,
    double taxAmount = 0,
    double exclusiveTaxAdded = 0,
    double deliveryCharge = 0,
    double totalAmount = 0,
    double paidAmount = 0,
    double balanceDue = 0,
    String paymentStatus = '',
    String paymentMode = '',
    String customerName = '',
    String customerPhone = '',
    String customerAddress = '',
    String invoiceNumber = '',
    String packSummary = '',
    Map<String, String> extraTokens = const {},
  }) {
    final tpl = findTemplateForStage(
      templates,
      stage,
      allowFallbackToFirst: false,
    );
    final rawBody = (tpl != null && tpl.bodyForLang(profile.appLanguage).trim().isNotEmpty)
        ? tpl.bodyForLang(profile.appLanguage)
        : fallbackBody;
    final msg = render(
      templateBody: rawBody,
      profile: profile,
      products: products,
      orderItems: orderItems,
      subtotal: subtotal,
      discountAmount: discountAmount,
      discountPercent: discountPercent,
      taxAmount: taxAmount,
      exclusiveTaxAdded: exclusiveTaxAdded,
      deliveryCharge: deliveryCharge,
      totalAmount: totalAmount,
      paidAmount: paidAmount,
      balanceDue: balanceDue,
      paymentStatus: paymentStatus,
      paymentMode: paymentMode,
      customerName: customerName,
      customerPhone: customerPhone,
      customerAddress: customerAddress,
      invoiceNumber: invoiceNumber,
      packSummary: packSummary,
      extraTokens: extraTokens,
    );
    return (
      stage: stage,
      template: tpl,
      message: msg,
      includePaymentQr:
          hasPaymentQrPlaceholder(rawBody) && profile.hasAnyPaymentQr,
      includeBrandLogo: hasBrandLogoPlaceholder(rawBody),
    );
  }

  static String render({
    required String templateBody,
    required BusinessProfile profile,
    required List<ProductModel> products,
    ProductModel? selectedProduct,
    List<OrderItem> orderItems = const [],
    double subtotal = 0,
    double discountAmount = 0,
    double discountPercent = 0,
    double taxAmount = 0,
    double exclusiveTaxAdded = 0,
    double deliveryCharge = 0,
    double totalAmount = 0,
    double paidAmount = 0,
    double balanceDue = 0,
    String paymentStatus = '',
    String paymentMode = '',
    String customerName = '',
    String customerPhone = '',
    String customerAddress = '',
    String invoiceNumber = '',
    String packSummary = '',
    String trackingId = 'RXXXXXXXXXX',
    DateTime? dueDate,
    bool includeOrderBillHeader = false,
    bool includeCustomerNameIfMissing = false,
    Map<String, String> extraTokens = const {},
  }) {
    final activeProd = selectedProduct ??
        (products.isNotEmpty ? products.first : null);
    final deliveryLine =
        deliveryCharge <= 0 ? '*Free Delivery*' : formatMoney(deliveryCharge);
    final itemsText = orderItems.isNotEmpty
        ? buildOrderItemsText(orderItems)
        : (packSummary.isNotEmpty
            ? '• $packSummary'
            : (activeProd?.name ?? 'Order'));
    final cleanCustomerName = customerName.trim();
    final billBlock = buildOrderBillBlock(
      items: orderItems,
      subtotal: subtotal,
      discountAmount: discountAmount,
      discountPercent: discountPercent,
      taxAmount: taxAmount,
      exclusiveTaxAdded: exclusiveTaxAdded,
      deliveryCharge: deliveryCharge,
      totalAmount: totalAmount,
      paidAmount: paidAmount,
      balanceDue: balanceDue,
      paymentStatus: paymentStatus,
      paymentMode: paymentMode,
      customerName: cleanCustomerName,
      packSummary: packSummary,
    );
    final discountLine = formatDiscount(
      discountAmount,
      discountPercent: discountPercent,
    );
    final upiPayUri = profile.buildUpiUri(
      amount: balanceDue > 0.01
          ? balanceDue
          : (totalAmount > 0.01 ? totalAmount : null),
      note: invoiceNumber.trim().isNotEmpty
          ? 'Bill ${invoiceNumber.trim()}'
          : profile.brandName,
      trRef: invoiceNumber.trim(),
    );
    final qrTokenReplacement = profile.hasValidUpiId &&
            !templateBody.contains('{{upi_pay_link}}') &&
            upiPayUri.isNotEmpty
        ? 'UPI: ${profile.upiId.trim()} · $upiPayUri'
        : '';

    final resolvedDue = dueDate ?? profile.effectiveDueDateFor(DateTime.now());
    final dueDateText =
        '${resolvedDue.day.toString().padLeft(2, '0')}/${resolvedDue.month.toString().padLeft(2, '0')}/${resolvedDue.year}';
    final structuredBankLines = <String>[
      if (profile.bankAccountName.trim().isNotEmpty)
        'Name: ${profile.bankAccountName.trim()}',
      if (profile.bankIfscCode.trim().isNotEmpty)
        'IFSC: ${profile.bankIfscCode.trim().toUpperCase()}',
      if (profile.bankAccountNumber.trim().isNotEmpty)
        'A/C No: ${profile.bankAccountNumber.trim()}',
      if (profile.bankNameBranch.trim().isNotEmpty)
        'Bank: ${profile.bankNameBranch.trim()}',
    ];
    final bankDetailsText = structuredBankLines.isNotEmpty
        ? structuredBankLines.join('\n')
        : profile.paymentBankLabel;

    final replacements = <String, String>{
      '{{brand_logo}}': '',
      '{{payment_qr}}': qrTokenReplacement,
      '{{brand_name}}': profile.brandName,
      '{{tagline}}': profile.tagline,
      '{{phone}}': profile.phone,
      '{{business_email}}': profile.businessEmail.trim(),
      '{{gstin}}': profile.gstin,
      '{{pan_number}}': profile.panNumber.trim().toUpperCase(),
      '{{business_address}}': profile.businessAddress,
      '{{website}}': profile.website,
      '{{instagram_handle}}': profile.instagramHandle,
      '{{instagram_url}}': profile.instagramUrl,
      '{{review_url}}': profile.reviewUrl,
      '{{courier_name}}': profile.courierName,
      '{{tracking_url}}': profile.trackingUrl,
      '{{payment_bank}}': profile.paymentBankLabel,
      '{{bank_details}}': bankDetailsText,
      '{{upi_id}}': profile.upiId.trim(),
      '{{upi_pay_link}}': upiPayUri,
      '{{customer_name}}':
          cleanCustomerName.isEmpty ? 'Customer' : cleanCustomerName,
      '{{customer_phone}}': customerPhone.trim(),
      '{{customer_address}}': customerAddress.trim(),
      '{{invoice_number}}': invoiceNumber.trim(),
      '{{due_date}}': dueDateText,
      '{{tax_amount}}': formatMoney(taxAmount),
      '{{payment_status}}': paymentStatus.trim(),
      '{{payment_mode}}': paymentMode.trim(),
      '{{product_name}}': activeProd?.name ?? profile.brandName,
      '{{product_origin}}': activeProd?.origin ?? '',
      '{{product_highlights}}': activeProd?.highlights.join('\n') ?? '',
      '{{product_list}}': buildProductListText(
        products,
        selectedProduct: selectedProduct,
      ),
      '{{order_items}}': itemsText,
      '{{order_bill}}': billBlock,
      '{{discount}}': discountLine,
      '{{subtotal}}': formatMoney(subtotal),
      '{{delivery_charge}}': deliveryLine,
      '{{total_amount}}': formatMoney(totalAmount),
      '{{paid_amount}}': formatMoney(paidAmount),
      '{{balance_due}}': formatMoney(balanceDue),
      '{{pack_summary}}': packSummary.isNotEmpty
          ? packSummary
          : (activeProd?.name ?? 'Order'),
      '{{tracking_id}}':
          trackingId.trim().isEmpty ? 'RXXXXXXXXXX' : trackingId.trim(),
    };

    // Inject all dynamic Custom Business Profile fields & module tokens
    for (final cf in profile.customFields) {
      if (cf.key.isNotEmpty) {
        replacements['{{${cf.key}}}'] = cf.value;
      }
    }
    if (extraTokens.isNotEmpty) {
      replacements.addAll(extraTokens);
    }

    final hasBillPlaceholder = templateBody.contains('{{order_bill}}') ||
        templateBody.contains('{{order_items}}');

    var output = templateBody;
    replacements.forEach((key, value) {
      output = output.replaceAll(key, value);
    });

    // Clean excessive blank lines left by stripped media tokens ({{brand_logo}} / {{payment_qr}})
    output = output.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();

    if (includeOrderBillHeader &&
        orderItems.isNotEmpty &&
        !hasBillPlaceholder) {
      output = '$billBlock\n\n$output';
    } else if ((includeOrderBillHeader || includeCustomerNameIfMissing) &&
        cleanCustomerName.isNotEmpty &&
        !output.toLowerCase().contains(cleanCustomerName.toLowerCase())) {
      output = '*Customer:* $cleanCustomerName\n\n$output';
    }
    return output;
  }

  static List<String> allAvailableVariables(BusinessProfile profile) {
    final base = [
      '{{brand_logo}}',
      '{{payment_qr}}',
      '{{customer_name}}',
      '{{brand_name}}',
      '{{tagline}}',
      '{{business_email}}',
      '{{gstin}}',
      '{{pan_number}}',
      '{{business_address}}',
      '{{invoice_number}}',
      '{{due_date}}',
      '{{product_name}}',
      '{{product_list}}',
      '{{product_origin}}',
      '{{product_highlights}}',
      '{{order_bill}}',
      '{{order_items}}',
      '{{subtotal}}',
      '{{discount}}',
      '{{tax_amount}}',
      '{{delivery_charge}}',
      '{{total_amount}}',
      '{{paid_amount}}',
      '{{balance_due}}',
      '{{payment_status}}',
      '{{payment_mode}}',
      '{{pack_summary}}',
      '{{tracking_id}}',
      '{{tracking_url}}',
      '{{courier_name}}',
      '{{payment_bank}}',
      '{{bank_details}}',
      '{{upi_id}}',
      '{{upi_pay_link}}',
      '{{review_url}}',
      '{{website}}',
      '{{instagram_handle}}',
      '{{instagram_url}}',
      '{{customer_phone}}',
      '{{customer_address}}',
      '{{party_name}}',
      '{{doc_type}}',
      '{{doc_number}}',
      '{{doc_date}}',
      '{{total_billed}}',
      '{{total_settled}}',
      '{{closing_balance}}',
      '{{voucher_type}}',
      '{{voucher_bills}}',
      '{{reference_no}}',
      '{{month_key}}',
      '{{net_payable}}',
      '{{salary_breakdown}}',
    ];
    for (final cf in profile.customFields) {
      if (cf.key.isNotEmpty) {
        base.add('{{${cf.key}}}');
      }
    }
    return base;
  }
}
