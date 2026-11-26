<div align="center">

# 🌿 FoodLoop — Give Food a Second Chance

**Rescuing freshly prepared surplus meals across all 50 districts of Bangkok.**

[![FoodLoop CI](https://github.com/Chalermsak1/FoodLoop/actions/workflows/ci.yml/badge.svg)](https://github.com/Chalermsak1/FoodLoop/actions/workflows/ci.yml)
[![Platform](https://img.shields.io/badge/Platform-iOS%20%26%20iPadOS%2017%2B-0E5A36?style=for-the-badge&logo=apple&logoColor=white)](https://developer.apple.com/ios/)
[![SwiftUI](https://img.shields.io/badge/Built%20With-SwiftUI%20%2B%20RealityKit-16854E?style=for-the-badge&logo=swift&logoColor=white)](https://developer.apple.com/xcode/swiftui/)
[![Firebase](https://img.shields.io/badge/Backend-Firebase%20%2B%20TypeScript-F59E0B?style=for-the-badge&logo=firebase&logoColor=112218)](https://firebase.google.com/)
[![Compliance](https://img.shields.io/badge/App%20Store-PrivacyInfo%20%2B%20PDPA-1447A8?style=for-the-badge)](FoodLoop/Resources/PrivacyInfo.xcprivacy)
[![Languages](https://img.shields.io/badge/Languages-Thai%20%26%20English-0C3F22?style=for-the-badge)](README.md)

</div>

---

## Overview

<p align="center">
  <img src="docs/images/foodloop-overview-hero.png" alt="FoodLoop iOS app showcasing Free Community Sharing, Afternoon Bakery Flash Countdown with Collectible Discount Coupons, Interactive 3D Eco-Garden, and iOS 18 App Icon" width="100%" />
</p>

Every evening across Bangkok, neighborhood bakeries, cafés, restaurants, and kitchens still have freshly prepared pastries, bentos, and hot meals left on the counter as closing time approaches. Too often, that perfectly good food is written off and thrown away.

**FoodLoop** turns daily food surplus into measurable revenue recovery and verifiable environmental impact. Diners browse live offers across **59+ partner storefronts spanning all 50 Bangkok districts**—claiming community-shared meals for **free (฿0)** or rescuing last-hour favorites at **up to 60% off** with **live flash countdowns, 1-tap collectible discount coupons (`RESCUE20`, `FLASH15`, `BAKERY25`, `BYOC10`), mandatory allergen disclosures, walking ETA, zero-fee PromptPay QR checkout, and Dynamic Island countdowns**. For merchants, FoodLoop automates end-of-day markdowns with 10-second menu templates, scheduled Cloud Functions auto-markdowns, and a real-time KDS pickup queue. Every single-use QR handover grows a living **3D RealityKit Eco-Garden** and updates auditable CO₂e and meal-rescue metrics.

Built natively for **iPhone and iPad (iOS/iPadOS 17.0+)** with instant **Thai & English** switching, FoodLoop ships ready to run immediately in a seeded Bangkok Pilot Engine and transitions seamlessly to live **Firebase Auth (Apple / Google), Firestore, Cloud Functions (`asia-southeast1`), Storage, and APNs/FCM Push Notifications** the moment `GoogleService-Info.plist` is added.

---

## Latest UX/UI & App Store Identity

<p align="center">
  <img src="docs/images/foodloop-welcome-identity.png" alt="FoodLoop Bangkok Boutique Café Welcome UI for Diner and Merchant portals alongside iOS 18 Light, Dark, and Tinted 1024x1024 App Icons" width="100%" />
</p>

- **Living Bangkok Storybook Welcome Experience** — Features an editorial sunlit morning backdrop with a MahaNakhon-inspired skyline, a quietly gliding elevated **Bangkok BTS Skytrain**, a boutique Ari/Thonglor café with emerald-and-linen striped awning and warm Edison festoon lights, a physics-driven scooter pickup micro-story, a frosted porcelain emblem with slow orbital sheen, and a **role-adaptive trust ribbon** that updates cleanly between **Diner** and **Merchant** entry portals.
- **iOS 18 App Icon Suite (1024×1024 Opaque RGB)** — Zero-alpha App Store Connect compliant icons across **Universal Light**, **Dark**, and **Tinted** Home Screen appearances (`AppIcon.appiconset`).
- **Live Federated Authentication (Apple & Google)** — Native **Sign in with Apple** (`AuthenticationServices` + CSPRNG SHA-256 nonce + `OAuthProvider.appleCredential`) and **Google OAuth** (`OAuthProvider` PKCE flow), paired with automatic Firestore user profile provisioning and LINE OIDC readiness.
- **Real-Time Push Notifications (APNs & FCM)** — Foreground banner presentation, tap-to-open reservation/listing deep-link routing, `#if canImport(FirebaseMessaging)` FCM bridge, and owner-scoped `users/{uid}/devices/{deviceId}` token synchronization.

---

## Experience the App

### For Diners — Discover, Verify & Pick Up Effortlessly

<p align="center">
  <img src="docs/images/foodloop-diner-journey.png" alt="FoodLoop diner experience showing Coupon Vault and Campaigns, Full Partner Storefronts, Allergen Safety Details, and PromptPay QR Checkout with Auto-Applied Vouchers" width="100%" />
</p>

- **Spotlight Campaigns, Flash Countdowns & Collectible Discount Coupons** — Auto-scrolling commercial campaign billboards (`Flash -60%`, `Free ฿0`, `Café Break`, `59 Partner Stores`, and `Surprise Bags`) paired with a live closing-hour countdown timer, a scalloped ticket-stub **Collectible Coupon Rail** (`RESCUE20`, `FLASH15`, `BAKERY25`, `BYOC10`, `HEALTHY20`, `FIRST30`), quick promo filter pills, and a full **Coupon Vault** with 1-tap Collect All and manual promo code redemption.
- **Always-On Partner Storefronts & Waitlists** — Browse full store menus across all 50 Bangkok districts even outside flash windows, follow favorite spots, and tap **Notify Me** on sold-out dishes to catch released stock.
- **On-Device Vision & Natural-Language Allergen Safety** — Parses bilingual Thai/English search intents (*"เบเกอรี่ฟรี ไม่ใส่ถั่ว"* / *"free bakery no peanuts"*), supports on-device Vision ingredient label scanning, and enforces Halal, Vegetarian, Vegan/Jay, Pork-Free, and T-12 allergen & preparation-time disclosures.
- **Zero-Fee PromptPay QR Escrow with Auto-Best Vouchers** — Automatically applies the best eligible collected coupon in checkout (with a 1-tap voucher picker), regenerates the live EMVCo Thai QR payload for the net discounted total, and protects diners with automatic stock release, refund protection, offline pickup passes, Siri App Intents, and Dynamic Island countdowns.

### For Partner Stores — Built for Peak-Hour Kitchens

<p align="center">
  <img src="docs/images/foodloop-merchant-ops.png" alt="FoodLoop merchant operations showing Live Store Dashboard, Auto-Drops and Last-Hour Markdown Rules, and 5-Stage Cold-Chain Handover" width="100%" />
</p>

- **10-Second Surplus Publishing** — Reuse yesterday's verified dishes in one tap or post closing-time Surprise Bags with pre-filled descriptions, storage attestations, and allergen disclosures.
- **Scheduled Cloud Functions Automation** — Server-side cron jobs in `asia-southeast1` run every 5 minutes (`sweepExpiredListingsAndReservations`) to expire overdue pickups and close ended listings atomically, and every 10 minutes (`runAutoMarkdownSweep`) to apply idempotent closing-hour price reductions with a safety floor (≥ ฿10).
- **Live KDS Queue & Single-Use Anti-Replay QR Handover** — Smooth queue management on iPhone and the iPad NavigationSplitView Hub with 5-stage cold-chain SOP checklists and 256-bit single-use SHA-256 QR verification.
- **Auditable 3D ESG Impact** — Every verified pickup updates real-time city, store, and seeker impact summaries, powering the interactive 3D Eco-Garden and shareable verified Impact Cards.

---

## Performance, Security & App Store Readiness

| Pillar | Implementation Highlights |
| :--- | :--- |
| **App Store & PDPA Compliance** | Validated [`PrivacyInfo.xcprivacy`](FoodLoop/Resources/PrivacyInfo.xcprivacy) (`NSPrivacyTracking = false`, Required Reason APIs), 1024×1024 opaque RGB Light/Dark/Tinted icons, compile-time `#if DEBUG` [`FoodLoopReleaseGuard`](FoodLoop/Core/Security/FoodLoopReleaseGuard.swift) locking demo shortcuts out of Release builds, and end-to-end **Self-Service Account Deletion** (`deleteMyAccount` Cloud Function + Seeker/Merchant UI cancelling active bookings, returning surplus stock, wiping PII/devices, and writing zero-PII PDPA audits). |
| **Backend & Security Rules** | Deny-by-default [`firestore.rules`](firestore.rules) with strict owner-scoped `users/{uid}/devices/{deviceId}` push-token schema rules and immutable server-managed provider rollups (`geohash`, `activeListingCount`, `minOfferPriceSatang`, `coverImagePath`), image-only [`storage.rules`](storage.rules), and composite [`firestore.indexes.json`](firestore.indexes.json). |
| **UI, Media & 3D Performance** | O(1) provider lookup & memoized sorting in [`DiscoveryViewModel`](FoodLoop/Features/Discovery/DiscoveryViewModel.swift), `ImageIO` thumbnail downsampling + dual-tier RAM/disk [`FoodLoopImagePipeline`](FoodLoop/Core/Media/FoodLoopImagePipeline.swift), RealityKit shared mesh caching (`SharedHabitatMeshLibrary`), battery-aware `FoodLoopMotionBudget` (`scenePhase` + Low Power Mode gating), and `OSSignposter` cold-start telemetry ([`FoodLoopPerfMonitor`](FoodLoop/Core/Performance/FoodLoopPerfMonitor.swift)). |
| **Spatial Geo-Queries & Rollups** | Cross-platform 6-character [`GeohashEncoder`](FoodLoop/Core/Location/GeohashEncoder.swift) (exact Swift & TypeScript parity), cursor-based listing pagination, and atomic provider summary rollups on publish/reserve/cancel/expire. |
| **CI/CD Automation** | Multi-job [`.github/workflows/ci.yml`](.github/workflows/ci.yml) running Cloud Functions TypeScript build & 16 acceptance tests, security/manifest/icon validation gates, and full `macos-15` Xcode iOS Simulator unit tests on every push and PR. |

---

## Architecture & Tech Stack

| Layer | Technology & Design |
| :--- | :--- |
| **iOS & iPadOS Client** | Swift 5 / SwiftUI (`NavigationStack` + `TabView` on iPhone, `NavigationSplitView` iPad Hub) following strict `View → ViewModel (@MainActor) → UseCase → Repository` separation with DTO/Mapper isolation. |
| **Native Apple Frameworks** | **RealityKit** (3D Eco-Garden), **ActivityKit** (Dynamic Island & Lock Screen Live Activities), **AuthenticationServices** (Sign in with Apple), **UserNotifications** (APNs/FCM & zero-PII local reminders), **Vision** & **NaturalLanguage** (on-device allergen OCR & bilingual search), **AppIntents** (Siri), **LocalAuthentication** (Biometric Digital ID lock), **AVFoundation** (QR scanner), **MapKit**, **TipKit**. |
| **Firebase Backend (`asia-southeast1`)** | **Firebase Auth** (Apple, Google, Email/Password + server custom claims), **Cloud Firestore** (64 MB bounded offline persistence + composite indexes), **Cloud Functions v2** (`onCall` atomic transactions + `onSchedule` expiration & auto-markdown sweeps), **Cloud Storage**, **Firebase Cloud Messaging (FCM)**. |
| **Localization** | Instant live **Thai / English** switching across Welcome, Discover, Checkout, Merchant KDS, Settings, Push Alerts, and Impact reports. |

---

## Repository Structure

```text
FoodLoop/
├── .github/workflows/ci.yml      # GitHub Actions CI (Cloud Functions, App Store gates, iOS tests)
├── FoodLoop.xcodeproj/           # Universal iOS/iPadOS Xcode project & Live Activity extension
├── FoodLoop/
│   ├── App/                      # FoodLoopApp, AppDelegate (APNs/FCM), AppRouter, AppSessionViewModel
│   ├── Core/
│   │   ├── Auth/                 # FirebaseSocialAuthCoordinator (Apple SHA-256 nonce + Google OAuth)
│   │   ├── DesignSystem/         # Theme, Components, Motion Budget, Bilingual Switcher
│   │   ├── Intelligence/         # On-device Vision allergen/safety scanners & NL bilingual search
│   │   ├── LiveActivity/         # Dynamic Island & Lock Screen pickup tracker + deep links
│   │   ├── Location/             # GeohashEncoder (6-char parity), LocationService, Navigation
│   │   ├── Media/                # FoodLoopImagePipeline (ImageIO downsampling + RAM/disk cache)
│   │   ├── Notifications/        # FoodLoopPushNotificationService (APNs/FCM) & PickupNotificationManager
│   │   ├── Performance/          # FoodLoopPerfMonitor (OSSignposter cold-start & frame telemetry)
│   │   └── Security/             # FoodLoopReleaseGuard (#if DEBUG), BiometricSecurityManager, Vault
│   ├── Data/                     # FirestoreDTOs, DomainMappers, Firebase & Pilot Repositories, UseCases
│   ├── Features/                 # Welcome (Bangkok Storybook), Discover, Detail, PromptPay, KDS, 3D Impact, Profile, Admin
│   ├── Resources/                # Assets.xcassets (Light/Dark/Tinted 1024px App Icons), PrivacyInfo.xcprivacy
│   └── Tests/                    # UnitTests & IntegrationTests (Domain, Security, Account Deletion, Perf)
├── functions/                    # TypeScript Cloud Functions v2 (atomic ops, deleteMyAccount, scheduled sweeps, 16 tests)
├── firestore.rules               # Deny-by-default Firestore security rules (users/devices, immutable rollups)
├── firestore.indexes.json        # Composite Firestore query indexes (geo, status, scheduled sweeps)
├── storage.rules                 # Image-only Cloud Storage security rules
├── docs/images/                  # README visual showcases & iPhone mockups
├── Presentation/                 # Executive Business & Marketing 11-slide deck (PPTX, PDF, HTML)
├── Marketing/                    # Social & horizontal studio campaign creatives
└── Promo/                        # 1080p FoodLoop promo showcase video
```

---

## Quick Start

### 1. Run Locally in Bangkok Pilot Mode (Zero Setup)
1. Clone the repository and open `FoodLoop.xcodeproj` in **Xcode 16+**:
   ```bash
   git clone https://github.com/Chalermsak1/FoodLoop.git
   cd FoodLoop
   open FoodLoop.xcodeproj
   ```
2. Select any **iPhone or iPad Simulator** (iOS 17.0+) and press **`⌘R`**.
3. Without `GoogleService-Info.plist`, FoodLoop boots safely into its atomic in-memory **Bangkok Pilot Engine** (59+ seeded stores across 50 districts) with DEBUG demo credentials:
   - **Diner**: `seeker@foodloop.app` · **Merchant**: `merchant@foodloop.app` · **Admin**: `admin@foodloop.app` *(password: `foodloop123`)*

### 2. Connect Live Firebase Production (Auth, Firestore, Functions & FCM)
1. Download your `GoogleService-Info.plist` from Firebase Console and add it to the `FoodLoop` target (kept gitignored via `.gitignore`).
2. In Xcode → Target `FoodLoop` → **Signing & Capabilities**, enable **Sign in with Apple** and **Push Notifications** (and link `FirebaseMessaging` from the existing Firebase SPM package to activate live FCM tokens).
3. In Firebase Console, enable **Apple**, **Google**, and **Email/Password** under Authentication, then deploy backend rules, indexes, and scheduled Cloud Functions:
   ```bash
   cd functions && npm ci && npm run build && cd ..
   firebase deploy --only firestore:rules,firestore:indexes,storage,functions
   ```
4. *(Optional Local Emulators)* Set `FOODLOOP_USE_EMULATORS=1` in the Xcode scheme environment variables and run `cd functions && npm run serve`.

### 3. Run Automated Verification Suites

**Cloud Functions Build & Acceptance Tests (16/16 passing — T-01–T-14, Rollups, Account Deletion, Expiration & Auto-Markdown Sweeps):**
```bash
cd functions
npm ci
npm test
```

**iOS Unit Tests, Privacy Manifest Lint & Release Guardrail Build:**
```bash
plutil -lint FoodLoop/Resources/PrivacyInfo.xcprivacy
xcodebuild test \
  -project FoodLoop.xcodeproj \
  -scheme FoodLoop \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro'
```

---

## Business & Marketing Showcase

The repository includes a complete **11-slide Business Operations & Marketing playbook** covering retail expansion, convenience-store yellow-sticker (*ป้ายเหลือง*) rescue workflows, unit economics, and B2B ESG reporting:

- **Interactive Web Deck**: [`Presentation/FoodLoop_Business_Marketing_Deck.html`](Presentation/FoodLoop_Business_Marketing_Deck.html)
- **Presentation PDF**: [`Presentation/FoodLoop_Business_Marketing_Deck.pdf`](Presentation/FoodLoop_Business_Marketing_Deck.pdf)
- **Editable PowerPoint**: [`Presentation/FoodLoop_Business_Marketing_Deck.pptx`](Presentation/FoodLoop_Business_Marketing_Deck.pptx)
