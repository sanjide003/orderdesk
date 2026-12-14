import '../models/business_profile.dart';
import '../models/delivery_rules.dart';
import '../models/product_model.dart';
import '../models/template_model.dart';

class LakfaSeedData {
  static const BusinessProfile profile = BusinessProfile(
    brandName: 'Lakfa Foods',
    tagline: 'The Tasty Secrets of Lakshadweep',
    phone: '+91 79073 45458',
    website: 'www.lakfafoods.com',
    instagramHandle: '@lakfaofficial',
    instagramUrl: 'https://instagram.com/lakfaofficial',
    reviewUrl: 'https://share.google/DgU5VLlj9bS9n8DCb',
    courierName: 'DTDC Courier',
    trackingUrl: 'https://www.dtdc.com/track-your-shipment/',
    paymentBankLabel: 'HDFC Bank QR Code',
    appLanguage: 'en',
    primaryColorHex: 0xFF0F766E,
    customFields: [
      CustomProfileField(
        key: 'origin_island',
        label: 'Origin Island',
        value: 'Chetlat Island, Lakshadweep',
      ),
    ],
  );

  static const DeliveryRules deliveryRules = DeliveryRules(
    mode: DeliveryMode.perPack,
    flatCharge: 50,
    freeThresholdAmount: 1000,
    belowThresholdCharge: 50,
  );

  static final List<ProductModel> products = [
    const ProductModel(
      id: 'lakfa_tuna_pickle',
      name: 'Lakfa Tuna Pickle',
      origin: 'Made in Chetlat Island, Lakshadweep',
      active: true,
      hsnCode: '2103',
      gstPercent: 5,
      gstInclusive: true,
      packs: [
        ProductPack(
          label: '350g',
          price: 549,
          taxNote: '5% GST incl.',
          deliveryCharge: 50,
        ),
        ProductPack(
          label: '1 kg',
          price: 1200,
          taxNote: '5% GST incl.',
          deliveryCharge: 0,
        ),
      ],
      highlights: [
        '🌴 Traditional Lakshadweep recipe',
        '🐟 High-quality Lakshadweep tuna fish',
        '🥥 Natural Lakshadweep Coconut Vinegar',
        '🚫 No artificial colors or flavor enhancers',
      ],
    ),
  ];

  static final List<TemplateModel> templates = [
    const TemplateModel(
      id: '01_welcome',
      order: 1,
      title: 'Welcome & Brand Intro',
      stage: 'welcome',
      bodyMl: '👋 നമസ്കാരം! *{{brand_name}}*-ലേക്ക് ഹൃദയം നിറഞ്ഞ സ്വാഗതം. 😊❤️\n\n'
          'ലക്ഷദ്വീപിന്റെ തനത് രുചികൾ എല്ലാവരിലേക്കും എത്തിക്കുക എന്ന ലക്ഷ്യത്തോടെ ആരംഭിച്ച ഒരു സ്റ്റാർട്ടപ്പ് ബ്രാൻഡാണ് ഞങ്ങൾ.\n\n'
          'ഞങ്ങളുടെ *{{product_name}}*-ന്റെ യഥാർത്ഥ രുചി ആസ്വദിക്കൂ. 🌊🐟\n\n'
          'കൂടുതൽ അറിയാനോ സംശയങ്ങൾ ഉണ്ടെങ്കിലോ ചോദിക്കാവുന്നതാണ്. 😊',
      bodyEn: '👋 Hello! Welcome to *{{brand_name}}*. 😊❤️\n\n'
          'We are a startup dedicated to bringing authentic Lakshadweep flavors straight to your home.\n\n'
          'Experience the real taste of our *{{product_name}}*. 🌊🐟\n\n'
          'Feel free to ask if you have any questions or would like to order! 😊',
      bodyManglish: '👋 Namaskaram! *{{brand_name}}*-lekku hridayam niranja swagatham. 😊❤️\n\n'
          'Lakshadweep-inte thanathu ruchikal ellavarilekkum ethikkuka enna lakshyathode aarambhicha startup brand aanu njangal.\n\n'
          'Njangalude *{{product_name}}*-inte yadhartha ruchi aaswadikku. 🌊🐟\n\n'
          'Kooduthal ariyaano samshayangal undenkilo chodikkavunnathaanu. 😊',
    ),
    const TemplateModel(
      id: '02_product_list',
      order: 2,
      title: 'Product List & Pricing',
      stage: 'pricing',
      bodyMl: '*{{brand_name}} - ലഭ്യമായ പാക്കുകൾ*\n\n{{product_list}}',
      bodyEn: '*{{brand_name}} - Available Packs*\n\n{{product_list}}',
      bodyManglish: '*{{brand_name}} - Labhyamaya Packukal*\n\n{{product_list}}',
    ),
    const TemplateModel(
      id: '03_poster_caption',
      order: 3,
      title: 'Promotional Poster Caption',
      stage: 'poster',
      bodyMl: 'ലക്ഷദ്വീപിന്റെ തനതായ രുചി ഇനി നിങ്ങളുടെ വീട്ടിലും! 🌴🌊\n'
          'ലക്ഷദ്വീപിന്റെ തനത് രുചിക്കൂട്ടിൽ തയ്യാറാക്കിയ *{{product_name}}* ഇന്ന് തന്നെ പരീക്ഷിക്കൂ.\n'
          '📍 {{product_origin}}\n'
          '🚚 ഇന്ത്യയിലുടനീളം ഡെലിവറി ലഭ്യമാണ്.',
      bodyEn: 'Authentic Lakshadweep taste, now at your home! 🌴🌊\n'
          'Try our traditionally crafted *{{product_name}}* today.\n'
          '📍 {{product_origin}}\n'
          '🚚 Pan-India delivery available.',
      bodyManglish: 'Lakshadweep-inte thanathaya ruchi ini ningalude veettilum! 🌴🌊\n'
          'Traditional recipe-il thayyarakkiya *{{product_name}}* innu thanne try cheyyu.\n'
          '📍 {{product_origin}}\n'
          '🚚 India-yil udaneeelam delivery labhyamanu.',
    ),
    const TemplateModel(
      id: '04_address_request',
      order: 4,
      title: 'Order Address Collection',
      stage: 'address',
      bodyMl: '*ഓർഡർ ചെയ്യുന്നതിനായി ദയവായി താഴെ പറയുന്ന വിവരങ്ങൾ അയച്ചുതരുക:*\n\n'
          '1. Full Name\n'
          '2. Contact Number\n'
          '3. Full Delivery Address with Pincode\n\n'
          'സാധാരണയായി 2-5 Working Days-നുള്ളിൽ ഡെലിവറി ലഭിക്കുന്നതാണ്.\n'
          'പേയ്മെന്റ് ചെയ്യുന്നതിനുള്ള QR Code കൺഫോം ചെയ്ത ശേഷം അയച്ചുതരുന്നതാണ്.',
      bodyEn: '*To place your order, please share the following details:*\n\n'
          '1. Full Name\n'
          '2. Contact Number\n'
          '3. Full Delivery Address with Pincode\n\n'
          'Standard delivery takes 2-5 working days.\n'
          'We will share the payment QR code once your details are confirmed.',
      bodyManglish: '*Order cheyyan dayavayi thazhe parayunna details ayachutharuka:*\n\n'
          '1. Full Name\n'
          '2. Contact Number\n'
          '3. Full Delivery Address with Pincode\n\n'
          'Saadharanayayi 2-5 Working Days-nullil delivery labhikkum.\n'
          'Confirm cheytha shesham payment QR Code ayachutharunnathaanu.',
    ),
    const TemplateModel(
      id: '05_payment_details',
      order: 5,
      title: 'Payment Details & Total',
      stage: 'payment',
      bodyMl: '👋 നമസ്കാരം *{{customer_name}}*,\n\n'
          '{{order_bill}}\n\n'
          '*Payment Details*\n'
          'മുകളിൽ നൽകിയിരിക്കുന്ന {{payment_bank}} സ്കാൻ ചെയ്ത് പേയ്മെന്റ് ചെയ്യുക.\n\n'
          'പേയ്മെന്റ് പൂർത്തിയാക്കിയ ശേഷം Payment Screenshot ഈ ചാറ്റിൽ അയച്ചുതരുക. നന്ദി.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyEn: '👋 Hello *{{customer_name}}*,\n\n'
          '{{order_bill}}\n\n'
          '*Payment Details*\n'
          'Please scan the {{payment_bank}} shared above to complete your payment.\n\n'
          'Please share the payment screenshot in this chat after paying. Thank you!\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyManglish: '👋 Namaskaram *{{customer_name}}*,\n\n'
          '{{order_bill}}\n\n'
          '*Payment Details*\n'
          'Mukalil nalkiyirikkunna {{payment_bank}} scan cheythu payment cheyyuka.\n\n'
          'Payment kazhinjal dayavayi Payment Screenshot ee chat-il ayachutharuka. Nandi!\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
    ),
    const TemplateModel(
      id: '06_payment_confirmed',
      order: 6,
      title: 'Payment Received Confirmation',
      stage: 'paid',
      bodyMl: '*Payment Received* ✅\n\n'
          'നന്ദി! താങ്കളുടെ പേയ്മെന്റ് ലഭിച്ചിട്ടുണ്ട്. ഓർഡർ സ്ഥിരീകരിച്ചിരിക്കുന്നു.\n\n'
          '{{courier_name}} വഴി ഡിസ്പാച്ച് ചെയ്ത ഉടൻ Tracking ID ഈ ചാറ്റിൽ പങ്കുവെക്കുന്നതാണ്.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyEn: '*Payment Received* ✅\n\n'
          'Thank you! We have received your payment and your order is confirmed.\n\n'
          'We will share your {{courier_name}} Tracking ID here as soon as your parcel is dispatched.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyManglish: '*Payment Received* ✅\n\n'
          'Nandi! Thankalude payment labhichittundu. Order confirm aayittundu.\n\n'
          '{{courier_name}} vazhi dispatch cheytha udan Tracking ID ee chat-il share cheyyam.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
    ),
    const TemplateModel(
      id: '07_dispatched',
      order: 7,
      title: 'Order Dispatched & Tracking',
      stage: 'dispatched',
      bodyMl: '*Order Dispatched Successfully!* ✅\n\n'
          'നമസ്കാരം! താങ്കളുടെ *{{pack_summary}}* വിജയകരമായി *{{courier_name}}* വഴി ഡിസ്പാച്ച് ചെയ്തിരിക്കുന്നു.\n\n'
          '*Tracking ID:* {{tracking_id}}\n\n'
          'ട്രാക്ക് ചെയ്യാനുള്ള ലിങ്ക്:\n{{tracking_url}}\n\n'
          'സാധാരണയായി 2-5 Working Days-നുള്ളിൽ ഡെലിവറി ലഭിക്കും.\n\n'
          'Website: {{website}}\nInstagram: {{instagram_handle}}\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyEn: '*Order Dispatched Successfully!* ✅\n\n'
          'Hello! Your *{{pack_summary}}* has been dispatched via *{{courier_name}}*.\n\n'
          '*Tracking ID:* {{tracking_id}}\n\n'
          'Track your shipment here:\n{{tracking_url}}\n\n'
          'Estimated delivery: 2-5 working days.\n\n'
          'Website: {{website}}\nInstagram: {{instagram_handle}}\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyManglish: '*Order Dispatched Successfully!* ✅\n\n'
          'Namaskaram! Thankalude *{{pack_summary}}* *{{courier_name}}* vazhi dispatch cheythirikkunnu.\n\n'
          '*Tracking ID:* {{tracking_id}}\n\n'
          'Status check cheyyan ee link upayogikkam:\n{{tracking_url}}\n\n'
          '2-5 Working Days-nullil delivery labhikkum.\n\n'
          'Website: {{website}}\nInstagram: {{instagram_handle}}\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
    ),
    const TemplateModel(
      id: '08_review_followup',
      order: 8,
      title: 'Delivery Check-in & Review',
      stage: 'review',
      bodyMl: 'നമസ്കാരം!\n\n'
          'താങ്കളുടെ *{{pack_summary}}* സുരക്ഷിതമായി ലഭിച്ചോ?\n\n'
          'താങ്കളുടെ വിലപ്പെട്ട അഭിപ്രായം Google Review ആയി പങ്കുവെക്കാമോ?\n\n'
          'Google Review:\n{{review_url}}\n\n'
          'Instagram:\n{{instagram_url}}\n\n'
          'നന്ദി!\n*{{brand_name}}*\n`{{tagline}}`',
      bodyEn: 'Hello!\n\n'
          'Did you receive your *{{pack_summary}}* safely?\n\n'
          'We would love to hear your feedback! Please take a moment to leave us a Google Review:\n\n'
          'Google Review:\n{{review_url}}\n\n'
          'Instagram:\n{{instagram_url}}\n\n'
          'Thank you!\n*{{brand_name}}*\n`{{tagline}}`',
      bodyManglish: 'Namaskaram!\n\n'
          'Thankalude *{{pack_summary}}* safe aayi labhicho?\n\n'
          'Thankalude vilappetta abhiprayam Google Review aayi share cheyyamo?\n\n'
          'Google Review:\n{{review_url}}\n\n'
          'Instagram:\n{{instagram_url}}\n\n'
          'Nandi!\n*{{brand_name}}*\n`{{tagline}}`',
    ),
    const TemplateModel(
      id: '09_new_inquiry',
      order: 9,
      title: 'Order: New Inquiry Greeting',
      stage: 'inquiry',
      bodyMl: '👋 നമസ്കാരം *{{customer_name}}*,\n\n'
          '*{{brand_name}}*-ലേക്ക് ബന്ധപ്പെട്ടതിന് നന്ദി!\n\n'
          '*അന്വേഷണ വിവരങ്ങൾ:*\n{{order_items}}\n\n'
          'ഓർഡർ ഉറപ്പിക്കുന്നതിനായി താഴെ പറയുന്ന വിവരങ്ങൾ അയച്ചുതരിക:\n'
          '1. Full Name\n'
          '2. Contact Number\n'
          '3. Full Delivery Address with Pincode\n\n'
          'സംശയങ്ങൾ ഉണ്ടെങ്കിൽ ഇവിടെ ചോദിക്കാവുന്നതാണ്.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyEn: '👋 Hello *{{customer_name}}*,\n\n'
          'Thank you for reaching out to *{{brand_name}}*!\n\n'
          '*Inquiry Details:*\n{{order_items}}\n\n'
          'To proceed with your order, please share:\n'
          '1. Full Name\n'
          '2. Contact Number\n'
          '3. Full Delivery Address with Pincode\n\n'
          'Feel free to reply here if you have any questions.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyManglish: '👋 Namaskaram *{{customer_name}}*,\n\n'
          '*{{brand_name}}*-lekku bandhappettathinu nandi!\n\n'
          '*Inquiry Details:*\n{{order_items}}\n\n'
          'Order confirm cheyyan dayavayi ee details share cheyyuka:\n'
          '1. Full Name\n'
          '2. Contact Number\n'
          '3. Full Delivery Address with Pincode\n\n'
          'Enthokkeyankilum doubts undengil ee chat-il chodikkam.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
    ),
    const TemplateModel(
      id: '10_order_confirmed',
      order: 10,
      title: 'Order: Confirmed & Packing',
      stage: 'confirmed',
      bodyMl: '👋 നമസ്കാരം *{{customer_name}}*,\n\n'
          '*ഓർഡർ സ്ഥിരീകരിച്ചു ({{invoice_number}})* ✅\n\n'
          '{{order_bill}}\n\n'
          'താങ്കളുടെ ഓർഡർ പാക്കിംഗ് ആരംഭിച്ചിട്ടുണ്ട്.\n'
          '{{courier_name}} വഴി ഡിസ്പാച്ച് ചെയ്ത ഉടൻ Tracking ID പങ്കുവെക്കുന്നതാണ്.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyEn: '👋 Hello *{{customer_name}}*,\n\n'
          '*Order Confirmed ({{invoice_number}})* ✅\n\n'
          '{{order_bill}}\n\n'
          'Your order is confirmed and queued for packing.\n'
          'We will share your {{courier_name}} tracking details once dispatched.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyManglish: '👋 Namaskaram *{{customer_name}}*,\n\n'
          '*Order Confirmed ({{invoice_number}})* ✅\n\n'
          '{{order_bill}}\n\n'
          'Thankalude order confirm cheythu, packing thudangiyittundu.\n'
          'Dispatch cheytha udan {{courier_name}} Tracking ID share cheyyam.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
    ),
    const TemplateModel(
      id: '11_order_delivered',
      order: 11,
      title: 'Order: Delivered Confirmation',
      stage: 'delivered',
      bodyMl: '🎉 നമസ്കാരം *{{customer_name}}*,\n\n'
          '*ഓർഡർ ഡെലിവറി ചെയ്തു ({{invoice_number}})* 📦✅\n\n'
          'താങ്കളുടെ *{{pack_summary}}* *{{courier_name}}* വഴി സുരക്ഷിതമായി ഡെലിവറി ചെയ്തിരിക്കുന്നു.\n'
          '*Tracking ID:* {{tracking_id}}\n\n'
          'ഉൽപ്പന്നം ഇഷ്ടമായെന്ന് കരുതുന്നു! വീണ്ടും ഓർഡർ ചെയ്യാനോ സഹായത്തിനോ ഈ ചാറ്റിൽ ബന്ധപ്പെടാം.\n\n'
          'Google Review:\n{{review_url}}\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyEn: '🎉 Hello *{{customer_name}}*,\n\n'
          '*Order Delivered ({{invoice_number}})* 📦✅\n\n'
          'Your *{{pack_summary}}* has been delivered via *{{courier_name}}*.\n'
          '*Tracking ID:* {{tracking_id}}\n\n'
          'We hope you enjoy it! Reply here anytime if you need help or want to reorder.\n\n'
          'Google Review:\n{{review_url}}\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyManglish: '🎉 Namaskaram *{{customer_name}}*,\n\n'
          '*Order Delivered ({{invoice_number}})* 📦✅\n\n'
          'Thankalude *{{pack_summary}}* *{{courier_name}}* vazhi deliver aayirikkunnu.\n'
          '*Tracking ID:* {{tracking_id}}\n\n'
          'Product ishtamayi ennu karuthunnu! Sahayamo reorder-o venamengil message cheyyam.\n\n'
          'Google Review:\n{{review_url}}\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
    ),
    const TemplateModel(
      id: '12_rto_notice',
      order: 12,
      title: 'Order: RTO Return Notice',
      stage: 'rto',
      bodyMl: '⚠️ നമസ്കാരം *{{customer_name}}*,\n\n'
          '*പാർസൽ തിരികെ എത്തിയ അറിയിപ്പ് (RTO) ({{invoice_number}})*\n\n'
          'താങ്കളുടെ പാർസൽ (*{{pack_summary}}*) *{{courier_name}}* വഴി ഡെലിവറി ചെയ്യാൻ കഴിയാതെ തിരികെ അയച്ചിരിക്കുകയാണ് (RTO).\n'
          '*Tracking ID:* {{tracking_id}}\n\n'
          'വീണ്ടും അയക്കുന്നതിനായി ദയവായി കൃത്യമായ വിലാസവും ലഭ്യമായ സമയവും ഇവിടെ പങ്കുവെക്കുക അല്ലെങ്കിൽ {{phone}}-ൽ വിളിക്കുക.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyEn: '⚠️ Hello *{{customer_name}}*,\n\n'
          '*Return to Origin (RTO) Update ({{invoice_number}})*\n\n'
          'Your parcel (*{{pack_summary}}*) could not be delivered via *{{courier_name}}* and has been marked as RTO (returned to us).\n'
          '*Tracking ID:* {{tracking_id}}\n\n'
          'Please reply with your updated delivery address and available time, or call {{phone}} so we can help with re-dispatch.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyManglish: '⚠️ Namaskaram *{{customer_name}}*,\n\n'
          '*Parcel Return (RTO) Update ({{invoice_number}})*\n\n'
          'Thankalude parcel (*{{pack_summary}}*) *{{courier_name}}* vazhi deliver cheyyan sadhikkathe thirichu vannirikkunnu (RTO).\n'
          '*Tracking ID:* {{tracking_id}}\n\n'
          'Re-dispatch cheyyan dayavayi correct delivery address-um available time-um share cheyyuka allenkil {{phone}} vilikkuka.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
    ),
    const TemplateModel(
      id: '13_cod_confirmed',
      order: 13,
      title: 'Order: COD Confirmation',
      stage: 'cod',
      bodyMl: '👋 നമസ്കാരം *{{customer_name}}*,\n\n'
          '*Cash on Delivery ഓർഡർ സ്ഥിരീകരിച്ചു* ✅\n\n'
          '{{order_bill}}\n\n'
          'ഓർഡർ ഡെലിവറി ലഭിക്കുമ്പോൾ തുക ക്യാഷ് ആയി നൽകാവുന്നതാണ്.\n'
          '{{courier_name}} വഴി ഡിസ്പാച്ച് ചെയ്ത ഉടൻ Tracking ID പങ്കുവെക്കുന്നതാണ്.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyEn: '👋 Hello *{{customer_name}}*,\n\n'
          '*Order Confirmed (Cash on Delivery)* ✅\n\n'
          '{{order_bill}}\n\n'
          'Please keep the total amount ready in cash at the time of delivery.\n'
          'We will share your {{courier_name}} tracking details once dispatched.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyManglish: '👋 Namaskaram *{{customer_name}}*,\n\n'
          '*Order Confirmed (Cash on Delivery)* ✅\n\n'
          '{{order_bill}}\n\n'
          'Parcel delivery samayathu thuka cash aayi kayyil karuthuka.\n'
          'Dispatch cheytha udan {{courier_name}} Tracking ID share cheyyam.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
    ),
    const TemplateModel(
      id: '14_promo_sample',
      order: 14,
      title: 'Order: Promotional Sample',
      stage: 'promotion',
      bodyMl: '👋 നമസ്കാരം *{{customer_name}}*,\n\n'
          '*പ്രൊമോഷൻ / സൗജന്യ സാംപിൾ പാർസൽ തയ്യാറാണ്* 🎁\n\n'
          '{{order_items}}\n\n'
          '• *വിഭാഗം:* പ്രൊമോഷൻ സാംപിൾ (പേയ്മെന്റ് ആവശ്യമില്ല)\n'
          '{{courier_name}} വഴി ഡിസ്പാച്ച് ചെയ്ത ഉടൻ Tracking ID പങ്കുവെക്കുന്നതാണ്.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyEn: '👋 Hello *{{customer_name}}*,\n\n'
          '*Promotional / Complimentary Parcel Confirmed* 🎁\n\n'
          '{{order_items}}\n\n'
          '• *Type:* Promotional Sample (No Payment Required)\n'
          'We will share your {{courier_name}} tracking details once dispatched.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
      bodyManglish: '👋 Namaskaram *{{customer_name}}*,\n\n'
          '*Promotional / Free Sample Parcel Confirmed* 🎁\n\n'
          '{{order_items}}\n\n'
          '• *Type:* Promotion Sample (Payment venda)\n'
          'Dispatch cheytha udan {{courier_name}} Tracking ID share cheyyam.\n\n'
          '*{{brand_name}}*\n`{{tagline}}`',
    ),
    const TemplateModel(
      id: '15_pos_receipt',
      order: 15,
      title: 'POS Bill Receipt',
      stage: 'pos_receipt',
      bodyMl: '*{{brand_name}} — ബിൽ ({{doc_number}})*\n\n'
          '{{order_bill}}\n\n'
          '{{upi_pay_link}}\n\n'
          'ഞങ്ങളെ തിരഞ്ഞെടുത്തതിന് നന്ദി!',
      bodyEn: '*{{brand_name}} — Bill Receipt ({{doc_number}})*\n\n'
          '{{order_bill}}\n\n'
          '{{upi_pay_link}}\n\n'
          'Thank you for shopping with us!',
      bodyManglish: '*{{brand_name}} — Bill ({{doc_number}})*\n\n'
          '{{order_bill}}\n\n'
          '{{upi_pay_link}}\n\n'
          'Nandi! Veendum varika.',
    ),
    const TemplateModel(
      id: '16_sale_document',
      order: 16,
      title: 'Estimate / Proforma / Challan',
      stage: 'sale_document',
      bodyMl: '*{{doc_type}} ({{doc_number}})*\n'
          'കസ്റ്റമർ: {{party_name}}\n'
          'തീയതി: {{doc_date}}\n'
          'ഉൽപ്പന്നങ്ങൾ: {{pack_summary}}\n'
          '*ആകെ തുക: {{total_amount}}*\n\n'
          '{{upi_pay_link}}\n'
          '— *{{brand_name}}*',
      bodyEn: '*{{doc_type}} ({{doc_number}})*\n'
          'Party: {{party_name}}\n'
          'Date: {{doc_date}}\n'
          'Items: {{pack_summary}}\n'
          '*Total: {{total_amount}}*\n\n'
          '{{upi_pay_link}}\n'
          '— *{{brand_name}}*',
      bodyManglish: '*{{doc_type}} ({{doc_number}})*\n'
          'Party: {{party_name}}\n'
          'Date: {{doc_date}}\n'
          'Items: {{pack_summary}}\n'
          '*Total: {{total_amount}}*\n\n'
          '{{upi_pay_link}}\n'
          '— *{{brand_name}}*',
    ),
    const TemplateModel(
      id: '17_due_reminder',
      order: 17,
      title: 'Customer Pending Due Reminder',
      stage: 'due_reminder',
      bodyMl: 'നമസ്കാരം *{{party_name}}*,\n\n'
          '*{{brand_name}}*-ൽ നിന്നുള്ള പേയ്മെന്റ് ഓർമ്മപ്പെടുത്തൽ.\n'
          'താങ്കളുടെ ബാക്കി അടയ്ക്കാനുള്ള തുക: *{{balance_due}}*\n\n'
          'സൗകര്യപ്രദമായ സമയത്ത് തുക അടയ്ക്കാൻ അഭ്യർത്ഥിക്കുന്നു.\n\n'
          '{{upi_pay_link}}\n\n'
          'നന്ദി!\n*{{brand_name}}*',
      bodyEn: 'Hello *{{party_name}}*,\n\n'
          'Gentle payment reminder from *{{brand_name}}*.\n'
          'Your outstanding balance is *{{balance_due}}*.\n\n'
          'Please remit at your earliest convenience.\n\n'
          '{{upi_pay_link}}\n\n'
          'Thank you!\n*{{brand_name}}*',
      bodyManglish: 'Namaskaram *{{party_name}}*,\n\n'
          '*{{brand_name}}*-il ninnulla payment reminder.\n'
          'Thankalude balance amount: *{{balance_due}}*\n\n'
          'Dayavayi ethrayum vegam payment cheyyuka.\n\n'
          '{{upi_pay_link}}\n\n'
          'Nandi!\n*{{brand_name}}*',
    ),
    const TemplateModel(
      id: '18_ledger_summary',
      order: 18,
      title: 'Party Ledger Balance Summary',
      stage: 'ledger_summary',
      bodyMl: '*ലെഡ്ജർ സംഗ്രഹം ({{party_name}})*\n'
          'ആകെ ബില്ല്: {{total_billed}}\n'
          'ആകെ ലഭിച്ചത്: {{total_settled}}\n'
          '*ബാക്കി തുക: {{closing_balance}}*\n\n'
          '— *{{brand_name}}*',
      bodyEn: '*LEDGER SUMMARY ({{party_name}})*\n'
          'Total Billed: {{total_billed}}\n'
          'Total Settled: {{total_settled}}\n'
          '*Closing Balance: {{closing_balance}}*\n\n'
          '— *{{brand_name}}*',
      bodyManglish: '*LEDGER SUMMARY ({{party_name}})*\n'
          'Total Billed: {{total_billed}}\n'
          'Total Settled: {{total_settled}}\n'
          '*Closing Balance: {{closing_balance}}*\n\n'
          '— *{{brand_name}}*',
    ),
    const TemplateModel(
      id: '19_purchase_order',
      order: 19,
      title: 'Supplier Purchase Order',
      stage: 'purchase_order',
      bodyMl: '*PURCHASE ORDER ({{doc_number}})*\n'
          'സ്വീകർത്താവ്: {{party_name}}\n'
          'തീയതി: {{doc_date}}\n'
          'സാധനങ്ങൾ: {{pack_summary}}\n'
          '*ആകെ തുക: {{total_amount}}*\n\n'
          '— *{{brand_name}}*',
      bodyEn: '*PURCHASE ORDER ({{doc_number}})*\n'
          'To: {{party_name}}\n'
          'Date: {{doc_date}}\n'
          'Items: {{pack_summary}}\n'
          '*Total: {{total_amount}}*\n\n'
          '— *{{brand_name}}*',
      bodyManglish: '*PURCHASE ORDER ({{doc_number}})*\n'
          'To: {{party_name}}\n'
          'Date: {{doc_date}}\n'
          'Items: {{pack_summary}}\n'
          '*Total: {{total_amount}}*\n\n'
          '— *{{brand_name}}*',
    ),
    const TemplateModel(
      id: '20_payment_voucher',
      order: 20,
      title: 'Payment Receipt / Advice Voucher',
      stage: 'payment_voucher',
      bodyMl: '*{{voucher_type}} ({{doc_number}})*\n'
          'പാർട്ടി: {{party_name}}\n'
          'തീയതി: {{doc_date}}\n'
          'രീതി: {{payment_mode}} {{reference_no}}\n'
          '*തുക: {{total_amount}}*\n'
          '{{voucher_bills}}\n'
          '— *{{brand_name}}*',
      bodyEn: '*{{voucher_type}} ({{doc_number}})*\n'
          'Party: {{party_name}}\n'
          'Date: {{doc_date}}\n'
          'Mode: {{payment_mode}} {{reference_no}}\n'
          '*Amount: {{total_amount}}*\n'
          '{{voucher_bills}}\n'
          '— *{{brand_name}}*',
      bodyManglish: '*{{voucher_type}} ({{doc_number}})*\n'
          'Party: {{party_name}}\n'
          'Date: {{doc_date}}\n'
          'Mode: {{payment_mode}} {{reference_no}}\n'
          '*Amount: {{total_amount}}*\n'
          '{{voucher_bills}}\n'
          '— *{{brand_name}}*',
    ),
    const TemplateModel(
      id: '21_staff_payslip',
      order: 21,
      title: 'Staff Salary Payslip',
      stage: 'staff_payslip',
      bodyMl: '*{{brand_name}} — ശമ്പള സ്ലിപ്പ് ({{month_key}})*\n'
          'സ്റ്റാഫ്: {{party_name}}\n'
          '{{salary_breakdown}}\n'
          '*ആകെ നൽകിയത്: {{net_payable}}*\n'
          'സ്റ്റാറ്റസ്: {{payment_status}}',
      bodyEn: '*{{brand_name}} — Salary Payslip ({{month_key}})*\n'
          'Staff: {{party_name}}\n'
          '{{salary_breakdown}}\n'
          '*Net Paid: {{net_payable}}*\n'
          'Status: {{payment_status}}',
      bodyManglish: '*{{brand_name}} — Salary Payslip ({{month_key}})*\n'
          'Staff: {{party_name}}\n'
          '{{salary_breakdown}}\n'
          '*Net Paid: {{net_payable}}*\n'
          'Status: {{payment_status}}',
    ),
  ];
}
