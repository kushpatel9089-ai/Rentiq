# Rentiq Platform — Flutter Marketplace + FastAPI Backend + Admin Panel

Rentiq is a full-stack multi-role rental marketplace (**Renter**, **Provider**, and **Admin Panel**) powered by Firebase (`rentiq-8220f`) and a Python FastAPI service on Render.

---

## Architecture Overview

1. **Flutter Mobile App (`lib/`)**
   - Uses Firebase Core (`firebase_core`), Firebase Auth (`firebase_auth`), Cloud Firestore (`cloud_firestore` with `CACHE_SIZE_UNLIMITED` offline persistence), Firebase Cloud Messaging (`firebase_messaging`), App Check (`firebase_app_check`), Google Sign-In (`google_sign_in`), and Cloudinary Free Tier image uploads proxied securely through the Render API (`/api/v1/storage/*`) so the entire app stays on the **Firebase Free (Spark) Plan**.
   - Normal catalog/chat/wishlist/notification/booking reads stream directly from Firestore under `firestore.rules`.
   - All security-critical and transactional workflows call the Render Backend API (`/api/v1/*`) with Firebase ID tokens (`Authorization: Bearer <idToken>`) and cold-start retry/backoff handling (`30s` timeout + `1.5s`/`3.5s` retries).
2. **Render Backend API (`backend/`)**
   - Python FastAPI (`backend/app/main.py`) using Firebase Admin SDK.
   - Enforces ID token verification (`verify_user_token`), role checks (`require_roles`), security headers, CORS restrictions, and `slowapi` rate limiting.
   - Handles OTP dispatch/verification, transactional availability/pricing booking creation, Razorpay order verification & HMAC webhook settlement, escrow release, provider wallets/withdrawals, sequential invoice counters, KYC signed URLs, notifications & FCM multicast, and admin CMS operations.
3. **Web Admin Panel (`frontend/`)**
   - Static HTML/CSS/ES-modules dashboard hosted via Firebase Hosting (`firebase.json`).
   - Manages Users & Customer Aadhaar KYC queue, Providers & GSTIN KYC, Product Approval queue, Carousel Banners, Flash Sales & Top Value Deals, Withdrawals queue, Support Tickets & Chat Moderation, FAQs CMS, Public Runtime Config (`app_config/public`), Promos, and Targeted Push Notifications.

---

## Firestore Schema

- `users/{uid}` (+ `addresses/{addressId}`, `payment_methods/{methodId}`): User profile, `role`, `kycStatus`, masked `aadhaarLast4`, private `kycPaths`, `notificationPrefs`, `fcmTokens`.
- `providers/{uid}`: Storefront details, `businessName`, `ownerName`, `email`, `gstin`, `category`, `kycStatus`, `pickupZone`, `serviceRadiusKm`, `sameDayHandoff`, `bankAccount` (`bankName`, `holderName`, `accountLast4`, `ifscCode`, `upiId`), `rating`, `reviewCount`, `controls`.
- `categories/{categoryId}`: Catalog & registration categories (`name`, `iconKey`, `imageUrl`, `maxDailyRate`, `kycLevel`, `status`, `sortOrder`).
- `products/{productId}`: Listings (`providerId`, `categoryId`, `categoryName`, `pricePerDay`, `pricePerWeek`, `pricePerMonth`, `depositAmount`, `stock`, `available`, `instantBooking`, `images`, `imageUrl`, `searchKeywords`, `blockedDates`, `bookedDates`, `status`, `rating`, `bookingCount`, `isFlashSale`, `isTopValueDeal`).
- `bookings/{bookingId}`: Order metadata, pricing breakdown, `stage`, `timeline`, `trackingSteps`, `handoverOtpCode`, `handoverChecklist`, `returnCondition`, `returnPhotos`, `damageDeduction`, `hasReviewed`.
- `invoices/{bookingId}`: Immutable sequential invoices (`INV-YYYY-NNNN`).
- `reviews/{reviewId}`: Renter reviews (`productId`, `providerId`, `bookingId`, `userId`, `rating`, `comment`, `tags`, `status`).
- `wishlists/{uid}`: Realtime wishlist `{ uid, productIds, updatedAt }`.
- `banners/{bannerId}`: Home carousel banners (`title`, `subtitle`, `imageUrl`, `categoryId`, `productId`, `sortOrder`, `active`).
- `sales/{saleId}`: Flash sale & top-value deal campaigns (`type`, `productIds`, `discountPercent`, `badgeLabel`, `endsAt`, `active`).
- `notifications/{notifId}`: Per-recipient notifications (`recipientUid`, `targetRole`, `category`, `title`, `body`, `targetRoute`, `read`, `dismissed`, `createdAt`).
- `chats/{chatId}` (+ `messages/{msgId}`): Participant-scoped realtime conversations (`participants`, `lastMessage`, `lastMessageAt`, `unreadCounts`, `isReported`, `moderationStatus`).
- `wallets/{providerId}` (+ `ledger/{entryId}`): Provider earnings (`availableBalance`, `totalEarned`, `thisMonthEarnings`, `pendingBalance`, `totalWithdrawn`).
- `withdrawals/{withdrawalId}`: Payout requests (`transactionId`, `providerId`, `amount`, `destination`, `status`, `utrNumber`, `failureReason`, `estimatedArrival`).
- `faqs/{faqId}`, `support_tickets/{ticketId}`, `promos/{promoId}`, `disputes/{disputeId}`, `otp_requests/{email}` (server-only), `counters/{docId}` (server-only), `app_config/public`, `settings/global`.

---

## Key Render API Endpoints (`/api/v1`)

| Method | Path | Auth | Purpose |
| --- | --- | --- | --- |
| `GET` | `/health` | Public | Health check & config status (`FIREBASE`, `SMTP/Resend`, `Razorpay`) |
| `POST` | `/auth/send-otp` | Public (rate-limited) | Hash & email 5-digit OTP via Resend/Gmail SMTP |
| `POST` | `/auth/verify-otp` | Public | Verify OTP + return Firebase custom token |
| `POST` | `/auth/session` | User Bearer | Sync profile & FCM token after Google/Firebase sign-in |
| `POST` | `/auth/logout` | User Bearer | Revoke FCM token & clear session |
| `POST` | `/users/fcm-token` | User Bearer | Register device FCM push token |
| `POST` | `/kyc/submit` | User Bearer | Save masked `aadhaarLast4` + private `kyc/{uid}/...` paths |
| `GET` | `/admin/kyc/{uid}/docs` | `kyc_officer` | Short-lived signed URLs for Aadhaar front & selfie |
| `PATCH` | `/admin/kyc/{uid}` | `kyc_officer` | Approve/reject User or Provider KYC & push alert |
| `POST` | `/provider/products` | Provider | Create listing (`pending_review` unless auto-approve) |
| `PATCH` | `/provider/products/{id}` | Provider owner | Update photos, availability, or blocked dates |
| `PATCH` | `/admin/products/{id}/approve` | Admin | Approve or reject provider product listing |
| `PATCH` | `/providers/me` | Provider owner | Update business details, GSTIN, bank/UPI, pickup zone, avatar |
| `POST` | `/bookings/quote` | User Bearer | Compute authoritative rental quote + GST + promo |
| `POST` | `/bookings` | User Bearer | Transactional booking + double-booking check + invoice |
| `PATCH` | `/bookings/{id}/status` | Renter / Provider | Confirm, decline, handover OTP check, complete return & settle wallet |
| `POST` | `/payments/create-order` | User Bearer | Create Razorpay order for booking payable |
| `POST` | `/payments/verify` | User Bearer | Verify Razorpay HMAC signature |
| `POST` | `/payments/webhook` | Razorpay Signature | Server webhook confirmation |
| `GET` | `/invoices/{bookingId}` | Renter / Provider / Admin | Fetch sequential rental invoice |
| `POST` | `/reviews` | Renter | Submit verified review after return |
| `POST` | `/withdrawals` | Provider | Transactional withdrawal request above `minWithdrawalAmount` |
| `GET/PATCH` | `/admin/withdrawals` | `finance_ops` | List/process withdrawals; auto-refunds wallet if marked `failed` |
| `POST` | `/chats/start` | Participant | Create or retrieve `chats/{id}` |
| `POST` | `/chats/{id}/report` | Participant | Flag conversation for admin moderation |
| `POST` | `/support-tickets` | User Bearer | Submit customer/provider support ticket |
| `GET/PATCH` | `/admin/support-tickets` | `support_lead` | View/reply to tickets with push notification |
| `GET/PATCH` | `/admin/chats` | `support_lead` | Moderate reported chats |
| `GET/POST/PATCH/DELETE` | `/admin/banners`, `/admin/sales`, `/admin/faqs` | Admin | Manage dashboard banners, sales countdowns & Help FAQs |
| `PATCH` | `/admin/app-config` | `super_admin` | Update `app_config/public` (helpline, withdrawal limit, legal text) |
| `POST` | `/notifications/send` | Admin | Send targeted cohort or user FCM notification |

---

## Local Development & Testing

### 1. Run Backend API Locally
```powershell
cd backend
.\run_local.ps1
```
Run backend tests:
```powershell
cd backend
.\.venv\Scripts\python.exe -m pytest -v
```

### 2. Run One-Time Firestore Seed (`backend/tools/seed.js`)
```powershell
cd backend\tools
npm install
$env:FIREBASE_SERVICE_ACCOUNT_PATH="C:\path\to\rentiq-service-account.json"
node seed.js
```

### 3. Run Flutter App (`dev` vs `prod` via `--dart-define`)
Production live mode (`APP_ENV=prod` -> `https://rentlux-admin-api.onrender.com/api/v1`):
```powershell
flutter run --dart-define=APP_ENV=prod --dart-define=RENTIQ_API_BASE_URL=https://rentlux-admin-api.onrender.com/api/v1
```
Dev / Secondary Firebase Project mode (`APP_ENV=dev`):
```powershell
flutter run --dart-define=APP_ENV=dev --dart-define=RENTIQ_API_BASE_URL=http://10.0.2.2:8000/api/v1 --dart-define=FIREBASE_PROJECT_ID=rentiq-dev --dart-define=FIREBASE_API_KEY=... --dart-define=FIREBASE_APP_ID=... --dart-define=FIREBASE_MESSAGING_SENDER_ID=...
```
Local emulator mode:
```powershell
firebase emulators:start --only auth,firestore
flutter run --dart-define=USE_FIREBASE_EMULATOR=true --dart-define=EMULATOR_HOST=10.0.2.2 --dart-define=RENTIQ_API_BASE_URL=http://10.0.2.2:8000/api/v1
```

### 4. Flutter Static Analysis, Tests, Web & Android Release Builds
```powershell
flutter analyze
flutter test -r expanded
flutter build web --release --dart-define=APP_ENV=prod
$env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
flutter build apk --release --dart-define=APP_ENV=prod
flutter build appbundle --release --dart-define=APP_ENV=prod
```

### 5. Security Rules Unit Tests (Requires `firebase-tools`)
```powershell
firebase emulators:exec --only firestore "npx mocha backend/tests/security_rules.test.mjs"
```

---

## Free Hosting & Distribution (Phase 6)

1. **Render Free Backend (`https://rentlux-admin-api.onrender.com`)**:
   - Free Render Web Services sleep after ~15 minutes of inactivity (`30-60s` first cold wake). The Flutter app and Admin Panel automatically show wake feedback and retry with backoff.
   - *(Optional free keep-alive)* Set up a free monitor on **UptimeRobot** (`uptimerobot.com`) pinging `GET https://rentlux-admin-api.onrender.com/health` every 14 minutes.
   - Verify `/health` reports `"firebase_configured": true`, `"cloudinary_configured": true`, and `"mail_configured": true`.
2. **Firebase Hosting (Free Spark Plan — Dual Sites)**:
   - **Admin Panel (`admin` target):** `https://rentiq-8220f.web.app` (`frontend/`)
   - **Flutter Web App (`app` target):** `https://rentiq-app-8220f.web.app` (`build/web/`)
   ```powershell
   flutter build web --release
   firebase deploy --only hosting,firestore:rules,firestore:indexes --project=rentiq-8220f
   ```
   - Add `rentiq-app-8220f.web.app` and `rentiq-app-8220f.firebaseapp.com` under **Firebase Console → Authentication → Settings → Authorized domains** and Render `CORS_ORIGINS`.
3. **Android Keystore, Firebase App Distribution (Free) & Google Play**:
   - Generate a release keystore once (keep outside git):
     ```powershell
     & 'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe' -genkey -v -keystore android\rentiq-release.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias rentiq
     ```
   - Copy [android/key.properties.example](android/key.properties.example) to `android/key.properties` with your passwords (`key.properties` and `*.jks` are gitignored).
   - Distribute APK to testers for free using **Firebase App Distribution** (enable App Distribution in Firebase Console and create a tester group named `testers`):
     ```powershell
     firebase appdistribution:distribute build\app\outputs\flutter-apk\app-release.apk --app 1:8627158144:android:8c11e99c63d60fd1427a65 --groups testers --release-notes "Initial Rentiq release"
     ```
   - Later for **Google Play Store**: pay Google Play's one-time `$25` developer registration fee, run `flutter build appbundle --release`, and upload `build\app\outputs\bundle\release\app-release.aab` in Google Play Console (also register your release keystore's SHA-1/SHA-256 in Firebase Console).
4. **iOS Distribution Note**:
   - [ios/Runner/Info.plist](ios/Runner/Info.plist) now includes camera, photo library, and Google Sign-In `CFBundleURLTypes` entries (`com.googleusercontent.apps.8627158144-670jc8ecfa67bkcgjotummnq33l1ujhe`).
   - Building & distributing to iOS **TestFlight / App Store** requires **macOS (Xcode)** and an active **Apple Developer Program membership (`$99/year`)**.
5. **GitHub Actions CI ([.github/workflows/ci_deploy.yml](.github/workflows/ci_deploy.yml))**:
   - Runs backend `pytest`, `flutter analyze`, `flutter test`, Web build, and Android release APK artifact on every push to `main`, plus automatic Firebase deploy when GitHub secret `FIREBASE_SERVICE_ACCOUNT_RENTIQ` (and optional `ANDROID_KEYSTORE_*` secrets) are configured.
6. **Seed Database Once**:
   - Run `node backend/tools/seed.js "C:\path\to\key.json"`, configure real `helplinePhone` & legal copy in Admin Settings, set Razorpay webhook (`https://rentlux-admin-api.onrender.com/api/v1/payments/webhook`), and turn on `APP_CHECK_ENFORCE=true` once Play Integrity / ReCaptcha keys are live.
