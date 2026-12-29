import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle, AssetManifest;

// Every bundled asset by its exact path. Use these constants, never string literals.
// Paths match the uploaded asset pack (assets/, fonts/, images/); see docs/assets_guide.md.

class AppAssets {
  AppAssets._();

  // ---- sounds (assets/). audioplayers' AssetSource adds the «assets/» prefix itself ----
  static const beep = 'assets/beep.wav';
  static const downloadFail = 'assets/download_fail.mp3';
  static const downloaded = 'assets/downloaded.mp3';
  static const errorSoftBlock = 'assets/error_soft_block.wav';
  static const uploadFail = 'assets/upload_fail.mp3';
  static const uploaded = 'assets/uploaded.mp3';

  // ---- Lottie ----
  static const successAnim = 'assets/success_anim.json';
  static const failAnim = 'assets/fail_anim.json';
  static const loadingAnim = 'assets/images/loading_anim2.json';
  static const signupAnim = 'assets/images/signup_anim.json';

  // ---- currency symbols (SVG) ----
  static const saudiRiyalSymbol = 'assets/images/saudi_riyal_symbol.svg';
  static const omanRiyalSymbol = 'assets/images/oman_riyal_symbol.svg';
  static const uaeDirhamSymbol = 'assets/images/uae_dirham_symbol.svg';

  // ---- images ----
  static const atm = 'assets/images/atm.png';
  static const atm1 = 'assets/images/atm_1.png';
  static const barcode = 'assets/images/barcode.png';
  static const bill = 'assets/images/bill.png';
  static const budget = 'assets/images/budget.png';
  static const cashOnDelivery = 'assets/images/cash-on-delivery.png';
  static const cashier = 'assets/images/cashier.png';
  static const cashier1 = 'assets/images/cashier_1.png';
  static const dataTransfer = 'assets/images/data-transfer.png';
  static const diagram = 'assets/images/diagram.png';
  static const directMarketing = 'assets/images/direct-marketing.png';
  static const documentation = 'assets/images/documentation.png';
  static const earning = 'assets/images/earning.png';
  static const economy = 'assets/images/economy.png';
  static const facebook = 'assets/images/facebook.png';
  static const financ = 'assets/images/financ.png';
  static const house = 'assets/images/house.png';
  static const instagram = 'assets/images/instagram.png';
  static const invoice = 'assets/images/invoice.png';
  static const invoiceReturned = 'assets/images/invoiceReturned.png';
  static const invoices = 'assets/images/invoices.png';
  static const logo = 'assets/images/logo.png';
  static const logoForeground = 'assets/images/logo_foreground.png';
  static const maintenance = 'assets/images/maintenance.png';
  static const manager = 'assets/images/manager.png';
  static const mobile = 'assets/images/mobile.png';
  static const newIcon = 'assets/images/new.png';
  static const nullImage = 'assets/images/null_image.png';
  static const onboard1 = 'assets/images/onboard1.png';
  static const onboard3 = 'assets/images/onboard3.png';
  static const onboard4 = 'assets/images/onboard4.png';
  static const onboard7 = 'assets/images/onboard7.gif';
  static const onboard8 = 'assets/images/onboard8.png';
  static const onboard9 = 'assets/images/onboard9.jpg';
  static const order = 'assets/images/order.png';
  static const orderAlt = 'assets/images/order_.png';
  static const pay = 'assets/images/pay.png';
  static const people = 'assets/images/people.png';
  static const peopleBig = 'assets/images/people_big.png';
  static const priceTag = 'assets/images/price-tag.png';
  static const printer = 'assets/images/printer.png';
  static const purchasing = 'assets/images/purchasing.png';
  static const quantity = 'assets/images/quantity.png';
  static const rajhi = 'assets/images/rajhi.png';
  static const renting = 'assets/images/renting.png';
  static const safe = 'assets/images/safe.png';
  static const safetyBox = 'assets/images/safety-box.png';
  static const saleRe = 'assets/images/sale_re.png';
  static const settingLines = 'assets/images/setting-lines.png';
  static const sewing = 'assets/images/sewing.png';
  static const sms = 'assets/images/sms.png';
  static const store = 'assets/images/store.png';
  static const storeBig = 'assets/images/store_big.png';
  static const supplier = 'assets/images/supplier.png';
  static const supplierBig = 'assets/images/supplier_big.png';
  static const whatsapp = 'assets/images/whatsapp.png';
  static const windowsLogo = 'assets/images/windows_logo.png';
  static const withdrawal = 'assets/images/withdrawal.png';
  static const youtube = 'assets/images/youtube.png';

  // ---- fonts: UI families (declared in pubspec.yaml) ----
  static const fontAlmarai = 'Almarai';
  static const fontExpo = 'Expo';
  static const fontTajawal = 'Tajawal';
  static const fontHacen = 'Hacen-Tunisia';
  static const fontNoto = 'NotoSansArabic';
  static const fontIbmPlex = 'IBMPlexSansArabic';

  // ---- fonts: PDF only. These files are read as bytes by PdfFontService ----
  static const pdfCairoRegular = 'assets/fonts/Cairo-Regular.ttf';
  static const pdfCairoBold = 'assets/fonts/Cairo-Bold.ttf';
  static const pdfExpo = 'assets/fonts/Expo-Regular-Pdf.ttf';

  /// The image drawn on each home tile and on the screens that show the same subject.
  static const tileImages = <String, String>{
    'فاتورة مبيعات': invoices,
    'فاتورة مشتريات': order,
    'المخزن': store,
    'العملاء': people,
    'الموردين': supplier,
    'حركة الشركة': economy,
    'الصندوق': safe,
    'المصروفات': budget,
    'الموظفين': manager,
    'الصيانة': maintenance,
    'التأجير': renting,
    'الخياطة': sewing,
    'التقارير': diagram,
    'الإعدادات': settingLines,
    'تخزين البيانات': dataTransfer,
    'رأس المال': house,
    'مصروف': withdrawal,
  };

  /// Every file the app expects in the bundle; checked by [AppAssetCheck] in debug runs.
  static const expected = <String>[
    'assets/beep.wav',
    'assets/download_fail.mp3',
    'assets/downloaded.mp3',
    'assets/error_soft_block.wav',
    'assets/fail_anim.json',
    'assets/success_anim.json',
    'assets/upload_fail.mp3',
    'assets/uploaded.mp3',
    'assets/images/atm.png',
    'assets/images/atm_1.png',
    'assets/images/barcode.png',
    'assets/images/bill.png',
    'assets/images/budget.png',
    'assets/images/cash-on-delivery.png',
    'assets/images/cashier.png',
    'assets/images/cashier_1.png',
    'assets/images/data-transfer.png',
    'assets/images/diagram.png',
    'assets/images/direct-marketing.png',
    'assets/images/documentation.png',
    'assets/images/earning.png',
    'assets/images/economy.png',
    'assets/images/facebook.png',
    'assets/images/financ.png',
    'assets/images/house.png',
    'assets/images/instagram.png',
    'assets/images/invoice.png',
    'assets/images/invoiceReturned.png',
    'assets/images/invoices.png',
    'assets/images/loading_anim2.json',
    'assets/images/logo.png',
    'assets/images/logo_foreground.png',
    'assets/images/maintenance.png',
    'assets/images/manager.png',
    'assets/images/mobile.png',
    'assets/images/new.png',
    'assets/images/null_image.png',
    'assets/images/oman_riyal_symbol.svg',
    'assets/images/onboard1.png',
    'assets/images/onboard3.png',
    'assets/images/onboard4.png',
    'assets/images/onboard7.gif',
    'assets/images/onboard8.png',
    'assets/images/onboard9.jpg',
    'assets/images/order.png',
    'assets/images/order_.png',
    'assets/images/pay.png',
    'assets/images/people.png',
    'assets/images/people_big.png',
    'assets/images/price-tag.png',
    'assets/images/printer.png',
    'assets/images/purchasing.png',
    'assets/images/quantity.png',
    'assets/images/rajhi.png',
    'assets/images/renting.png',
    'assets/images/safe.png',
    'assets/images/safety-box.png',
    'assets/images/sale_re.png',
    'assets/images/saudi_riyal_symbol.svg',
    'assets/images/setting-lines.png',
    'assets/images/sewing.png',
    'assets/images/signup_anim.json',
    'assets/images/sms.png',
    'assets/images/store.png',
    'assets/images/store_big.png',
    'assets/images/supplier.png',
    'assets/images/supplier_big.png',
    'assets/images/uae_dirham_symbol.svg',
    'assets/images/whatsapp.png',
    'assets/images/windows_logo.png',
    'assets/images/withdrawal.png',
    'assets/images/youtube.png',
  ];

  static const expectedFonts = <String>[
    'assets/fonts/Cairo-Bold.ttf',
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Expo-Regular-Pdf.ttf',
    'assets/fonts/Expo.ttf',
    'assets/fonts/Hacen-Tunisia-Bold.ttf',
    'assets/fonts/Hacen-Tunisia.ttf',
    'assets/fonts/IBMPlexSansArabic-Bold.ttf',
    'assets/fonts/IBMPlexSansArabic.ttf',
    'assets/fonts/MaterialIcons-Regular.otf',
    'assets/fonts/NotoSansArabic-Bold.ttf',
    'assets/fonts/NotoSansArabic.ttf',
    'assets/fonts/Tajawal-Bold-Fixed.ttf',
    'assets/fonts/Tajawal-Regular-Fixed.ttf',
  ];
}

/// Checks the real bundle in debug runs: listed assets and the font families of FontManifest.json.
class AppAssetCheck {
  AppAssetCheck._();

  static const declaredFamilies = ['Almarai', 'Tajawal', 'Hacen-Tunisia', 'NotoSansArabic', 'IBMPlexSansArabic', 'Expo', 'Cairo-Pdf', 'Expo-Pdf'];

  static Future<List<String>> missing() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final have = manifest.listAssets().toSet();
    final out = <String>[for (final a in AppAssets.expected) if (!have.contains(a)) a];
    final fonts = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    final families = {for (final f in fonts) (f as Map)['family'] as String};
    out.addAll([for (final f in declaredFamilies) if (!families.contains(f)) 'font family $f']);
    return out;
  }
}
