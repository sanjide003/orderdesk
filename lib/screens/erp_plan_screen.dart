import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../models/business_profile.dart';
import '../services/app_strings.dart';
import '../services/ui_helpers.dart';
import '../widgets/compact_ui.dart';

class _GuideSectionItem {
  final String id;
  final String categoryId;
  final String categoryLabel;
  final String titleMl;
  final String subtitleEn;
  final IconData icon;
  final Color color;
  final String? shortcut;
  final String summaryMl;
  final List<String> stepsMl;

  const _GuideSectionItem({
    required this.id,
    required this.categoryId,
    required this.categoryLabel,
    required this.titleMl,
    required this.subtitleEn,
    required this.icon,
    required this.color,
    this.shortcut,
    required this.summaryMl,
    required this.stepsMl,
  });

  bool matchesQuery(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final buf = StringBuffer()
      ..write(titleMl.toLowerCase())
      ..write(' ')
      ..write(subtitleEn.toLowerCase())
      ..write(' ')
      ..write(categoryLabel.toLowerCase())
      ..write(' ')
      ..write(summaryMl.toLowerCase())
      ..write(' ')
      ..write((shortcut ?? '').toLowerCase());
    for (final step in stepsMl) {
      buf.write(' ');
      buf.write(step.toLowerCase());
    }
    return buf.toString().contains(q);
  }
}

class ErpPlanScreen extends StatefulWidget {
  final BusinessProfile profile;
  final AppStrings s;
  final bool embedded;

  const ErpPlanScreen({
    super.key,
    required this.profile,
    required this.s,
    this.embedded = false,
  });

  @override
  State<ErpPlanScreen> createState() => _ErpPlanScreenState();
}

class _ErpPlanScreenState extends State<ErpPlanScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = 'all';
  bool _expandAll = false;
  final Set<String> _expandedIds = {'dashboard', 'new_order', 'templates'};

  static const List<({String id, String label})> _categories = [
    (id: 'all', label: 'എല്ലാം'),
    (id: 'sales', label: 'ഹോം & സെയിൽസ്'),
    (id: 'purchase_stock', label: 'പർച്ചേസ് & സ്റ്റോക്ക്'),
    (id: 'accounts_gst', label: 'അക്കൗണ്ട്സ് & GST'),
    (id: 'whatsapp_crm', label: 'വാട്സാപ്പ് & കസ്റ്റമേഴ്സ്'),
    (id: 'system', label: 'സിസ്റ്റം & യൂണിറ്റുകൾ'),
  ];

  static const List<_GuideSectionItem> _guideItems = [
    _GuideSectionItem(
      id: 'dashboard',
      categoryId: 'sales',
      categoryLabel: 'ഹോം & സെയിൽസ്',
      titleMl: 'ഡാഷ്‌ബോർഡ് & ഔട്ട്‌ലെറ്റ് പോർട്ടൽ',
      subtitleEn: 'Dashboard & Outlet Partner Portal',
      icon: Icons.home_rounded,
      color: Color(0xFF0F766E),
      shortcut: 'F1 / Home',
      summaryMl:
          'ബിസിനസ്സിന്റെ ഇന്നത്തെ വിൽപ്പന, ഓർഡറുകൾ, ബാക്കി തുക, പെൻഡിംഗ് അപ്രൂവലുകൾ എന്നിവ ഒറ്റനോട്ടത്തിൽ കാണാം. മറ്റു ഷോപ്പുകൾക്കും ഡിസ്ട്രിബ്യൂട്ടർമാർക്കും ഔട്ട്‌ലെറ്റ് പോർട്ടൽ വഴി നേരിട്ട് ഓർഡർ നൽകാം.',
      stepsMl: [
        'മുകളിലെ കാർഡുകളിൽ ഇന്നത്തെ ആകെ വിൽപ്പന, ഓർഡർ എണ്ണം, കിട്ടാനുള്ള ബാലൻസ് എന്നിവ കാണാം.',
        'ഓരോ വിഭാഗത്തിന്റെയും ടൈലിൽ ക്ലിക്ക് ചെയ്താൽ ഉടൻ ആ സ്ക്രീനിലേക്ക് പോകാം.',
        'റീട്ടെയിൽ/ഹോൾസെയിൽ/ഡിസ്ട്രിബ്യൂഷൻ യൂണിറ്റ് ലോഗിനുകൾക്ക് "Outlet Portal" വഴി എളുപ്പത്തിൽ സ്റ്റോക്ക് ഓർഡർ ചെയ്യാം.',
      ],
    ),
    _GuideSectionItem(
      id: 'quick_pos',
      categoryId: 'sales',
      categoryLabel: 'ഹോം & സെയിൽസ്',
      titleMl: 'ക്വിക്ക് POS ബില്ലിംഗ്',
      subtitleEn: 'Quick POS / Instant Counter Sale',
      icon: Icons.point_of_sale_rounded,
      color: Color(0xFF0D9488),
      shortcut: 'F4',
      summaryMl:
          'കടയിലോ കൗണ്ടറിലോ വരുന്ന ഉപഭോക്താക്കൾക്ക് വേഗത്തിൽ ബിൽ അടിക്കാനും പ്രിന്റ്/വാട്സാപ്പ് അയക്കാനും ഉപയോഗിക്കുന്ന സ്ക്രീൻ.',
      stepsMl: [
        'ഉൽപ്പന്നങ്ങൾ ടാപ്പ് ചെയ്ത് കാർട്ടിലേക്ക് ചേർക്കുക, അളവ് (+/-) ക്രമീകരിക്കുക.',
        'ക്യാഷ്, UPI, കാർഡ് അല്ലെങ്കിൽ ക്രെഡിറ്റ് മോഡ് തിരഞ്ഞെടുത്ത് ഉടൻ ബിൽ സേവ് ചെയ്യാം.',
        'സേവ് ചെയ്ത ശേഷം QR കോഡ് സ്കാൻ ചെയ്യിക്കുകയോ വാട്സാപ്പ് ബിൽ അയക്കുകയോ ചെയ്യാം.',
      ],
    ),
    _GuideSectionItem(
      id: 'new_order',
      categoryId: 'sales',
      categoryLabel: 'ഹോം & സെയിൽസ്',
      titleMl: 'പുതിയ ഓർഡർ & വാട്സാപ്പ് QR പേയ്മെന്റ്',
      subtitleEn: 'New Order (Retail / Wholesale / Distributor)',
      icon: Icons.add_shopping_cart_rounded,
      color: Color(0xFF0F766E),
      shortcut: 'F2',
      summaryMl:
          'ഫോൺ വഴിയോ വാട്സാപ്പ് വഴിയോ വരുന്ന ഓർഡറുകൾ രേഖപ്പെടുത്താം. കസ്റ്റമറുടെ വില വിഭാഗം (Retail / Wholesale / Distributor), ഡെലിവറി ചാർജ്, GST എന്നിവ തനിയെ കണക്കാക്കും.',
      stepsMl: [
        'കസ്റ്റമറുടെ പേര്/ഫോൺ തിരയുക അല്ലെങ്കിൽ പുതിയ കസ്റ്റമറെ ചേർക്കുക; പിൻകോഡ് നൽകിയാൽ സ്ഥലം തനിയെ വരും.',
        'ഉൽപ്പന്നത്തിന്റെ യൂണിറ്റ്, പായ്ക്ക്, വില എന്നിവ ചേർത്താൽ ഡെലിവറി ചാർജും ഡിസ്കൗണ്ടും കണക്കാക്കും.',
        'പേയ്മെന്റ് ബാക്കി ഉണ്ടെങ്കിൽ "QR ചിത്രം + മെസ്സേജ് അയക്കുക" അമർത്തിയാൽ തുക അടങ്ങിയ QR കോഡ് ചിത്രവും മെസ്സേജും ഒരുമിച്ച് വാട്സാപ്പിലേക്ക് ഷെയർ ചെയ്യാം.',
      ],
    ),
    _GuideSectionItem(
      id: 'orders',
      categoryId: 'sales',
      categoryLabel: 'ഹോം & സെയിൽസ്',
      titleMl: 'സെയിൽ ഇൻവോയ്‌സുകൾ (Orders)',
      subtitleEn: 'Orders & Sale Invoices',
      icon: Icons.receipt_long_rounded,
      color: Color(0xFF0284C7),
      shortcut: 'F3',
      summaryMl:
          'എല്ലാ സെയിൽ ബില്ലുകളും സ്റ്റാറ്റസ് അനുസരിച്ച് (Pending, Packed, Shipped, Delivered) കാണാനും അപ്‌ഡേറ്റ് ചെയ്യാനുമുള്ള കേന്ദ്രം.',
      stepsMl: [
        'തീയതി ഫിൽട്ടർ (ഇന്ന്, ഈ മാസം, കസ്റ്റം) ഉപയോഗിച്ച് പഴയതും പുതിയതുമായ ബില്ലുകൾ വേഗം കണ്ടെത്താം.',
        'ഓരോ ഓർഡറിലും ക്ലിക്ക് ചെയ്ത് പണം കിട്ടിയത് രേഖപ്പെടുത്താം, PDF/Thermal ബിൽ പ്രിന്റ് ചെയ്യാം.',
        'ഓർഡർ അപ്‌ഡേറ്റ് മെസ്സേജും ബാക്കി തുകയുടെ QR കോഡും നേരിട്ട് വാട്സാപ്പിലേക്ക് അയക്കാം.',
      ],
    ),
    _GuideSectionItem(
      id: 'payment_in',
      categoryId: 'sales',
      categoryLabel: 'ഹോം & സെയിൽസ്',
      titleMl: 'പേയ്മെന്റ് ഇൻ & സെയിൽ റിട്ടേൺ',
      subtitleEn: 'Payment In & Credit Note / Sale Return',
      icon: Icons.payments_rounded,
      color: Color(0xFF16A34A),
      summaryMl:
          'കടം നൽകിയ ബില്ലുകളിൽ നിന്ന് ലഭിക്കുന്ന തുക രേഖപ്പെടുത്താനും, തിരിച്ചുവരുന്ന സാധനങ്ങൾക്ക് ക്രെഡിറ്റ് നോട്ട് (Sale Return) നൽകാനുമുള്ള ടാബുകൾ.',
      stepsMl: [
        'Payment In-ൽ കസ്റ്റമറെ തിരഞ്ഞെടുത്ത് കിട്ടിയ തുക നൽകിയാൽ പഴയ ബില്ലുകളിലേക്ക് തനിയെ വരവ് വയ്ക്കും.',
        'ക്യാഷ് / ബാങ്ക് അക്കൗണ്ട് തിരഞ്ഞെടുത്താൽ ബാലൻസും കസ്റ്റമർ ലെഡ്ജറും ഉടൻ അപ്‌ഡേറ്റ് ആകും.',
        'സാധനങ്ങൾ തിരിച്ചെടുക്കുമ്പോൾ Sale Return ഉപയോഗിച്ചാൽ സ്റ്റോക്ക് തിരികെ കൂടുകയും അക്കൗണ്ട് കൃത്യമാവുകയും ചെയ്യും.',
      ],
    ),
    _GuideSectionItem(
      id: 'sale_docs',
      categoryId: 'sales',
      categoryLabel: 'ഹോം & സെയിൽസ്',
      titleMl: 'കൊട്ടേഷൻ, പ്രൊഫോർമ, ചലാൻ & ബില്ലുകൾ',
      subtitleEn: 'Quotation, Proforma, Sale Order, Challan & Bills',
      icon: Icons.request_quote_rounded,
      color: Color(0xFF0369A1),
      summaryMl:
          'വ്യാപാര ആവശ്യങ്ങൾക്കായുള്ള എസ്റ്റിമേറ്റ്/കൊട്ടേഷൻ, പ്രൊഫോർമ ഇൻവോയ്‌സ്, സെയിൽ ഓർഡർ, ഡെലിവറി ചലാൻ, ബിൽ പ്രിന്റ് & ഷിപ്പിംഗ് ലേബലുകൾ എന്നിവ ഇതിലുണ്ട്.',
      stepsMl: [
        'കസ്റ്റമർക്ക് മുൻകൂട്ടി വില അറിയിക്കാൻ Estimate / Quotation ഉണ്ടാക്കി വാട്സാപ്പ് PDF ആയി അയക്കാം.',
        'സെയിൽ ഓർഡറോ പ്രൊഫോർമയോ കൺഫേം ആയാൽ ഒറ്റ ക്ലിക്കിൽ Sale Invoice ആക്കി മാറ്റാം.',
        'Bills & Print ടാബിൽ നിന്ന് A4 PDF, 80mm/58mm തെർമൽ ബിൽ, കൊറിയർ അഡ്രസ്സ് ലേബൽ എന്നിവ എടുക്കാം.',
      ],
    ),
    _GuideSectionItem(
      id: 'customer_ledger',
      categoryId: 'sales',
      categoryLabel: 'ഹോം & സെയിൽസ്',
      titleMl: 'കസ്റ്റമർ ലെഡ്ജർ',
      subtitleEn: 'Customer Ledger & Party Statement',
      icon: Icons.account_balance_wallet_rounded,
      color: Color(0xFF15803D),
      summaryMl:
          'ഓരോ ഉപഭോക്താവിന്റെയും എല്ലാ ബില്ലുകളും, വരവ് തുകകളും, ബാക്കി കിട്ടാനുള്ള തുകയും (Statement) തീയതി ക്രമത്തിൽ കാണാം.',
      stepsMl: [
        'കസ്റ്റമറെ തിരഞ്ഞെടുത്താൽ ആകെ വാങ്ങിയതും അടച്ചതും ബാക്കി തുകയും മുകളിൽ തെളിയും.',
        'സ്റ്റേറ്റ്മെന്റ് PDF ആയോ വാട്സാപ്പ് സന്ദേശമായോ കസ്റ്റമർക്ക് അയച്ചുകൊടുക്കാം.',
      ],
    ),
    _GuideSectionItem(
      id: 'purchase_suite',
      categoryId: 'purchase_stock',
      categoryLabel: 'പർച്ചേസ് & സ്റ്റോക്ക്',
      titleMl: 'പർച്ചേസ് ബില്ലുകൾ, ഓർഡർ & സപ്ലയർ പേയ്മെന്റ്',
      subtitleEn: 'Purchase Bills, Payment Out, Return, PO & Supplier Ledger',
      icon: Icons.local_shipping_rounded,
      color: Color(0xFFB45309),
      summaryMl:
          'അസംസ്കൃത വസ്തുക്കളോ സാധനങ്ങളോ വാങ്ങുമ്പോഴുള്ള ബില്ലുകൾ, സപ്ലയർക്കുള്ള പേയ്മെന്റ് ഔട്ട്, ഡെബിറ്റ് നോട്ട് (Return), പർച്ചേസ് ഓർഡർ, സപ്ലയർ ലെഡ്ജർ എന്നിവ.',
      stepsMl: [
        'Purchase Bill ചേർക്കുമ്പോൾ Raw Material സ്റ്റോക്കും ഇൻപുട്ട് GST-യും (ITC) തനിയെ അപ്‌ഡേറ്റ് ആകും.',
        'സപ്ലയർക്ക് പണം നൽകുമ്പോൾ Payment Out വഴി ക്യാഷ്/ബാങ്ക് അക്കൗണ്ടിൽ നിന്ന് കുറയ്ക്കാം.',
        'Supplier Ledger-ൽ ഓരോ വെണ്ടർക്കും കൊടുക്കാനുള്ള ബാക്കി തുക കൃത്യമായി കാണാം.',
      ],
    ),
    _GuideSectionItem(
      id: 'products',
      categoryId: 'purchase_stock',
      categoryLabel: 'പർച്ചേസ് & സ്റ്റോക്ക്',
      titleMl: 'ഉൽപ്പന്നങ്ങൾ (Products & BOM)',
      subtitleEn: 'Products, Pricing Tiers & Recipes',
      icon: Icons.inventory_2_rounded,
      color: Color(0xFFD97706),
      shortcut: 'F6',
      summaryMl:
          'വില്പനയ്ക്കുള്ള എല്ലാ ഉൽപ്പന്നങ്ങളും, അവയുടെ പായ്ക്ക് വലിപ്പങ്ങളും, റീട്ടെയിൽ / ഹോൾസെയിൽ / ഡിസ്ട്രിബ്യൂട്ടർ വിലകളും, HSN & GST നിരക്കും ഇവിടെ സെറ്റ് ചെയ്യാം.',
      stepsMl: [
        'ഒരു ഉൽപ്പന്നത്തിന് വ്യത്യസ്ത തൂക്കം/പായ്ക്ക് (ഉദാ: 250g, 500g, 1Kg) ചേർക്കാം.',
        'Retail, Wholesale, Distributor എന്നിങ്ങനെ 3 തരം വിലകൾ മുൻകൂട്ടി നൽകാം.',
        'പ്രൊഡക്ഷൻ ഉൽപ്പന്നമാണെങ്കിൽ അതിന് വേണ്ട അസംസ്കൃത വസ്തുക്കളുടെ അളവ് (BOM Recipe) ചേർത്താൽ നിർമ്മാണ സമയത്ത് സ്റ്റോക്ക് തനിയെ കുറയും.',
      ],
    ),
    _GuideSectionItem(
      id: 'raw_materials_mfg',
      categoryId: 'purchase_stock',
      categoryLabel: 'പർച്ചേസ് & സ്റ്റോക്ക്',
      titleMl: 'അസംസ്കൃത വസ്തുക്കൾ, പ്രൊഡക്ഷൻ & സ്റ്റോക്ക് ലെഡ്ജർ',
      subtitleEn: 'Raw Materials, Production Batch & Stock Ledger',
      icon: Icons.precision_manufacturing_rounded,
      color: Color(0xFF9333EA),
      summaryMl:
          'ഫാക്ടറിയിലെ/പ്രൊഡക്ഷൻ യൂണിറ്റിലെ അസംസ്കൃത വസ്തുക്കളുടെ അളവ്, പുതിയ ബാച്ച് ഉൽപ്പാദനം, എല്ലാ സ്റ്റോക്ക് ചലനങ്ങളുടെയും ലെഡ്ജർ എന്നിവ.',
      stepsMl: [
        'Raw Materials-ൽ ലോ-സ്റ്റോക്ക് അലർട്ട് പരിധി സെറ്റ് ചെയ്താൽ സാധനം തീരാറാകുമ്പോൾ മുന്നറിയിപ്പ് കിട്ടും.',
        'Production Batch തുടങ്ങുമ്പോൾ ഉൽപ്പാദിപ്പിച്ച എണ്ണം നൽകിയാൽ ഫിനിഷ്ഡ് ഗുഡ്സ് സ്റ്റോക്ക് കൂടുകയും അസംസ്കൃത വസ്തുക്കൾ കുറയുകയും ചെയ്യും.',
        'Stock Ledger-ൽ ഏതൊക്കെ സാധനങ്ങൾ എപ്പോൾ വന്നു/പോയി എന്ന പൂർണ്ണ വിവരം പരിശോധിക്കാം.',
      ],
    ),
    _GuideSectionItem(
      id: 'accounts_cash',
      categoryId: 'accounts_gst',
      categoryLabel: 'അക്കൗണ്ട്സ് & GST',
      titleMl: 'വരവ്-ചെലവ് & ക്യാഷ്/ബാങ്ക് അക്കൗണ്ടുകൾ',
      subtitleEn: 'Income & Expense Ledger, Cash & Bank',
      icon: Icons.account_balance_rounded,
      color: Color(0xFF0F766E),
      shortcut: 'F8 (Cash & Bank)',
      summaryMl:
          'ദൈനംദിന വാടക, കറന്റ് ബിൽ, യാത്രാ ചെലവുകൾ, മറ്റ് വരവുകൾ എന്നിവയും; ക്യാഷ് പെട്ടി, ബാങ്ക്, UPI അക്കൗണ്ടുകളിലെ ബാലൻസും ഇതിൽ കൈകാര്യം ചെയ്യാം.',
      stepsMl: [
        'Income & Expense-ൽ വൗച്ചറുകൾ ചേർത്താൽ മാസാവസാനം ലാഭ-നഷ്ട കണക്കിൽ കൃത്യമായി വരും.',
        'Cash & Bank-ൽ പുതിയ അക്കൗണ്ടുകൾ ചേർക്കാം; ക്യാഷിൽ നിന്ന് ബാങ്കിലേക്കോ തിരിച്ചോ മാറ്റാൻ (Contra Transfer) സൗകര്യമുണ്ട്.',
      ],
    ),
    _GuideSectionItem(
      id: 'staff_payroll',
      categoryId: 'accounts_gst',
      categoryLabel: 'അക്കൗണ്ട്സ് & GST',
      titleMl: 'സ്റ്റാഫ് & ശമ്പളം (Payroll)',
      subtitleEn: 'Staff Attendance, Advances & Monthly Salary',
      icon: Icons.badge_rounded,
      color: Color(0xFF4F46E5),
      summaryMl:
          'ജീവനക്കാരുടെ വിവരങ്ങൾ, ദിവസേനയുള്ള ഹാജർ (Present/Half/Leave), ശമ്പള അഡ്വാൻസ്, മാസ ശമ്പള വിതരണം എന്നിവ കൈകാര്യം ചെയ്യാം.',
      stepsMl: [
        'ഓരോ സ്റ്റാഫിനെയും ചേർത്ത് ദിവസക്കൂലിയോ മാസശമ്പളമോ സെറ്റ് ചെയ്യുക.',
        'ഹാജരും അഡ്വാൻസും രേഖപ്പെടുത്തിയാൽ ശമ്പള ദിവസം ബാക്കി തുക തനിയെ കണക്കാക്കി പേയ്മെന്റ് നൽകാം.',
      ],
    ),
    _GuideSectionItem(
      id: 'gst_analytics',
      categoryId: 'accounts_gst',
      categoryLabel: 'അക്കൗണ്ട്സ് & GST',
      titleMl: 'GST റിപ്പോർട്ടുകൾ, ലാഭനഷ്ടം & ബാക്കപ്പ്',
      subtitleEn: 'GSTR-1, GSTR-3B, HSN, P&L, Balance Sheet & Backup',
      icon: Icons.assessment_rounded,
      color: Color(0xFF047857),
      summaryMl:
          'ഓഡിറ്റർക്ക് നൽകാനുള്ള GSTR-1, GSTR-3B, HSN Summary റിപ്പോർട്ടുകളും, കമ്പനിയുടെ ലാഭനഷ്ടം (P&L), ബാലൻസ് ഷീറ്റ്, ഡാറ്റ ബാക്കപ്പ് സൗകര്യങ്ങളും.',
      stepsMl: [
        'GST Reports-ൽ നിന്ന് Excel/CSV ഫയലായി B2B, B2C, HSN വിവരങ്ങൾ ഡൗൺലോഡ് ചെയ്യാം.',
        'Analytics & Backup-ൽ നിന്ന് മുഴുവൻ ഡാറ്റയും JSON/CSV ബാക്കപ്പായി സുരക്ഷിതമായി എക്സ്പോർട്ട് ചെയ്യാം.',
      ],
    ),
    _GuideSectionItem(
      id: 'customers',
      categoryId: 'whatsapp_crm',
      categoryLabel: 'വാട്സാപ്പ് & കസ്റ്റമേഴ്സ്',
      titleMl: 'ഉപഭോക്താക്കൾ (Customers CRM)',
      subtitleEn: 'Customers Directory, Price Tiers & Credit Limits',
      icon: Icons.people_rounded,
      color: Color(0xFF0E7490),
      shortcut: 'F5',
      summaryMl:
          'കസ്റ്റമേഴ്സിന്റെ ഫോൺ നമ്പർ, വിലാസം, GSTIN, ക്രെഡിറ്റ് ലിമിറ്റ്, റീട്ടെയിൽ/ഹോൾസെയിൽ വിഭാഗം, പഴയ ഓർഡറുകൾ എന്നിവ ഒരിടത്ത് സൂക്ഷിക്കാം.',
      stepsMl: [
        'ഓരോ കസ്റ്റമർക്കും Retail, Wholesale അല്ലെങ്കിൽ Distributor വില വിഭാഗം നിശ്ചയിച്ചാൽ ഓർഡർ എടുക്കുമ്പോൾ ആ വില തനിയെ വരും.',
        'Credit Limit നൽകിയാൽ പരിധി കവിയുമ്പോൾ ഓർഡർ സ്ക്രീനിൽ മുന്നറിയിപ്പ് ലഭിക്കും.',
      ],
    ),
    _GuideSectionItem(
      id: 'templates_whatsapp',
      categoryId: 'whatsapp_crm',
      categoryLabel: 'വാട്സാപ്പ് & കസ്റ്റമേഴ്സ്',
      titleMl: 'വാട്സാപ്പ് ടെംപ്ലേറ്റുകൾ, ബൾക്ക് & മെസ്സേജ് ലോഗ്',
      subtitleEn: 'Templates ({{brand_logo}}, {{payment_qr}}), Bulk WA & Logs',
      icon: Icons.chat_rounded,
      color: Color(0xFF16A34A),
      shortcut: 'F7 (Templates)',
      summaryMl:
          'മലയാളത്തിലും ഇംഗ്ലീഷിലും മംഗ്ലീഷിലും വാട്സാപ്പ് സന്ദേശങ്ങൾ മുൻകൂട്ടി തയ്യാറാക്കാം. ബൾക്ക് മെസ്സേജുകൾ അയക്കാനും അയച്ചവയുടെ ലോഗ് കാണാനും സാധിക്കും.',
      stepsMl: [
        'ടെംപ്ലേറ്റ് എഡിറ്ററിൽ മുകളിലെ സെർച്ച് ബോക്സിൽ "qr" അല്ലെങ്കിൽ "logo" എന്ന് തിരഞ്ഞാൽ വേരിയബിളുകൾ വേഗം എടുക്കാം.',
        '{{brand_logo}} അല്ലെങ്കിൽ {{payment_qr}} ടെംപ്ലേറ്റിൽ മുകളിലോ ഇടയിലോ അവസാനമോ എവിടെ ചേർത്താലും വാട്സാപ്പിലേക്ക് അയക്കുമ്പോൾ ചിത്രം കൃത്യമായി കൂടെ പോകും.',
        'രണ്ടും കൂടി ഉണ്ടെങ്കിൽ ബ്രാൻഡ് ലോഗോയും പേയ്മെന്റ് QR കോഡും ഒരൊറ്റ മനോഹരമായ കാർഡ് ചിത്രമായി വാട്സാപ്പിൽ പോകും.',
      ],
    ),
    _GuideSectionItem(
      id: 'governance_units',
      categoryId: 'system',
      categoryLabel: 'സിസ്റ്റം & യൂണിറ്റുകൾ',
      titleMl: 'യൂണിറ്റുകൾ, ടീം റോളുകൾ & പെർമിഷനുകൾ',
      subtitleEn: 'Governance, Multi-Unit Setup (HO, Production, Retail, Wholesale, Dist)',
      icon: Icons.admin_panel_settings_rounded,
      color: Color(0xFF4338CA),
      summaryMl:
          'സ്ഥാപനം വളരുമ്പോൾ മെയിൻ ഓഫീസ്, പ്രൊഡക്ഷൻ, റീട്ടെയിൽ ഷോപ്പ്, ഹോൾസെയിൽ, ഡിസ്ട്രിബ്യൂഷൻ എന്നീ യൂണിറ്റുകളും ഓരോ സ്റ്റാഫിന്റെയും അധികാരങ്ങളും നിയന്ത്രിക്കാം.',
      stepsMl: [
        'പുതിയ ഷോപ്പുകളോ ഡിസ്ട്രിബ്യൂട്ടർ യൂണിറ്റുകളോ ഇവിടെ ആഡ് ചെയ്ത് അഡ്മിൻ/മാനേജർ/സ്റ്റാഫ് റോളുകൾ നൽകാം.',
        'ഓരോ റോളിനും ഏതൊക്കെ ടാബുകൾ കാണാമെന്നും എഡിറ്റ് ചെയ്യാമെന്നും Role Matrix-ൽ നിശ്ചയിക്കാം.',
        'ആരൊക്കെ എന്തൊക്കെ മാറ്റങ്ങൾ വരുത്തി എന്ന് Audit Log-ൽ പരിശോധിക്കാം.',
      ],
    ),
    _GuideSectionItem(
      id: 'business_settings',
      categoryId: 'system',
      categoryLabel: 'സിസ്റ്റം & യൂണിറ്റുകൾ',
      titleMl: 'ബിസിനസ്സ് & ആപ്പ് സെറ്റിംഗ്സ്',
      subtitleEn: 'Brand, Universal Payment QR, Delivery, ERP & Number Series',
      icon: Icons.tune_rounded,
      color: Color(0xFF334155),
      shortcut: 'F9',
      summaryMl:
          '4 ചെറിയ ടാബുകളായി (ബ്രാൻഡ്, QR & പേ, ERP, സീരീസ്) ക്രമീകരിച്ചിരിക്കുന്നു. ലോഗോ, UPI QR, ഡെലിവറി ചാർജ്, ഇൻവോയ്‌സ് നമ്പർ സീരീസ്, ഭാഷ എന്നിവ ഇവിടെ മാറ്റാം.',
      stepsMl: [
        'ബ്രാൻഡ്: കമ്പനി പേര്, ലോഗോ, നിറം, മലയാളം/ഇംഗ്ലീഷ് ഭാഷ, കസ്റ്റം ഫീൽഡുകൾ.',
        'QR & പേ: Auto UPI QR അല്ലെങ്കിൽ സ്വന്തം Payment QR ഇമേജ് അപ്‌ലോഡ്, ഡെലിവറി ചാർജ് നിയമങ്ങൾ.',
        'ERP & സീരീസ്: സ്റ്റോക്ക് ഓട്ടോ ഡിഡക്ഷൻ, GST മോഡ്, ഇൻവോയ്‌സ്/വൗച്ചർ നമ്പർ സീരീസ് (ഉദാ: INV-001).',
      ],
    ),
    _GuideSectionItem(
      id: 'bin_shortcuts',
      categoryId: 'system',
      categoryLabel: 'സിസ്റ്റം & യൂണിറ്റുകൾ',
      titleMl: 'ട്രാഷ് ബിൻ & ഡെസ്ക്ടോപ്പ് ഷോർട്ട്കട്ടുകൾ',
      subtitleEn: 'Recycle Bin & Keyboard Shortcuts (F1-F9, Ctrl+K)',
      icon: Icons.keyboard_rounded,
      color: Color(0xFF475569),
      shortcut: 'F1 / Ctrl+K',
      summaryMl:
          'അബദ്ധത്തിൽ ഡിലീറ്റ് ചെയ്ത ഓർഡറുകളും കസ്റ്റമേഴ്സിനെയും ട്രാഷ് ബിന്നിൽ നിന്ന് തിരികെ എടുക്കാം. ഡെസ്ക്ടോപ്പിൽ കീബോർഡ് ഷോർട്ട്കട്ടുകൾ വേഗത കൂട്ടും.',
      stepsMl: [
        'Recycle Bin: ഡിലീറ്റ് ചെയ്ത വിവരങ്ങൾ Restore ചെയ്ത് തിരികെ കൊണ്ടുവരാം.',
        'ഡെസ്ക്ടോപ്പ് ഷോർട്ട്കട്ടുകൾ: F1 (ഷോർട്ട്കട്ട് ബാർ), F2 (പുതിയ ഓർഡർ), F3 (ബില്ലുകൾ), F4 (POS), F5 (കസ്റ്റമേഴ്സ്), F6 (ഉൽപ്പന്നങ്ങൾ), F7 (ടെംപ്ലേറ്റുകൾ), F8 (ക്യാഷ് & ബാങ്ക്), F9 (സെറ്റിംഗ്സ്), Ctrl+K (സെർച്ച്), Ctrl+L (ഭാഷ മാറ്റൽ).',
      ],
    ),
    _GuideSectionItem(
      id: 'branch_transfers',
      categoryId: 'purchase_stock',
      categoryLabel: 'പർച്ചേസ് & സ്റ്റോക്ക്',
      titleMl: 'ബ്രാഞ്ച് സ്റ്റോക്ക്, ട്രാൻസ്ഫറുകൾ & പ്രൊഡക്ഷൻ ക്യൂ',
      subtitleEn: 'Unit Stock Matrix, Inter-Unit Transfers (STN) & Production Requests (PRQ)',
      icon: Icons.compare_arrows_rounded,
      color: Color(0xFF4338CA),
      summaryMl:
          'ഹെഡ് ഓഫീസ്, പ്രൊഡക്ഷൻ, റീട്ടെയിൽ, ഹോൾസെയിൽ, ഡിസ്ട്രിബ്യൂഷൻ എന്നീ യൂണിറ്റുകളുടെ സ്റ്റോക്ക് പ്രത്യേകം ട്രാക്ക് ചെയ്യാനും, ഇന്റർ-യൂണിറ്റ് ട്രാൻസ്ഫർ (STN) നടത്താനും ഔട്ട്‌ലെറ്റ് റിക്വസ്റ്റുകൾ (PRQ) പ്രൊഡക്ഷനിലേക്ക് അയക്കാനും ഉപയോഗിക്കാം.',
      stepsMl: [
        'യൂണിറ്റ് സ്റ്റോക്ക് മാട്രിക്സ് ടാബിൽ ഓരോ ബ്രാഞ്ചിലും ബാക്കിയുള്ള സ്റ്റോക്ക് കാണാം.',
        'സ്റ്റോക്ക് ട്രാൻസ്ഫർ (STN): ഹെഡ് ഓഫീസിൽ നിന്നോ പ്രൊഡക്ഷനിൽ നിന്നോ മറ്റു യൂണിറ്റുകളിലേക്ക് 2-ഘട്ടമായി (Dispatch -> Receive) സ്റ്റോക്ക് അയക്കാം.',
        'ഔട്ട്‌ലെറ്റ് പോർട്ടലിൽ നിന്ന് വരുന്ന പ്രൊഡക്ഷൻ റിക്വസ്റ്റുകൾ (PRQ) അംഗീകരിച്ച് നിർമ്മാണ ബാച്ചിലേക്കോ ട്രാൻസ്ഫറിലേക്കോ മാറ്റാം.',
      ],
    ),
    _GuideSectionItem(
      id: 'routes_commissions',
      categoryId: 'sales',
      categoryLabel: 'ഹോം & സെയിൽസ്',
      titleMl: 'ഡെലിവറി റൂട്ടുകൾ & സെയിൽസ്‌മാൻ കമ്മീഷൻ',
      subtitleEn: 'Delivery Beats, Route Collections, Cash Handover & Payroll Commission',
      icon: Icons.route_rounded,
      color: Color(0xFF0F766E),
      summaryMl:
          'ദിവസേനയുള്ള ഡെലിവറി ബീറ്റ് റൂട്ടുകൾ തയ്യാറാക്കാനും, ഓരോ സ്റ്റോപ്പിലെയും കളക്ഷനുകൾ (Cash/UPI/Cheque) രേഖപ്പെടുത്താനും, ഡെലിവറി പണം ക്യാഷ് & ബാങ്കിലേക്ക് ഹാൻഡ്ഓവർ ചെയ്യാനും ഉപയോഗിക്കാം.',
      stepsMl: [
        'Routes Setup-ൽ റൂട്ട് പേരും സ്ഥിരം സെയിൽസ്‌മാനും കമ്മീഷൻ ശതമാനവും (%) സെറ്റ് ചെയ്യുക.',
        'Route & Collections-ൽ ഓർഡറുകൾ റൂട്ടിലേക്ക് അസൈൻ ചെയ്ത് കളക്ഷനുകൾ രേഖപ്പെടുത്തി Cash Handover വഴി ക്യാഷ്/ബാങ്ക് അക്കൗണ്ടിലേക്ക് മാറ്റാം.',
        'Commissions & Payroll ടാബിൽ മാസാന്ത്യ സെയിൽസ്‌മാൻ കമ്മീഷൻ കണക്കാക്കി സ്റ്റാഫ് പേറോൾ വൗച്ചറിലേക്ക് നേരിട്ട് പോസ്റ്റ് ചെയ്യാം.',
      ],
    ),
    _GuideSectionItem(
      id: 'hardware_upi_upgrade',
      categoryId: 'system',
      categoryLabel: 'സിസ്റ്റം & യൂണിറ്റുകൾ',
      titleMl: 'ബാർകോഡ് സ്കാൻ, ബ്ലൂടൂത്ത് തെർമൽ പ്രിന്റ് & UPI വെരിഫിക്കേഷൻ',
      subtitleEn: 'Camera/USB Barcode, 58mm/80mm Bluetooth ESC/POS & Dynamic UPI UTR Match',
      icon: Icons.qr_code_scanner_rounded,
      color: Color(0xFF0369A1),
      summaryMl:
          'മൊബൈൽ ക്യാമറ വഴിയോ USB സ്കാനർ വഴിയോ ബാർകോഡ് സ്കാൻ ചെയ്ത് ബില്ലിംഗ് നടത്താം, 58mm/80mm ബ്ലൂടൂത്ത് തെർമൽ പ്രിന്ററിൽ നേരിട്ട് പ്രിന്റ് ചെയ്യാം, കൂടാതെ 12-അക്ക UTR വഴി UPI പേയ്മെന്റുകൾ ഉറപ്പിക്കാം.',
      stepsMl: [
        'ഉൽപ്പന്നങ്ങളുടെ പാക്കുകളിൽ ബാർകോഡ്/SKU ചേർത്താൽ POS-ലും പുതിയ ഓർഡറിലും "Scan" ബട്ടൺ വഴി ഉടൻ കാർട്ടിൽ ചേർക്കാം.',
        'Settings -> QR & പേ എന്നതിൽ പെയർ ചെയ്ത ബ്ലൂടൂത്ത് പ്രിന്റർ തിരഞ്ഞെടുത്ത് 58mm അല്ലെങ്കിൽ 80mm പേപ്പർ സൈസും Auto-Print-ഉം സെറ്റ് ചെയ്യാം.',
        'ഓർഡറുകളിലെയും POS ബില്ലുകളിലെയും "Verify UPI" വഴി Dynamic Reference (trRef)-ഉം 12-അക്ക UTR നമ്പറും സേവ് ചെയ്ത് പേയ്മെന്റ് ഉറപ്പിക്കാം.',
      ],
    ),
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<_GuideSectionItem> get _filteredItems {
    return _guideItems.where((item) {
      if (_selectedCategory != 'all' && item.categoryId != _selectedCategory) {
        return false;
      }
      return item.matchesQuery(_searchQuery);
    }).toList();
  }

  String _buildPlainTextGuide(List<_GuideSectionItem> items) {
    final buf = StringBuffer()
      ..writeln('${widget.profile.brandName} - ആപ്പ് ഗൈഡ് & ഫീച്ചറുകൾ')
      ..writeln('========================================')
      ..writeln();
    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      buf.writeln('${i + 1}. ${item.titleMl} (${item.subtitleEn})');
      if (item.shortcut != null) {
        buf.writeln('   ഷോർട്ട്കട്ട്: ${item.shortcut}');
      }
      buf.writeln('   ${item.summaryMl}');
      for (final step in item.stepsMl) {
        buf.writeln('   • $step');
      }
      buf.writeln();
    }
    return buf.toString().trim();
  }

  void _toggleExpandAll(List<_GuideSectionItem> visibleItems) {
    setState(() {
      _expandAll = !_expandAll;
      if (_expandAll) {
        _expandedIds.addAll(visibleItems.map((e) => e.id));
      } else {
        _expandedIds.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final filtered = _filteredItems;
    final hasSearch = _searchQuery.trim().isNotEmpty;

    final content = Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(Icons.menu_book_rounded, color: primary, size: 18),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.t('erp_plan_title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          'ആപ്പിലെ ഓരോ ടാബും ഫീച്ചറും എങ്ങനെ ഉപയോഗിക്കാം (${filtered.length}/${_guideItems.length})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: _expandAll ? 'ചുരുക്കുക' : 'എല്ലാം തുറക്കുക',
                    style: CompactButtonStyles.iconBox(
                      borderColor: Colors.black12,
                      fg: primary,
                    ),
                    onPressed: () => _toggleExpandAll(filtered),
                    icon: Icon(
                      _expandAll
                          ? Icons.unfold_less_rounded
                          : Icons.unfold_more_rounded,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton.icon(
                    style: CompactButtonStyles.outlined(
                      fg: const Color(0xFF0F172A),
                    ),
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: _buildPlainTextGuide(filtered)),
                      );
                      if (context.mounted) {
                        UiHelpers.showFeedback(context, s.t('plan_copied'));
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 14),
                    label: CompactButtonStyles.singleLineLabel(
                      s.t('copy_plan_md'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  FilledButton.icon(
                    style: CompactButtonStyles.filled(primary),
                    onPressed: () {
                      SharePlus.instance.share(
                        ShareParams(
                          text: _buildPlainTextGuide(filtered),
                          title: s.t('erp_plan_title'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.share_rounded, size: 14),
                    label: CompactButtonStyles.singleLineLabel(
                      s.t('share_plan_md'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              CompactSearchField(
                controller: _searchCtrl,
                hintText: 'ടാബ് അല്ലെങ്കിൽ ഫീച്ചർ തിരയുക (ഉദാ: QR, GST, POS, പർച്ചേസ്)...',
                hasText: hasSearch,
                onChanged: (v) => setState(() => _searchQuery = v),
                onClear: () {
                  _searchCtrl.clear();
                  setState(() => _searchQuery = '');
                },
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final cat in _categories)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: CompactFilterChipButton(
                          label: cat.label,
                          selected: _selectedCategory == cat.id,
                          color: primary,
                          onTap: () =>
                              setState(() => _selectedCategory = cat.id),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.search_off_rounded,
                                size: 42, color: Colors.grey.shade400),
                            const SizedBox(height: 8),
                            const Text(
                              'തിരച്ചിലുമായി യോജിക്കുന്ന വിവരങ്ങൾ കണ്ടെത്തിയില്ല',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton(
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {
                                  _searchQuery = '';
                                  _selectedCategory = 'all';
                                });
                              },
                              child: const Text('എല്ലാം കാണിക്കുക'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
                      itemCount: filtered.length,
                      itemBuilder: (context, idx) {
                        final item = filtered[idx];
                        final expanded =
                            hasSearch || _expandedIds.contains(item.id);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: expanded
                                  ? item.color.withValues(alpha: 0.35)
                                  : Colors.black12,
                            ),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              setState(() {
                                if (_expandedIds.contains(item.id)) {
                                  _expandedIds.remove(item.id);
                                } else {
                                  _expandedIds.add(item.id);
                                }
                              });
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          color: item.color
                                              .withValues(alpha: 0.12),
                                          borderRadius:
                                              BorderRadius.circular(9),
                                        ),
                                        child: Icon(
                                          item.icon,
                                          size: 18,
                                          color: item.color,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.titleMl,
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFF0F172A),
                                              ),
                                            ),
                                            const SizedBox(height: 1),
                                            Text(
                                              '${item.categoryLabel} • ${item.subtitleEn}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF64748B),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (item.shortcut != null)
                                        Container(
                                          margin:
                                              const EdgeInsets.only(right: 6),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF1F5F9),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            border: Border.all(
                                              color: const Color(0xFFCBD5E1),
                                            ),
                                          ),
                                          child: Text(
                                            item.shortcut!,
                                            style: const TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                        ),
                                      Icon(
                                        expanded
                                            ? Icons.keyboard_arrow_up_rounded
                                            : Icons.keyboard_arrow_down_rounded,
                                        size: 20,
                                        color: const Color(0xFF475569),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    item.summaryMl,
                                    style: const TextStyle(
                                      fontSize: 12.2,
                                      height: 1.45,
                                      color: Color(0xFF1E293B),
                                    ),
                                  ),
                                  if (expanded) ...[
                                    const SizedBox(height: 9),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF8FAFC),
                                        borderRadius: BorderRadius.circular(9),
                                        border: Border.all(
                                          color: const Color(0xFFE2E8F0),
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'എങ്ങനെ ഉപയോഗിക്കാം:',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          for (final step in item.stepsMl)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      vertical: 2.5),
                                              child: Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            top: 4),
                                                    child: Icon(
                                                      Icons.circle,
                                                      size: 6,
                                                      color: item.color,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 7),
                                                  Expanded(
                                                    child: Text(
                                                      step,
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        height: 1.42,
                                                        color:
                                                            Color(0xFF1E293B),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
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
        body: content,
      );
    }
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F6),
      appBar: AppBar(
        title: Text(s.t('erp_plan_title')),
        backgroundColor: primary,
        foregroundColor: Colors.white,
      ),
      body: content,
    );
  }
}
