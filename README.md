# المحاسب المالي — clean-room rebuild

A Flutter / SQLite rebuild of the POS + accounting app found in `المحاسب_الماليdha1.8.4.apk`
(package `com.finacc.financial_accountant`, v1.8.4). It re-implements the functionality recovered
from analysing the APK; it contains none of the original's code, assets, Firebase keys or
licence/billing logic. See `docs/REVERSE_ENGINEERING.md` for what was found.

## Build the APK
No Flutter SDK is needed locally: push this folder to a GitHub repo and run the **Build APK**
workflow (Actions tab). The APK appears as the `mohasib-apk` artifact.
Local: `flutter create . --platforms=android --org app.rebuild --project-name mohasib && flutter build apk --release`
(add `<uses-permission android:name="android.permission.INTERNET"/>` to the main manifest).

## Implemented
Sales / purchases / both kinds of returns (stock, client-supplier balances, cash box and product
movement all updated in one DB transaction) · cash and credit · discount · optional tax ·
products (barcode, 3 prices, low-stock alert, services) · clients & suppliers with ledger and
receipt / payment vouchers · multiple cash boxes + transfers · expenses · employees (advances,
absence, due salary) · reports (sales, purchases, profit, tax return, balances, capital, top items,
low stock) · A4 invoice PDF (share/print) · backup / restore of the database file.

## Not yet rebuilt (present in the original)
Secondary currencies & exchange rates, instalments, units/combos/serial numbers/batches, multiple
storage transfers & stocktaking, rental/tailoring/maintenance modules, thermal 58/80 mm printing,
barcode generation & scanning, Excel import, Google Drive backup, SMS/notifications, biometric
lock, year-end closing, Firebase login & Play subscription.
