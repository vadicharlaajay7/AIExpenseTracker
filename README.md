# AIExpenseTracker

An iOS 17+ SwiftUI app that turns a photo of a receipt into structured expense data. Text is read **on the device**, personal data is **masked before anything leaves the phone**, and the Gemini API key lives **only on a Cloudflare Worker**, never in the app. History is stored locally with SwiftData.

<!-- Add 3-4 screenshots to docs/ (Scan, result card, History, Dashboard) and link them here. -->

## Highlights

- **Private by design:** Apple Vision OCR runs on the device; phone numbers, e-mails, card numbers, Aadhaar, PAN and UPI IDs are masked before any network call.
- **No API key in the app:** a Cloudflare Worker holds the key, validates every request, and rate-limits clients.
- **Fast:** a real receipt was extracted end to end in **2.79 s**, or **1.72 s** with `gemini-3.5-flash-lite` (one receipt, one device; not a benchmark).
- **A real tracker, not a demo:** editable fields, line items, searchable history, charts, CSV export, duplicate detection, optional Face ID lock.
- **Tested:** 97 XCTest unit tests and 26 Worker tests.

## How it works

```mermaid
flowchart LR
  subgraph iPhone
    A[Camera or Photos] --> B[Vision OCR]
    B --> C[PII masking]
    C --> D[Scanner ViewModel]
    D --> E[Review and edit]
    E --> F[(SwiftData history)]
    F --> G[History, Dashboard, CSV]
  end
  C -- masked text only --> W[Cloudflare Worker]
  W -- adds the API key server-side --> H[Gemini API]
  H --> W
  W --> D
```

1. **Capture** with the VisionKit document camera (up to 3 pages stitched into one image) or the photo picker.
2. **Read on device** with Apple Vision. Only this text is used by default.
3. **Mask personal data** locally with regular expressions (`PIIRedactor`).
4. **Extract** merchant, date, total, tax, currency, category, subscription flag and line items. Gemini is forced to return schema-constrained JSON via the Worker.
5. **Review:** every field is editable, and a wrong line item can be swiped away. Invalid data (for example tax above total) cannot be saved.
6. **Save** to SwiftData. If a matching receipt already exists, the app warns first.

## Features

| Area | What you get |
|---|---|
| Capture | VisionKit camera with edge detection, multi-page stitching, Photos picker |
| Extraction | Schema-constrained Gemini JSON, line items, model fallback, retry with backoff and `Retry-After` |
| Editing | Validated draft (`Decimal` money, 3-letter currency, tax <= total), line-item removal |
| History | SwiftData, monthly sections, search, category filter, swipe to delete, thumbnails |
| Dashboard | Category donut, last-6-months bars, recurring-charges list (Swift Charts) |
| Export | CSV via `ShareLink`, UTF-8 BOM for Excel, spreadsheet-formula injection neutralised |
| Duplicates | Warns before saving a receipt that matches one in History; "Possible duplicate" badge in History |
| Security | Optional Face ID / Touch ID / passcode lock, app-switcher cover, Delete All History |

## Privacy and security

**What leaves the device:** only OCR text with these values masked: e-mail, UPI ID, card numbers (any 13-19 digit run and masked forms like `**** 1234`), Aadhaar, PAN, phone numbers. They become `[EMAIL]`, `[CARD]`, `[PHONE]` and so on.

**What is not masked:** names, addresses, merchant names, item names and amounts. The AI needs the last three to do its job. Don't scan receipts you would not want a third-party AI service to process.

| Protection | How |
|---|---|
| No secrets in the app | Gemini key stored as a Cloudflare secret; the app only knows the Worker URL (not a secret) |
| Worker allow-list | Only `POST /v1beta/models/<allowed model>:generateContent`; body limited to one `contents` entry (text and/or one JPEG/PNG) plus an allow-listed `generationConfig`; `maxOutputTokens` <= 1024; no tools, system instructions or file references |
| Abuse limits | Body <= 1.5 MB, 10 requests/minute per IP, 25 s upstream timeout |
| No server-side logging of receipts | The Worker never logs request bodies |
| Photos need consent | A photo cannot be masked, so it is sent only if the user taps "Send photo this once" or enables it in Settings |
| Local data | History, thumbnails and line items stay in SwiftData on the device; no account, no analytics, no sync |
| App lock | `LocalAuthentication` (`deviceOwnerAuthentication`); locks on background; turning it off needs authentication |
| CSV safety | Cells starting with `=`, `+`, `-`, `@` are prefixed so they cannot execute in Excel or Sheets |

The in-app **Privacy Notice** (Settings) states the same in plain language.

## Architecture

```
AIExpenseTracker/
├── App/                      App entry, SwiftData container
├── AIExpenseTracker/
│   ├── Models/               ExpenseReceipt, ExpenseDraft, SavedExpense (@Model), LineItem,
│   │                         ExpenseAnalytics, CSVExport, DuplicateDetector, ImageStitcher, Gemini request types
│   ├── Network/              AIExpenseService (OCR, masking, retries, model fallback), ExpenseExtracting protocol
│   ├── Privacy/              PIIRedactor, AppLockManager, AIPrivacySettings
│   ├── ViewModels/           ExpenseScannerViewModel (cancellation, save, duplicate outcome)
│   └── Views/                Scan, History, Dashboard, Edit, Settings, Privacy Notice, lock screens
├── AIExpenseTrackerTests/    XCTest suites
└── worker/                   Cloudflare Worker (JavaScript) + Node tests
```

**Design decisions**

- **MVVM with a protocol seam.** `ExpenseExtracting` lets the ViewModel be tested with a mock service: loading, cancellation, errors, saving.
- **Pure logic where numbers matter.** Chart data, CSV, validation, redaction and duplicate rules are pure functions over plain values, so they are tested without SwiftData or SwiftUI.
- **`Decimal` for money, `Double` only for chart display.**
- **Mask more than needed.** Any 13-19 digit run is masked without a Luhn check: a masked barcode costs nothing, a leaked card number costs a lot.
- **Duplicate rule is explainable:** same currency and exact total, dates at most 1 day apart, similar merchant name (normalised, edit-distance based). A monthly subscription is not a duplicate, and the user can always "Save Anyway".
- **Worker validates the shape, not just the key.** A `ProxyContractTests` test fails the build if the app starts sending a field the Worker would reject.

## Testing

| Suite | Count |
|---|---|
| XCTest unit tests (parsing, validation, SwiftData store, analytics, CSV, redaction, line items, app lock, privacy settings, proxy contract, duplicate detection) | 97 |
| Worker tests (Node built-in test runner; validation, rate limiting, key never leaked, error mapping) | 26 |

Run them:

```bash
# iOS: Product > Test (Cmd+U) in Xcode
# Worker (no Cloudflare account needed)
cd worker && node --test
```

## Getting started

**Requirements:** Xcode 15+, iOS 17+, Node.js (current LTS), a free Cloudflare account, a Google AI Studio API key.

1. **Deploy the Worker**
   ```bash
   cd worker
   npm install
   npx wrangler login
   npx wrangler deploy                     # note the workers.dev URL it prints
   npx wrangler secret put GEMINI_API_KEY  # paste your key (hidden input)
   ```
2. **Configure the app:** set `AppConfig.proxyBaseURL` to your Worker URL.
3. **Add Info keys** (target > Info): `NSCameraUsageDescription` and `NSFaceIDUsageDescription`.
4. **Run** on a device. The simulator has no document camera, but the Photos flow and Face ID simulation work.

Models are allow-listed in `worker/wrangler.toml` and tried in order by `AIExpenseService`.

## Known limitations

- **The Worker does not authenticate the app.** Anyone who finds the Worker URL can call it within the limits above. Apple App Attest verification would close this; it requires a paid Apple Developer Program account and a physical device, so it is not implemented yet.
- Rate limiting is per client IP and per Cloudflare location (approximate; mobile carriers share IPs).
- No currency conversion: the dashboard shows one currency at a time.
- "Recurring" assumes every charge repeats monthly; there is no frequency detection yet.
- Line items are not reconciled against the total, and very long receipts (about 35-40+ items) may exceed the output-token cap.
- On-device OCR reads some scripts worse (for example Telugu or Hindi receipts); those fall back to the photo-consent prompt.
- The app lock gates the UI; it is not additional encryption of the database.
- Not security-audited. The privacy notice describes the app's behaviour, not legal compliance. Check Google's current terms for how Gemini API prompts are handled on your plan.

## Roadmap

- App Attest verification in the Worker
- Frequency detection for recurring charges (monthly vs yearly)
- Line-item reconciliation and per-item analytics
- Optional iCloud sync

## Built in stages

| Stage | Focus |
|---|---|
| P0 | Review and hardening: key handling, speed (OCR first, HTTP/3 fix, thinking level), UI, first tests |
| P1 | Editable validated fields, SwiftData history |
| P2 | Swift Charts dashboard, recurring list, CSV export |
| P3a | Cloudflare Worker proxy, API key removed from the app |
| P3b | Document camera, line items, on-device PII masking, app lock, privacy notice |
| P4 | Duplicate detection |

## License

Add a license of your choice (for example MIT) before making the repository public.
