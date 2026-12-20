# FoodLoop — Student App Challenge Thailand Credits & Attributions

## Individual Work Statement
**FoodLoop** is an individual submission designed, architected, and implemented entirely by **Chalermsak** for **Student App Challenge Thailand**.

## Open-Source Dependencies
**None (0 external third-party packages).**  
To guarantee 100% offline compilation and execution in **Xcode 27+** with zero external network dependencies, this submission removes all remote Swift Package Manager dependencies and runs exclusively on first-party Apple SDK frameworks.

## First-Party Apple Frameworks Used & Rationale

| Framework | Purpose & Engineering Rationale |
| :--- | :--- |
| **SwiftUI & Observation** | Modern declarative UI supporting iPhone & iPad adaptive layouts, Dynamic Type, Warm Silk Light & Midnight Botanical Dark Mode, and a 100% offline interactive Bangkok 50-District vector map (`Canvas`). |
| **RealityKit** | Real-time interactive 3D Eco-Garden & Impact Habitat visualization driven by verified rescued-meal milestones. |
| **ActivityKit & WidgetKit** | Live pickup countdowns and kitchen preparation status rendered directly in the Dynamic Island and Lock Screen. |
| **Vision & CoreImage** | On-device allergen & temperature-seal OCR food-safety inspection, plus crisp vector EMVCo PromptPay & single-use Pickup QR generation. |
| **CryptoKit, Security & LocalAuthentication** | PBKDF2-SHA256 credential hashing, HMAC-SHA256 single-use pickup QR token verification, Keychain-backed pass caching, and Face ID unlock for digital member passes. |
| **AVFoundation & AudioToolbox** | Live merchant counter QR verification camera scanner and peak-hour Kitchen Display System (KDS) incoming-order audio chimes. |
| **Photos (`PHPhotoLibrary`)** | One-tap saving of high-contrast PromptPay QR receipts and verified eco-impact share cards to the device gallery. |
| **TipKit & UserNotifications** | Guided interactive onboarding walkthrough tips and local on-device pickup reminder notifications. |
| **CoreLocation** | Optional When-In-Use walking/riding distance estimation with seamless manual 50-district fallback. |

## Bundled Assets & On-Device Data
- **Images & Icons**: All food photography, promotional illustrations, and iOS App Icons are bundled locally inside `FoodLoop/Resources/Assets.xcassets`. Zero remote image URLs are requested at runtime.
- **Iconography**: Apple SF Symbols.
- **Pilot Catalog**: Synthetic Bangkok 50-district store & menu catalog (`InMemoryFoodLoopEngine`) with local persistence so judges can test the entire end-to-end Diner + Merchant lifecycle completely offline.
