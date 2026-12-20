# FoodLoop — Student App Challenge Thailand Credits & Attributions

## Individual Work Statement
**FoodLoop** is an individual submission designed, architected, and implemented entirely by **Chalermsak** for **Asia Student App Challenge Thailand**.

## Design Philosophy: Zero-Login · 80/20 · 3-Minute End-to-End Experience
- **No Sign-Up / Sign-In Wall**: Launches immediately onto live Bangkok surplus food rescue so anyone can experience the complete Diner + Merchant loop within 3 minutes.
- **80/20 Focused Core**: Removes secondary promotional clutter, ad banners, gamification wheels, and KYC gates to keep the 4-tab core razor sharp (**Rescue · Pickups · Impact · Profile**).

## Open-Source Dependencies
**None (0 external third-party packages).**  
To guarantee 100% offline compilation and execution in **Xcode 27+** with zero external network dependencies, this submission uses **zero third-party Swift Packages** and runs exclusively on first-party Apple SDK frameworks.

## First-Party Apple Technologies Used & Rationale

| Pillar | Apple Frameworks | Purpose & Engineering Rationale |
| :--- | :--- | :--- |
| **Fundamental** | **Swift & SwiftUI** (`Observation`) | Adaptive Universal iPhone & iPad UI (including iPad Split-View Merchant Hub), Warm Silk Light & Midnight Botanical Dark themes, and atomic on-device rescue engine. |
| **Games & 3D** | **RealityKit** | Real-time interactive **3D Eco-Garden & Impact Habitat** prominently accessible from the top-level **Impact** tab, growing dynamically with verified rescued meals. |
| **On-Device AI** | **Vision & NaturalLanguage** | 100% on-device OCR allergen & food-safety temperature seal scanning (`Vision`) plus conversational surplus search intent parsing (`NaturalLanguage`, e.g., `"free bakery no peanuts"`). |
| **Charts & Drawing** | **Swift Charts & Canvas** | Evidence-based verified rescue analytics (`Swift Charts`) and custom-drawn **100% Offline Bangkok Interactive Vector Map** (`Canvas`) with Chao Phraya River, parks, BTS/MRT corridors, pan/zoom, and store-grouped pins. |
| **Accessibility** | **VoiceOver & Dynamic Type** | Semantic VoiceOver dish/allergen/pass summaries, adaptive Dynamic Type stacking headers, and high-contrast border enforcement across Light and Dark modes. |
| **System Integration** | **ActivityKit, WidgetKit, CoreImage, CryptoKit, AVFoundation, AudioToolbox, Photos, TipKit** | Dynamic Island & Lock Screen Live Activities, HMAC-SHA256 single-use QR pickup passes, live counter QR scanner, KDS order chimes, offline PromptPay QR photo gallery export, and interactive TipKit tips. |

## Bundled Assets & On-Device Data
- **Images & Icons**: All food photography and iOS App Icons are bundled locally inside `FoodLoop/Resources/Assets.xcassets`. Zero remote image URLs are requested at runtime.
- **Iconography**: Apple SF Symbols.
- **Pilot Catalog**: Synthetic Bangkok 50-district store & menu catalog (`InMemoryFoodLoopEngine`) with local persistence so judges can test the entire end-to-end Diner + Merchant lifecycle completely offline.
