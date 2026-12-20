# دليل الأصول (Assets)

المسارات والأسماء كما رُفعت تماماً: `assets/` و`fonts/` و`images/` في جذر المشروع. لا تكتب المسارات يدوياً، استعمل `lib/app_assets.dart`.

## 1. الطبقات الموحدة
| الملف | مهمته |
|---|---|
| `lib/app_assets.dart` | `AppAssets`: كل المسارات كثوابت. `AppAssetCheck`: فحص الحزمة في تشغيل التطوير |
| `lib/sound_service.dart` | `SoundService`: يشغّل الأصوات الستة، مع كتم، ولا يُظهر خطأ التشغيل للمستخدم |
| `lib/app_feedback.dart` | `AppFeedback`: بطاقة نتيجة (حركة Lottie + رسالة + الصوت المناسب) |
| `lib/app_theme.dart` | `AppTheme`: خط الواجهة المختار (Almarai افتراضياً) + صف اختياره في إعدادات النظام |
| `lib/pdf_fonts.dart` | `PdfFontService`: خطوط مستندات PDF (Cairo ثم Expo-Pdf احتياطياً) |
| `lib/currency_mark.dart` | `CurrencyMark`: رموز SVG للعملات التي لها رمز |

## 2. متى يُستعمل كل ملف
### الأصوات
| الملف | الحدث | أين رُبط |
|---|---|---|
| `assets/beep.wav` | قراءة باركود، أو إضافة صنف إلى فاتورة | `screen_on.dart` (`beep()`) و`scanner.dart` |
| `assets/downloaded.mp3` | نجاح تجهيز النسخة الاحتياطية للمشاركة | `backup_screen.dart` |
| `assets/download_fail.mp3` | فشل تجهيز النسخة الاحتياطية | `backup_screen.dart` |
| `assets/uploaded.mp3` | نجاح استعادة نسخة أو استيراد أصناف من Excel | `backup_screen.dart` و`import_screen.dart` |
| `assets/upload_fail.mp3` | فشل الاستعادة أو الاستيراد | نفس الملفين |
| `assets/error_soft_block.wav` | رفض بلا خطأ: لا صلاحية، رمز موظف خاطئ، تغييب موظف سجّل حضوره | `blockToast()` في `widgets.dart` |

الكتم: «كتم أصوات التطبيق» في إعدادات النظام (`soundMuted`).

### الحركات (Lottie)
| الملف | الاستعمال |
|---|---|
| `assets/success_anim.json` | نجاح العمليات في `AppFeedback.success` |
| `assets/fail_anim.json` | فشلها في `AppFeedback.failure` |
| `images/loading_anim2.json` | جاهز للتحميل الطويل، غير مربوط بعد (`AppAssets.loadingAnim`) |
| `images/signup_anim.json` | جاهز لشاشة التعريف، غير مربوط بعد (`AppAssets.signupAnim`) |

### الخطوط
| العائلة | الفئة | الاستعمال |
|---|---|---|
| `Almarai` | واجهة (الأصلية) | الافتراضي |
| `Tajawal` و`Hacen-Tunisia` و`NotoSansArabic` و`IBMPlexSansArabic` و`Expo` | واجهة | تُختار من إعدادات النظام، وتُطبَّق بعد إعادة التشغيل |
| `Cairo-Pdf` (`Cairo-Regular`, `Cairo-Bold`) | PDF فقط | النص الأساسي في كل تقارير PDF |
| `Expo-Pdf` | PDF فقط | خط احتياطي لرموز لا يحويها Cairo |
| `MaterialIcons` و`cupertino_icons` | أيقونات النظام | تأتي تلقائياً، ولا تُعرَّف في pubspec |

### الصور ورموز العملات
| الملفات | الاستعمال |
|---|---|
| `invoices` `order` `store` `people` `supplier` `economy` `safe` `budget` `manager` `diagram` `setting-lines` `data-transfer` | بلاطات الرئيسية الاثنتا عشرة، بالترتيب نفسه (`AppAssets.tileImages`) |
| `house.png` | نافذة إجمالي رأس المال |
| `withdrawal.png` | بطاقة تسجيل مصروف جديد |
| `saudi_riyal_symbol.svg` و`oman_riyal_symbol.svg` و`uae_dirham_symbol.svg` | رمز العملة في شارات الصناديق (`CurrencyMark`) |
| بقية الصور (`atm` `barcode` `bill` `printer` `pay` `maintenance` `logo` ... ) | معرّفة في `AppAssets`، وتنتظر مواضعها |
| `onboard*` و`facebook` و`instagram` و`whatsapp` و`youtube` | معرّفة، ولا توجد شاشة تعريف أو روابط اجتماعية في التطبيق بعد |

### أصول الحزم (`packages/`)
لا تُنسخ يدوياً؛ تأتي مع الحزمة عند إضافتها. لم أُضف أياً من هذه الحزم لأن التطبيق لا يستعملها:
`fl_country_code_picker` (أعلام)، `flex_color_picker`، `flutter_local_notifications_web`، `thermal_printer`، `wakelock_plus`، `win_ble` (ويندوز فقط).

## 3. تنبيهات (لم يُحذف شيء)
1. **`onboard2` و`onboard5` و`onboard6` غير موجودة** في الحزمة. ثم إن `onboard1.png` هو نفسه `financ.png` بايتاً بايتاً (627KB).
2. **الحجم:** `images/` وحدها 5.2MB، منها نحو 3.3MB لصور `onboard*` و`logo.png` وهي غير مستعملة. إن أردت تخفيف التطبيق فاستبدل في `pubspec.yaml` سطر `- images/` بقائمة الملفات المستعملة.
3. **Lottie:**
   - مكتبة `lottie` لا تنفّذ الـ Expressions، وفي `success_anim.json` تعبيران وفي `fail_anim.json` ثمانية. المشهد يعمل بالأشكال والمفاتيح، لكن قد تختلف بعض الحركات الدقيقة عن معاينة After Effects.
   - كل طبقات `success_anim.json` الأربع (128×128 عند 24fps ومدتها 48 إطاراً) تنتهي بعد نهاية المشهد، وهذا لا يضرّ لأن المشغّل يتوقف عند نهاية المشهد.
4. **`درهم`:** رُبط برمز الدرهم الإماراتي. إن كان في حساباتك درهم مغربي فسمِّه باسم مختلف.
5. **المنصات:** الصوت عبر `audioplayers` يعمل على الجوال والويب وويندوز. وعلى الويب يحتاج المتصفح لنقرة من المستخدم قبل أول صوت.

## 4. خطة التحقق بعد الرفع
1. فك `assets-overlay.zip` في جذر المشروع **قبل** تطبيق الدفعة، ثم `flutter pub get`.
2. `flutter test`: يتأكد `test/assets_test.dart` أن كل ملف في `AppAssets` موجود وأن pubspec يعرّف الخطوط.
3. شغّل تطبيق debug وراقب سطر `Missing assets:` في السجل، ويجب ألا يظهر.
4. امسح باركوداً وأضف صنفاً (صوت beep)، ثم جرّب «كتم الأصوات».
5. خذ نسخة احتياطية ثم استعدها: بطاقة نجاح وصوت، ثم اختر ملفاً فاسداً: بطاقة فشل وصوت.
6. افتح أي تقرير PDF بلا إنترنت: يجب أن يظهر العربي متصلاً وبلا مربعات.
7. بدّل «خط التطبيق» وأعد التشغيل، وافحص الأرقام والعربي في الفواتير.
8. افتح الرئيسية والصناديق: صور البلاطات ورمز الريال السعودي (إن وُجد صندوق بعملة سعودية).
