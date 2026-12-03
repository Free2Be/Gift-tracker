# 🎄 Gift Tracker

An Android app (Flutter) for keeping Christmas organized: who each gift is
**for**, who it's **from** (Santa, Mom & Dad, Grandma…), what it cost, where
it's hidden, and **which wrapping paper it goes in**.

## Features

- **Gifts** – name, photos, price, store, barcode, brand, hiding spot,
  stocking-stuffer flag, tracking number, return-by date, notes.
- **Status pipeline** – Idea → Ordered → Shipped → Received → Wrapped →
  Under the tree → Opened. Ideas form a separate **wish list**.
- **Barcode scanning** – scan a UPC with the camera; the product name, brand,
  picture and typical price are filled in (UPCitemdb, then Open Products
  Facts / Open Food Facts). Scanning something already in the list tells you
  who it's for and **which paper to use**.
- **Share a link from any store** – in Amazon, Walmart, Target, Chrome or any
  other app tap **Share → Gift Tracker** (or copy a link and tap the 🔗
  button). The app reads the product name, picture, price, brand and store
  from the page and opens a new wish-list gift with the link saved. When the
  page has several pictures you can tap the one you want. If a store blocks
  the app (Amazon often does), it asks the free link-preview service
  [Microlink](https://microlink.io), which is sent the product link, and for
  Amazon it also tries the product's picture by its product number. The name
  falls back to the shared text or the link.
- **Gifts for more than one kid** – pick several kids (or **Everyone**) under
  "For". A shared gift counts as a gift for each of them, with the price
  split evenly in their totals and budgets (the overall total counts it once).
  Shared gifts get their own group in the list.
- **Wrapping paper per giver** – every giver gets a paper (with a photo,
  ribbon and tag style), so Santa's gifts never match Mom's. Any gift can
  override it. The **Wrapping** tab is a checklist of everything that's
  arrived but isn't wrapped, grouped by paper. Mark papers as *running low*.
- **Totals** – spending per person, per giver and overall; per-person
  **budgets** with progress bars; a "fairness" bar per kid, split by giver
  color, with a warning when gift counts get uneven.
- **Compare kids** – a side-by-side table (one column per kid): gifts, spent,
  budget left, average per gift, stocking stuffers, wrapped, ideas, and how
  many came from each giver. Highest is bold, lowest is shaded. People like
  teachers can be left out of the comparison.
- **Shared between phones** – create a household and type its 6-letter
  code on the other phone. Changes sync both ways and work offline.
- **PIN / fingerprint lock** – locks again after 30 seconds in the background.
- **Christmas morning mode** – check off gifts as they're opened, then track
  thank-you notes.
- **Years** – people, givers and papers carry over; past years stay viewable
  ("what did we get him in 2025?"). January–February still count as the
  previous Christmas.

## Getting the APK

GitHub Actions builds the app on every push (`.github/workflows/build-apk.yml`).

- **Builds from `main`** are published as the
  [**latest** release](../../releases/tag/latest). On your phone, open that
  page, download `gift-tracker.apk`, and open it. Android will ask you to allow
  installs from your browser the first time.
- **Builds from other branches**: open the run under the **Actions** tab and
  download the `gift-tracker-apk` artifact (a zip containing the APK).

## Turning on sharing (Firebase, free)

Sharing uses Google Firebase on the free **Spark** plan. Photos are stored in
the database itself (compressed), so you don't need Cloud Storage or a paid
plan. Without these steps the app still works, but everything stays on the phone.

1. Go to <https://console.firebase.google.com> → **Add project** (Google
   Analytics isn't needed).
2. **Build → Authentication → Get started → Sign-in method → Anonymous →
   Enable.**
3. **Build → Firestore Database → Create database** (production mode, any
   location). Open the **Rules** tab, replace everything with the contents
   of [`firestore.rules`](firestore.rules), and click **Publish**.
4. **Project settings (gear) → Your apps → Android icon**. Package name:
   `com.free2be.gift_tracker`. Register it and download `google-services.json`.
   You don't need to add it to the project.
5. Pull these four values out of `google-services.json`:

   | Value | Where in google-services.json |
   |---|---|
   | `FIREBASE_API_KEY` | `client[0].api_key[0].current_key` |
   | `FIREBASE_APP_ID` | `client[0].client_info.mobilesdk_app_id` |
   | `FIREBASE_SENDER_ID` | `project_info.project_number` |
   | `FIREBASE_PROJECT_ID` | `project_info.project_id` |

6. In GitHub: **Settings → Secrets and variables → Actions → New repository
   secret**. Name it `FIREBASE_CONFIG`, with this value:

   ```json
   {
     "FIREBASE_API_KEY": "AIza...",
     "FIREBASE_APP_ID": "1:1234567890:android:abc123",
     "FIREBASE_SENDER_ID": "1234567890",
     "FIREBASE_PROJECT_ID": "my-gift-tracker"
   }
   ```

7. Re-run the build (**Actions → Build APK → Run workflow**) and install the
   new APK on both phones.
8. Phone 1: **Settings → Sharing → Create a shared household**. Anything
   already on that phone can be copied in. Phone 2: **Settings → Sharing →
   Join with a code**.

### Signing key

Android only installs an update over an existing app when both builds were
signed with the same key. For testing, a key is **committed to this
repository** (`android/app/testing-release.jks`, password in
`android/key.properties`), so every build is signed the same way and updates
install over each other.

⚠️ The repository is public, so anyone can read that key. Before any real
release, make a new key and keep it out of git:

```sh
keytool -genkeypair -v -keystore release.jks -alias gifttracker \
  -keyalg RSA -keysize 2048 -validity 10000
base64 -w0 release.jks   # copy the output
```

Then add repository secrets `KEYSTORE_BASE64` (the base64 text) and
`KEYSTORE_PASSWORD` (the password, used for both store and key), and delete
the testing key files. When those secrets exist, the build uses them instead
of the testing key. Switching keys means uninstalling the app once.

## Developing

```sh
flutter pub get
flutter test
flutter run --dart-define-from-file=firebase_config.json   # file optional
```

Code layout:

| Path | What |
|---|---|
| `lib/models/` | Person, Giver, Paper, Gift, statuses |
| `lib/data/` | Storage: `LocalRepository` (JSON file on the phone) and `FirestoreRepository` (shared) |
| `lib/state/` | `AppState` (what screens read and write) and `YearStats` (totals) |
| `lib/services/` | UPC lookup, store-link import, share receiver, household create/join, PIN lock, tracking links |
| `lib/screens/` | UI |
