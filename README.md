# Rasid (रसिद)

**Photograph a bill. Rasid reads it on your phone and shows where your money goes.**

Rasid is a private Android app for tracking spending in Nepal. You take a photo of a paper receipt, or share a Fonepay, eSewa, Khalti, IME Pay or bank-app screenshot to it. Optical character recognition (OCR) runs on the phone and reads the text. Rule-based parsers turn it into a record, and an analytics engine turns the records into a report. There is no account, no server and no internet permission.

<p>
  <img src="screenshots/report-1.png" width="23%" alt="Report: hero total, pace line and month-end projection">
  <img src="screenshots/report-2.png" width="23%" alt="Report: where the money went">
  <img src="screenshots/report-3.png" width="23%" alt="Report: when and who">
  <img src="screenshots/report-dark.png" width="23%" alt="Report in dark mode">
</p>
<p>
  <img src="screenshots/bill-detail.png" width="23%" alt="Bill detail with the text the phone read">
  <img src="screenshots/check.png" width="23%" alt="Check queue for bills Rasid is unsure about">
  <img src="screenshots/share-sheet.png" width="23%" alt="Add bill to Rasid in the Android share sheet">
  <img src="screenshots/icon.png" width="23%" alt="App icon in the launcher">
</p>

*Screenshots use invented demo data.*

---

## OCR is the core

Everything in Rasid starts with reading an image of a bill correctly. Most of the engineering effort went here, not into charts.

### On-device text recognition
- **Google ML Kit text recognition**, running entirely on the phone. Both the **Latin** and the **Devanagari** models are bundled in the APK, so nothing is downloaded and no network is used. Bills in English, in Nepali, or mixed are read.
- **Both scripts run on every image** and the results are merged. Where the two disagree on an ASCII numeric field (an amount, an account tail), the Latin reading is preferred, and OCR digit confusions are repaired (`O98` to `098`, Devanagari zeros read as `०.००`, `l`/`1`, `S`/`5`).
- Android's Share sheet, the camera and the gallery are all entry points. Several images can be imported at once. Identical images are skipped by hash, and a repeat transaction reference is flagged as a duplicate.

### Reading tables, not just lines
Payment confirmation screens are two-column tables: labels on the left, values on the right. ML Kit returns each column as its own block, so a plain line-by-line reader sees all the labels and then all the values. Values also wrap onto several lines while their label sits in the middle.

Rasid's row builder pairs each label with its value **by geometry**: it clusters lines into a label column and a value column, groups wrapped lines into one value, and joins two-line labels. A title that lands inside the label column is tolerated. The result is shown in the app as `Label: value` lines, with the phone's raw reading kept below it so you can always see what was actually read.

### From text to a record
Deterministic parsers, one per kind of document, turn the rows into a typed record (amount in paisa, date, shop or person, reference, direction, status):

| Kind | Examples |
|---|---|
| Retail receipt | supermarket and local shop bills, VAT lines, totals |
| Wallet payment | Fonepay QR, eSewa, Khalti, IME Pay |
| Bank transfer | mobile-banking confirmations, including the table layout above |
| Utility bill | electricity, telephone, internet |
| Generic | anything else, always sent to review |

- **Cross-checks, not trust.** An amount is checked against the amount in words, line items against the total, VAT against the subtotal. A mismatch lowers confidence and sends the bill to review.
- **Direction.** Your own names, phone numbers, wallet ids and account tails (set once, stored only on the phone) decide whether you paid or received. With no profile, direction is unknown and the bill goes to review.
- **Failed and pending payments** are recognised, including negated wording such as "not successful", and are not counted as spending.
- **A wrong answer given confidently is treated as worse than asking.** Every record has a confidence and the reasons behind it. Anything below the threshold waits in the **Check** queue until you confirm it, and is not counted in the report before that.
- **Nepal specifics:** NPR in `Rs`, `NPR`, `रू` and `/-` forms; lakh grouping (`1,50,000`) and Western grouping; Devanagari numerals; AD and Bikram Sambat dates.

### Categories that fill themselves in
Category is decided in this order: your own learned rules, then keywords in the remarks, then keywords in the merchant name, then a built-in shop list, then source heuristics. The food vocabulary understands Nepali usage: `khaja`, `momo`, `chiya`, `nasta`, `sekuwa`, `thakali`, `samosa`, `bakery`, `cafe` and more, plus Devanagari spellings (खाजा, मोमो, चिया). Matching is word-boundary based (`barbershop` is not `bar`). Ambiguous words give a flagged suggestion, never a silent guess. When you correct a bill, Rasid learns the rule and can apply it to your earlier bills.

---

## Analytics engine

The report is computed on the phone from your confirmed records with plain SQL and Dart, no model and no network. It is the first screen of the app.

- **Period selector:** week, month, 3 months, year or a custom range, always compared with the same days of the previous period, not a full previous period against a part-way one.
- **Hero card:** total spent, change versus the previous period, a **pace line** against last period, and a **month-end projection**.
- **Insight lines in plain language**, written by rules, for example "Transport up 120% on last month". Each chart card carries one line saying what to notice, and no card repeats another's sentence.
- **Breakdowns:** a donut you can group by category, shop or payment source, with tap-to-drill into the filtered bills; ranked category bars with change versus the previous period; the biggest changes.
- **When and how often:** day-by-day stacked bars with a running-total toggle, a calendar heatmap of daily totals, a weekday pattern, and time of day (shown only when enough bills carry a real time).
- **Who:** top payees with sparklines, the biggest single bills, and **regular payments** detected from repeating payee and similar amount.
- **Money in and out:** income versus spending and a savings rate (shown only when income exists), a daily average, and a month-by-month view.
- **Unusual spending** is flagged with outlier rules.
- **Honest about thin data:** cards without enough data are hidden, not shown empty. Every chart has a screen-reader summary, and charts use labels as well as colour.

Where the code lives: `lib/domain/report.dart`, `breakdowns.dart`, `insights.dart`, `outliers.dart`, `summary.dart`, `lib/data/report_queries.dart`, and `lib/ui/report/`.

---

## Privacy

- No account, no server, no sync, no analytics, no crash reporter.
- The **release** build has no `INTERNET` or `ACCESS_NETWORK_STATE` permission; they are removed on purpose in `android/app/src/main/AndroidManifest.xml`. The code under `lib/` contains no network package and does not log bill text. (A debug build adds `INTERNET` through Flutter's hot-reload template, so install a release build.)
- Photos and records live in the app's private storage. Android cloud backup is **off**.
- App lock uses the phone's own screen lock, with no PIN of its own. A setting hides Rasid in recent apps and from screenshots.
- The only copy that leaves the app is a backup you make yourself: one file named `...UNENCRYPTED.db`. It is not encrypted, so keep it somewhere private.

## Build and install

Requirements: Flutter 3.47 (Dart 3.13), the Android SDK, a phone with USB debugging on.

```bash
flutter pub get
flutter test
flutter build apk --release --split-per-abi --target-platform android-arm64
adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

The release build is signed with the debug key. Replace it with your own key before distributing, and note that a build signed with a different key cannot update an installed one.

To put Rasid at the top of the Share sheet, Android decides the order and apps cannot force it. Rasid publishes an "Add bill to Rasid" sharing shortcut, and the app shows the steps to pin it (press and hold, Pin; on Samsung, Edit, Favourites).

## Measuring accuracy

Accuracy on real bills is **not measured in this repository.** `dart run tool/eval.dart` runs invented fixtures and prints `SYNTHETIC PIPELINE CHECK - NOT ACCURACY`. The fixtures are written from the same rules they test, so this checks plumbing, not reading ability.

To measure it on your own bills: add about 10 to 50 real bills, correct what is wrong, tap **Looks right, and keep it as a labelled example**, then use Settings to export the labelled examples (a personal, unencrypted file) and run:

```bash
dart run tool/eval.dart --labels path/to/labels
dart run tool/eval.dart --labels path/to/labels --calibrate   # needs 50+ labels
```

The headline number is the **wrong-while-sure rate**, reported with a 95% upper bound, because a wrong silent answer is worse than a question.

## Limits

- No handwriting. Rotated, crumpled or faded thermal receipts read badly. QR code contents are not decoded, only the text around them.
- Wallet and bank layouts were written from exported receipts and a few screenshots. Other banks' tables, and failed or pending screens, are untested. Expect more bills in Check at first.
- Sharing was verified from the Files app on an Android 15 emulator, and from a real phone's share sheet only in part. Other senders and OEM share sheets vary.
- Android only. One person, one phone.

## Stack

Flutter and Dart, Google ML Kit text recognition (Latin and Devanagari), sqflite for local storage, fl_chart and custom painters for charts, Manrope and Noto Sans Devanagari bundled fonts (SIL OFL), a small Kotlin layer for share intake and the sharing shortcut. About 700 tests cover parsing, categorising, storage, the report queries and the screens.
