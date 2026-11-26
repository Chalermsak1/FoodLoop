<div align="center">

# 🌿 FoodLoop — Give Food a Second Chance

**Rescuing freshly prepared surplus meals across all 50 districts of Bangkok.**

[![Platform](https://img.shields.io/badge/Platform-iOS%20%26%20iPadOS%2017%2B-0E5A36?style=for-the-badge&logo=apple&logoColor=white)](https://developer.apple.com/ios/)
[![SwiftUI](https://img.shields.io/badge/Built%20With-SwiftUI%20%2B%20RealityKit-16854E?style=for-the-badge&logo=swift&logoColor=white)](https://developer.apple.com/xcode/swiftui/)
[![Firebase](https://img.shields.io/badge/Backend-Firebase%20%2B%20TypeScript-F2B705?style=for-the-badge&logo=firebase&logoColor=112218)](https://firebase.google.com/)
[![Languages](https://img.shields.io/badge/Languages-Thai%20%26%20English-1447A8?style=for-the-badge)](README.md)

</div>

---

## Overview

<p align="center">
  <img src="docs/images/foodloop-overview-hero.png" alt="FoodLoop iOS app showcasing Diner Welcome, Flash Deals Discovery Feed, and Interactive 3D Eco-Garden" width="100%" />
</p>

Every evening across Bangkok, great neighborhood bakeries, cafés, restaurants, and kitchens still have freshly made pastries, bentos, and hot dishes left on the counter as closing time approaches. Too often, that perfectly good food ends up written off and thrown away.

**FoodLoop** turns that daily surplus into a win for everyone in the neighborhood. Diners can browse live offers across **59+ partner storefronts in all 50 Bangkok districts**—claiming community-shared meals for **free (฿0)** or grabbing last-hour favorites at **up to 60% off** with clear allergen labels, walking ETA, and zero-fee PromptPay QR checkout. For merchants, FoodLoop takes the friction out of end-of-day markdowns with 10-second menu templates, scheduled auto-drops, and a real-time kitchen queue. And every time a meal is picked up with a verified single-use QR scan, it helps grow a living **3D RealityKit Eco-Garden** that turns everyday food rescue into visible, shareable community impact.

Designed natively for **iPhone and iPad (iOS/iPadOS 17.0+)** with instant **Thai & English** switching, FoodLoop ships ready to explore right out of the box—complete with a seeded Bangkok pilot engine and a production-structured Firebase backend.

---

## Experience the App

### For Diners — Discover, Verify & Pick Up Effortlessly

<p align="center">
  <img src="docs/images/foodloop-diner-journey.png" alt="FoodLoop diner experience showing Campaigns Hub, Full Partner Storefronts, Allergen Safety Details, and PromptPay QR Escrow" width="100%" />
</p>

- **Spotlight Campaigns & Offers Hub** — Auto-scrolling commercial campaign billboards (`Flash -60%`, `Free ฿0`, `Café Break`, `59 Partner Stores`, and `Surprise Bags`) wired directly to live, bookable inventory.
- **Always-On Partner Storefronts** — Browse complete menus across Bangkok even outside flash windows, follow favorite spots, and tap **Notify Me** on sold-out items to catch the next drop.
- **On-Device Natural-Language Search & Food Safety** — Understands everyday Thai and English queries (like *"เบเกอรี่ฟรี ไม่ใส่ถั่ว"* or *"free bakery no peanuts"*), alongside Halal, Vegetarian, Vegan/Jay, Pork-Free, and mandatory T-12 allergen & prep-time disclosures.
- **Zero-Fee PromptPay QR Escrow & Live Activities** — Native Thai banking QR flow with automatic stock release, refund protection, and live Dynamic Island pickup countdowns.

### For Partner Stores — Built for Peak-Hour Kitchens

<p align="center">
  <img src="docs/images/foodloop-merchant-ops.png" alt="FoodLoop merchant operations showing Live Store Dashboard, Auto-Drops and Last-Hour Markdown Rules, and 5-Stage Cold-Chain Handover" width="100%" />
</p>

- **10-Second Surplus Publishing** — Reuse yesterday's verified dishes in one tap or launch closing-time Surprise Bags without re-typing descriptions or allergen fields.
- **Auto-Drops & Dynamic Last-Hour Markdowns** — Pre-schedule nightly surplus drops and trigger automatic final-30-minute price reductions (such as `Auto -60%`) to maximize sell-through before doors close.
- **Live KDS Queue & Single-Use QR Handover** — Manage pickups smoothly on iPhone or the iPad Hub with a 5-stage cold-chain SOP and cryptographic single-use QR tokens that prevent screenshot replay while protecting customer privacy.
- **Auditable 3D ESG Impact** — Every verified handover updates real-time CO₂e and meal-diversion metrics, powering shareable Impact Cards and corporate sustainability reporting.

---

## Architecture & Tech Stack

| Layer | Technology & Design |
| :--- | :--- |
| **iOS & iPadOS Client** | Swift 5 / SwiftUI (`NavigationStack` + `TabView` on iPhone, `NavigationSplitView` iPad Hub) following strict `View → ViewModel (@MainActor) → UseCase → Repository` separation with DTO/Mapper isolation. |
| **Native Apple Frameworks** | **RealityKit** (interactive 3D Eco-Garden), **ActivityKit** (Dynamic Island & Lock Screen Live Activities), **NaturalLanguage** (on-device bilingual search parsing), **AVFoundation** (QR camera scanning), **MapKit**. |
| **Backend & Security** | **Firebase** (`firebase-ios-sdk` via Swift Package Manager) — Auth (Apple, Google, LINE & email flows), Cloud Firestore with deny-by-default `firestore.rules`, image-only `storage.rules`, composite `firestore.indexes.json`, and **TypeScript Cloud Functions** (`functions/`) enforcing atomic reservations, `requestId` idempotency, and 256-bit single-use SHA-256 QR tokens. |
| **Localization** | Full live **Thai / English** language switching across consumer, merchant, checkout, and impact experiences. |

---

## Repository Structure

```text
FoodLoop/
├── FoodLoop.xcodeproj/           # Universal iOS/iPadOS Xcode project & Live Activity extension
├── FoodLoop/                     # SwiftUI client (App, Domain, Data, Features, Resources, Tests)
├── functions/                    # Firebase TypeScript Cloud Functions & acceptance tests (T-01–T-14)
├── firestore.rules               # Deny-by-default Firestore security rules
├── firestore.indexes.json        # Composite Firestore query indexes
├── storage.rules                 # Image-only Cloud Storage security rules
├── docs/images/                  # README visual showcases & iPhone mockups
├── Presentation/                 # Executive Business & Marketing slide deck (PPTX, PDF, HTML)
├── Marketing/                    # Social & campaign poster creatives (4:5 & 9:16)
└── Promo/                        # 1080p FoodLoop promo showcase video
```

---

## Quick Start

### 1. Run the iOS / iPadOS App in Xcode
1. Clone the repository and open `FoodLoop.xcodeproj` in **Xcode 16+**:
   ```bash
   git clone https://github.com/Chalermsak1/FoodLoop.git
   cd FoodLoop
   open FoodLoop.xcodeproj
   ```
2. Choose any **iPhone or iPad Simulator** (iOS 17.0+) and press **`⌘R`**.
3. **Out-of-the-Box Bangkok Pilot Mode**: Without `GoogleService-Info.plist`, FoodLoop automatically launches into its atomic in-memory Bangkok Pilot Engine with 59+ pre-seeded partner stores across 50 districts and built-in demo accounts:
   - **Diner**: `seeker@foodloop.app` · **Merchant**: `merchant@foodloop.app` · **Admin**: `admin@foodloop.app` *(password: `foodloop123`)*
4. **Live Firebase / Emulator Mode** *(optional)*: Drop your `GoogleService-Info.plist` into `FoodLoop/Resources/` (and set `FOODLOOP_USE_EMULATORS=1` in the Xcode scheme environment variables for local emulators).

### 2. Run Automated Tests

**Swift Unit & Domain Tests:**
```bash
xcodebuild test \
  -project FoodLoop.xcodeproj \
  -scheme FoodLoop \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro'
```

**Cloud Functions Acceptance Tests (`T-01`–`T-14`):**
```bash
cd functions
npm install
npm test
```

---

## Business & Marketing Showcase

Looking for the commercial story behind FoodLoop? The repository includes a complete 11-slide executive playbook covering retail expansion, yellow-sticker (*ป้ายเหลือง*) convenience store workflows, and monetization:

- **Interactive Web Deck**: [`Presentation/FoodLoop_Business_Marketing_Deck.html`](Presentation/FoodLoop_Business_Marketing_Deck.html)
- **Presentation PDF**: [`Presentation/FoodLoop_Business_Marketing_Deck.pdf`](Presentation/FoodLoop_Business_Marketing_Deck.pdf)
- **Editable PowerPoint**: [`Presentation/FoodLoop_Business_Marketing_Deck.pptx`](Presentation/FoodLoop_Business_Marketing_Deck.pptx)
