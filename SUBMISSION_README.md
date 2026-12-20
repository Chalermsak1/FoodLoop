# FoodLoop — Student App Challenge Thailand

**Give Good Food a Second Chance — 100% Offline, 100% Native Apple Frameworks, 100% English.**

FoodLoop connects surplus-food partner stores across all **50 Bangkok districts** with nearby diners before closing time, combining instant QR rescue passes, personal allergen safety guards, a live Kitchen Display System (KDS), and a 3D RealityKit Eco-Garden.

## Competition Requirements Checklist
- **Format**: Standard Xcode Project (`FoodLoop.xcodeproj`), ZIP well under 500 MB (~14 MB).
- **Tools**: Built and verified on **Xcode 27.3** (`iOS 17.0+` / `iPadOS 17.0+`).
- **Platforms**: Universal **iPhone & iPad** (including adaptive iPad split-view Merchant Hub).
- **100% Offline**: Zero external Swift Package dependencies, zero remote image URLs, built-in atomic on-device engine (`InMemoryFoodLoopEngine`), and a custom **100% Offline Bangkok Interactive Vector Map** (`Canvas`) with Chao Phraya River, parks, BTS/MRT corridors, pan/zoom, and store-grouped pins.
- **100% English**: Every screen, seeded store, dish, voucher, pickup pass, alert, and permission prompt is in English.
- **Individual Work & Credits**: 100% individual work using exclusively first-party Apple SDK frameworks (see `CREDITS.md` and in-app **Profile / Settings → About FoodLoop & Credits**).

## Quick Judge Walkthrough (3 Minutes)
1. Open `FoodLoop.xcodeproj` in **Xcode 27+**, select any **iPhone** or **iPad** simulator, and press **⌘R** (works immediately with Wi-Fi / internet turned OFF).
2. Tap **Start Exploring** (or **Instant Demo**) to browse **59+ Bangkok partner stores** and **100+ surplus dishes** across all 50 districts.
3. Tap the **Map** icon in the top bar to pan, zoom, filter, and tap store-grouped pins on the **100% Offline Bangkok Vector Map**.
4. Open any store menu (e.g. *Samyan ButterBake*) and add multiple dishes into the **Same-Store Multi-Item Basket**, check out with zero-fee **PromptPay QR** (or free community claim), and inspect the live **Pickup Pass QR** & **Dynamic Island / Lock Screen Live Activity** preview.
5. Tap **`Merchant ⇄`** in the top navigation bar to switch live into the **Merchant Dashboard** sharing the same on-device orders: explore **Live KDS** (audio chimes, batch advance, Vision OCR temperature & seal safety check), **10s Repeat / Surprise Bag** quick posting, live price & cutoff editing, and the **3D RealityKit Eco-Garden**.
6. Open **Profile → About FoodLoop & Credits** (or read `CREDITS.md`) for full framework rationale and attributions.

## Automated Unit Tests
Press **⌘U** in Xcode to run the full **57-test** unit test suite covering atomic concurrency, idempotency, T-12 allergen safety, QR replay protection, KDS alerts, optimistic rollback, real-time pricing/cutoff rules, and multi-item basket checkout.
