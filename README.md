<div align="center">

<!-- Animated Botanical Aurora SVG Hero Banner -->
<img src="docs/images/foodloop-animated-hero.svg" alt="FoodLoop — Give Good Food a Second Chance across Bangkok" width="100%" />

<br/><br/>

<!-- Vibrant Color-Harmonized Status & Tech Badges -->
[![FoodLoop CI](https://github.com/Chalermsak1/FoodLoop/actions/workflows/ci.yml/badge.svg)](https://github.com/Chalermsak1/FoodLoop/actions/workflows/ci.yml)
[![Platform](https://img.shields.io/badge/Platform-iOS%20%26%20iPadOS%2017%2B-0E623B?style=for-the-badge&logo=apple&logoColor=white)](https://developer.apple.com/ios/)
[![SwiftUI](https://img.shields.io/badge/UI-SwiftUI%20%2B%20RealityKit%203D-168A52?style=for-the-badge&logo=swift&logoColor=white)](https://developer.apple.com/xcode/swiftui/)
[![Themes](https://img.shields.io/badge/Themes-Warm%20Silk%20%26%20Midnight%20Dark-F59E0B?style=for-the-badge&logo=sparkles&logoColor=0B1510)](#-adaptive-design-system--warm-silk-light--midnight-botanical-dark)
[![Firebase](https://img.shields.io/badge/Backend-Firebase%20v2%20%2B%20TypeScript-E5482D?style=for-the-badge&logo=firebase&logoColor=white)](functions/src/index.ts)
[![Tests](https://img.shields.io/badge/Verified-19%2F19%20Cloud%20%2B%20Swift%20Suites-1EA65B?style=for-the-badge&logo=checkmarx&logoColor=white)](.github/workflows/ci.yml)
[![Compliance](https://img.shields.io/badge/Trust-PrivacyInfo%20%2B%20PDPA%20%2B%20HMAC-1D4ED8?style=for-the-badge)](FoodLoop/Resources/PrivacyInfo.xcprivacy)
[![Languages](https://img.shields.io/badge/Bilingual-Thai%20%26%20English-073D24?style=for-the-badge)](README.md)

<br/>

<!-- Quick Jump Navigation Bar -->
<p>
  <a href="#-live-interactive-app-tour"><b>🎬 Live Tour</b></a> &nbsp;·&nbsp;
  <a href="#-adaptive-design-system--warm-silk-light--midnight-botanical-dark"><b>🌙 Dark &amp; Light</b></a> &nbsp;·&nbsp;
  <a href="#-for-diners--discover-reserve--celebrate"><b>🍜 Diner Journey</b></a> &nbsp;·&nbsp;
  <a href="#-for-partner-stores--peak-hour-command-suite"><b>🏪 Merchant Ops</b></a> &nbsp;·&nbsp;
  <a href="#-end-to-end-architecture--cloud-hardening"><b>⚡ Architecture</b></a> &nbsp;·&nbsp;
  <a href="#-quick-start"><b>🚀 Quick Start</b></a>
</p>

<!-- Vibrant At-a-Glance Metric Strip -->
<table>
  <tr>
    <td align="center" width="20%">
      <h3>🏪 59+</h3>
      <sub><b>Partner Stores</b><br/>All 50 BMA Districts</sub>
    </td>
    <td align="center" width="20%">
      <h3>🔥 ฿0 – 60%</h3>
      <sub><b>Free &amp; Flash Deals</b><br/>Server-Checked Coupons</sub>
    </td>
    <td align="center" width="20%">
      <h3>🌙 Light &amp; Dark</h3>
      <sub><b>Adaptive Botanical</b><br/>Warm Silk &amp; Midnight Pine</sub>
    </td>
    <td align="center" width="20%">
      <h3>🎫 Zero-PII QR</h3>
      <sub><b>Offline Boarding Pass</b><br/>256-Bit Anti-Replay</sub>
    </td>
    <td align="center" width="20%">
      <h3>🌍 3D ESG</h3>
      <sub><b>RealityKit Globe</b><br/>FAO/WRAP CO₂e Math</sub>
    </td>
  </tr>
</table>

</div>

<p align="center">
  <img src="docs/images/foodloop-animated-divider.svg" alt="" width="100%" />
</p>

## 🎬 Live Interactive App Tour

<p align="center">
  <img src="docs/images/foodloop-live-showcase.gif" alt="Animated FoodLoop iOS walkthrough across Warm Silk Light Discover, Midnight Botanical Dark Mode, Interactive Bangkok Map, Holographic Pickup Pass QR, Post-Pickup Celebration, and 3D RealityKit Impact" width="96%" />
</p>

<br/>

<p align="center">
  <img src="docs/images/foodloop-overview-hero.png" alt="FoodLoop flagship showcase with Midnight Botanical Dark Mode, Warm Silk Light Discover, and Holographic Pickup Pass QR" width="100%" />
</p>

Every evening across Bangkok, neighborhood bakeries, cafés, restaurants, and kitchens still have freshly prepared pastries, bentos, and hot meals left on the counter as closing time approaches. Too often, that perfectly good food is written off and thrown away.

**FoodLoop** turns daily food surplus into measurable revenue recovery and verifiable environmental impact. Diners browse live offers across **59+ partner storefronts spanning all 50 Bangkok districts** — claiming community-shared meals for **free (฿0)** or rescuing last-hour favorites at **up to 60% off** with a **Bangkok time-aware living greeting, Rescue Club streaks & Daily Lucky Box, 1-tap collectible vouchers (`RESCUE20`, `FLASH15`, `BAKERY25`, `BYOC10`, `LUCKY35`), interactive Bangkok Map Mode, mandatory T-12 allergen protection, zero-fee PromptPay QR checkout, holographic offline QR passes, and post-pickup confetti celebrations with 2-tap store praise**.

Built natively for **iPhone and iPad (iOS/iPadOS 17.0+)** with instant live **Thai & English** switching, FoodLoop runs out of the box in a seeded Bangkok Pilot Engine and scales seamlessly to production **Firebase Auth (Apple / Google), Cloud Firestore (`users/{uid}/appState/engagement` cloud sync), Cloud Functions v2 (`asia-southeast1`), Storage, and APNs/FCM Push Notifications** the moment `GoogleService-Info.plist` is added.

<p align="center">
  <img src="docs/images/foodloop-animated-divider.svg" alt="" width="100%" />
</p>

## 🌙 Adaptive Design System — Warm Silk Light & Midnight Botanical Dark

<p align="center">
  <img src="docs/images/foodloop-dark-light-showcase.png" alt="Split comparison of FoodLoop Warm Silk Light Mode and Midnight Botanical Dark Mode on Discover and Seeker Profile" width="100%" />
</p>

Crafted around an adaptive **Bangkok Botanical Warmth** color system in [`FoodLoopTheme.swift`](FoodLoop/Core/DesignSystem/FoodLoopTheme.swift) with an in-app **Auto / Light / Dark** switcher (`FoodLoopAppearanceManager`):

<div align="center">

| Palette Token | Light Mode | Dark Mode | Role in FoodLoop |
| :--- | :---: | :---: | :--- |
| **Bangkok Jade Emerald** | ![#0E623B](https://img.shields.io/badge/%230E623B-0E623B?style=flat-square) | ![#26B36E](https://img.shields.io/badge/%2326B36E-26B36E?style=flat-square) | Signature brand headers, verified badges, primary CTAs |
| **Canvas Backdrop** | ![#FAF7F0](https://img.shields.io/badge/Warm%20Silk%20%23FAF7F0-FAF7F0?style=flat-square) | ![#0B1510](https://img.shields.io/badge/Midnight%20Pine%20%230B1510-0B1510?style=flat-square) | Warm porcelain silk makes food glow; velvet pine excels at night |
| **Elevated Surface** | ![#FFFFFF](https://img.shields.io/badge/%23FFFFFF-FFFFFF?style=flat-square) | ![#13231A](https://img.shields.io/badge/Jade%20Slate%20%2313231A-13231A?style=flat-square) | Cards, coupon stubs, Apple Wallet tickets, sheets |
| **Sunlit Marigold Gold** | ![#F59E0B](https://img.shields.io/badge/%23F59E0B-F59E0B?style=flat-square) | ![#FBBF24](https://img.shields.io/badge/%23FBBF24-FBBF24?style=flat-square) | Rescue Club streaks, Eco-Rank tiers, Mystery Box, foil glow |
| **Coral Flash** | ![#E5482D](https://img.shields.io/badge/%23E5482D-E5482D?style=flat-square) | ![#F27121](https://img.shields.io/badge/%23F27121-F27121?style=flat-square) | Closing-hour flash countdowns, low-stock urgency (`<= 2 left`) |
| **Fresh Leaf** | ![#1EA65B](https://img.shields.io/badge/%231EA65B-1EA65B?style=flat-square) | ![#34C97A](https://img.shields.io/badge/%2334C97A-34C97A?style=flat-square) | Free `฿0` community shares, verified handovers, CO₂e pills |

</div>

<p align="center">
  <img src="docs/images/foodloop-animated-divider.svg" alt="" width="100%" />
</p>

## ⚡ Animated 5-Stage Rescue & Trust Pipeline

<p align="center">
  <img src="docs/images/foodloop-animated-pipeline.svg" alt="Animated 5-stage pipeline from Discover & Map to Vouchers & PromptPay, Offline QR Pass, Live KDS Scan, and Post-Pickup Celebration with 3D ESG" width="100%" />
</p>

<p align="center">
  <img src="docs/images/foodloop-animated-divider.svg" alt="" width="100%" />
</p>

## 🍜 For Diners — Discover, Reserve & Celebrate

<p align="center">
  <img src="docs/images/foodloop-diner-journey.png" alt="FoodLoop diner experience showing Interactive Bangkok Map, Holographic Pickup Pass QR, Post-Pickup Celebration with 2-Tap Praise, and 3D ESG Impact Dashboard" width="100%" />
</p>

- **Living Discover Feed & Rescue Club** — Time-of-day Bangkok greeting + live available-meal pulse, rebalanced so **Ending-Soon dishes** appear near the top alongside the **FoodLoop Rescue Club** daily streak, **Daily Lucky Rescue Box** mystery vouchers, asymmetric `2×2` visual promo bento grid, and 1-tap collectible coupons (`RESCUE20`, `FLASH15`, `BAKERY25`, `BYOC10`, `LUCKY35`, `LOOPBKK30`).
- **Interactive Grab/Airbnb-Style Bangkok Map** — [`BangkokDiscoveryMapView.swift`](FoodLoop/Features/Discovery/BangkokDiscoveryMapView.swift) maps all 59 partner stores across 50 districts with floating quick-filters (`ทั้งหมด`, `ฟรี ฿0`, `ลดคุ้ม`, `เบเกอรี่`), a **Near Me** recenter control, emerald-gold pin highlighting, and a bottom preview carousel synced via `ScrollViewReader`.
- **Smart Allergen Shield & Bilingual Search** — Parses natural-language Thai/English queries (*"เบเกอรี่ฟรี ไม่ใส่ถั่ว"* / *"free bakery no peanuts"*) labeled cleanly as **Smart Match**, scans ingredient labels with on-device **Vision OCR**, and automatically protects users against saved allergens & undisclosed T-12 ingredients.
- **Holographic Apple Wallet Pickup Pass & Perforated Tickets** — Single-use 256-bit offline QR boarding pass crowned with an emerald-to-gold shimmer header, 1-tap **15-Min Pickup Alert**, walking ETA navigation, **Dynamic Island** Live Activity, and perforated collector ticket cards in [`MyReservationsView.swift`](FoodLoop/Features/Reservations/MyReservationsView.swift).
- **Post-Pickup "Meal Rescued!" Celebration & 2-Tap Store Praise** — [`PickupCelebrationAndRatingSheet.swift`](FoodLoop/Features/PickupPass/PickupCelebrationAndRatingSheet.swift) triggers right on QR handover with botanical confetti, `+20/+30` Eco Points, unified FAO/WRAP CO₂e savings (`~0.8 kg CO₂e / meal`), interactive 5-star + 2-tap praise tags, and 1-tap IG/LINE Story Impact Card export.

<p align="center">
  <img src="docs/images/foodloop-animated-divider.svg" alt="" width="100%" />
</p>

## 🏪 For Partner Stores — Peak-Hour Command Suite

<p align="center">
  <img src="docs/images/foodloop-merchant-ops.png" alt="FoodLoop merchant operations showing Sunlit Store Command Hero, Auto-Drops & Last-Hour Markdown Rules, and 5-Stage Cold-Chain Handover" width="100%" />
</p>

- **Sunlit Aurora Store Command Hero** — Real-time live inventory, pending pickup counts, verified rescues, and PromptPay payout summaries on iPhone and the adaptive iPad `NavigationSplitView` Hub.
- **10-Second Publishing & Real Firebase Storage Uploads** — Reuse yesterday's verified templates or launch closing-time Surprise Bags with pre-filled storage attestations, Vision allergen checks, and resilient JPEG upload error handling in [`ListingEditorView.swift`](FoodLoop/Features/ListingEditor/ListingEditorView.swift).
- **Scheduled Cloud Functions Automation (`asia-southeast1`)** — `sweepExpiredListingsAndReservations` (every 5 min) closes expired windows atomically and `runAutoMarkdownSweep` (every 10 min) applies idempotent last-hour discounts down to a `฿10` safety floor.
- **Anti-Replay Live KDS & Cold-Chain Handover** — Real-time kitchen queue, 5-stage cold-chain SOP tracker, and 256-bit SHA-256 single-use QR scanning that updates auditable city, store, and seeker 3D ESG impact metrics.

<p align="center">
  <img src="docs/images/foodloop-animated-divider.svg" alt="" width="100%" />
</p>

## 🎨 Welcome Storybook, iOS 18 App Icons & Complete 35-Screen UX/UI Pack

<p align="center">
  <img src="docs/images/foodloop-welcome-identity.png" alt="FoodLoop Bangkok Boutique Café Welcome UI for Diner and Merchant portals alongside iOS 18 Light, Dark, and Tinted 1024x1024 App Icons" width="100%" />
</p>

- **Living Bangkok Storybook Welcome** — MahaNakhon-inspired morning skyline, gently gliding **BTS Skytrain**, boutique Ari/Thonglor café with striped awning & warm festoon lights, physics-driven pickup scooter micro-story, and role-adaptive Diner/Merchant trust ribbon.
- **iOS 18 App Icon Suite (1024×1024 Opaque RGB)** — App Store Connect compliant zero-alpha icons for **Universal Light**, **Dark**, and **Tinted** Home Screens (`AppIcon.appiconset`).

<details>
<summary><b>🖼️ Expand Complete 35-Screen UX/UI Overview Contact Boards (Board 1 &amp; Board 2)</b></summary>
<br/>
<p align="center">
  <b>Board 1 — Onboarding, Discovery, Coupons, Interactive Map &amp; PromptPay Checkout</b><br/><br/>
  <img src="UXUI_Exports/03_Overview_Boards/FoodLoop_UXUI_Board_1_Onboarding_Discovery_Checkout.png" alt="FoodLoop UX/UI Board 1 — Screens 01 to 16" width="100%" />
</p>
<br/>
<p align="center">
  <b>Board 2 — Holographic Pickup Pass, Saved Favorites, Seeker Profile, 3D Impact &amp; Merchant Ops</b><br/><br/>
  <img src="UXUI_Exports/03_Overview_Boards/FoodLoop_UXUI_Board_2_Pickup_Profile_3D_Merchant.png" alt="FoodLoop UX/UI Board 2 — Screens 17 to 32" width="100%" />
</p>
<p align="center">
  See the complete 35-screen index (including Midnight Dark Mode &amp; Post-Pickup Celebration) in <a href="UXUI_Exports/SCREEN_INDEX.md"><code>UXUI_Exports/SCREEN_INDEX.md</code></a>.
</p>
</details>

<p align="center">
  <img src="docs/images/foodloop-animated-divider.svg" alt="" width="100%" />
</p>

## 🏗️ End-to-End Architecture & Cloud Hardening

```mermaid
flowchart LR
    subgraph Client["📱 iOS & iPadOS 17+ (SwiftUI + RealityKit)"]
        UI["Adaptive Light/Dark Views<br/>Discover · Map · Pass · KDS · 3D"]
        VM["@MainActor ViewModels &<br/>Offline-First Stores"]
        SYNC["UserCloudStateSyncService<br/>+ Offline QR Cache + FCM Topics"]
        UI --> VM --> SYNC
    end

    subgraph Cloud["☁️ Firebase Production (asia-southeast1)"]
        AUTH["Firebase Auth<br/>Apple · Google · Email"]
        CF["Cloud Functions v2 (TypeScript)<br/>Atomic Reserve · Server Coupons<br/>PICKED_UP Ratings · PromptPay HMAC"]
        CRON["Scheduled Sweeps<br/>5m Expiry · 10m Auto-Markdown"]
        FS[("Cloud Firestore<br/>Hardened Security Rules<br/>& Composite Indexes")]
        ST[("Cloud Storage<br/>Image-Only Rules")]
    end

    VM <-->|Auth & Claims| AUTH
    VM -->|onCall Transactions| CF
    SYNC <-->|users/uid/appState| FS
    VM -->|Compressed JPEG| ST
    CF <-->|ACID Tx| FS
    CRON --> FS
```

### Security, Production Hardening & Quality Matrix

| Pillar | What’s Built & Verified |
| :--- | :--- |
| **Server-Side Coupon & Payment Integrity** | [`foodLoopService.ts`](functions/src/services/foodLoopService.ts) validates coupon eligibility, category rules, minimum spend, `฿10` floor, and atomic single-use redemption dedup (`couponRedemptions/{uid}_{code}`) inside `createReservation`; [`createPromptPayCheckoutIntent`](functions/src/index.ts) uses dynamic Bangkok-date `PPyyyyMMdd-XXXX` refs and constant-time HMAC-SHA256 `verifyPromptPayWebhook`. |
| **Verified Post-Pickup Store Ratings** | [`submitPickupRating`](functions/src/index.ts) verifies the caller owns a completed `PICKED_UP` reservation before writing `storeRatings/{reservationId}` and atomically aggregating `providers.ratingSum` & `ratingCount` (rejecting duplicates, unpicked bookings, or non-owners). |
| **Cross-Device Cloud Sync & FCM Store Drops** | [`UserCloudStateSyncService.swift`](FoodLoop/Data/Repositories/UserCloudStateSyncService.swift) deterministically merges Favorites, Followed Stores, Waitlists, Coupons, and Rescue Club progress via `users/{uid}/appState/engagement`; [`FoodLoopPushNotificationService.swift`](FoodLoop/Core/Notifications/FoodLoopPushNotificationService.swift) subscribes followed stores to `store_drop_<providerId>` FCM topics. |
| **Hardened Firestore & Storage Rules** | Deny-by-default [`firestore.rules`](firestore.rules) with strict `hasOnly` field allowlists & DoS size caps on `users/{uid}/appState/engagement` and `users/{uid}/devices/{deviceId}`, backend-only Admin SDK writes on `couponRedemptions`, `storeRatings`, and `paymentIntents`, plus image-only [`storage.rules`](storage.rules). |
| **App Store, PDPA & Release Guardrails** | Validated [`PrivacyInfo.xcprivacy`](FoodLoop/Resources/PrivacyInfo.xcprivacy) (`NSPrivacyTracking = false`), compile-time `#if DEBUG` gating on demo shortcuts & pilot OTP (`123456`), end-to-end **Self-Service Account Deletion** (`deleteMyAccount`), and zero-PII single-use offline QR passes. |
| **Automated Test Coverage & CI/CD** | **19 / 19 Cloud Functions TypeScript tests** (`T-01`–`T-14`, Rollups, Account Deletion, Sweeps, Server Coupons, Verified Ratings & PromptPay HMAC in [`hardening.test.ts`](functions/test/hardening.test.ts)), full Swift unit & integration suites, and automated Light/Dark UI layout render smoke tests ([`FoodLoopViewRenderSmokeTests.swift`](FoodLoop/Tests/IntegrationTests/FoodLoopViewRenderSmokeTests.swift)) wired into [`.github/workflows/ci.yml`](.github/workflows/ci.yml). |

<details>
<summary><b>📂 Expand Repository Structure</b></summary>

```text
FoodLoop/
├── .github/workflows/ci.yml              # GitHub Actions CI (Cloud Functions, App Store gates, iOS tests)
├── FoodLoop.xcodeproj/                   # Universal iOS/iPadOS Xcode project & Live Activity extension
├── FoodLoop/
│   ├── App/                              # FoodLoopApp, AppDelegate (APNs/FCM), AppRouter, AppSessionViewModel
│   ├── Core/
│   │   ├── Auth/                         # FirebaseSocialAuthCoordinator (Apple SHA-256 nonce + Google OAuth)
│   │   ├── DesignSystem/                 # Adaptive Light/Dark Theme, Components, Motion Budget, Bilingual Switcher
│   │   ├── Intelligence/                 # On-device Vision allergen/safety scanners & NL Smart Match search
│   │   ├── LiveActivity/                 # Dynamic Island & Lock Screen pickup tracker + deep links
│   │   ├── Location/                     # GeohashEncoder (6-char parity), LocationService, Navigation ETA
│   │   ├── Media/                        # FoodLoopImagePipeline (ImageIO downsampling + RAM/disk cache)
│   │   ├── Models/                       # DomainModels + unified FoodLoopImpactMath (FAO/WRAP CO₂e)
│   │   ├── Notifications/                # FoodLoopPushNotificationService (APNs/FCM + store-drop topics)
│   │   ├── Performance/                  # FoodLoopPerfMonitor (OSSignposter cold-start & frame telemetry)
│   │   ├── Security/                     # FoodLoopReleaseGuard (#if DEBUG), BiometricSecurityManager, Vault
│   │   └── Tips/                         # Native TipKit contextual onboarding tips
│   ├── Data/                             # DTOs, Mappers, Firebase & Pilot Repos, UserCloudStateSyncService, Rewards & Coupon Stores
│   ├── Features/                         # Welcome, Discover, BangkokDiscoveryMapView, Favorites, Detail, PromptPay, PickupCelebration, KDS, 3D Impact, Profile, Admin
│   ├── Resources/                        # Assets.xcassets (Light/Dark/Tinted 1024px App Icons + bespoke promo banners), PrivacyInfo.xcprivacy
│   └── Tests/                            # UnitTests, IntegrationTests & Light/Dark FoodLoopViewRenderSmokeTests
├── functions/                            # TypeScript Cloud Functions v2 (atomic ops, server coupons, ratings, PromptPay HMAC, sweeps, 19 tests)
├── firestore.rules                       # Hardened deny-by-default Firestore security rules
├── firestore.indexes.json                # Composite Firestore query indexes
├── storage.rules                         # Image-only Cloud Storage rules
├── docs/images/                          # Animated SVGs, live walkthrough GIF & Titanium iPhone Pro showcase banners
├── UXUI_Exports/                         # 35-screen UX/UI catalog & high-res overview contact boards
├── Presentation/                         # Executive Business & Marketing 11-slide deck (PPTX, PDF, HTML)
├── Marketing/                            # Social & horizontal studio campaign creatives
└── Promo/                                # 1080p FoodLoop promo showcase video
```

</details>

<p align="center">
  <img src="docs/images/foodloop-animated-divider.svg" alt="" width="100%" />
</p>

## 🚀 Quick Start

### 1. Run Locally in Bangkok Pilot Mode (Zero Setup)
```bash
git clone https://github.com/Chalermsak1/FoodLoop.git
cd FoodLoop
open FoodLoop.xcodeproj
```
Select any **iPhone or iPad Simulator (iOS 17.0+)** and press **`⌘R`**. Without `GoogleService-Info.plist`, FoodLoop boots safely into its atomic in-memory **Bangkok Pilot Engine** (59+ seeded stores across 50 districts) with DEBUG demo credentials:
- **Diner**: `seeker@foodloop.app` · **Merchant**: `merchant@foodloop.app` · **Admin**: `admin@foodloop.app` *(password: `foodloop123`)*

### 2. Connect Live Firebase Production (Auth, Firestore, Functions & FCM)
1. Download `GoogleService-Info.plist` from Firebase Console and add it to the `FoodLoop` target (strictly gitignored).
2. Enable **Sign in with Apple** and **Push Notifications** under **Signing & Capabilities** in Xcode.
3. Deploy the hardened rules, indexes, and Cloud Functions to `asia-southeast1`:
   ```bash
   cd functions && npm ci && npm run build && cd ..
   firebase deploy --only firestore:rules,firestore:indexes,storage,functions
   ```

### 3. Run All Automated Verification Suites
```bash
# 1. Cloud Functions TypeScript build + 19/19 acceptance & hardening tests
cd functions && npm ci && npm test

# 2. Privacy manifest validation + full iOS unit, integration & Light/Dark UI smoke tests
cd ..
plutil -lint FoodLoop/Resources/PrivacyInfo.xcprivacy
xcodebuild test \
  -project FoodLoop.xcodeproj \
  -scheme FoodLoop \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro'
```

---

## 📊 Business & Marketing Playbook

Explore the complete **11-slide Business Operations & Marketing deck** covering retail expansion, convenience-store yellow-sticker (*ป้ายเหลือง*) rescue workflows, unit economics, and B2B ESG reporting:

- **Interactive Web Deck**: [`Presentation/FoodLoop_Business_Marketing_Deck.html`](Presentation/FoodLoop_Business_Marketing_Deck.html)
- **Presentation PDF**: [`Presentation/FoodLoop_Business_Marketing_Deck.pdf`](Presentation/FoodLoop_Business_Marketing_Deck.pdf)
- **Editable PowerPoint**: [`Presentation/FoodLoop_Business_Marketing_Deck.pptx`](Presentation/FoodLoop_Business_Marketing_Deck.pptx)

<br/>

<!-- Animated Botanical Wave Footer -->
<p align="center">
  <img src="docs/images/foodloop-animated-footer.svg" alt="FoodLoop — Give Good Food a Second Chance across all 50 districts of Bangkok" width="100%" />
</p>
