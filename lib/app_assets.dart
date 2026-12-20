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
  static const loadingAnim = 'images/loading_anim2.json';
  static const signupAnim = 'images/signup_anim.json';

  // ---- currency symbols (SVG) ----
  static const saudiRiyalSymbol = 'images/saudi_riyal_symbol.svg';
  static const omanRiyalSymbol = 'images/oman_riyal_symbol.svg';
  static const uaeDirhamSymbol = 'images/uae_dirham_symbol.svg';

  // ---- images ----
  static const atm = 'images/atm.png';
  static const atm1 = 'images/atm_1.png';
  static const barcode = 'images/barcode.png';
  static const bill = 'images/bill.png';
  static const budget = 'images/budget.png';
  static const cashOnDelivery = 'images/cash-on-delivery.png';
  static const cashier = 'images/cashier.png';
  static const cashier1 = 'images/cashier_1.png';
  static const dataTransfer = 'images/data-transfer.png';
  static const diagram = 'images/diagram.png';
  static const directMarketing = 'images/direct-marketing.png';
  static const documentation = 'images/documentation.png';
  static const earning = 'images/earning.png';
  static const economy = 'images/economy.png';
  static const facebook = 'images/facebook.png';
  static const financ = 'images/financ.png';
  static const house = 'images/house.png';
  static const instagram = 'images/instagram.png';
  static const invoice = 'images/invoice.png';
  static const invoiceReturned = 'images/invoiceReturned.png';
  static const invoices = 'images/invoices.png';
  static const logo = 'images/logo.png';
  static const logoForeground = 'images/logo_foreground.png';
  static const maintenance = 'images/maintenance.png';
  static const manager = 'images/manager.png';
  static const mobile = 'images/mobile.png';
  static const new = 'images/new.png';
  static const nullImage = 'images/null_image.png';
  static const onboard1 = 'images/onboard1.png';
  static const onboard3 = 'images/onboard3.png';
  static const onboard4 = 'images/onboard4.png';
  static const onboard7 = 'images/onboard7.gif';
  static const onboard8 = 'images/onboard8.png';
  static const onboard9 = 'images/onboard9.jpg';
  static const order = 'images/order.png';
  static const orderAlt = 'images/order_.png';
  static const pay = 'images/pay.png';
  static const people = 'images/people.png';
  static const peopleBig = 'images/people_big.png';
  static const priceTag = 'images/price-tag.png';
  static const printer = 'images/printer.png';
  static const purchasing = 'images/purchasing.png';
  static const quantity = 'images/quantity.png';
  static const rajhi = 'images/rajhi.png';
  static const renting = 'images/renting.png';
  static const safe = 'images/safe.png';
  static const safetyBox = 'images/safety-box.png';
  static const saleRe = 'images/sale_re.png';
  static const settingLines = 'images/setting-lines.png';
  static const sewing = 'images/sewing.png';
  static const sms = 'images/sms.png';
  static const store = 'images/store.png';
  static const storeBig = 'images/store_big.png';
  static const supplier = 'images/supplier.png';
  static const supplierBig = 'images/supplier_big.png';
  static const whatsapp = 'images/whatsapp.png';
  static const windowsLogo = 'images/windows_logo.png';
  static const withdrawal = 'images/withdrawal.png';
  static const youtube = 'images/youtube.png';

  // ---- fonts: UI families (declared in pubspec.yaml) ----
  static const fontAlmarai = 'Almarai';
  static const fontExpo = 'Expo';
  static const fontTajawal = 'Tajawal';
  static const fontHacen = 'Hacen-Tunisia';
  static const fontNoto = 'NotoSansArabic';
  static const fontIbmPlex = 'IBMPlexSansArabic';

  // ---- fonts: PDF only. These files are read as bytes by PdfFontService ----
  static const pdfCairoRegular = 'fonts/Cairo-Regular.ttf';
  static const pdfCairoBold = 'fonts/Cairo-Bold.ttf';
  static const pdfExpo = 'fonts/Expo-Regular-Pdf.ttf';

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
    'images/atm.png',
    'images/atm_1.png',
    'images/barcode.png',
    'images/bill.png',
    'images/budget.png',
    'images/cash-on-delivery.png',
    'images/cashier.png',
    'images/cashier_1.png',
    'images/data-transfer.png',
    'images/diagram.png',
    'images/direct-marketing.png',
    'images/documentation.png',
    'images/earning.png',
    'images/economy.png',
    'images/facebook.png',
    'images/financ.png',
    'images/house.png',
    'images/instagram.png',
    'images/invoice.png',
    'images/invoiceReturned.png',
    'images/invoices.png',
    'images/loading_anim2.json',
    'images/logo.png',
    'images/logo_foreground.png',
    'images/maintenance.png',
    'images/manager.png',
    'images/mobile.png',
    'images/new.png',
    'images/null_image.png',
    'images/oman_riyal_symbol.svg',
    'images/onboard1.png',
    'images/onboard3.png',
    'images/onboard4.png',
    'images/onboard7.gif',
    'images/onboard8.png',
    'images/onboard9.jpg',
    'images/order.png',
    'images/order_.png',
    'images/pay.png',
    'images/people.png',
    'images/people_big.png',
    'images/price-tag.png',
    'images/printer.png',
    'images/purchasing.png',
    'images/quantity.png',
    'images/rajhi.png',
    'images/renting.png',
    'images/safe.png',
    'images/safety-box.png',
    'images/sale_re.png',
    'images/saudi_riyal_symbol.svg',
    'images/setting-lines.png',
    'images/sewing.png',
    'images/signup_anim.json',
    'images/sms.png',
    'images/store.png',
    'images/store_big.png',
    'images/supplier.png',
    'images/supplier_big.png',
    'images/uae_dirham_symbol.svg',
    'images/whatsapp.png',
    'images/windows_logo.png',
    'images/withdrawal.png',
    'images/youtube.png',
  ];

  static const expectedFonts = <String>[
    'fonts/Cairo-Bold.ttf',
    'fonts/Cairo-Regular.ttf',
    'fonts/Expo-Regular-Pdf.ttf',
    'fonts/Expo.ttf',
    'fonts/Hacen-Tunisia-Bold.ttf',
    'fonts/Hacen-Tunisia.ttf',
    'fonts/IBMPlexSansArabic-Bold.ttf',
    'fonts/IBMPlexSansArabic.ttf',
    'fonts/MaterialIcons-Regular.otf',
    'fonts/NotoSansArabic-Bold.ttf',
    'fonts/NotoSansArabic.ttf',
    'fonts/Tajawal-Bold-Fixed.ttf',
    'fonts/Tajawal-Regular-Fixed.ttf',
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
