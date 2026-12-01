# فواتير القدس — Quds Invoices (`sqlite_plus` + `quds_reports`)

A bilingual (**Arabic RTL & English LTR**, Light/Dark Material 3) offline-first Flutter **Invoices, Inventory & Business Reports** app written **100% in Quds** (`lib/*.quds`), integrating two real `pub.dev` packages directly:

- **`sqlite_plus: ^0.1.14`** (`lib/src/store.quds`): Persistent local SQLite database (`products`, `invoices`, `invoice_items`) with parameterized CRUD queries, live SQL aggregations (`SUM`, `COUNT`, `GROUP BY`), search/status filters, automatic stock decrements, and binary image persistence via `path_provider`.
- **`quds_reports: ^1.5.1`** (`lib/src/reports.quds` + `lib/src/preview_painter.quds`):
  - Embedded `Cairo.ttf` Arabic font via `ReportFontRegistry.registerBytes`
  - Live grammatical Arabic amount-in-words via `ArabicTafqeet.amount(..., 'SAR')`
  - **3 live band reports** generated straight from SQLite data:
    1. **Tax Invoice** (Arabic RTL & English LTR, QR Code, 15% VAT, striped items table, Arabic Tafqeet)
    2. **Sales Analytics Dashboard** (KPI cards, Bar Chart + Donut Chart by category, invoices table)
    3. **Inventory Valuation Report** (Horizontal Bar Chart of stock value + full SKU table)
  - Interactive **A4 Paper Preview** rendered directly in Quds (`ReportPagePainter` over `ReportDocumentLayout`) + 1-tap export to **PDF (`.pdf`)**, **Excel (`.xlsx`)**, and **Word (`.docx`)**.

## Build & Run

```sh
cd examples/flutter_app/quds_invoices
flutter pub get
quds run -d android
# Build arm64-v8a release APK:
quds build apk --release --target-platform android-arm64
```
