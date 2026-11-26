import SwiftUI

// MARK: - 0. Seamless Full-Screen Morning Sky Backdrop for WelcomeView

/// Full-screen sunlit morning sky canvas spanning behind the entire WelcomeView
/// so there is zero rectangular seam between the top header and the storybook café skyline.
public struct FoodLoopWelcomeSkyBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shimmer = false

    public init() {}

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                // Continuous refined sunlit linen-to-botanical-sage morning gradient
                LinearGradient(
                    stops: [
                        .init(color: Color(hex: 0xFAF9F4), location: 0.0),
                        .init(color: Color(hex: 0xF3F8F2), location: 0.28),
                        .init(color: Color(hex: 0xFBF6E8), location: 0.50),
                        .init(color: Color(hex: 0xF9EED4), location: 0.65),
                        .init(color: Color(hex: 0xE3F0E6), location: 0.84),
                        .init(color: Color(hex: 0xEAF4EC), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // Soft sage-mint botanical mist top-left
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(hex: 0xB8E5C8).opacity(0.26),
                                Color(hex: 0xD8F1E1).opacity(0.08),
                                .clear
                            ],
                            center: .center,
                            startRadius: 10,
                            endRadius: w * 0.56
                        )
                    )
                    .frame(width: w * 1.1, height: w * 1.1)
                    .position(x: w * 0.06, y: h * 0.08)

                // Warm sunlit champagne-gold glow radiating cleanly behind the café horizon
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(hex: 0xFFEBC0).opacity(0.62),
                                Color(hex: 0xFDE2AD).opacity(0.22),
                                .clear
                            ],
                            center: .center,
                            startRadius: 16,
                            endRadius: w * 0.58
                        )
                    )
                    .frame(width: w * 1.14, height: w * 1.14)
                    .position(x: w * 0.50, y: h * 0.48)

                // Soft warm apricot-linen light kiss top-right
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(hex: 0xF8E4C8).opacity(0.28),
                                .clear
                            ],
                            center: .center,
                            startRadius: 8,
                            endRadius: w * 0.46
                        )
                    )
                    .frame(width: w * 0.9, height: w * 0.9)
                    .position(x: w * 0.96, y: h * 0.14)

                // Diagonal sunlit rays sweeping subtly from upper-left across the whole sky
                SunbeamOverlay(width: w, height: h * 0.64, shimmer: shimmer && !reduceMotion)
                    .position(x: w * 0.46, y: h * 0.28)
                    .opacity(0.65)

                // Gentle sunlit dust motes & subtle drifting botanical leaves
                StorybookAtmosphereCanvas()
                    .frame(width: w, height: h * 0.72)
                    .position(x: w * 0.5, y: h * 0.36)
                    .opacity(0.45)
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .ignoresSafeArea()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.0).repeatForever(autoreverses: true)) {
                shimmer = true
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 1. Boutique Storybook Café, Park & Physics-Driven Cruising Rider Stage

/// Scenic Bangkok boutique café & bakery house nestled in sunlit rolling hills with
/// drifting fluffy clouds, swaying trees, glowing bistro lights, rising chimney aroma,
/// and a realistic physics-driven FoodLoop motorcycle pickup micro-story along the road.
public struct FoodLoopStorybookCityStage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let stageHeight: CGFloat
    @State private var cloudDrift = false
    @State private var lightsTwinkle = false
    @State private var breezeSway = false

    public init(height: CGFloat = 266) {
        self.stageHeight = height
    }

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack(alignment: .bottom) {
                // Layer 1: Transparent top seamlessly merging into FoodLoopWelcomeSkyBackdrop
                // with only a subtle warm horizon haze hugging the hills
                LinearGradient(
                    colors: [
                        Color.clear,
                        Color(hex: 0xFFF5D4).opacity(0.24),
                        Color(hex: 0xDDF4E5).opacity(0.82)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(width: w, height: h)

                // Layer 2: Soft floating clouds positioned safely inside stage bounds
                ZStack {
                    softCloudCluster(scale: 0.90)
                        .offset(x: -w * 0.30 + (cloudDrift && !reduceMotion ? 15 : -10), y: -h * 0.72)
                    softCloudCluster(scale: 0.74)
                        .offset(x: w * 0.31 + (cloudDrift && !reduceMotion ? -13 : 10), y: -h * 0.74)
                    softCloudCluster(scale: 0.56)
                        .offset(x: w * 0.04 + (cloudDrift && !reduceMotion ? 10 : -8), y: -h * 0.80)
                        .opacity(0.72)
                }

                // Layer 3: Layered Atmospheric Bangkok Skyline (MahaNakhon pixel spire + Sathorn silhouettes)
                HStack(alignment: .bottom, spacing: 0) {
                    leftCitySkyline(height: h * 0.60)
                    Spacer(minLength: w * 0.24)
                    rightCitySkyline(height: h * 0.58)
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 74)
                .opacity(0.90)

                // Layer 3b: Subtle Elevated Bangkok BTS Skytrain Viaduct & Quietly Gliding 3-Car Train
                AmbientBangkokSkytrain(stageWidth: w)
                    .padding(.bottom, 100)

                // Layer 4: Back rolling botanical sage hill (harmonized with deep forest CTA)
                HillWaveShape(peakRatio: 0.25, dipRatio: 0.72)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x6DB884), Color(hex: 0x3A8D5B), Color(hex: 0x20643C)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(height: h * 0.40)
                    .padding(.bottom, 52)

                // Layer 5: Gently swaying botanical park trees flanking the boutique café
                HStack(alignment: .bottom) {
                    HStack(alignment: .bottom, spacing: -10) {
                        StylizedParkTree(height: 62, canopyTint: Color(hex: 0x2B7A4B), highlightTint: Color(hex: 0x5DB379))
                            .rotationEffect(.degrees(breezeSway && !reduceMotion ? 2.2 : -1.8), anchor: .bottom)
                        StylizedParkTree(height: 46, canopyTint: Color(hex: 0x1F653C), highlightTint: Color(hex: 0x4A9E67))
                            .rotationEffect(.degrees(breezeSway && !reduceMotion ? -1.8 : 2.0), anchor: .bottom)
                            .offset(y: 4)
                    }
                    .offset(x: -4, y: -54)

                    Spacer()

                    HStack(alignment: .bottom, spacing: -10) {
                        StylizedParkTree(height: 48, canopyTint: Color(hex: 0x257044), highlightTint: Color(hex: 0x54AA72))
                            .rotationEffect(.degrees(breezeSway && !reduceMotion ? 2.0 : -1.5), anchor: .bottom)
                            .offset(y: 4)
                        StylizedParkTree(height: 66, canopyTint: Color(hex: 0x1B5C36), highlightTint: Color(hex: 0x459964))
                            .rotationEffect(.degrees(breezeSway && !reduceMotion ? -2.2 : 1.8), anchor: .bottom)
                    }
                    .offset(x: 4, y: -54)
                }

                // Layer 6: Front botanical emerald meadow slope
                HillWaveShape(peakRatio: 0.78, dipRatio: 0.20)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x4CA16A), Color(hex: 0x1D653B)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(height: h * 0.27)
                    .padding(.bottom, 46)

                // Layer 7: Vintage glowing bistro streetlamp on the left sidewalk
                VintageBistroStreetlamp(glowPulse: lightsTwinkle && !reduceMotion)
                    .offset(x: -w * 0.34)
                    .padding(.bottom, 53)

                // Layer 7b: Warm Edison Festoon String-Light Garland draped from streetlamp to café awning
                CafeFestoonGarland(
                    spanWidth: max(42, w * 0.34 - 78),
                    twinkle: lightsTwinkle && !reduceMotion
                )
                .offset(x: -(w * 0.34 + 78) / 2, y: -116)

                // Layer 8: Distinctive Boutique FoodLoop Café & Bakery House!
                FoodLoopBoutiqueCafeHouse(
                    lightsTwinkle: lightsTwinkle && !reduceMotion,
                    breezeSway: breezeSway && !reduceMotion
                )
                .padding(.bottom, 54)

                // Layer 8b: Soft warm golden light spill from streetlamp & café windows onto sidewalk
                HStack(spacing: 0) {
                    Ellipse()
                        .fill(
                            RadialGradient(
                                colors: [Color(hex: 0xFFE8A3).opacity(lightsTwinkle ? 0.36 : 0.22), .clear],
                                center: .center,
                                startRadius: 2,
                                endRadius: 34
                            )
                        )
                        .frame(width: 68, height: 14)
                        .offset(x: -w * 0.34 + 34)
                    Spacer()
                }
                .padding(.bottom, 48)
                .allowsHitTesting(false)

                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: 0xFFE6A1).opacity(lightsTwinkle ? 0.32 : 0.20), .clear],
                            center: .center,
                            startRadius: 8,
                            endRadius: 86
                        )
                    )
                    .frame(width: 172, height: 16)
                    .padding(.bottom, 47)
                    .allowsHitTesting(false)

                // Layer 9: Subtle foreground sunlit dust motes & gentle drifting green breeze leaves
                StorybookAtmosphereCanvas()
                    .frame(width: w, height: h)
                    .opacity(0.55)
                    .clipped()

                // Layer 9b: Soft botanical foreground bushes framing the sidewalk edges
                HStack {
                    ForegroundBotanicalCluster(flip: false)
                        .offset(x: -10)
                    Spacer()
                    ForegroundBotanicalCluster(flip: true)
                        .offset(x: 10)
                }
                .padding(.bottom, 49)
                .allowsHitTesting(false)

                // Layer 10: Warm Sandstone Sidewalk Curb + Textured Slate Asphalt Road
                // Includes a 14pt lower asphalt skirt so the curved bottom sheet tucks smoothly over the road
                VStack(spacing: 0) {
                    // Warm sandstone sidewalk curb
                    LinearGradient(
                        colors: [Color(hex: 0xF2E8D5), Color(hex: 0xD6C8AE)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 6)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Color.black.opacity(0.18)).frame(height: 1.5)
                    }

                    // Rich textured asphalt road with soft center sheen & perspective lane dashes
                    ZStack(alignment: .top) {
                        LinearGradient(
                            colors: [Color(hex: 0x33473C), Color(hex: 0x27382F), Color(hex: 0x1E2C25)],
                            startPoint: .top,
                            endPoint: .bottom
                        )

                        // Soft subtle overhead sky/light reflection band
                        LinearGradient(
                            colors: [.clear, Color.white.opacity(0.05), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 36)

                        HStack(spacing: 22) {
                            ForEach(0..<10, id: \.self) { _ in
                                Capsule()
                                    .fill(Color(hex: 0xF5EFE3).opacity(0.42))
                                    .frame(width: 20, height: 2.5)
                            }
                        }
                        .padding(.top, 16)
                    }
                    .frame(height: 50)
                }
                .frame(width: w)

                // Layer 11: Physics-Driven Cruising FoodLoop Motorcycle Rider Pickup Story!
                AmbientWelcomeCruisingRider(stageWidth: w)
                    .padding(.bottom, 21)
            }
            .frame(width: w, height: h, alignment: .bottom)
            .clipped()
        }
        .frame(height: stageHeight)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 6.5).repeatForever(autoreverses: true)) {
                cloudDrift = true
            }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                lightsTwinkle = true
            }
            withAnimation(.easeInOut(duration: 3.4).repeatForever(autoreverses: true)) {
                breezeSway = true
            }
        }
        .accessibilityHidden(true)
    }

    private func softCloudCluster(scale: CGFloat) -> some View {
        HStack(spacing: -14) {
            Circle().fill(Color.white.opacity(0.78)).frame(width: 26, height: 26)
            Circle().fill(Color.white.opacity(0.92)).frame(width: 38, height: 38).offset(y: -5)
            Circle().fill(Color.white.opacity(0.84)).frame(width: 24, height: 24)
        }
        .scaleEffect(scale)
    }

    private func leftCitySkyline(height: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: 5) {
            skylineTower(width: 28, height: height * 0.56, tint: Color(hex: 0xD2E3D9), roofStyle: .flat)
            mahanakhonPixelTower(width: 36, height: height * 1.0, tint: Color(hex: 0xB6D0C4))
            skylineTower(width: 26, height: height * 0.50, tint: Color(hex: 0xDAE8DF), roofStyle: .arch)
        }
    }

    private func rightCitySkyline(height: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: 5) {
            skylineTower(width: 26, height: height * 0.54, tint: Color(hex: 0xD6E6DC), roofStyle: .arch)
            skylineTower(width: 36, height: height * 0.94, tint: Color(hex: 0xB9D3C7), roofStyle: .spire)
            skylineTower(width: 32, height: height * 0.70, tint: Color(hex: 0xCBE0D4), roofStyle: .flat)
        }
    }

    /// Subtle Bangkok MahaNakhon-inspired pixelated glass skyscraper silhouette.
    private func mahanakhonPixelTower(width: CGFloat, height: CGFloat, tint: Color) -> some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [tint, tint.opacity(0.52)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: width, height: height)

            // Signature diagonal pixel-terrace notches catching morning light
            VStack(spacing: 8) {
                HStack {
                    Spacer()
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color(hex: 0xF8F5E8).opacity(0.92))
                        .frame(width: 9, height: 9)
                }
                HStack {
                    Spacer()
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color(hex: 0xF8F5E8).opacity(0.88))
                        .frame(width: 11, height: 8)
                        .offset(x: -5)
                }
                HStack {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color(hex: 0xF8F5E8).opacity(0.86))
                        .frame(width: 10, height: 8)
                    Spacer()
                }
                HStack {
                    Spacer()
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color(hex: 0xFFF3CC).opacity(0.68))
                        .frame(width: 7, height: 6)
                    Spacer()
                }
            }
            .padding(.top, 10)
            .frame(width: width)
        }
    }

    private enum TowerRoofStyle { case flat, spire, arch }

    private func skylineTower(width: CGFloat, height: CGFloat, tint: Color, roofStyle: TowerRoofStyle) -> some View {
        VStack(spacing: 0) {
            switch roofStyle {
            case .spire:
                VStack(spacing: 0) {
                    Capsule().fill(tint).frame(width: 2.5, height: 9)
                    TriangleRoofShape()
                        .fill(tint.opacity(0.92))
                        .frame(width: width * 0.74, height: 16)
                }
            case .arch:
                Circle()
                    .trim(from: 0.5, to: 1.0)
                    .fill(tint.opacity(0.9))
                    .frame(width: width * 0.76, height: width * 0.76)
                    .offset(y: width * 0.38)
                    .frame(height: width * 0.38)
            case .flat:
                EmptyView()
            }

            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint, tint.opacity(0.5)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: width, height: height)

                VStack(spacing: 6) {
                    ForEach(0..<4, id: \.self) { row in
                        HStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(Color(hex: 0xFFF6D6).opacity(row % 2 == 0 ? 0.72 : 0.45))
                                .frame(width: width * 0.22, height: 7)
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(Color(hex: 0xFFF6D6).opacity(row % 2 == 1 ? 0.72 : 0.42))
                                .frame(width: width * 0.22, height: 7)
                        }
                    }
                }
                .padding(.top, 10)
            }
        }
    }
}

// MARK: - Distinctive Boutique FoodLoop Café & Bakery House

/// Architectural boutique Bangkok café house with pitched terracotta roof, glowing attic
/// window, smoking brick chimney, swinging hanging shop sign, twinkling awning fairy lights,
/// arched pastry showcase with flower window box, oak glass café door, wall lantern, and sidewalk chalkboard.
private struct FoodLoopBoutiqueCafeHouse: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let lightsTwinkle: Bool
    let breezeSway: Bool

    var body: some View {
        ZStack(alignment: .bottom) {
            // Soft grounded shadow pool beneath storefront
            Ellipse()
                .fill(Color(hex: 0x16512B).opacity(0.28))
                .frame(width: 196, height: 18)
                .offset(y: 6)

            // Sidewalk miniature A-frame chalkboard menu sign on left
            sidewalkChalkboardMenu
                .offset(x: -88, y: -2)

            // Hanging wrought-iron swinging FoodLoop signboard on right wall
            hangingSignboard
                .offset(x: 92, y: -56)

            // Main architectural boutique building stack
            VStack(spacing: 0) {
                roofAndChimneySection
                    .offset(y: 7)
                    .zIndex(4)

                stripedAwningSection
                    .zIndex(3)

                facadeWallSection
                    .offset(y: -3)
            }
        }
    }

    private var roofAndChimneySection: some View {
        ZStack(alignment: .bottom) {
            // Brick chimney + animated rising baking steam puffs on right roof slope
            ZStack(alignment: .top) {
                if !reduceMotion {
                    ChimneyAromaSmokeView()
                        .offset(y: -38)
                }

                VStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(Color(hex: 0x9C4727))
                        .frame(width: 20, height: 5)
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: 0xC8643B), Color(hex: 0xA84D2A)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: 15, height: 22)
                        .overlay(
                            VStack(spacing: 4) {
                                Rectangle().fill(Color.white.opacity(0.18)).frame(height: 1)
                                Rectangle().fill(Color.white.opacity(0.18)).frame(height: 1)
                                Rectangle().fill(Color.white.opacity(0.18)).frame(height: 1)
                            }
                        )
                }
            }
            .offset(x: 38, y: -12)

            // Pitched artisan terracotta-clay gable roof with dormer & glowing round attic window
            ZStack(alignment: .bottom) {
                GableRoofShape()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xCD6B45), Color(hex: 0xA64B2C)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 162, height: 48)
                    .overlay(GableRoofShape().stroke(Color(hex: 0xFAF3E3), lineWidth: 2.2))
                    .shadow(color: Color.black.opacity(0.12), radius: 4, y: 2)

                GableRoofShape()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xFCF7EA), Color(hex: 0xEFE1C4)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 112, height: 34)
                    .offset(y: 1)

                atticPortholeWindow
                    .offset(y: -7)
            }
        }
    }

    private var atticPortholeWindow: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(hex: 0xFFFCE3), Color(hex: 0xFFD97D)],
                        center: .center,
                        startRadius: 2,
                        endRadius: 12
                    )
                )
                .opacity(lightsTwinkle ? 1.0 : 0.85)
            Rectangle().fill(Color(hex: 0x8F4E27)).frame(width: 1.6, height: 18)
            Rectangle().fill(Color(hex: 0x8F4E27)).frame(width: 18, height: 1.6)
            Circle().stroke(Color(hex: 0x8F4E27), lineWidth: 2.2)
        }
        .frame(width: 20, height: 20)
    }

    private var stripedAwningSection: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x1D6E40), Color(hex: 0x0F4828)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 158, height: 7)
                .offset(y: 2)

            ZStack(alignment: .bottom) {
                HStack(spacing: 0) {
                    ForEach(0..<9, id: \.self) { idx in
                        awningStripeColumn(isEmerald: idx % 2 == 0)
                    }
                }
                .frame(width: 170)
                .clipShape(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 10,
                        bottomLeadingRadius: 6,
                        bottomTrailingRadius: 6,
                        topTrailingRadius: 10
                    )
                )
                .shadow(color: Color(hex: 0x0A2E19).opacity(0.22), radius: 6, y: 4)

                bistroFairyLightsRow
                    .offset(y: 5)
            }
        }
    }

    private func awningStripeColumn(isEmerald: Bool) -> some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(
                    isEmerald
                        ? LinearGradient(colors: [Color(hex: 0x1B6B3E), Color(hex: 0x104B2A)], startPoint: .top, endPoint: .bottom)
                        : LinearGradient(colors: [Color(hex: 0xFCF9F2), Color(hex: 0xEFE6D6)], startPoint: .top, endPoint: .bottom)
                )
                .frame(height: 24)
            UnevenRoundedRectangle(
                topLeadingRadius: 0,
                bottomLeadingRadius: 8,
                bottomTrailingRadius: 8,
                topTrailingRadius: 0
            )
            .fill(isEmerald ? Color(hex: 0x0C3D21) : Color(hex: 0xE2D7C5))
            .frame(height: 7)
        }
    }

    private var bistroFairyLightsRow: some View {
        HStack(spacing: 22) {
            ForEach(0..<6, id: \.self) { idx in
                let bright = (idx % 2 == 0) ? lightsTwinkle : !lightsTwinkle
                ZStack {
                    Circle()
                        .fill(Color(hex: 0xFFE68A).opacity(bright ? 0.65 : 0.25))
                        .frame(width: 12, height: 12)
                        .blur(radius: 2.5)
                    Circle()
                        .fill(bright ? Color(hex: 0xFFFCE3) : Color(hex: 0xFFD266))
                        .frame(width: 4.5, height: 4.5)
                }
            }
        }
    }

    private var facadeWallSection: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0xFCF7EB), Color(hex: 0xF1E4C9)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 152, height: 84)
                .overlay(alignment: .top) {
                    LinearGradient(colors: [Color(hex: 0x0D311C).opacity(0.14), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 14)
                }
                .overlay(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(LinearGradient(colors: [Color(hex: 0xBC895C), Color(hex: 0x9C6B42)], startPoint: .top, endPoint: .bottom))
                        .frame(height: 14)
                }
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Color(hex: 0xD8C29E), lineWidth: 1.1))
                .shadow(color: Color(hex: 0x0C3A1F).opacity(0.20), radius: 10, y: 5)

            HStack(alignment: .bottom, spacing: 8) {
                bakeryDisplayWindow.padding(.bottom, 10)
                cafeDoorSection
                pickupCounterWindow.padding(.bottom, 14)
            }

            HStack {
                pottedShrub.offset(x: -10, y: 2)
                Spacer()
                pottedShrub.offset(x: 10, y: 2)
            }
            .frame(width: 156)
        }
    }

    private var bakeryDisplayWindow: some View {
        VStack(spacing: 0) {
            ZStack {
                UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 4, bottomTrailingRadius: 4, topTrailingRadius: 16)
                    .fill(LinearGradient(colors: [Color(hex: 0xFFF9DD), Color(hex: 0xF9D384)], startPoint: .top, endPoint: .bottom))

                VStack(spacing: 5) {
                    HStack(spacing: 4) {
                        Capsule().fill(Color(hex: 0xD87624)).frame(width: 11, height: 6)
                        Circle().fill(Color(hex: 0xE85A4F)).frame(width: 7, height: 7)
                    }
                    Rectangle().fill(Color(hex: 0xA86432)).frame(height: 1.8)
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2).fill(Color(hex: 0xF5F5F5)).frame(width: 10, height: 7)
                            .overlay(Circle().fill(Color(hex: 0xE84B4B)).frame(width: 3.5, height: 3.5).offset(y: -3))
                        RoundedRectangle(cornerRadius: 2).fill(FoodLoopColors.leaf).frame(width: 9, height: 7)
                    }
                }
                .padding(.top, 5)
                .padding(.horizontal, 5)

                windowGlassGlare
            }
            .frame(width: 40, height: 42)
            .overlay(
                UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 4, bottomTrailingRadius: 4, topTrailingRadius: 16)
                    .stroke(Color(hex: 0x8F4E27), lineWidth: 2.2)
            )

            // Terracotta flower window box
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color(hex: 0xC85E32))
                    .frame(width: 44, height: 8)
                    .offset(y: 4)
                HStack(spacing: -2) {
                    Circle().fill(Color(hex: 0x35A853)).frame(width: 9, height: 9)
                    Circle().fill(Color(hex: 0xFF7B6B)).frame(width: 6, height: 6).offset(y: -2)
                    Circle().fill(Color(hex: 0x2E9648)).frame(width: 10, height: 10)
                    Circle().fill(Color(hex: 0xFFD95A)).frame(width: 6, height: 6).offset(y: -2)
                    Circle().fill(Color(hex: 0x45B85A)).frame(width: 9, height: 9)
                }
            }
            .offset(y: -2)
        }
    }

    private var cafeDoorSection: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                ZStack(alignment: .top) {
                    UnevenRoundedRectangle(topLeadingRadius: 14, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 14)
                        .fill(LinearGradient(colors: [Color(hex: 0x9C5527), Color(hex: 0x733A16)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 34, height: 56)

                    UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 10)
                        .fill(LinearGradient(colors: [Color(hex: 0xFFF6CC), Color(hex: 0xF7C768)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 24, height: 26)
                        .padding(.top, 5)
                        .overlay(
                            RoundedRectangle(cornerRadius: 2)
                                .fill(FoodLoopColors.forest)
                                .frame(width: 14, height: 6)
                                .offset(y: 4)
                        )

                    Circle()
                        .fill(Color(hex: 0xFFE082))
                        .frame(width: 4.5, height: 4.5)
                        .offset(x: 10, y: 36)
                }

                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(hex: 0xE8D5B5))
                    .frame(width: 42, height: 5)
            }

            ZStack {
                Circle()
                    .fill(Color(hex: 0xFFE382).opacity(lightsTwinkle ? 0.55 : 0.25))
                    .frame(width: 16, height: 16)
                    .blur(radius: 3)
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(hex: 0xFFF7CE))
                    .frame(width: 5, height: 7)
                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color(hex: 0x4E342E), lineWidth: 1))
            }
            .offset(x: 6, y: 6)
        }
    }

    private var pickupCounterWindow: some View {
        VStack(spacing: 0) {
            ZStack {
                UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 4, bottomTrailingRadius: 4, topTrailingRadius: 16)
                    .fill(LinearGradient(colors: [Color(hex: 0xFBF4DC), Color(hex: 0xEAD4A2)], startPoint: .top, endPoint: .bottom))

                VStack(spacing: 4) {
                    ZStack {
                        Circle().fill(Color.white.opacity(0.95)).frame(width: 19, height: 19)
                            .shadow(color: Color(hex: 0x0F4828).opacity(0.15), radius: 2, y: 1)
                        Image(systemName: "leaf.fill")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Color(hex: 0x166537))
                    }
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(LinearGradient(colors: [Color(hex: 0xC9935B), Color(hex: 0xAE7944)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 15, height: 10)
                }
                .padding(.top, 3)

                windowGlassGlare
            }
            .frame(width: 40, height: 42)
            .overlay(
                UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 4, bottomTrailingRadius: 4, topTrailingRadius: 16)
                    .stroke(Color(hex: 0x6E3F22), lineWidth: 2.1)
            )

            RoundedRectangle(cornerRadius: 3)
                .fill(Color(hex: 0x7A4728))
                .frame(width: 46, height: 6)
        }
    }

    private var windowGlassGlare: some View {
        Path { p in
            p.move(to: CGPoint(x: 6, y: 36))
            p.addLine(to: CGPoint(x: 24, y: 6))
            p.addLine(to: CGPoint(x: 31, y: 6))
            p.addLine(to: CGPoint(x: 13, y: 36))
            p.closeSubpath()
        }
        .fill(Color.white.opacity(0.30))
    }

    private var pottedShrub: some View {
        VStack(spacing: -3) {
            ZStack {
                Circle().fill(Color(hex: 0x2F9647)).frame(width: 17, height: 17)
                Circle().fill(Color(hex: 0x56C75B)).frame(width: 11, height: 11).offset(x: -2, y: -3)
            }
            UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: 5, bottomTrailingRadius: 5, topTrailingRadius: 2)
                .fill(Color(hex: 0xC66337))
                .frame(width: 13, height: 9)
        }
    }

    private var hangingSignboard: some View {
        VStack(spacing: 0) {
            // Wrought-iron horizontal arm
            HStack(spacing: 0) {
                Rectangle().fill(Color(hex: 0x37474F)).frame(width: 24, height: 2.5)
                Circle().fill(Color(hex: 0x37474F)).frame(width: 4, height: 4)
            }
            // Gently swaying wooden circular FoodLoop plaque
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Rectangle().fill(Color(hex: 0x546E7A)).frame(width: 1.4, height: 5)
                    Rectangle().fill(Color(hex: 0x546E7A)).frame(width: 1.4, height: 5)
                }
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(FoodLoopColors.forest)
                        .frame(width: 24, height: 20)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(Color(hex: 0xFFE39E), lineWidth: 1.4)
                        )
                        .shadow(color: .black.opacity(0.18), radius: 3, y: 2)
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color(hex: 0x99FBB6))
                }
            }
            .rotationEffect(.degrees(breezeSway ? 5.0 : -4.0), anchor: .top)
            .offset(x: 4)
        }
    }

    private var sidewalkChalkboardMenu: some View {
        ZStack(alignment: .bottom) {
            // Back easel leg
            Rectangle()
                .fill(Color(hex: 0x795548))
                .frame(width: 3, height: 24)
                .rotationEffect(.degrees(-14))
                .offset(x: 6)

            // Chalkboard face with wooden frame
            ZStack {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color(hex: 0x263A2F))
                    .frame(width: 20, height: 24)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(Color(hex: 0xA86A3D), lineWidth: 2)
                    )
                VStack(spacing: 3) {
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 6.5, weight: .bold))
                        .foregroundStyle(Color(hex: 0x7CFF9E))
                    Capsule().fill(Color.white.opacity(0.85)).frame(width: 10, height: 1.5)
                    Capsule().fill(Color(hex: 0xFFE082)).frame(width: 8, height: 1.5)
                }
            }
            .rotationEffect(.degrees(6))
        }
    }
}

/// Smooth curling warm baking smoke wisps rising gently from the boutique café chimney.
private struct ChimneyAromaSmokeView: View {
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(
            .animation(
                minimumInterval: FoodLoopMotionBudget.frameInterval(standardFPS: 30, lowPowerFPS: 15),
                paused: scenePhase != .active
            )
        ) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                for i in 0..<4 {
                    let phase = (t * 0.34 + Double(i) * 0.25).truncatingRemainder(dividingBy: 1.0)
                    let x = size.width * 0.5 + sin(phase * .pi * 2.4 + Double(i)) * (4.0 + phase * 8.0) + phase * 10.0
                    let y = size.height - phase * size.height
                    let r = 3.5 + phase * 7.5
                    let alpha = max(0, sin(phase * .pi) * 0.42)
                    let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(alpha)))
                }
            }
            .frame(width: 44, height: 42)
        }
        .allowsHitTesting(false)
    }
}

/// Stylized multi-layered park tree with slender trunk & dappled sunlight crown.
private struct StylizedParkTree: View {
    let height: CGFloat
    let canopyTint: Color
    let highlightTint: Color

    var body: some View {
        VStack(spacing: -14) {
            ZStack {
                Circle()
                    .fill(canopyTint)
                    .frame(width: height * 0.64, height: height * 0.64)
                Circle()
                    .fill(highlightTint)
                    .frame(width: height * 0.44, height: height * 0.44)
                    .offset(x: -height * 0.08, y: -height * 0.10)
                Circle()
                    .fill(canopyTint.opacity(0.92))
                    .frame(width: height * 0.42, height: height * 0.42)
                    .offset(x: height * 0.14, y: height * 0.06)
            }
            RoundedRectangle(cornerRadius: 2.5)
                .fill(Color(hex: 0x7A4D31))
                .frame(width: max(4, height * 0.10), height: height * 0.42)
        }
    }
}

/// Subtle elevated Bangkok BTS Skytrain viaduct & quietly gliding 3-car white-and-emerald train
/// adding unmistakable local Bangkok character and serene kinetic depth behind the hills.
private struct AmbientBangkokSkytrain: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let stageWidth: CGFloat

    var body: some View {
        ZStack(alignment: .bottom) {
            // Minimalist elevated viaduct beam + evenly spaced pale-sage concrete piers
            VStack(spacing: 0) {
                Rectangle()
                    .fill(Color(hex: 0xC6DCD0).opacity(0.82))
                    .frame(width: stageWidth, height: 3.5)
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(Color(hex: 0x9FBFB0).opacity(0.55))
                            .frame(height: 1.2)
                    }
                HStack(spacing: max(48, stageWidth * 0.20)) {
                    ForEach(0..<5, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(Color(hex: 0xB8D2C5).opacity(0.60))
                            .frame(width: 5.5, height: 22)
                    }
                }
            }

            // Gliding 3-car Bangkok Skytrain seated smoothly atop the viaduct
            if reduceMotion {
                skytrainCarSet
                    .offset(x: -stageWidth * 0.22, y: -25.5)
            } else {
                TimelineView(
                    .animation(
                        minimumInterval: FoodLoopMotionBudget.frameInterval(standardFPS: 30, lowPowerFPS: 15),
                        paused: scenePhase != .active
                    )
                ) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let cycle = (t / 15.0).truncatingRemainder(dividingBy: 1.0)
                    let travelSpan = stageWidth + 190
                    let xPos = -travelSpan * 0.5 + CGFloat(cycle) * travelSpan
                    skytrainCarSet
                        .offset(x: xPos, y: -25.5)
                }
            }
        }
        .frame(width: stageWidth, height: 34, alignment: .bottom)
        .allowsHitTesting(false)
    }

    private var skytrainCarSet: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { idx in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.96), Color(hex: 0xE8F1EC)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 28, height: 9.5)
                        .overlay(
                            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                .stroke(Color(hex: 0x97BAA9).opacity(0.45), lineWidth: 0.6)
                        )

                    // Signature emerald transit stripe along lower body
                    Rectangle()
                        .fill(Color(hex: 0x1D7A47).opacity(0.85))
                        .frame(width: 26, height: 1.8)
                        .padding(.bottom, 1.5)

                    // Soft warm glowing cabin windows
                    HStack(spacing: 2.5) {
                        ForEach(0..<4, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 0.8)
                                .fill(Color(hex: 0xFFE9A8).opacity(0.88))
                                .frame(width: 4, height: 3)
                        }
                    }
                    .padding(.bottom, 4.5)
                }
                .overlay(alignment: .trailing) {
                    if idx == 2 {
                        Circle()
                            .fill(Color(hex: 0xFFF3B0))
                            .frame(width: 2.5, height: 2.5)
                            .offset(x: -1, y: 1.5)
                    }
                }
            }
        }
        .shadow(color: Color(hex: 0x1A4D32).opacity(0.12), radius: 2, y: 1)
    }
}

/// Delicate catenary café festoon string-light garland draped from the vintage streetlamp to the awning.
private struct CafeFestoonGarland: View {
    let spanWidth: CGFloat
    let twinkle: Bool

    var body: some View {
        ZStack {
            // Subtle sagging dark-olive wire curve
            Path { p in
                p.move(to: CGPoint(x: 0, y: 2))
                p.addQuadCurve(
                    to: CGPoint(x: spanWidth, y: 8),
                    control: CGPoint(x: spanWidth * 0.48, y: 24)
                )
            }
            .stroke(Color(hex: 0x264433).opacity(0.58), lineWidth: 1.0)

            // 5 softly glowing warm Edison bulbs along the catenary curve
            ForEach(0..<5, id: \.self) { idx in
                let u = CGFloat(idx + 1) / 6.0
                let x = spanWidth * u
                let y = (1 - u) * (1 - u) * 2 + 2 * (1 - u) * u * 24 + u * u * 8
                let bright = (idx % 2 == 0) ? twinkle : !twinkle

                ZStack {
                    Circle()
                        .fill(Color(hex: 0xFFE38A).opacity(bright ? 0.52 : 0.22))
                        .frame(width: 11, height: 11)
                        .blur(radius: 2.2)
                    Circle()
                        .fill(bright ? Color(hex: 0xFFFCE6) : Color(hex: 0xFFD978))
                        .frame(width: 3.8, height: 3.8)
                }
                .position(x: x, y: y + 2)
            }
        }
        .frame(width: spanWidth, height: 28)
        .allowsHitTesting(false)
    }
}

/// Layered foreground botanical shrub cluster softly framing the left and right edges of the sidewalk.
private struct ForegroundBotanicalCluster: View {
    let flip: Bool

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Circle()
                .fill(Color(hex: 0x175230))
                .frame(width: 34, height: 34)
                .offset(x: 0, y: 8)
            Circle()
                .fill(Color(hex: 0x277748))
                .frame(width: 26, height: 26)
                .offset(x: 18, y: 9)
            Circle()
                .fill(Color(hex: 0x459A64))
                .frame(width: 17, height: 17)
                .offset(x: 8, y: 3)
        }
        .frame(width: 46, height: 28)
        .scaleEffect(x: flip ? -1 : 1, y: 1)
    }
}

/// Charming vintage dark-green sidewalk bistro streetlamp with warm glowing glass lantern.
private struct VintageBistroStreetlamp: View {
    let glowPulse: Bool

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: 0xFFE891).opacity(glowPulse ? 0.65 : 0.35), .clear],
                            center: .center,
                            startRadius: 2,
                            endRadius: 22
                        )
                    )
                    .frame(width: 44, height: 44)

                VStack(spacing: 0) {
                    TriangleRoofShape()
                        .fill(Color(hex: 0x1E3A2A))
                        .frame(width: 14, height: 5)
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(Color(hex: 0xFFF9D6))
                        .frame(width: 9, height: 12)
                        .overlay(RoundedRectangle(cornerRadius: 2.5).stroke(Color(hex: 0x1E3A2A), lineWidth: 1.4))
                }
            }
            Rectangle()
                .fill(Color(hex: 0x264433))
                .frame(width: 3.2, height: 52)
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(hex: 0x1E3A2A))
                .frame(width: 10, height: 7)
        }
    }
}

/// Soft diagonal golden sunlight rays shimmering delicately over the storybook scene.
private struct SunbeamOverlay: View {
    let width: CGFloat
    let height: CGFloat
    let shimmer: Bool

    var body: some View {
        HStack(spacing: width * 0.12) {
            ForEach(0..<3, id: \.self) { idx in
                LinearGradient(
                    colors: [
                        Color(hex: 0xFFF3C4).opacity(shimmer ? 0.24 : 0.12),
                        Color(hex: 0xFFF3C4).opacity(0.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(width: 34 + CGFloat(idx) * 12, height: height * 1.35)
                .rotationEffect(.degrees(-22))
            }
        }
        .offset(x: -width * 0.08, y: -height * 0.1)
        .allowsHitTesting(false)
    }
}

/// 60fps sunlit pollen motes & fluttering breeze leaves floating peacefully across the scene.
private struct StorybookAtmosphereCanvas: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        if !reduceMotion {
            TimelineView(
                .animation(
                    minimumInterval: FoodLoopMotionBudget.frameInterval(standardFPS: 30, lowPowerFPS: 15),
                    paused: scenePhase != .active
                )
            ) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    // Warm floating sunlit dust motes
                    for i in 0..<14 {
                        let seed = Double(i) * 1.913
                        let progress = (t * (0.045 + Double(i % 3) * 0.015) + seed).truncatingRemainder(dividingBy: 1.0)
                        let x = (sin(seed * 5.2) * 0.5 + 0.5) * size.width + sin(t * 0.8 + seed) * 12.0
                        let y = (1.0 - progress) * (size.height * 0.82)
                        let twinkle = 0.4 + 0.6 * sin(t * 2.1 + seed * 3.0)
                        let alpha = min(progress * 4.0, (1.0 - progress) * 4.0, 1.0) * twinkle * 0.55
                        let r = 1.5 + Double(i % 3) * 0.8
                        let color = (i % 2 == 0) ? Color(hex: 0xFFE68A).opacity(alpha) : Color(hex: 0xA8FBC2).opacity(alpha)
                        context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(color))
                    }

                    // 3 gentle fluttering emerald breeze leaves gliding left-to-right
                    for j in 0..<3 {
                        let seed = Double(j) * 2.7
                        let p = (t * 0.085 + seed).truncatingRemainder(dividingBy: 1.0)
                        let lx = -14 + p * (size.width + 28)
                        let ly = size.height * (0.24 + Double(j) * 0.16) + sin(p * .pi * 4.0 + seed) * 12.0
                        let alpha = min(p * 5.0, (1.0 - p) * 5.0, 1.0) * 0.48
                        var leafCtx = context
                        leafCtx.translateBy(x: lx, y: ly)
                        leafCtx.rotate(by: .radians(sin(t * 2.4 + seed) * 0.6 + 0.4))
                        let leafRect = CGRect(x: -5, y: -2.4, width: 10, height: 4.8)
                        leafCtx.fill(Path(ellipseIn: leafRect), with: .color(FoodLoopColors.leaf.opacity(alpha)))
                    }
                }
            }
            .allowsHitTesting(false)
        }
    }
}

private struct AmbientRiderFrame {
    let posX: CGFloat
    let speedNorm: Double
    let pitch: Double
    let showPickupPop: Bool
    let pickupPopProgress: Double
    let wheelDegrees: Double
    let bounceY: CGFloat
    let scarfWave: Double
    let steamPhase: Double

    static func evaluate(at t: TimeInterval, stageWidth: CGFloat) -> AmbientRiderFrame {
        let cycle: Double = 9.4
        let u = (t.truncatingRemainder(dividingBy: cycle)) / cycle

        let xStart = -(stageWidth * 0.5 + 125)
        let xStop: CGFloat = 14
        let xEnd = (stageWidth * 0.5 + 135)

        let posX: CGFloat
        let speedNorm: Double
        let pitch: Double
        let showPickupPop: Bool
        let pickupPopProgress: Double
        let wheelDegrees: Double

        if u < 0.36 {
            let p = u / 0.36
            let eased = 1.0 - pow(1.0 - p, 3.0)
            posX = xStart + (xStop - xStart) * CGFloat(eased)
            speedNorm = max(0, pow(1.0 - p, 2.0))
            pitch = p > 0.72 ? sin((p - 0.72) / 0.28 * .pi) * 2.8 : 0.4
            showPickupPop = false
            pickupPopProgress = 0
            wheelDegrees = eased * 980.0
        } else if u < 0.60 {
            let p = (u - 0.36) / 0.24
            posX = xStop
            speedNorm = 0
            pitch = p < 0.18 ? -sin(p / 0.18 * .pi) * 1.4 : 0
            showPickupPop = true
            pickupPopProgress = p
            wheelDegrees = 980.0
        } else if u < 0.94 {
            let p = (u - 0.60) / 0.34
            let eased = pow(p, 2.3)
            posX = xStop + (xEnd - xStop) * CGFloat(eased)
            speedNorm = min(1.0, pow(p, 1.3) * 1.25)
            pitch = -sin(min(1.0, p * 2.0) * .pi) * 3.4
            showPickupPop = false
            pickupPopProgress = 0
            wheelDegrees = 980.0 + eased * 1120.0
        } else {
            posX = xEnd + 40
            speedNorm = 0
            pitch = 0
            showPickupPop = false
            pickupPopProgress = 0
            wheelDegrees = 0
        }

        let bounceY: CGFloat = speedNorm > 0.05
            ? CGFloat(sin(t * (10.0 + speedNorm * 10.0)) * (0.9 + speedNorm * 1.4))
            : CGFloat(sin(t * 28.0) * 0.45)

        let scarfWave = speedNorm > 0.05 ? sin(t * (7.0 + speedNorm * 8.0)) : sin(t * 3.2) * 0.25
        let steamPhase = (t * 0.65).truncatingRemainder(dividingBy: 1.0)

        return AmbientRiderFrame(
            posX: posX,
            speedNorm: speedNorm,
            pitch: pitch,
            showPickupPop: showPickupPop,
            pickupPopProgress: pickupPopProgress,
            wheelDegrees: wheelDegrees,
            bounceY: bounceY,
            scarfWave: scarfWave,
            steamPhase: steamPhase
        )
    }
}

/// Realistic physics-coupled micro-story rider along the Welcome foreground road:
/// smoothly decelerates into the boutique café -> stops briefly with glowing pickup heart bubble ->
/// accelerates smoothly with throttle pitch & progressively spinning wheels!
private struct AmbientWelcomeCruisingRider: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let stageWidth: CGFloat

    var body: some View {
        let pickupBadgeText = FL.t("รับอาหารพร้อมส่งต่อ!", "Fresh meal pickup!")

        if reduceMotion {
            FoodLoopMotorcycleRiderIllustration(
                wheelAngle: 0,
                bounceY: 0,
                scarfWave: 0,
                steamPhase: 0.4,
                speedFactor: 0,
                showSpeedLines: false,
                showArrivalSparkle: true
            )
            .scaleEffect(0.58)
            .frame(width: 136, height: 86)
            .offset(x: 16)
        } else {
            TimelineView(.animation(minimumInterval: FoodLoopMotionBudget.frameInterval(standardFPS: 60, lowPowerFPS: 24))) { timeline in
                let frame = AmbientRiderFrame.evaluate(
                    at: timeline.date.timeIntervalSinceReferenceDate,
                    stageWidth: stageWidth
                )
                riderFrameView(frame, badgeText: pickupBadgeText)
            }
        }
    }

    private func riderFrameView(_ frame: AmbientRiderFrame, badgeText: String) -> some View {
        ZStack {
            FoodLoopMotorcycleRiderIllustration(
                wheelAngle: frame.wheelDegrees,
                bounceY: frame.bounceY,
                scarfWave: frame.scarfWave,
                steamPhase: frame.steamPhase,
                pitchDegrees: frame.pitch,
                speedFactor: frame.speedNorm,
                showSpeedLines: frame.speedNorm > 0.28,
                showArrivalSparkle: frame.showPickupPop && frame.pickupPopProgress > 0.2
            )
            .scaleEffect(0.58)
            .frame(width: 136, height: 86)

            if frame.showPickupPop {
                let popAlpha = sin(min(1.0, frame.pickupPopProgress) * .pi)
                HStack(spacing: 4) {
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Color(hex: 0x7CE89F))
                    Text(badgeText)
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(Color(hex: 0x0F4828).opacity(0.92))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.28), lineWidth: 0.9))
                .shadow(color: Color(hex: 0x0A2E19).opacity(0.24), radius: 6, y: 2)
                .scaleEffect(0.84 + popAlpha * 0.18)
                .opacity(popAlpha)
                .offset(x: -10, y: -52 - CGFloat(frame.pickupPopProgress) * 12)
            }
        }
        .offset(x: frame.posX)
    }
}

// MARK: - 2. High-Detail Realistic FoodLoop Eco-Scooter, Rider & Food Order

/// Multi-layered Vespa-inspired FoodLoop scooter with realistic metallic rims, brake rotors,
/// coiled rear shock, glossy fairing reflections, aero windshield, volumetric headlight pool,
/// friendly helmeted rider with physics-driven scarf, and insulated FoodLoop thermal box
/// topped with a warm takeaway parcel & smooth curling steam ribbons.
public struct FoodLoopMotorcycleRiderIllustration: View {
    var wheelAngle: Double
    var rearWheelAngle: Double?
    var frontWheelLift: CGFloat = 0
    var bounceY: CGFloat
    var scarfWave: Double
    var steamPhase: Double
    var pitchDegrees: Double = 0
    var speedFactor: Double = 1.0
    var showSpeedLines: Bool = true
    var showArrivalSparkle: Bool = false
    var exhaustFlameIntensity: Double = 0
    var flamePhase: Double = 0

    public init(
        wheelAngle: Double = 0,
        rearWheelAngle: Double? = nil,
        frontWheelLift: CGFloat = 0,
        bounceY: CGFloat = 0,
        scarfWave: Double = 0,
        steamPhase: Double = 0.5,
        pitchDegrees: Double = 0,
        speedFactor: Double = 1.0,
        showSpeedLines: Bool = true,
        showArrivalSparkle: Bool = false,
        exhaustFlameIntensity: Double = 0,
        flamePhase: Double = 0
    ) {
        self.wheelAngle = wheelAngle
        self.rearWheelAngle = rearWheelAngle
        self.frontWheelLift = frontWheelLift
        self.bounceY = bounceY
        self.scarfWave = scarfWave
        self.steamPhase = steamPhase
        self.pitchDegrees = pitchDegrees
        self.speedFactor = speedFactor
        self.showSpeedLines = showSpeedLines
        self.showArrivalSparkle = showArrivalSparkle
        self.exhaustFlameIntensity = exhaustFlameIntensity
        self.flamePhase = flamePhase
    }

    public var body: some View {
        ZStack {
            // Soft elliptical road shadow reacting to suspension bounce
            Ellipse()
                .fill(Color.black.opacity(0.22))
                .frame(width: 152 - bounceY * 2, height: 13)
                .blur(radius: 2)
                .offset(x: 4, y: 62)

            exhaustTarmacGlow
            headlightRoadPool
            speedLinesLayer
            burnoutSmokeLayer

            // Rear spinning realistic alloy wheel with brake rotor
            realisticWheel(angle: rearWheelAngle ?? wheelAngle)
                .offset(x: -44, y: 42)

            // Front spinning realistic alloy wheel (lifts cleanly off tarmac on launch pitch!)
            realisticWheel(angle: wheelAngle)
                .offset(x: 52, y: 42 - frontWheelLift)

            // Suspended chassis + rider + food order group
            ZStack {
                headlightBeamLayer
                exhaustMufflerGroup

                // Visible coiled rear shock absorber spring
                Capsule()
                    .fill(Color(hex: 0xB0BEC5))
                    .frame(width: 6, height: 24)
                    .overlay(
                        VStack(spacing: 2.5) {
                            ForEach(0..<4, id: \.self) { _ in
                                Capsule().fill(FoodLoopColors.accent).frame(width: 8, height: 2)
                            }
                        }
                    )
                    .rotationEffect(.degrees(22))
                    .offset(x: -36, y: 28)

                // Front telescopic metallic fork leg
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: 0xECEFF1), Color(hex: 0x78909C)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 7, height: 50)
                    .rotationEffect(.degrees(-19))
                    .offset(x: 44, y: 20)

                // Rear metallic carrier rack
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color(hex: 0x37474F))
                    .frame(width: 48, height: 5.5)
                    .offset(x: -54, y: 11)

                // --- RIDER FIGURE ---
                riderFigure

                // --- INSULATED FOODLOOP THERMAL BOX + TAKEAWAY PARCEL ---
                foodOrderCarrierBox
                    .offset(x: -57, y: -15)

                // --- SCULPTED GLOSSY ECO-SCOOTER BODY ---
                scooterBodyFairing

                // Subtle golden arrival sparkle accents
                if showArrivalSparkle {
                    Image(systemName: "sparkle")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color(hex: 0xFFE066))
                        .shadow(color: Color(hex: 0xFFE066).opacity(0.6), radius: 4)
                        .offset(x: 56, y: -44)
                    Image(systemName: "sparkle")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color(hex: 0x7CFF9E))
                        .offset(x: -44, y: -56)
                }
            }
            .offset(y: bounceY)
            .rotationEffect(.degrees(pitchDegrees), anchor: .bottom)
        }
        .frame(width: 236, height: 150)
    }

    @ViewBuilder
    private var exhaustTarmacGlow: some View {
        if exhaustFlameIntensity > 0.05 {
            let glowStrength = min(1.0, exhaustFlameIntensity)
            let glowW: CGFloat = 92 + CGFloat(glowStrength) * 32
            Ellipse()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(hex: 0xFF6D00).opacity(0.45 * glowStrength),
                            Color(hex: 0xFF3D00).opacity(0.18 * glowStrength),
                            .clear
                        ],
                        center: .center,
                        startRadius: 4,
                        endRadius: 52
                    )
                )
                .frame(width: glowW, height: 18)
                .offset(x: -96, y: 60)
        }
    }

    private var headlightRoadPool: some View {
        let opacityBoost = min(0.24, exhaustFlameIntensity * 0.16)
        return Ellipse()
            .fill(
                RadialGradient(
                    colors: [Color(hex: 0xFFE99A).opacity(0.32 + opacityBoost), .clear],
                    center: .center,
                    startRadius: 4,
                    endRadius: 56
                )
            )
            .frame(width: 110, height: 18)
            .offset(x: 112, y: 60)
    }

    @ViewBuilder
    private var speedLinesLayer: some View {
        if showSpeedLines && speedFactor > 0.18 {
            VStack(alignment: .trailing, spacing: 7) {
                Capsule()
                    .fill(LinearGradient(colors: [.clear, Color.white.opacity(0.55 * speedFactor)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: CGFloat(34 + 24 * speedFactor), height: 2.5)
                Capsule()
                    .fill(LinearGradient(colors: [.clear, FoodLoopColors.leaf.opacity(0.38 * speedFactor)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: CGFloat(44 + 28 * speedFactor), height: 2.2)
                    .offset(x: -12)
                Capsule()
                    .fill(LinearGradient(colors: [.clear, Color(hex: 0xFFE39E).opacity(0.42 * speedFactor)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: CGFloat(24 + 18 * speedFactor), height: 2)
            }
            .offset(x: -116, y: 12)
        }
    }

    @ViewBuilder
    private var burnoutSmokeLayer: some View {
        if exhaustFlameIntensity > 0.42 {
            let smokeAlpha = min(1.0, (exhaustFlameIntensity - 0.42) * 1.45)
            ZStack {
                ForEach(0..<3, id: \.self) { idx in
                    burnoutPuff(idx: idx, smokeAlpha: smokeAlpha)
                }
            }
        }
    }

    private func burnoutPuff(idx: Int, smokeAlpha: Double) -> some View {
        let p = (flamePhase * 0.65 + Double(idx) * 0.33).truncatingRemainder(dividingBy: 1.0)
        let diam: CGFloat = CGFloat(10.0 + p * 20.0)
        let alpha = max(0.0, (1.0 - p) * 0.52 * smokeAlpha)
        let dx: CGFloat = -64 - CGFloat(p) * 52
        let dy: CGFloat = 54 - CGFloat(p) * 18
        return Circle()
            .fill(Color.white.opacity(alpha))
            .frame(width: diam, height: diam)
            .blur(radius: 2.5)
            .offset(x: dx, y: dy)
    }

    private var headlightBeamLayer: some View {
        let clampedFlame = min(1.0, exhaustFlameIntensity)
        let beamAlpha = 0.48 + min(0.28, exhaustFlameIntensity * 0.20)
        let beamW: CGFloat = 104 + CGFloat(clampedFlame) * 22
        let beamX: CGFloat = 106 + CGFloat(clampedFlame) * 10
        return HeadlightBeamShape()
            .fill(
                LinearGradient(
                    colors: [
                        Color(hex: 0xFFF0AD).opacity(beamAlpha),
                        Color(hex: 0xFFE68A).opacity(0.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(width: beamW, height: 48)
            .offset(x: beamX, y: 14)
    }

    private var exhaustMufflerGroup: some View {
        ZStack {
            if speedFactor > 0.12 && exhaustFlameIntensity < 0.2 {
                ForEach(0..<2, id: \.self) { idx in
                    ecoExhaustPuff(idx: idx)
                }
            }

            if exhaustFlameIntensity > 0.04 {
                ExhaustFlameJetView(
                    intensity: exhaustFlameIntensity,
                    phase: flamePhase
                )
                .rotationEffect(.degrees(-8), anchor: .trailing)
                .offset(x: -120, y: 42.5)
            }

            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0xCFD8DC), Color(hex: 0x78909C), Color(hex: 0x546E7A)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 36, height: 10)
                .overlay(
                    Capsule()
                        .fill(Color.white.opacity(0.45))
                        .frame(width: 22, height: 2.2)
                        .offset(y: -2)
                )
                .overlay(alignment: .leading) {
                    if exhaustFlameIntensity > 0.05 {
                        Capsule()
                            .fill(Color(hex: 0xFF8A00).opacity(min(0.85, exhaustFlameIntensity * 0.75)))
                            .frame(width: 5, height: 8)
                            .blur(radius: 1)
                    }
                }
                .rotationEffect(.degrees(-8))
                .offset(x: -56, y: 40)
        }
    }

    private func ecoExhaustPuff(idx: Int) -> some View {
        let p = (steamPhase + Double(idx) * 0.5).truncatingRemainder(dividingBy: 1.0)
        let diam: CGFloat = CGFloat(7.0 + p * 12.0)
        let alpha = max(0.0, (1.0 - p) * 0.44 * speedFactor)
        return Circle()
            .fill(Color.white.opacity(alpha))
            .frame(width: diam, height: diam)
            .blur(radius: 1.5)
            .offset(x: CGFloat(-74.0 - p * 30.0), y: CGFloat(41.0 - p * 8.0))
    }

    private func realisticWheel(angle: Double) -> some View {
        ZStack {
            // Rubber tire with deep tread shading
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(hex: 0x37474F), Color(hex: 0x1D272C)],
                        center: .topLeading,
                        startRadius: 4,
                        endRadius: 24
                    )
                )
                .frame(width: 43, height: 43)

            // Sidewall specular tire ring
            Circle()
                .stroke(Color.white.opacity(0.16), lineWidth: 1.6)
                .frame(width: 36, height: 36)

            // Dark alloy rim well
            Circle()
                .fill(Color(hex: 0x2E3D45))
                .frame(width: 27, height: 27)
                .overlay(Circle().stroke(Color(hex: 0xCFD8DC), lineWidth: 2.2))

            // Inner metallic brake rotor disc + warm orange brake caliper
            Circle()
                .fill(Color(hex: 0xB0BEC5).opacity(0.55))
                .frame(width: 16, height: 16)
            Capsule()
                .fill(FoodLoopColors.accentDeep)
                .frame(width: 6, height: 9)
                .offset(x: -7, y: -4)

            // Spinning 5-spoke metallic alloy wheel
            ZStack {
                ForEach(0..<5, id: \.self) { i in
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color.white, Color(hex: 0xB0BEC5)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 2.4, height: 11)
                        .offset(y: -5.5)
                        .rotationEffect(.degrees(Double(i) * 72))
                }
            }
            .rotationEffect(.degrees(angle))

            // Center emerald axle cap
            Circle()
                .fill(FoodLoopColors.forest)
                .frame(width: 8, height: 8)
                .overlay(Circle().stroke(Color.white, lineWidth: 1.4))
        }
    }

    private var scooterBodyFairing: some View {
        ZStack {
            // Sculpted glossy emerald rear body shell
            ScooterRearShellShape()
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x39BE60), FoodLoopColors.forest, Color(hex: 0x0F4B28)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 114, height: 43)
                .offset(x: -16, y: 24)
                .shadow(color: FoodLoopColors.forest.opacity(0.26), radius: 5, y: 3)

            // Glossy curved specular highlight on rear body fairing
            Capsule()
                .fill(Color.white.opacity(0.32))
                .frame(width: 52, height: 4)
                .rotationEffect(.degrees(-7))
                .offset(x: -34, y: 17)

            // Warm cream decorative stripe
            Capsule()
                .fill(FoodLoopColors.cream)
                .frame(width: 44, height: 4.5)
                .rotationEffect(.degrees(-8))
                .offset(x: -34, y: 24)

            // Glowing red rear taillight + amber indicator
            VStack(spacing: 1) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color(hex: 0xFF5252))
                    .frame(width: 7, height: 9)
                    .shadow(color: Color(hex: 0xFF5252).opacity(0.75), radius: 4)
                RoundedRectangle(cornerRadius: 2)
                    .fill(FoodLoopColors.accent)
                    .frame(width: 6, height: 4)
            }
            .offset(x: -70, y: 19)

            // Sculpted two-tone stitched leather seat
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x3B4850), Color(hex: 0x1F292E)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 54, height: 15)
                .overlay(
                    Capsule()
                        .stroke(Color(hex: 0x607D8B).opacity(0.45), lineWidth: 1)
                )
                .rotationEffect(.degrees(-4))
                .offset(x: -12, y: 7)

            // Curved Vespa-style front leg shield with specular ridge
            ScooterFrontShieldShape()
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x42C466), FoodLoopColors.forest, Color(hex: 0x10532C)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 45, height: 57)
                .offset(x: 34, y: 12)

            // Warm cream inner leg-shield apron
            Capsule()
                .fill(FoodLoopColors.cream)
                .frame(width: 8, height: 35)
                .rotationEffect(.degrees(-16))
                .offset(x: 24, y: 15)

            // Translucent curved aero windshield above handlebars!
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.55), Color(hex: 0xA8E8F5).opacity(0.22)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 7, height: 24)
                .overlay(Capsule().stroke(Color.white.opacity(0.75), lineWidth: 1))
                .rotationEffect(.degrees(-18))
                .offset(x: 47, y: -18)

            // Sculpted warm-amber front mudguard over front wheel
            Circle()
                .trim(from: 0.55, to: 0.94)
                .stroke(
                    LinearGradient(colors: [Color(hex: 0xFFBC66), FoodLoopColors.accentDeep], startPoint: .top, endPoint: .bottom),
                    style: StrokeStyle(lineWidth: 6.5, lineCap: .round)
                )
                .frame(width: 47, height: 47)
                .offset(x: 52, y: 40)

            // Steering stem + handlebar grip
            Capsule()
                .fill(Color(hex: 0x263238))
                .frame(width: 19, height: 6)
                .rotationEffect(.degrees(-14))
                .offset(x: 34, y: -15)

            // Chrome side mirror
            ZStack {
                Capsule()
                    .fill(Color(hex: 0x90A4AE))
                    .frame(width: 2.4, height: 13)
                    .rotationEffect(.degrees(15))
                Ellipse()
                    .fill(Color.white)
                    .frame(width: 11, height: 7.5)
                    .overlay(Ellipse().stroke(Color(hex: 0x607D8B), lineWidth: 1.5))
                    .offset(x: 2, y: -7)
            }
            .offset(x: 38, y: -23)

            // Bright glossy LED headlight housing + amber signal dot
            ZStack {
                Capsule()
                    .fill(
                        RadialGradient(
                            colors: [Color.white, Color(hex: 0xFFF4B8)],
                            center: .center,
                            startRadius: 1,
                            endRadius: 9
                        )
                    )
                    .frame(width: 13, height: 17)
                    .overlay(Capsule().stroke(Color(hex: 0xCFD8DC), lineWidth: 2))
                    .shadow(color: Color(hex: 0xFFE68A).opacity(0.88), radius: 7)
            }
            .offset(x: 53, y: 1)
        }
    }

    private var riderFigure: some View {
        ZStack {
            // Physics-driven flowing amber-gold silk scarf responding to speed
            Path { path in
                let amp = CGFloat(scarfWave) * (2.0 + CGFloat(speedFactor) * 4.5)
                let length = 22.0 + CGFloat(speedFactor) * 16.0
                path.move(to: CGPoint(x: 44, y: 14))
                path.addQuadCurve(
                    to: CGPoint(x: 44 - length, y: 13 + amp),
                    control: CGPoint(x: 44 - length * 0.5, y: 7 - amp)
                )
                path.addLine(to: CGPoint(x: 44 - length + 3, y: 20 + amp))
                path.addQuadCurve(
                    to: CGPoint(x: 44, y: 21),
                    control: CGPoint(x: 44 - length * 0.5, y: 16 - amp)
                )
                path.closeSubpath()
            }
            .fill(
                LinearGradient(
                    colors: [FoodLoopColors.accent, Color(hex: 0xFFE68F)],
                    startPoint: .trailing,
                    endPoint: .leading
                )
            )
            .frame(width: 52, height: 30)
            .offset(x: -23, y: -26)

            // Rider's seated leg & crisp sneaker
            ZStack {
                Capsule()
                    .fill(Color(hex: 0x263238))
                    .frame(width: 28, height: 13)
                    .rotationEffect(.degrees(12))
                    .offset(x: 2, y: 14)
                Capsule()
                    .fill(Color(hex: 0x1D262B))
                    .frame(width: 13, height: 28)
                    .rotationEffect(.degrees(-8))
                    .offset(x: 13, y: 26)
                Capsule()
                    .fill(Color.white)
                    .frame(width: 19, height: 8.5)
                    .overlay(Capsule().stroke(FoodLoopColors.forest, lineWidth: 1.5))
                    .offset(x: 19, y: 38)
            }

            // Rider's tailored FoodLoop windbreaker jacket
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x39BE60), FoodLoopColors.forest],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 29, height: 35)
                .overlay(
                    VStack(spacing: 4) {
                        Capsule().fill(Color.white.opacity(0.9)).frame(width: 19, height: 4)
                        Capsule().fill(Color(hex: 0x99FBB6).opacity(0.6)).frame(width: 14, height: 2)
                    }
                    .offset(y: -4)
                )
                .rotationEffect(.degrees(14))
                .offset(x: -2, y: -11)

            // Rider's bent arm & gloved hand gripping throttle
            ZStack {
                Capsule()
                    .fill(Color(hex: 0x289B49))
                    .frame(width: 31, height: 10)
                    .overlay(
                        Capsule()
                            .fill(Color.white.opacity(0.3))
                            .frame(width: 14, height: 2.5)
                            .offset(y: -2)
                    )
                    .rotationEffect(.degrees(8))
                    .offset(x: 15, y: -14)

                Circle()
                    .fill(Color(hex: 0x263238))
                    .frame(width: 9.5, height: 9.5)
                    .offset(x: 29, y: -12)
            }

            // Friendly Rider Head & Glossy Two-Tone Aerodynamic Helmet
            ZStack {
                // Warm smiling face
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: 0xFFE0C4), Color(hex: 0xF7C19A)],
                            center: .center,
                            startRadius: 2,
                            endRadius: 14
                        )
                    )
                    .frame(width: 25, height: 25)
                    .offset(x: 2, y: 1)

                // Happy sparkling eye, rosy cheek & friendly smile
                Circle()
                    .fill(Color(hex: 0x1E292E))
                    .frame(width: 3.4, height: 3.4)
                    .offset(x: 9, y: -1)
                Circle()
                    .fill(Color.white)
                    .frame(width: 1.2, height: 1.2)
                    .offset(x: 9.8, y: -1.6)
                Ellipse()
                    .fill(Color(hex: 0xF58E7E).opacity(0.6))
                    .frame(width: 5.2, height: 3.2)
                    .offset(x: 8, y: 3)
                Path { p in
                    p.move(to: CGPoint(x: 6, y: 6))
                    p.addQuadCurve(to: CGPoint(x: 12, y: 5), control: CGPoint(x: 9, y: 9.2))
                }
                .stroke(Color(hex: 0xA64B38), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                .frame(width: 20, height: 16)
                .offset(x: 3, y: 2)

                // Glossy Forest Helmet shell with specular white highlight curve
                Circle()
                    .trim(from: 0.34, to: 0.96)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x39BE60), FoodLoopColors.forest, Color(hex: 0x0F4B28)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 33, height: 33)
                    .overlay(
                        Circle()
                            .trim(from: 0.56, to: 0.85)
                            .stroke(Color.white.opacity(0.75), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                            .frame(width: 25, height: 25)
                    )

                // Sleek tinted helmet visor brim
                Capsule()
                    .fill(Color(hex: 0x163221))
                    .frame(width: 15, height: 4.5)
                    .rotationEffect(.degrees(-8))
                    .offset(x: 11, y: -6)
            }
            .offset(x: 7, y: -39)
        }
    }

    private var foodOrderCarrierBox: some View {
        ZStack {
            // Smooth curling translucent Bezier steam ribbons rising above warm food parcel!
            ForEach(0..<2, id: \.self) { idx in
                let p = (steamPhase + Double(idx) * 0.5).truncatingRemainder(dividingBy: 1.0)
                let alpha = max(0, sin(p * .pi) * 0.72)
                SteamRibbonShape(waveOffset: CGFloat(p) * .pi * 2.0)
                    .stroke(Color.white.opacity(alpha), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
                    .frame(width: 10, height: 18)
                    .offset(x: idx == 0 ? -7 : 7, y: -36 - CGFloat(p) * 14)
            }

            // Kraft paper takeaway food bag with folded top & fresh goodies peeking out
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xEEB875), Color(hex: 0xC8863F)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 30, height: 21)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5)
                            .stroke(Color(hex: 0xA86A2B), lineWidth: 1)
                    )

                // Fresh salad greens & baguette peeking cheerfully out
                HStack(spacing: 2) {
                    Circle().fill(FoodLoopColors.leaf).frame(width: 8, height: 8)
                    Capsule().fill(Color(hex: 0xF7C670)).frame(width: 10, height: 6).rotationEffect(.degrees(-14))
                    Circle().fill(Color(hex: 0xE85A4F)).frame(width: 5.5, height: 5.5)
                }
                .offset(y: -10)
            }
            .offset(y: -23)

            // Main Insulated FoodLoop Thermal Delivery Box with perspective bevel & clasps
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [FoodLoopColors.forest, Color(hex: 0x0E4B27)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 54, height: 43)
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(Color.white.opacity(0.9), lineWidth: 2)
                    )
                    .shadow(color: FoodLoopColors.forest.opacity(0.35), radius: 7, y: 4)

                // Warm beveled amber insulated lid flap + dual metallic buckle clasps
                VStack(spacing: 0) {
                    UnevenRoundedRectangle(
                        topLeadingRadius: 10,
                        bottomLeadingRadius: 3,
                        bottomTrailingRadius: 3,
                        topTrailingRadius: 10
                    )
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xFFC070), FoodLoopColors.accentDeep],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 54, height: 12)
                    .overlay(alignment: .bottom) {
                        HStack(spacing: 22) {
                            RoundedRectangle(cornerRadius: 1.5).fill(Color(hex: 0xECEFF1)).frame(width: 5, height: 4)
                            RoundedRectangle(cornerRadius: 1.5).fill(Color(hex: 0xECEFF1)).frame(width: 5, height: 4)
                        }
                        .offset(y: 1.5)
                    }
                    Spacer()
                }
                .frame(height: 43)

                // Crisp FoodLoop leaf badge emblem centered on thermal box
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 22, height: 22)
                        .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(FoodLoopColors.leaf)
                }
                .offset(y: 5)
            }
        }
    }
}

// MARK: - 3. Full-Screen Borderless Cinematic Parallax iPhone Recipient Login Overlay

/// Full-screen edge-to-edge login transition on iPhone for Food Recipients:
/// zero card borders, full-bleed morning sky with golden sunbeams, fluffy drifting clouds,
/// 3-depth parallax Bangkok skyline, rolling hills, Boutique Café, wide asphalt road,
/// and a full-scale physics-driven FoodLoop motorcycle rider driving smoothly into view.
public struct RecipientRiderTransitionOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let recipientDisplayName: String?
    let onFinished: () -> Void

    @State private var riderOffsetX: CGFloat = -360
    @State private var pitchDegrees: Double = 0
    @State private var currentSpeedFactor: Double = 1.0
    @State private var greetingVisible = false
    @State private var showArrivalSparkle = false
    @State private var roadScrollActive = true
    @State private var progressFill: CGFloat = 0
    @State private var overlayOpacity: Double = 1
    @State private var hasCompleted = false

    public init(recipientDisplayName: String?, onFinished: @escaping () -> Void) {
        self.recipientDisplayName = recipientDisplayName
        self.onFinished = onFinished
    }

    private var greetingTitle: String {
        if let name = recipientDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines),
           !name.isEmpty
        {
            let localizedName = FL.userDisplayName(name)
            return FL.t("ยินดีต้อนรับ, \(name)!", "Welcome, \(localizedName)!")
        }
        return FL.t("ยินดีต้อนรับสู่ FoodLoop!", "Welcome to FoodLoop!")
    }

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack(alignment: .bottom) {
                // 1. Full-Screen Morning Sky-to-Horizon Sunlit Backdrop (Zero Borders!)
                fullScreenSkyBackdrop(w: w, h: h)

                // 2. Fluffy Multi-Puff Clouds + Distant Pastel Bangkok Skyline (Parallax)
                fullScreenCloudsAndSkyline(w: w, h: h)

                // 3. Full-Bleed Rolling Emerald Hills & Swaying Park Trees
                fullScreenHillsAndTrees(w: w, h: h)

                // 4. Roadside Vintage Streetlamp & Distinctive Boutique FoodLoop Café
                fullScreenRoadsideCafe(w: w)

                // 5. Full-Screen Floating Sunlit Motes & Emerald Breeze Leaves
                StorybookAtmosphereCanvas()
                    .frame(width: w, height: h)
                    .clipped()

                // 6. Full-Bleed Sandstone Curb + Wide Textured Asphalt Highway + Progress Footer
                fullScreenHighwayAndFooter(w: w)

                // 7. HERO FULL-SCALE MOTORCYCLE RIDER (100% Unclipped, Wheels Planted on Asphalt!)
                heroMotorcycleLayer(w: w)

                // 8. Serene Floating Brand Logo & Personalized Greeting in Upper Sky
                VStack(spacing: 12) {
                    FoodLoopVectorLogo(size: 64, animateEntrance: true, continuousLoopMotion: true)

                    Text(greetingTitle)
                        .font(.system(.title2, design: .rounded, weight: .heavy))
                        .foregroundStyle(FoodLoopColors.forest)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .padding(.horizontal, 24)

                    Text(FL.t("กำลังพาคุณไปพบกับอาหารดี มีคุณค่า ใกล้คุณ...", "Finding quality surplus meals near you..."))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .multilineTextAlignment(.center)

                    HStack(spacing: 6) {
                        PulsingLiveDot(color: FoodLoopColors.leaf, size: 6.5)
                            .frame(width: 12)
                        Text(FL.t("กรุงเทพมหานคร ครบ 50 เขต · 59 ร้านพันธมิตรพร้อมรับวันนี้", "Bangkok · 50 Districts · 59 Partner Stores Today"))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(FoodLoopColors.forest)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.78))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(FoodLoopColors.forest.opacity(0.14), lineWidth: 1))
                    .shadow(color: FoodLoopColors.forest.opacity(0.08), radius: 8, y: 3)
                    .padding(.top, 2)

                    Spacer()
                }
                .padding(.top, max(68, h * 0.10))
                .opacity(greetingVisible || reduceMotion ? 1 : 0)
                .offset(y: (greetingVisible || reduceMotion) ? 0 : 14)
            }
            .frame(width: w, height: h, alignment: .bottom)
            .clipped()
            .opacity(overlayOpacity)
            .contentShape(Rectangle())
            .onTapGesture {
                finishImmediately()
            }
            .task {
                await runDriveInChoreography(stageWidth: w)
            }
        }
        .ignoresSafeArea()
    }

    private func fullScreenSkyBackdrop(w: CGFloat, h: CGFloat) -> some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: 0xF8FDF9),
                    Color(hex: 0xEBF9F0),
                    Color(hex: 0xE2F6EA),
                    Color(hex: 0xFFF7E2)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // Warm golden sunrise radial glow behind the horizon & café
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(hex: 0xFFF0B8).opacity(0.82),
                            Color(hex: 0xFFE89E).opacity(0.28),
                            .clear
                        ],
                        center: .center,
                        startRadius: 16,
                        endRadius: w * 0.62
                    )
                )
                .frame(width: w * 1.15, height: w * 1.15)
                .offset(x: w * 0.08, y: h * 0.04)

            SunbeamOverlay(width: w, height: h * 0.72, shimmer: showArrivalSparkle)
                .offset(y: -h * 0.06)
        }
        .frame(width: w, height: h)
        .clipped()
    }

    private func fullScreenCloudsAndSkyline(w: CGFloat, h: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            if !reduceMotion {
                TimelineView(.animation(minimumInterval: FoodLoopMotionBudget.frameInterval(standardFPS: 60, lowPowerFPS: 24))) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let cloudShift = roadScrollActive
                        ? CGFloat((t * 22.0).truncatingRemainder(dividingBy: w + 120))
                        : 0
                    let skylineShift = roadScrollActive
                        ? CGFloat((t * 34.0).truncatingRemainder(dividingBy: 180.0))
                        : 0

                    ZStack(alignment: .bottom) {
                        // Fluffy multi-puff watercolor clouds drifting gracefully across the upper sky
                        HStack(spacing: 84) {
                            fluffyCloud(scale: 1.05)
                            fluffyCloud(scale: 0.78).offset(y: -26)
                            fluffyCloud(scale: 0.95).offset(y: 12)
                            fluffyCloud(scale: 0.82).offset(y: -14)
                        }
                        .offset(x: 80 - cloudShift * 0.45, y: -h * 0.46)

                        // Edge-to-edge pastel Bangkok skyline scrolling smoothly at far parallax depth
                        HStack(alignment: .bottom, spacing: 10) {
                            ForEach(0..<10, id: \.self) { idx in
                                parallaxSkylineTower(index: idx)
                            }
                        }
                        .offset(x: -skylineShift * 0.35)
                        .padding(.bottom, 212)
                        .opacity(0.76)
                    }
                    .frame(width: w, height: h, alignment: .bottom)
                    .clipped()
                }
            } else {
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(0..<8, id: \.self) { idx in
                        parallaxSkylineTower(index: idx)
                    }
                }
                .padding(.bottom, 212)
                .opacity(0.76)
            }
        }
        .frame(width: w, height: h, alignment: .bottom)
        .clipped()
    }

    private func fluffyCloud(scale: CGFloat) -> some View {
        HStack(spacing: -16) {
            Circle().fill(Color.white.opacity(0.84)).frame(width: 28, height: 28)
            Circle().fill(Color.white.opacity(0.95)).frame(width: 42, height: 42).offset(y: -7)
            Circle().fill(Color.white.opacity(0.90)).frame(width: 34, height: 34).offset(y: -3)
            Circle().fill(Color.white.opacity(0.82)).frame(width: 24, height: 24)
        }
        .scaleEffect(scale)
    }

    private func parallaxSkylineTower(index: Int) -> some View {
        let heights: [CGFloat] = [94, 142, 78, 126, 108, 152, 86, 134, 98, 138]
        let widths: [CGFloat] = [34, 42, 30, 38, 36, 44, 32, 40, 34, 42]
        let tints: [Color] = [
            Color(hex: 0xB8DFD2), Color(hex: 0x99D1C7), Color(hex: 0xCFE8D6),
            Color(hex: 0xA5D6CB), Color(hex: 0xC1E3D4)
        ]
        let towerH = heights[index % heights.count]
        let towerW = widths[index % widths.count]
        let tint = tints[index % tints.count]

        return VStack(spacing: 0) {
            if index % 3 == 1 {
                VStack(spacing: 0) {
                    Capsule().fill(tint).frame(width: 2.5, height: 10)
                    TriangleRoofShape().fill(tint.opacity(0.92)).frame(width: towerW * 0.74, height: 16)
                }
            }
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(LinearGradient(colors: [tint, tint.opacity(0.45)], startPoint: .top, endPoint: .bottom))
                    .frame(width: towerW, height: towerH)

                VStack(spacing: 7) {
                    ForEach(0..<4, id: \.self) { row in
                        HStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(Color(hex: 0xFFF7D6).opacity((row + index) % 2 == 0 ? 0.72 : 0.35))
                                .frame(width: towerW * 0.22, height: 7)
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(Color(hex: 0xFFF7D6).opacity((row + index) % 2 == 1 ? 0.68 : 0.35))
                                .frame(width: towerW * 0.22, height: 7)
                        }
                    }
                }
                .padding(.top, 11)
            }
        }
    }

    private func fullScreenHillsAndTrees(w: CGFloat, h: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            // Back lush sunlit hill
            HillWaveShape(peakRatio: 0.26, dipRatio: 0.74)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x99E46C), Color(hex: 0x45B555), Color(hex: 0x2B8F45)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: w + 40, height: 146)
                .padding(.bottom, 166)

            // Front lush emerald meadow slope
            HillWaveShape(peakRatio: 0.78, dipRatio: 0.22)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x72D659), Color(hex: 0x2D9948)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: w + 40, height: 106)
                .padding(.bottom, 152)

            // Park trees framing the left & far-right roadside
            HStack(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: -10) {
                    StylizedParkTree(height: 76, canopyTint: Color(hex: 0x35A448), highlightTint: Color(hex: 0x7BE063))
                    StylizedParkTree(height: 56, canopyTint: Color(hex: 0x2A8A41), highlightTint: Color(hex: 0x5EC95B))
                        .offset(y: 4)
                }
                .offset(x: -6)

                Spacer()

                StylizedParkTree(height: 68, canopyTint: Color(hex: 0x2C8F43), highlightTint: Color(hex: 0x67CF5E))
                    .offset(x: 12)
            }
            .frame(width: w)
            .padding(.bottom, 162)
        }
        .frame(width: w, height: h, alignment: .bottom)
        .clipped()
    }

    private func fullScreenRoadsideCafe(w: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            // Vintage glowing bistro streetlamp on the left sidewalk
            VintageBistroStreetlamp(glowPulse: showArrivalSparkle)
                .scaleEffect(1.08)
                .offset(x: -w * 0.36)
                .padding(.bottom, 164)

            // Boutique FoodLoop Café nestled invitingly on the right sidewalk
            FoodLoopBoutiqueCafeHouse(lightsTwinkle: showArrivalSparkle, breezeSway: showArrivalSparkle)
                .scaleEffect(0.76)
                .frame(width: 152, height: 152)
                .offset(x: w * 0.24)
                .padding(.bottom, 162)
        }
        .frame(width: w, alignment: .bottom)
    }

    private func fullScreenHighwayAndFooter(w: CGFloat) -> some View {
        VStack(spacing: 0) {
            // Warm sandstone sidewalk curb spanning 100% edge-to-edge
            LinearGradient(
                colors: [Color(hex: 0xF4EBD8), Color(hex: 0xD5C6AA)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 8)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.black.opacity(0.22)).frame(height: 2)
            }

            // Wide textured dark-emerald asphalt highway (158pt tall total down to bottom bezel)
            ZStack(alignment: .top) {
                LinearGradient(
                    colors: [Color(hex: 0x34493D), Color(hex: 0x27382F), Color(hex: 0x1D2B24)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // Soft road highlight band
                LinearGradient(
                    colors: [Color.white.opacity(0.06), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 32)

                // Smoothly scrolling crisp dashed highway lane markings right behind the tires!
                Group {
                    if !reduceMotion {
                        TimelineView(.animation(minimumInterval: FoodLoopMotionBudget.frameInterval(standardFPS: 60, lowPowerFPS: 24))) { timeline in
                            let t = timeline.date.timeIntervalSinceReferenceDate
                            let dashShift = roadScrollActive
                                ? CGFloat((t * 250.0).truncatingRemainder(dividingBy: 62.0))
                                : 0
                            HStack(spacing: 26) {
                                ForEach(0..<14, id: \.self) { _ in
                                    Capsule()
                                        .fill(Color.white.opacity(0.76))
                                        .frame(width: 36, height: 4.5)
                                }
                            }
                            .offset(x: -dashShift)
                        }
                    } else {
                        HStack(spacing: 26) {
                            ForEach(0..<10, id: \.self) { _ in
                                Capsule()
                                    .fill(Color.white.opacity(0.76))
                                    .frame(width: 36, height: 4.5)
                            }
                        }
                    }
                }
                .padding(.top, 38)

                // Clean sleek progress indicator & tap-to-skip floating comfortably at bottom
                VStack(spacing: 10) {
                    Spacer()

                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.18))
                            .frame(width: 204, height: 6)
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: 0x7CFF9E), FoodLoopColors.leaf],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(20, 204 * progressFill), height: 6)
                            .shadow(color: Color(hex: 0x7CFF9E).opacity(0.55), radius: 6)
                    }

                    Text(FL.t("แตะหน้าจอเพื่อเข้าสู่หน้าหลักทันที", "Tap anywhere to continue"))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.72))
                }
                .padding(.bottom, 34)
            }
            .frame(width: w, height: 162)
            .clipped()
        }
        .frame(width: w)
    }

    private func heroMotorcycleLayer(w: CGFloat) -> some View {
        Group {
            if reduceMotion {
                FoodLoopMotorcycleRiderIllustration(
                    wheelAngle: 0,
                    bounceY: 0,
                    scarfWave: 0,
                    steamPhase: 0.4,
                    speedFactor: 0,
                    showSpeedLines: false,
                    showArrivalSparkle: true
                )
                .scaleEffect(1.16)
                .frame(width: 274, height: 174)
            } else {
                TimelineView(.animation(minimumInterval: FoodLoopMotionBudget.frameInterval(standardFPS: 60, lowPowerFPS: 24))) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let wheelSpin = roadScrollActive ? t * 600.0 : t * 18.0
                    let bounce: CGFloat = roadScrollActive
                        ? CGFloat(sin(t * 16.0) * 2.2)
                        : CGFloat(sin(t * 26.0) * 0.55)
                    let scarf = sin(t * (roadScrollActive ? 12.0 : 4.0))
                    let steam = (t * 0.8).truncatingRemainder(dividingBy: 1.0)

                    FoodLoopMotorcycleRiderIllustration(
                        wheelAngle: wheelSpin,
                        bounceY: bounce,
                        scarfWave: scarf,
                        steamPhase: steam,
                        pitchDegrees: pitchDegrees,
                        speedFactor: currentSpeedFactor,
                        showSpeedLines: roadScrollActive,
                        showArrivalSparkle: showArrivalSparkle
                    )
                    .scaleEffect(1.16)
                    .frame(width: 274, height: 174)
                    .offset(x: riderOffsetX)
                }
            }
        }
        // Planted solidly on the wide asphalt highway — BOTH tires & road shadow 100% visible!
        .padding(.bottom, 92)
    }

    @MainActor
    private func runDriveInChoreography(stageWidth: CGFloat) async {
        if reduceMotion {
            greetingVisible = true
            progressFill = 1
            try? await Task.sleep(for: .milliseconds(650))
            finishImmediately()
            return
        }

        riderOffsetX = -(stageWidth * 0.65 + 165)
        roadScrollActive = true
        currentSpeedFactor = 1.0

        withAnimation(FoodLoopSpring.gentle) {
            greetingVisible = true
        }
        withAnimation(.linear(duration: 2.6)) {
            progressFill = 1.0
        }

        // Smooth decelerating drive-in right into center stage
        withAnimation(.timingCurve(0.14, 0.90, 0.26, 1.0, duration: 1.15)) {
            riderOffsetX = -16
            pitchDegrees = 2.6
        }

        try? await Task.sleep(for: .milliseconds(980))
        guard !hasCompleted else { return }

        // Suspension settle + arrival sparkle + soft brake haptic
        FoodLoopHaptics.lightTap()
        withAnimation(FoodLoopSpring.bouncy) {
            pitchDegrees = -2.0
            currentSpeedFactor = 0.0
            showArrivalSparkle = true
        }
        roadScrollActive = false

        try? await Task.sleep(for: .milliseconds(220))
        guard !hasCompleted else { return }
        withAnimation(FoodLoopSpring.gentle) {
            pitchDegrees = 0
        }

        try? await Task.sleep(for: .milliseconds(920))
        guard !hasCompleted else { return }

        // Smooth throttle acceleration off to the right edge
        roadScrollActive = true
        withAnimation(.easeIn(duration: 0.50)) {
            currentSpeedFactor = 1.0
            pitchDegrees = -4.2
            riderOffsetX = stageWidth * 0.72 + 185
        }

        try? await Task.sleep(for: .milliseconds(280))
        finishImmediately()
    }

    @MainActor
    private func finishImmediately() {
        guard !hasCompleted else { return }
        hasCompleted = true
        withAnimation(.easeOut(duration: 0.26)) {
            overlayOpacity = 0
        }
        Task {
            try? await Task.sleep(for: .milliseconds(260))
            onFinished()
        }
    }
}

// MARK: - Supporting Custom Vector Shapes

private struct HillWaveShape: Shape {
    var peakRatio: CGFloat
    var dipRatio: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: rect.height * 0.42))
        path.addCurve(
            to: CGPoint(x: rect.width, y: rect.height * 0.36),
            control1: CGPoint(x: rect.width * peakRatio, y: -rect.height * 0.14),
            control2: CGPoint(x: rect.width * dipRatio, y: rect.height * 0.76)
        )
        path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        path.closeSubpath()
        return path
    }
}

private struct GableRoofShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: 0))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: 0, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct TriangleRoofShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: 0))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: 0, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct HeadlightBeamShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.midY - 6))
        p.addLine(to: CGPoint(x: rect.maxX, y: 0))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: 0, y: rect.midY + 6))
        p.closeSubpath()
        return p
    }
}

private struct SteamRibbonShape: Shape {
    var waveOffset: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let midX = rect.midX
        p.move(to: CGPoint(x: midX, y: rect.maxY))
        p.addCurve(
            to: CGPoint(x: midX + sin(waveOffset) * 2.5, y: 0),
            control1: CGPoint(x: midX - 4.5, y: rect.height * 0.66),
            control2: CGPoint(x: midX + 4.5, y: rect.height * 0.33)
        )
        return p
    }
}

private struct ScooterRearShellShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 6, y: rect.height * 0.25))
        p.addQuadCurve(to: CGPoint(x: rect.width * 0.56, y: rect.height * 0.16), control: CGPoint(x: rect.width * 0.28, y: 0))
        p.addLine(to: CGPoint(x: rect.width * 0.74, y: rect.height * 0.62))
        p.addLine(to: CGPoint(x: rect.width, y: rect.height * 0.68))
        p.addLine(to: CGPoint(x: rect.width, y: rect.height * 0.92))
        p.addLine(to: CGPoint(x: rect.width * 0.52, y: rect.height * 0.92))
        p.addQuadCurve(to: CGPoint(x: 4, y: rect.height * 0.62), control: CGPoint(x: rect.width * 0.24, y: rect.height * 0.78))
        p.closeSubpath()
        return p
    }
}

private struct ScooterFrontShieldShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.width * 0.22, y: rect.height))
        p.addQuadCurve(to: CGPoint(x: rect.width * 0.54, y: 2), control: CGPoint(x: rect.width * 0.25, y: rect.height * 0.4))
        p.addQuadCurve(to: CGPoint(x: rect.width * 0.94, y: rect.height * 0.34), control: CGPoint(x: rect.width * 0.95, y: 6))
        p.addQuadCurve(to: CGPoint(x: rect.width * 0.54, y: rect.height), control: CGPoint(x: rect.width * 0.82, y: rect.height * 0.85))
        p.closeSubpath()
        return p
    }
}

/// Tapered flickering exhaust flame plume pointing left from a right-aligned muffler nozzle.
private struct ExhaustFlameShape: Shape {
    var flicker: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let midY = rect.midY
        let rootX = rect.maxX
        let tipX = rect.minX
        let tipY = midY + flicker * rect.height * 0.16

        p.move(to: CGPoint(x: rootX, y: midY - rect.height * 0.24))
        p.addCurve(
            to: CGPoint(x: tipX, y: tipY),
            control1: CGPoint(x: rect.width * 0.62, y: midY - rect.height * 0.48 - flicker * 3),
            control2: CGPoint(x: rect.width * 0.28, y: midY - rect.height * 0.18 + flicker * 4)
        )
        p.addCurve(
            to: CGPoint(x: rootX, y: midY + rect.height * 0.24),
            control1: CGPoint(x: rect.width * 0.28, y: midY + rect.height * 0.22 - flicker * 4),
            control2: CGPoint(x: rect.width * 0.62, y: midY + rect.height * 0.48 + flicker * 3)
        )
        p.closeSubpath()
        return p
    }
}

/// Multi-layered animated exhaust flame jet (outer crimson-orange tongue, golden core,
/// superheated white-cyan turbo afterburner jet at high RPM, and flying ember sparks).
private struct ExhaustFlameJetView: View {
    let intensity: Double
    let phase: Double

    var body: some View {
        let clamped = min(1.4, max(0.0, intensity))
        let f1 = CGFloat(sin(phase * 26.0))
        let f2 = CGFloat(cos(phase * 39.0 + 1.1))

        let outerW = CGFloat(28.0 + clamped * 46.0) + f1 * CGFloat(4.0 + clamped * 5.0)
        let outerH = CGFloat(13.0 + clamped * 12.0) + f2 * 2.0
        let midW = outerW * 0.72
        let midH = outerH * 0.68
        let coreW = outerW * 0.44
        let coreH = outerH * 0.42

        ZStack(alignment: .trailing) {
            // Soft fiery heat bloom around the tailpipe
            Ellipse()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(hex: 0xFF6D00).opacity(min(0.75, 0.28 + clamped * 0.42)),
                            Color(hex: 0xFF3D00).opacity(min(0.40, clamped * 0.28)),
                            .clear
                        ],
                        center: .trailing,
                        startRadius: 2,
                        endRadius: outerW * 0.85
                    )
                )
                .frame(width: outerW * 1.15, height: outerH * 1.85)
                .blur(radius: 4)

            // Layer 1: Outer roaring crimson-to-orange flame tongue
            ExhaustFlameShape(flicker: f1 * 0.65)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: 0xFF2A00).opacity(0.92),
                            Color(hex: 0xFF6D00),
                            Color(hex: 0xFFAB00)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: outerW, height: outerH)
                .shadow(color: Color(hex: 0xFF5722).opacity(0.65), radius: 5)

            // Layer 2: Bright golden-yellow inner flame
            ExhaustFlameShape(flicker: f2 * 0.55)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: 0xFFAB00),
                            Color(hex: 0xFFE548),
                            Color(hex: 0xFFFDE7)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: midW, height: midH)

            // Layer 3: Superheated white-cyan turbo afterburner core at high rev!
            if clamped > 0.42 {
                let coreAlpha = min(1.0, (clamped - 0.42) * 1.65)
                ExhaustFlameShape(flicker: -f1 * 0.35)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hex: 0x64FFDA).opacity(coreAlpha),
                                Color(hex: 0xE0F7FA).opacity(coreAlpha),
                                Color.white.opacity(coreAlpha)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: coreW, height: coreH)
            }

            // Layer 4: Flying hot glowing ember sparks shooting off the exhaust plume
            if clamped > 0.25 {
                ForEach(0..<4, id: \.self) { idx in
                    emberSpark(idx: idx, clamped: clamped, outerW: outerW)
                }
            }
        }
        .frame(width: 96, height: 42, alignment: .trailing)
        .allowsHitTesting(false)
    }

    private func emberSpark(idx: Int, clamped: Double, outerW: CGFloat) -> some View {
        let p = (phase * 1.35 + Double(idx) * 0.27).truncatingRemainder(dividingBy: 1.0)
        let dir: CGFloat = (idx % 2 == 0) ? -1.0 : 1.0
        let spreadY: CGFloat = dir * CGFloat(3 + idx * 2) * CGFloat(p)
        let sparkSize: CGFloat = CGFloat(max(2.0, (4.2 - p * 2.4) * min(1.2, clamped)))
        let alpha: Double = max(0.0, (1.0 - p) * min(1.0, clamped))
        let travel: CGFloat = CGFloat(p) * CGFloat(30.0 + clamped * 28.0)
        let dx: CGFloat = -outerW * 0.55 - travel
        let fillColor: Color = (idx % 2 == 0) ? Color(hex: 0xFFE066) : Color(hex: 0xFF7043)

        return Circle()
            .fill(fillColor)
            .frame(width: sparkSize, height: sparkSize)
            .opacity(alpha)
            .offset(x: dx, y: spreadY)
    }
}

// MARK: - 4. Interactive Typing-Reactive Launch Stage for Recipient AuthSheetView

/// Interactive starting-line motorcycle header for Recipient Login (`AuthSheetView`):
/// - At idle: engine warm-up rumble with lively licking exhaust flames, poised to take off.
/// - As the user focuses & types: exhaust flames surge to a cyan-white turbo afterburner with
///   flying embers, tire burnout smoke, high-RPM vibration, wheelie launch pitch, and eager forward strain.
/// - On sign-in launch: full afterburner blast-off right off the runway into the full-screen ride!
public struct AuthRiderLaunchStage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isFieldFocused: Bool
    let typedCharacterCount: Int
    let isFormReady: Bool
    let throttleBurst: Double
    let isLaunching: Bool

    public init(
        isFieldFocused: Bool,
        typedCharacterCount: Int,
        isFormReady: Bool,
        throttleBurst: Double,
        isLaunching: Bool
    ) {
        self.isFieldFocused = isFieldFocused
        self.typedCharacterCount = typedCharacterCount
        self.isFormReady = isFormReady
        self.throttleBurst = throttleBurst
        self.isLaunching = isLaunching
    }

    private var targetRevLevel: Double {
        if isLaunching { return 1.35 }
        if isFormReady { return min(1.18, 0.96 + throttleBurst * 0.22) }
        if typedCharacterCount > 0 {
            let progressBoost = Double(min(typedCharacterCount, 18)) * 0.018
            return min(0.95, 0.58 + progressBoost + throttleBurst * 0.28)
        }
        if isFieldFocused {
            return 0.50 + throttleBurst * 0.20
        }
        return 0.36
    }

    private var activeSegments: Int {
        if isLaunching || isFormReady { return 5 }
        if typedCharacterCount >= 8 { return 4 }
        if typedCharacterCount > 0 { return 3 }
        if isFieldFocused { return 2 }
        return 1
    }

    private var statusText: String {
        if isLaunching { return FL.t("พุ่งออกตัวเลย!", "Launching now!") }
        if isFormReady { return FL.t("เครื่องแรงเต็มพิกัด · พร้อมออกตัว!", "Full throttle · Ready to go!") }
        if typedCharacterCount > 0 { return FL.t("กำลังเร่งเครื่องเตรียมพุ่งตัว...", "Revving up your account...") }
        if isFieldFocused { return FL.t("บิดคันเร่งรอแล้ว · พิมพ์เพื่อออกตัว", "Engine warm · Type to continue") }
        return FL.t("เครื่องติดพร้อมออกตัว · พิมพ์เพื่อเร่งเครื่อง", "Ready to roll · Enter your details")
    }

    private var statusAccent: Color {
        if isLaunching || isFormReady { return Color(hex: 0xE65100) }
        if typedCharacterCount > 0 { return FoodLoopColors.accentDeep }
        return FoodLoopColors.forest
    }

    public var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geo in
                let w = geo.size.width
                let rev = targetRevLevel

                ZStack(alignment: .bottom) {
                    // Warm sunlit + turbo aura behind the starting-line rider
                    Ellipse()
                        .fill(
                            RadialGradient(
                                colors: [
                                    (rev > 0.65 ? Color(hex: 0xFFE0B2) : Color(hex: 0xD8F5E3)).opacity(0.82),
                                    Color(hex: 0xE8F5E9).opacity(0.28),
                                    .clear
                                ],
                                center: .center,
                                startRadius: 12,
                                endRadius: w * 0.44
                            )
                        )
                        .frame(width: w * 0.88, height: 108)
                        .offset(y: -8)

                    // Sleek borderless asphalt starting runway with horizontal edge fade
                    runwayTrack(width: w, rev: rev)

                    // Animated 60fps revving scooter, exhaust flames, speed streaks & launch blast-off
                    if reduceMotion {
                        staticMotorcycle(rev: rev)
                    } else {
                        TimelineView(.animation(minimumInterval: FoodLoopMotionBudget.frameInterval(standardFPS: 60, lowPowerFPS: 24))) { timeline in
                            let t = timeline.date.timeIntervalSinceReferenceDate
                            animatedMotorcycleStage(t: t, width: w, rev: rev)
                        }
                    }
                }
                .frame(width: w, height: 118, alignment: .bottom)
                .clipped()
            }
            .frame(height: 118)

            // Compact live RPM & Launch Status Pill
            HStack(spacing: 7) {
                Image(systemName: isLaunching || isFormReady ? "flame.fill" : (typedCharacterCount > 0 ? "bolt.fill" : "flame"))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(statusAccent)
                    .symbolEffect(.bounce, value: activeSegments)

                Text(statusText)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(statusAccent)
                    .lineLimit(1)
                    .contentTransition(.interpolate)

                // Mini 5-bar RPM tachometer meter
                HStack(spacing: 2.5) {
                    ForEach(1...5, id: \.self) { idx in
                        let lit = idx <= activeSegments
                        let barColor: Color = idx >= 4
                            ? Color(hex: 0xFF5722)
                            : (idx == 3 ? Color(hex: 0xFF9800) : FoodLoopColors.leaf)
                        Capsule()
                            .fill(lit ? barColor : FoodLoopColors.forest.opacity(0.14))
                            .frame(width: 4, height: CGFloat(6.0 + Double(idx) * 1.4))
                            .animation(FoodLoopSpring.snappy, value: activeSegments)
                    }
                }
                .padding(.leading, 2)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5.5)
            .background(.ultraThinMaterial)
            .background(Color.white.opacity(0.72))
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(statusAccent.opacity(revStrokeOpacity), lineWidth: 1)
            )
            .shadow(color: statusAccent.opacity(0.10), radius: 6, y: 2)
        }
    }

    private var revStrokeOpacity: Double {
        (isLaunching || isFormReady || typedCharacterCount > 0) ? 0.35 : 0.16
    }

    private func runwayTrack(width: CGFloat, rev: Double) -> some View {
        ZStack(alignment: .top) {
            // Subtle warm sandstone upper curb hairline
            LinearGradient(
                colors: [Color(hex: 0x2F4438), Color(hex: 0x203027)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 26)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Color(hex: 0xEADEC8).opacity(0.85))
                    .frame(height: 2.5)
            }

            // Scrolling tarmac lane markings accelerating with typing RPM!
            if !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let scrollSpeed = rev > 0.45 ? (40.0 + rev * 220.0) : 14.0
                    let shift = CGFloat((t * scrollSpeed).truncatingRemainder(dividingBy: 46.0))
                    HStack(spacing: 22) {
                        ForEach(0..<12, id: \.self) { _ in
                            Capsule()
                                .fill(Color.white.opacity(0.55))
                                .frame(width: 24, height: 2.5)
                        }
                    }
                    .offset(x: -shift)
                    .padding(.top, 12)
                }
            } else {
                HStack(spacing: 22) {
                    ForEach(0..<9, id: \.self) { _ in
                        Capsule()
                            .fill(Color.white.opacity(0.55))
                            .frame(width: 24, height: 2.5)
                    }
                }
                .padding(.top, 12)
            }

            // Crisp checkered starting-line mark positioned just ahead of front wheel
            VStack(spacing: 2) {
                ForEach(0..<4, id: \.self) { row in
                    HStack(spacing: 2) {
                        Rectangle()
                            .fill(row % 2 == 0 ? Color.white.opacity(0.82) : FoodLoopColors.leaf.opacity(0.55))
                            .frame(width: 4, height: 4)
                        Rectangle()
                            .fill(row % 2 == 1 ? Color.white.opacity(0.82) : FoodLoopColors.leaf.opacity(0.55))
                            .frame(width: 4, height: 4)
                    }
                }
            }
            .offset(x: 68, y: 4)
            .opacity(isLaunching ? 0.15 : 0.85)
        }
        .frame(width: width, height: 26)
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .black, location: 0.10),
                    .init(color: .black, location: 0.90),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
    }

    private func animatedMotorcycleStage(t: TimeInterval, width: CGFloat, rev: Double) -> some View {
        let engineVib: CGFloat = CGFloat(sin(t * (20.0 + rev * 36.0)) * (0.75 + rev * 1.15))
        let rearSpin: Double = t * (95.0 + rev * 960.0)
        let frontSpin: Double = isLaunching ? t * 1100.0 : 0.0
        let throttleKick: Double = sin(t * 14.0) * (rev > 0.55 ? 1.1 : 0.35)
        let basePitch: Double = isLaunching ? -11.5 : -(2.0 + rev * 6.8 + throttleKick)
        let frontLift: CGFloat = isLaunching ? 11.5 : CGFloat(max(0.8, rev * 7.8 + throttleKick * 0.9))
        let creepJitter: CGFloat = CGFloat(sin(t * 11.0)) * CGFloat(rev > 0.5 ? 2.4 : 0.6)
        let eagerCreepX: CGFloat = isLaunching
            ? (width * 0.65 + 150)
            : CGFloat(rev * 16.0 + throttleBurst * 10.0) + creepJitter
        let scarf: Double = sin(t * (8.0 + rev * 14.0))
        let steam: Double = (t * 0.85).truncatingRemainder(dividingBy: 1.0)
        let speedVal: Double = min(1.0, 0.35 + rev * 0.65)

        return ZStack(alignment: .bottom) {
            if rev > 0.45 {
                ForEach(0..<4, id: \.self) { idx in
                    launchSpeedStreak(idx: idx, t: t, width: width, rev: rev)
                }
            }

            FoodLoopMotorcycleRiderIllustration(
                wheelAngle: frontSpin,
                rearWheelAngle: rearSpin,
                frontWheelLift: frontLift,
                bounceY: engineVib,
                scarfWave: scarf,
                steamPhase: steam,
                pitchDegrees: basePitch,
                speedFactor: speedVal,
                showSpeedLines: rev > 0.45,
                showArrivalSparkle: isFormReady || isLaunching,
                exhaustFlameIntensity: rev,
                flamePhase: t
            )
            .scaleEffect(0.68)
            .frame(width: 170, height: 108)
            .offset(x: -4 + eagerCreepX)
            .animation(
                isLaunching ? .easeIn(duration: 0.36) : FoodLoopSpring.snappy,
                value: isLaunching
            )
            .animation(FoodLoopSpring.snappy, value: typedCharacterCount)
            .animation(FoodLoopSpring.snappy, value: isFieldFocused)
            .padding(.bottom, 12)
        }
    }

    private func launchSpeedStreak(idx: Int, t: TimeInterval, width: CGFloat, rev: Double) -> some View {
        let streakAlpha: Double = min(0.85, (rev - 0.45) * 1.45)
        let p = (t * (1.2 + rev * 1.8) + Double(idx) * 0.27).truncatingRemainder(dividingBy: 1.0)
        let streakX: CGFloat = width * 0.55 - CGFloat(p) * (width * 1.15)
        let streakY: CGFloat = -CGFloat(32 + idx * 17)
        let streakColor: Color = (idx % 2 == 0) ? Color(hex: 0xFF9800) : FoodLoopColors.leaf
        let streakW: CGFloat = 34 + CGFloat(rev) * 30

        return Capsule()
            .fill(
                LinearGradient(
                    colors: [.clear, streakColor.opacity(streakAlpha * 0.55), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(width: streakW, height: 2.2)
            .offset(x: streakX, y: streakY)
    }

    private func staticMotorcycle(rev: Double) -> some View {
        FoodLoopMotorcycleRiderIllustration(
            wheelAngle: 0,
            rearWheelAngle: 0,
            frontWheelLift: CGFloat(rev * 5.0),
            bounceY: 0,
            scarfWave: 0.6,
            steamPhase: 0.4,
            pitchDegrees: -(2.5 + rev * 5.0),
            speedFactor: min(1.0, rev),
            showSpeedLines: rev > 0.5,
            showArrivalSparkle: isFormReady,
            exhaustFlameIntensity: rev,
            flamePhase: 0.5
        )
        .scaleEffect(0.68)
        .frame(width: 170, height: 108)
        .offset(x: isLaunching ? 240 : CGFloat(rev * 12.0))
        .padding(.bottom, 12)
    }
}
