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

### 3. Run Flutter App Against Live Render API or Local Firebase Emulator
Standard live mode:
```powershell
flutter run --dart-define=RENTIQ_API_BASE_URL=https://rentlux-admin-api.onrender.com/api/v1
```
Local emulator mode:
```powershell
firebase emulators:start --only auth,firestore
flutter run --dart-define=USE_FIREBASE_EMULATOR=true --dart-define=EMULATOR_HOST=10.0.2.2 --dart-define=RENTIQ_API_BASE_URL=http://10.0.2.2:8000/api/v1
```

### 4. Flutter Static Analysis, Tests & APK Build
```powershell
flutter analyze
flutter test -r expanded
$env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
flutter build apk --debug
```

### 5. Security Rules Unit Tests (Requires `firebase-tools`)
```powershell
firebase emulators:exec --only firestore,storage "npx mocha backend/tests/security_rules.test.mjs"
```

---

## Production Deployment Checklist

1. **Render Web Service (`render.yaml`)**:
   - Deploy repo with root directory `backend`, build `pip install -r requirements.txt`, start `uvicorn app.main:app --host 0.0.0.0 --port $PORT`.
   - Configure secret env vars in Render Dashboard: `FIREBASE_SERVICE_ACCOUNT_JSON`, `OTP_PEPPER`, `CLOUDINARY_CLOUD_NAME`, `CLOUDINARY_API_KEY`, `CLOUDINARY_API_SECRET`, mail credentials (`RENTIQ_SMTP_EMAIL` + `RENTIQ_SMTP_APP_KEY` OR `RESEND_API_KEY`), `RAZORPAY_KEY_ID`, `RAZORPAY_KEY_SECRET`, `RAZORPAY_WEBHOOK_SECRET`, and `CORS_ORIGINS`.
   - Verify `/health` reports `"firebase_configured": true`, `"cloudinary_configured": true`, and `"mail_configured": true`.
2. **Firebase Native App Registration**:
   - Run `flutterfire configure --project=rentiq-8220f` to generate `lib/firebase_options.dart`, `android/app/google-services.json`, and `ios/Runner/GoogleService-Info.plist`.
   - Add debug and release **SHA-1** & **SHA-256** fingerprints in Firebase Console Project Settings (required for Google Sign-In & App Check Play Integrity).
   - Update `GOOGLE_SERVER_CLIENT_ID` via `--dart-define` if using Web OAuth client ID for Google Sign-In.
3. **Firebase Rules, Indexes & Hosting (Spark Free Plan compatible)**:
   ```powershell
   firebase deploy --only firestore:rules,firestore:indexes,hosting
   ```
4. **Seed Database Once**:
   - Run `node backend/tools/seed.js` with `FIREBASE_SERVICE_ACCOUNT_PATH`, then configure real `helplinePhone`, Razorpay webhook URL (`https://<render-service>.onrender.com/api/v1/payments/webhook`), and enable `APP_CHECK_ENFORCE=true` once native App Check is live.
