# FoodLoop — Asia Student App Challenge Thailand

**Give Good Food a Second Chance — Zero-Login · 80/20 Focused · 100% Offline · 100% Native Apple SDKs · 100% English.**

FoodLoop connects surplus-food partner stores across all **50 Bangkok districts** with nearby diners before closing time — designed around the **80/20 rule** so judges can experience the complete end-to-end **Diner → PromptPay / Free QR Pass → Merchant Live KDS → 3D RealityKit Eco-Garden** loop in **under 3 minutes**, with **zero account creation or internet connection**.

## Competition Requirements Checklist
- **Format**: Standard Xcode Project (`FoodLoop.xcodeproj`), ZIP well under 500 MB (~13 MB).
- **Tools**: Built and verified on **Xcode 27.3** (`iOS 17.0+` / `iPadOS 17.0+`).
- **Platforms**: Universal **iPhone & iPad** (including adaptive iPad Split-View Merchant Hub).
- **100% Offline**: Zero external Swift Packages, zero remote URLs, on-device atomic reservation engine (`InMemoryFoodLoopEngine`), and a custom-drawn **100% Offline Bangkok Interactive Vector Map** (`Canvas`).
- **100% English**: Every screen, seeded store, dish, pickup pass, alert, and permission prompt is in English.
- **Individual Work & Credits**: 100% individual work using exclusively first-party Apple SDK frameworks (see `CREDITS.md` and in-app **Profile → About FoodLoop & Credits**).

## Apple Technologies Showcased
- **Swift & SwiftUI**: Universal iPhone/iPad adaptive UI, Observation state, Warm Silk Light & Midnight Botanical Dark modes.
- **RealityKit (3D)**: Interactive **3D Eco-Garden** directly in the top-level **Impact** tab.
- **Vision & NaturalLanguage (On-Device AI)**: On-device OCR allergen & food-safety temperature seal inspection (`Vision`) + conversational NaturalLanguage search (`"free bakery no peanuts"`).
- **Swift Charts & Canvas**: Verified rescued-meal breakdown charts (`Swift Charts`) + custom **100% Offline Bangkok Vector Map** (`Canvas`).
- **VoiceOver & Dynamic Type**: Full semantic VoiceOver descriptions, allergen safety announcements, and adaptive Dynamic Type layouts.

## 3-Minute End-to-End Judge Walkthrough
1. **Launch Directly Into Core Rescue (0:00 – 0:30)**: Open `FoodLoop.xcodeproj` in **Xcode 27+**, pick any **iPhone** or **iPad** simulator, and press **⌘R** (even with Wi-Fi OFF). **No login or sign-up wall** — you land immediately on live Bangkok surplus meals across 59 partner stores.
2. **Explore Offline Vector Map & Natural-Language Search (0:30 – 1:00)**: Try typing `"free bakery"` in the search bar, tap **Allergen Guard** (`No Peanuts`) to verify automatic safety filtering, or tap **Offline Map** to pan, zoom, and tap store-grouped pins across all 50 Bangkok districts.
3. **Reserve Surplus Meal & Inspect QR Pass (1:00 – 1:45)**: Open any dish or store menu (e.g., *Samyan ButterBake*), add multiple items into the **Same-Store Multi-Item Basket**, complete zero-fee **PromptPay QR** (or free community claim), and view the live **Pickup Pass QR**, countdown, and **Dynamic Island / Live Activity** preview in the **Pickups** tab.
4. **Explore 3D RealityKit Eco-Garden & Swift Charts (1:45 – 2:15)**: Tap the top-level **Impact** tab to interact with the **3D RealityKit Eco-Garden** and evidence-based **Swift Charts** rescued-meal analytics.
5. **Switch Live to Merchant Workspace (2:15 – 3:00)**: Tap **`Merchant ⇄`** in the top bar to switch instantly into the shared **Merchant Dashboard**: manage the live **Kitchen Display System (KDS)** with audio chimes, run the **Vision OCR Food-Safety & Allergen Scanner**, adjust prices/cutoffs in real time, and scan pickup QR codes.

## Automated Unit Tests
Press **⌘U** in Xcode to run the full **57-test** unit test suite covering atomic concurrency, idempotency, T-12 allergen safety, QR replay protection, KDS alerts, optimistic rollback, real-time pricing/cutoff rules, and multi-item basket checkout.
