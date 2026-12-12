import '../models/business_profile.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/template_model.dart';

class TemplateEngine {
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
        buffer.writeln('• Price: ${formatMoney(pack.price)} only$taxText');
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
  /// and Payment Mode so outgoing messages always match the selected order state.
  static String resolveOrderStage({
    required String orderStatus,
    required String paymentStatus,
    required String paymentMode,
    bool hasItems = true,
    bool isPromotional = false,
  }) {
    if (orderStatus == 'Review Sent') return 'review';
    if (orderStatus == 'Dispatched' || orderStatus == 'Delivered') {
      return 'dispatched';
    }
    if (isPromotional) return 'promotion';
    if (paymentStatus == 'Paid') return 'paid';
    if (paymentMode == 'COD') return 'cod';
    if (!hasItems && orderStatus == 'New Inquiry') return 'address';
    return 'payment';
  }

  static TemplateModel? findTemplateForStage(
    List<TemplateModel> templates,
    String stage,
  ) {
    if (templates.isEmpty) return null;
    for (final t in templates) {
      if (t.stage == stage && t.productId.isEmpty) return t;
    }
    for (final t in templates) {
      if (t.stage == stage) return t;
    }
    return templates.first;
  }

  static String _buildCodConfirmationBody({
    required String lang,
    required String customerName,
    required String billBlock,
    required BusinessProfile profile,
  }) {
    final name = customerName.trim().isEmpty ? 'Customer' : customerName.trim();
    final brand = profile.brandName.trim();
    final tagline = profile.tagline.trim();
    final footer = brand.isEmpty
        ? ''
        : (tagline.isEmpty ? '*$brand*' : '*$brand*\n`$tagline`');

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
    final brand = profile.brandName.trim();
    final tagline = profile.tagline.trim();
    final footer = brand.isEmpty
        ? ''
        : (tagline.isEmpty ? '*$brand*' : '*$brand*\n`$tagline`');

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

    final tpl = findTemplateForStage(templates, stage);
    var body = tpl != null ? tpl.bodyForLang(lang) : 'Order Update';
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
      trackingId: trackingId,
      dueDate: dueDate,
      includeOrderBillHeader: stage == 'payment' || stage == 'paid',
      includeCustomerNameIfMissing: true,
    );

    return (
      stage: stage,
      template: tpl,
      message: msg,
      includePaymentQr: wantsQr,
      includeBrandLogo: wantsLogo,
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

    // Inject all dynamic Custom Business Profile fields!
    for (final cf in profile.customFields) {
      if (cf.key.isNotEmpty) {
        replacements['{{${cf.key}}}'] = cf.value;
      }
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
    ];
    for (final cf in profile.customFields) {
      if (cf.key.isNotEmpty) {
        base.add('{{${cf.key}}}');
      }
    }
    return base;
  }
}
