import SwiftUI

/// Judge-friendly About, Apple Technologies & Open-Source Attributions sheet
/// surfaced in both Diner Profile and Merchant Settings.
public struct FoodLoopAboutAndCreditsSheet: View {
    @Environment(\.dismiss) private var dismiss

    private struct FrameworkEntry: Identifiable {
        let id = UUID()
        let icon: String
        let name: String
        let rationale: String
    }

    private let appleFrameworks: [FrameworkEntry] = [
        FrameworkEntry(
            icon: "swift",
            name: "Swift & SwiftUI (Fundamental)",
            rationale: "Adaptive Universal iPhone & iPad UI, Observation state architecture, Warm Silk Light & Midnight Botanical Dark themes, and custom 100% offline Bangkok 50-District vector cartography (Canvas)."
        ),
        FrameworkEntry(
            icon: "cube.transparent.fill",
            name: "RealityKit 3D (Games & 3D)",
            rationale: "Interactive 3D Eco-Garden & Impact Habitat directly inside the Impact tab, scaling dynamically as surplus meals are verified as rescued."
        ),
        FrameworkEntry(
            icon: "brain.head.profile",
            name: "Vision & NaturalLanguage (On-Device AI)",
            rationale: "100% on-device OCR allergen & food-safety temperature seal scanning (Vision) plus NaturalLanguage intent parsing for conversational surplus search (e.g. \"free bakery no peanuts\")."
        ),
        FrameworkEntry(
            icon: "chart.bar.xaxis",
            name: "Swift Charts & Canvas (Charts & Drawing)",
            rationale: "Verified rescued-meal breakdown charts (Swift Charts) and custom-drawn interactive offline Bangkok vector map with Chao Phraya River, parks, and BTS/MRT corridors."
        ),
        FrameworkEntry(
            icon: "accessibility",
            name: "VoiceOver & Dynamic Type (Accessibility)",
            rationale: "Full VoiceOver semantic summaries on every dish card, allergen alert, and pickup pass, plus adaptive Dynamic Type scaling and High-Contrast borders."
        ),
        FrameworkEntry(
            icon: "rectangle.topthird.inset.filled",
            name: "ActivityKit, CryptoKit, AVFoundation & TipKit",
            rationale: "Dynamic Island & Lock Screen Live Activities, HMAC-SHA256 single-use QR pickup passes, live counter QR scanner, KDS audio chimes, offline PromptPay QR photo save, and interactive TipKit tips."
        )
    ]

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Hero Banner
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(Color.white.opacity(0.18))
                                    .frame(width: 52, height: 52)
                                    .overlay(Circle().stroke(Color(hex: 0xFFE57A).opacity(0.55), lineWidth: 1.4))
                                Image(systemName: "arrow.3.trianglepath")
                                    .font(.title2.bold())
                                    .foregroundStyle(.white)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text("FoodLoop")
                                    .font(.title2.weight(.heavy))
                                    .foregroundStyle(.white)
                                Text("Student App Challenge Thailand Edition")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color(hex: 0xFFE57A))
                            }
                            Spacer()
                        }

                        Text("An offline-first Bangkok surplus-food marketplace & rescue hub connecting 59+ neighborhood stores across all 50 Bangkok districts with diners before closing time.")
                            .font(.subheadline)
                            .foregroundStyle(Color.white.opacity(0.92))
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 8) {
                            complianceBadge(icon: "wifi.slash", text: "100% Offline")
                            complianceBadge(icon: "character.book.closed.fill", text: "English")
                            complianceBadge(icon: "person.fill.checkmark", text: "Individual Work")
                        }
                    }
                    .padding(18)
                    .background(FoodLoopColors.emeraldSignatureGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    // Open-Source & Third-Party Disclosure
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Open-Source Dependencies & Credits", systemImage: "checkmark.seal.fill")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)

                        Text("Zero third-party open-source code libraries or external Swift Packages are used in this submission.")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.forest)

                        Text("All app architecture, atomic reservation & single-use QR verification engine, allergen safety engine, offline Bangkok vector cartography, multi-item basket, Kitchen Display System (KDS), and 3D Eco-Garden were individually authored in Swift using exclusively first-party Apple SDK frameworks so the project compiles and operates 100% offline with zero internet dependency.")
                            .font(.caption)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foodLoopCard()

                    // Apple Native Frameworks Used
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Native Apple Frameworks & Rationale", systemImage: "cpu.fill")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)

                        ForEach(appleFrameworks) { fw in
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: fw.icon)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(FoodLoopColors.forest)
                                    .frame(width: 30, height: 30)
                                    .background(FoodLoopColors.mint)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(fw.name)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(FoodLoopColors.inkPrimary)
                                    Text(fw.rationale)
                                        .font(.caption)
                                        .foregroundStyle(FoodLoopColors.inkSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            if fw.id != appleFrameworks.last?.id {
                                Divider()
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foodLoopCard()

                    // Bundled Assets & Pilot Data Attribution
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Bundled Assets & On-Device Pilot Data", systemImage: "photo.stack.fill")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)

                        Text("• All food photography, promotional graphics, and app icons are bundled locally inside Assets.xcassets (zero remote URLs).\n• UI iconography uses Apple SF Symbols.\n• The 50-district Bangkok partner catalog, sample reservations, and PromptPay QR checkout run through FoodLoop's on-device atomic engine (`InMemoryFoodLoopEngine`) with local persistence for seamless offline evaluation.")
                            .font(.caption)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foodLoopCard()
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle("About & Credits")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func complianceBadge(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
            Text(text)
                .font(.caption2.weight(.bold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.18))
        .clipShape(Capsule())
    }
}
