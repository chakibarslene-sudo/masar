# Dourak – دورك
Barber appointment booking for Algeria. Flutter + Firebase (Auth, Firestore, Storage, FCM) + Google Maps.
UI languages: Darija, Arabic (RTL), French. Currency DZD. Phones validated as +213 (05/06/07…).

> **Status:** written without access to the Flutter/Android toolchain, so it has **not been compiled or run yet**.
> Expect to fix a few small compile/Gradle issues on the first build; send me the log and I'll iterate.

## What is implemented
| Area | Where |
|---|---|
| Phone login (SMS OTP), role choice customer/barber | `lib/screens/auth.dart` |
| Splash (animated barber pole), onboarding + language picker | `lib/screens/start.dart` |
| Browse shops: search, nearest (GPS), top rated, cheapest, open today, < 1000 DA | `customer/customer_shell.dart` |
| Shop page: photos, services, hours, map, directions, call, reviews | `customer/shop_details.dart` |
| Booking: barber → service → 30 days strip → **realtime** slot grid → atomic booking | `customer/booking.dart`, `data/db.dart` |
| Confirmation, my appointments, cancel, reschedule, rating | `customer/*` |
| Reminder 1 h before (local notification, works offline) | `data/notifications.dart` |
| Barber: dashboard day/week/month, accept/reject, done/no-show, customers list | `barber/barber_shell.dart` |
| Barber: working hours, breaks, days off, unavailable periods | `barber/schedule.dart` |
| Barber: shop profile, GPS location, photos, services, several barbers, auto-accept | `barber/shop_settings.dart` |
| Dark/light theme, Cairo font, offline Firestore cache | `core/theme.dart`, `main.dart` |
| Security rules (Firestore + Storage), indexes | `firestore.rules`, `storage.rules`, `firestore.indexes.json` |
| Optional push via Cloud Functions (needs Blaze plan) | `functions/index.js` |
| Slot logic unit tests | `test/slots_test.dart` |

Home and "shop list" are one screen. Customer "search by availability" is approximated by *open today*; real free slots are shown on the booking screen.

## 1. Firebase setup (≈15 min)
1. https://console.firebase.google.com → **Add project** (Spark plan is enough to start).
2. **Add app → Android.** Package name: `dz.dourak.dourak`. Add these fingerprints (they belong to `ci/debug.keystore`, which the build uses so they never change):
   - SHA-1 `C3:09:CE:AE:58:B6:0B:A6:CB:E5:D4:C8:29:A9:EA:B6:78:15:67:8B`
   - SHA-256 `59:11:AF:8A:AF:D1:4F:A7:1E:01:E0:D3:B0:66:FE:B8:95:D5:2F:73:68:62:D0:AD:FC:92:27:6D:FE:ED:5F:E7`

   Download **google-services.json** and put it in `config/google-services.json`.
3. **Authentication → Sign-in method → Phone → Enable.** Then *Settings → SMS region policy*: allow **Algeria (DZ)**. For testing, add *test phone numbers* (free, no SMS). Real SMS volume may require the Blaze plan – check current Firebase pricing.
4. **Firestore Database → Create** (production mode, a European region). Open *Rules* and paste `firestore.rules`; open *Indexes* and add the one in `firestore.indexes.json` (or run `firebase deploy --only firestore,storage` with the Firebase CLI). *If Firebase says "Cloud Firestore already has an index required", click its link once.*
5. **Storage → Get started**, paste `storage.rules`. (If your project requires Blaze for Storage, the app still works – shops just show the placeholder instead of photos.)
6. **Google Maps (optional):** Google Cloud Console → enable *Maps SDK for Android* → create an API key restricted to the package + SHA-1 above. Needs a billing account. Without it the small map is blank, but the **Directions** button (opens the Google Maps app) still works.
7. **Push (optional):** `cd functions && npm i && firebase deploy --only functions` (Blaze plan). Not required – local notifications cover reminders and new-booking alerts while the app is running.

## 2. Build the APK – no Flutter install needed (GitHub Actions)
1. Create a GitHub repo and push this folder (including `config/google-services.json`).
2. Optional: repo → *Settings → Secrets → Actions* → add `MAPS_API_KEY`.
3. *Actions → Build APK → Run workflow*. After ~8 min download the **dourak-apk** artifact → `app-release.apk` → install on a phone.

## 3. Build locally instead
```bash
# Flutter 3.27.4, JDK 17, Android SDK
cp ci/debug.keystore ~/.android/debug.keystore          # keeps the SHA fingerprints valid
cp lib/main.dart /tmp/ && cp pubspec.yaml /tmp/
flutter create --org dz.dourak --project-name dourak --platforms android .
cp /tmp/main.dart lib/ && cp /tmp/pubspec.yaml .         # flutter create must not replace these
cp config/google-services.json android/app/
MAPS_API_KEY=your_key python3 tool/patch_android.py      # Firebase plugin, permissions, Maps key, desugaring
flutter pub get && dart run flutter_launcher_icons
flutter build apk --release                              # build/app/outputs/flutter-apk/app-release.apk
```

## 4. Data model
```
users/{uid}                 name, phone, role(customer|barber), lang, fcmToken, photoUrl
shops/{ownerUid}            name, description, phone, address, city, lat, lng, photos[], hours{1..7:{closed,open,close}},
                            breaks[], daysOff[], blocks[{date,start,end}], slotStep, autoAccept, ratingSum, ratingCount,
                            minPrice, isActive
  services/{id}             name, price (DZD), duration (15–120 min)
  staff/{id}                name
  reviews/{appointmentId}   customerId, customerName, rating 1–5, comment
appointments/{id}           shopId, ownerId, staffId, customerId, serviceId, price, date 'yyyy-MM-dd', startMin, endMin,
                            step, cells, startAt, status(pending|confirmed|rejected|cancelled|completed|no_show), reviewed
slotLocks/{staffId_date_startMin}   appointmentId, shopId, staffId, date, startMin   ← one doc per occupied 30-min cell
```

## 5. How double booking is prevented
Booking runs in **one Firestore transaction**: read every lock id the service needs (a 60-min cut at 14:30 = cells 14:30 and 15:00),
abort with `SlotTakenException` if any exists, otherwise write the appointment and its locks. The slot grid listens to
`slotLocks` in realtime, so a booked slot turns grey on every phone immediately. The **security rules enforce it server-side**:
a lock can only be created if it does not exist, its id must equal `staffId_date_startMin`, and an appointment is only accepted if all
its locks are created in the same batch. Price and duration are checked against the service document. Cancel/reject delete the locks in the same batch.

## 6. Before real launch
- Run the rules in the **Firebase Emulator / Rules Playground** and test two phones booking the same slot (I could not run them).
- Rules do not check opening hours (the client does). For hard guarantees add a Cloud Function that validates bookings.
- Barbers must press **Done** after a visit; only then can the customer rate.
- Shops are loaded as one list (max 100) and sorted on the phone. For thousands of shops add a geohash/wilaya query.
- Appointment times use the phone's clock; Algeria is UTC+1 all year.
- Debug keystore is fine for direct installs; for Google Play create your own upload key.
- Bundle the Cairo font in `assets/fonts` (and set `GoogleFonts.config.allowRuntimeFetching = false`) to avoid the first-run font download.
