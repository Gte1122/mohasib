# Findings from المحاسب_الماليdha1.8.4.apk

| Item | Value |
|---|---|
| Package / version | `com.finacc.financial_accountant` 1.8.4 (code 103), minSdk 23, target 34 |
| Framework | Flutter, release AOT build (`libapp.so`); Dart source is not recoverable, only strings/symbols |
| Local DB | SQLite via `sqflite` (schema in `schema.txt`, recovered verbatim from string pool) |
| Cloud | Firebase Auth/Firestore/Messaging, Google Sign-In, Google Drive backup |
| Monetisation | Play Billing subscription (yearly / lifetime), operation cap before subscribing, Play "pairip" licence check |
| Hardware | Bluetooth/USB/Sunmi thermal printers (58/80 mm), camera barcode scan, fingerprint lock |
| Output | PDF (A4, 58 mm receipts, barcode labels), Excel import, SMS/WhatsApp notifications |
| Font / UI | Hacen-Tunisia Arabic font, RTL, onboarding + login/sign-up screens |

## Modules (from the 208 `package:financial_accountant/...` source paths)
sale_screen, buy_screens (invoices + returns + daily lists) · product_screens (categories, companies,
units, storages, combos, stocktaking, price update, Excel import, stock transfer) · clients/suppliers
(balances, instalment-late report, statements) · money_box (boxes, transfers, traffic reports) ·
employee (salary, advances, absence) · servicing (maintenance/tailoring/rental) · expenses ·
reports (client/supplier/product movement, profits, tax return) · settings (currency, tax, printer,
invoice numbering, barcode, year close, SMS) · backup_restore (Google Drive).

## Business rules recovered from tables and strings
* Invoice rows carry `type` (cash/credit), `returnedinvoice`, `prepayment`, `discount`, `tax`, `isIncTax`, `profit`, `payMeth` (cash/card/bank transfer).
* Client/supplier ledgers hold `onHim` / `forHim` with a running total; instalments add `isInst`, `paidInstAmount`.
* Up to three currencies per account (`totalremainOne/Tow/Three`) and per-product secondary price.
* Product movement table (`product_traffic`) logs every in/out with storage name.

## Not copied on purpose
Original code cannot be recovered from AOT, and this rebuild deliberately omits the Firebase
configuration, Play licence check and subscription gate; the UI, logic and assets are written fresh.
