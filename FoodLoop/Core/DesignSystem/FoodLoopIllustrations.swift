import SwiftUI

// MARK: - 1. Exact FoodLoop Brand Emblem (PDF Page 2 Screen 1)

/// Custom vector circular green leaf-arrow FoodLoop logo matching the UX/UI Concept Pack.
/// Supports smooth continuous orbital loop rotation + breathing leaf for onboarding hero screens.
public struct FoodLoopVectorLogo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var size: CGFloat = 68
    var animateEntrance: Bool = false
    var continuousLoopMotion: Bool = false
    var onDark: Bool = false

    @State private var appeared = false
    @State private var leafBreathe = false
    @State private var orbitAngle: Double = 0
    @State private var pulseRing = false

    public init(
        size: CGFloat = 68,
        animateEntrance: Bool = false,
        continuousLoopMotion: Bool = false,
        onDark: Bool = false
    ) {
        self.size = size
        self.animateEntrance = animateEntrance
        self.continuousLoopMotion = continuousLoopMotion
        self.onDark = onDark
    }

    public var body: some View {
        ZStack {
            // Expanding soft radar halo ring when continuous onboarding motion is active on light surfaces
            if !onDark && continuousLoopMotion && !reduceMotion {
                Circle()
                    .stroke(FoodLoopColors.leaf.opacity(0.28), lineWidth: 2)
                    .frame(width: size * 1.15, height: size * 1.15)
                    .scaleEffect(pulseRing ? 1.48 : 0.96)
                    .opacity(pulseRing ? 0 : 0.75)
            }

            // Soft mint radial aura behind logo (omitted on dark hero photography for pure architectural clarity)
            if !onDark {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [FoodLoopColors.mint, FoodLoopColors.mint.opacity(0.35)],
                            center: .center,
                            startRadius: 4,
                            endRadius: size * 0.65
                        )
                    )
                    .frame(width: size * 1.18, height: size * 1.18)
                    .scaleEffect(leafBreathe && !reduceMotion ? 1.07 : 0.98)
            }

            // Orbital rotating loop group (crisp white/luminous-mint on dark surfaces; deep forest on light)
            let primaryArcColor: Color = onDark ? Color.white : FoodLoopColors.forest
            let secondaryArcColor: Color = onDark ? Color(hex: 0xB8F5CB) : FoodLoopColors.leaf
            ZStack {
                Circle()
                    .trim(from: 0.08, to: 0.44)
                    .stroke(
                        LinearGradient(
                            colors: [primaryArcColor, secondaryArcColor],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        style: StrokeStyle(lineWidth: size * (onDark ? 0.095 : 0.115), lineCap: .round)
                    )
                    .frame(width: size * 0.84, height: size * 0.84)

                Circle()
                    .trim(from: 0.56, to: 0.92)
                    .stroke(
                        LinearGradient(
                            colors: [secondaryArcColor, primaryArcColor],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: size * (onDark ? 0.095 : 0.115), lineCap: .round)
                    )
                    .frame(width: size * 0.84, height: size * 0.84)

                Image(systemName: "play.fill")
                    .font(.system(size: size * 0.16, weight: .bold))
                    .foregroundStyle(secondaryArcColor)
                    .rotationEffect(.degrees(-25))
                    .offset(x: size * 0.30, y: -size * 0.28)

                Image(systemName: "play.fill")
                    .font(.system(size: size * 0.16, weight: .bold))
                    .foregroundStyle(primaryArcColor)
                    .rotationEffect(.degrees(155))
                    .offset(x: -size * 0.30, y: size * 0.28)
            }
            .rotationEffect(.degrees(appeared || !animateEntrance ? orbitAngle : -60))

            // Central botanical leaf cradling inside the loop
            Image(systemName: "leaf.fill")
                .font(.system(size: size * 0.36, weight: .semibold))
                .foregroundStyle(
                    LinearGradient(
                        colors: onDark
                            ? [Color(hex: 0xA8F7C2), Color(hex: 0x4ED87E)]
                            : [Color(hex: 0x52C86A), FoodLoopColors.forest],
                        startPoint: .topTrailing,
                        endPoint: .bottomLeading
                    )
                )
                .rotationEffect(.degrees(leafBreathe && !reduceMotion ? 6 : -5))
                .scaleEffect(appeared || !animateEntrance ? (leafBreathe && !reduceMotion ? 1.06 : 0.97) : 0.35)
        }
        .frame(width: size * 1.25, height: size * 1.25)
        .onAppear {
            if animateEntrance && !reduceMotion {
                withAnimation(FoodLoopSpring.bouncy) {
                    appeared = true
                }
            } else {
                appeared = true
            }
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true)) {
                leafBreathe = true
            }
            if continuousLoopMotion {
                withAnimation(.linear(duration: 14).repeatForever(autoreverses: false)) {
                    orbitAngle = 360
                }
                withAnimation(.easeOut(duration: 2.4).repeatForever(autoreverses: false)) {
                    pulseRing = true
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 2. Welcome Bangkok Cityscape & Heart Bowl Illustration (PDF Screen 1)

/// Charming animated vector scene matching Screen 1:
/// Two warm hands holding up a mint food bowl overflowing with fresh dishes and a heart emblem
/// centered between a pastel Bangkok skyline (left) and golden Thai temple spire (right).
public struct WelcomeBangkokSceneView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var heartPulse = false
    @State private var cloudDrift = false
    @State private var steamRise = false

    public init() {}

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack(alignment: .bottom) {
                // Soft vertical sky fade from pure white into pastel mint-sky
                LinearGradient(
                    colors: [
                        Color.white,
                        Color(hex: 0xEEF8F1),
                        Color(hex: 0xD8F0DF)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // Drifting pastel clouds cleanly constrained inside width
                cloudShape
                    .frame(width: 72, height: 24)
                    .position(x: w * 0.22 + (cloudDrift ? 10 : -6), y: h * 0.14)
                    .opacity(0.9)

                cloudShape
                    .frame(width: 60, height: 20)
                    .position(x: w * 0.78 + (cloudDrift ? -10 : 6), y: h * 0.10)
                    .opacity(0.9)

                // Pastel Bangkok skyline (left) + golden Thai temple spire (right)
                bangkokSkylineLayer(width: w, height: h)

                // Rolling lush green park meadow & flanking trees
                parkFoliageLayer(width: w, height: h)

                // Floating decorative sparkles & green leaves above the center bowl
                Group {
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(FoodLoopColors.leaf)
                        .rotationEffect(.degrees(-28))
                        .position(x: w * 0.28, y: h * 0.13)
                        .floatingMotion(amplitude: 5, duration: 2.5, delay: 0.1)

                    Image(systemName: "leaf.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(FoodLoopColors.forest)
                        .rotationEffect(.degrees(32))
                        .position(x: w * 0.72, y: h * 0.15)
                        .floatingMotion(amplitude: 5, duration: 2.9, delay: 0.4)

                    Image(systemName: "sparkle")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(FoodLoopColors.accent)
                        .position(x: w * 0.42, y: h * 0.06)
                        .floatingMotion(amplitude: 4, duration: 2.0, delay: 0.2)

                    Image(systemName: "sparkle")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(FoodLoopColors.leaf)
                        .position(x: w * 0.59, y: h * 0.08)
                        .floatingMotion(amplitude: 4, duration: 2.3, delay: 0.6)
                }

                // Centered Hero: Two warm illustrated hands lifting the Heart Food Bowl cleanly above the buttons!
                handsAndBowlHero
                    .position(x: w * 0.50, y: h * 0.36)
                    .floatingMotion(amplitude: 4.5, duration: 3.0)
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.35).repeatForever(autoreverses: true)) {
                heartPulse = true
            }
            withAnimation(.easeInOut(duration: 7.0).repeatForever(autoreverses: true)) {
                cloudDrift = true
            }
            steamRise = true
        }
        .accessibilityHidden(true)
    }

    private var cloudShape: some View {
        ZStack {
            Capsule().fill(Color.white.opacity(0.92))
            Circle().fill(Color.white.opacity(0.92)).frame(width: 24, height: 24).offset(x: -10, y: -6)
            Circle().fill(Color.white.opacity(0.92)).frame(width: 20, height: 20).offset(x: 10, y: -4)
        }
    }

    private func bangkokSkylineLayer(width w: CGFloat, height h: CGFloat) -> some View {
        HStack(alignment: .bottom) {
            // Left modern pastel Bangkok buildings
            HStack(alignment: .bottom, spacing: 5) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(hex: 0xC6E0D6))
                    .frame(width: 32, height: h * 0.42)
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(hex: 0xD3EBDF))
                    .frame(width: 44, height: h * 0.54)
                    .overlay(
                        VStack(spacing: 6) {
                            ForEach(0..<4, id: \.self) { _ in
                                HStack(spacing: 5) {
                                    RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.65)).frame(width: 9, height: 6)
                                    RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.65)).frame(width: 9, height: 6)
                                }
                            }
                        }
                        .padding(.top, 10),
                        alignment: .top
                    )
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(hex: 0xDFEFE6))
                    .frame(width: 24, height: h * 0.34)
            }
            .padding(.leading, 8)

            Spacer()

            // Right golden Thai temple pagoda / prang silhouette matching Screen 1
            HStack(alignment: .bottom, spacing: 6) {
                thaiSpire(height: h * 0.34, color: Color(hex: 0xE7C388))
                thaiSpire(height: h * 0.52, color: Color(hex: 0xDDA75C))
            }
            .padding(.trailing, 10)
        }
        .frame(width: w)
        .padding(.bottom, h * 0.28)
    }

    private func thaiSpire(height: CGFloat, color: Color) -> some View {
        VStack(spacing: -2) {
            Capsule().fill(color).frame(width: 3, height: height * 0.24)
            TriangleShape().fill(color).frame(width: 18, height: height * 0.24)
            TriangleShape().fill(color.opacity(0.92)).frame(width: 28, height: height * 0.22)
            RoundedRectangle(cornerRadius: 4).fill(color.opacity(0.86)).frame(width: 34, height: height * 0.30)
        }
    }

    private func parkFoliageLayer(width w: CGFloat, height h: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            // Left & right lush park canopy trees
            HStack {
                ZStack(alignment: .bottomLeading) {
                    Circle().fill(Color(hex: 0x5BC66B)).frame(width: 74, height: 74).offset(x: -18, y: -12)
                    Circle().fill(Color(hex: 0x35A853)).frame(width: 58, height: 58).offset(x: 22, y: 0)
                }
                Spacer()
                ZStack(alignment: .bottomTrailing) {
                    Circle().fill(Color(hex: 0x45B75C)).frame(width: 60, height: 60).offset(x: -22, y: 0)
                    Circle().fill(Color(hex: 0x2B9345)).frame(width: 78, height: 78).offset(x: 18, y: -12)
                }
            }
            .frame(width: w)
            .padding(.bottom, h * 0.24)

            // Smooth curved green meadow background for the bottom pill buttons
            MeadowArchShape()
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x86DF87), Color(hex: 0x4EC064)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: w, height: h * 0.36)
        }
        .frame(width: w, height: h, alignment: .bottom)
    }

    private var handsAndBowlHero: some View {
        ZStack {
            // Rising subtle warm food steam curves
            if !reduceMotion {
                HStack(spacing: 12) {
                    ForEach(0..<3, id: \.self) { i in
                        Capsule()
                            .fill(Color.white.opacity(0.75))
                            .frame(width: 4, height: 18)
                            .offset(y: steamRise ? -78 : -64)
                            .opacity(steamRise ? 0.2 : 0.85)
                            .animation(
                                .easeInOut(duration: 1.8)
                                    .repeatForever(autoreverses: true)
                                    .delay(Double(i) * 0.35),
                                value: steamRise
                            )
                    }
                }
            }

            // Two warm illustrated arms/hands gently cradling the bowl
            HStack(spacing: 46) {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xFAD0AC), Color(hex: 0xE8A878)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 30, height: 86)
                    .rotationEffect(.degrees(-26))
                    .offset(y: 44)

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xFAD0AC), Color(hex: 0xE8A878)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 30, height: 86)
                    .rotationEffect(.degrees(26))
                    .offset(y: 44)
            }

            // Delicious overflowing Thai food mound visibly peeking ABOVE the bowl rim!
            ZStack {
                // Fresh leafy greens
                Circle().fill(Color(hex: 0x2A8A42)).frame(width: 42, height: 42).offset(x: -40, y: -22)
                Circle().fill(Color(hex: 0x45B75C)).frame(width: 38, height: 38).offset(x: 38, y: -20)
                Circle().fill(Color(hex: 0x35A853)).frame(width: 36, height: 36).offset(x: 0, y: -32)

                // Fluffy jasmine rice bed
                Ellipse()
                    .fill(Color(hex: 0xFFFBF2))
                    .frame(width: 108, height: 52)
                    .offset(y: -18)

                // Golden roasted chicken slices
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: 0xE9A243), Color(hex: 0xC67222)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 50, height: 22)
                    .rotationEffect(.degrees(-14))
                    .offset(x: -16, y: -24)
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: 0xF0B25A), Color(hex: 0xD2812E)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 46, height: 20)
                    .rotationEffect(.degrees(10))
                    .offset(x: 16, y: -22)

                // Glossy cherry tomatoes
                Circle().fill(Color(hex: 0xF24C3D)).frame(width: 18, height: 18).offset(x: 34, y: -12)
                Circle().fill(Color.white.opacity(0.65)).frame(width: 5, height: 5).offset(x: 31, y: -16)
                Circle().fill(Color(hex: 0xE53935)).frame(width: 16, height: 16).offset(x: -30, y: -10)
            }

            // Mint-green ceramic bowl sitting in front of the food base with pulsing heart emblem
            ZStack {
                BowlShape()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x58D286), Color(hex: 0x2CA358)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 152, height: 76)
                    .shadow(color: FoodLoopColors.forest.opacity(0.24), radius: 12, y: 6)

                // Crisp rim highlight
                Capsule()
                    .fill(Color.white.opacity(0.4))
                    .frame(width: 144, height: 5)
                    .offset(y: -33)

                // White circle + pulsing coral heart badge
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 40, height: 40)
                        .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Color(hex: 0xF15546))
                        .scaleEffect(heartPulse ? 1.15 : 0.94)
                }
                .offset(y: 2)
            }
            .offset(y: 18)
        }
        .frame(width: 210, height: 180)
    }
}

// MARK: - 3. Discover Hero Character Illustration (PDF Screen 2)

/// Charming cheerful character hugging a fresh food sharing box (right side of Discover banner).
public struct DiscoverCharacterBoxArtwork: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var heartFloat = false

    public init() {}

    public var body: some View {
        ZStack {
            // Soft sunny glow halo
            Circle()
                .fill(Color.white.opacity(0.45))
                .frame(width: 112, height: 112)
                .offset(y: 4)

            // Floating coral heart above right shoulder
            Image(systemName: "heart.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color(hex: 0xF46053))
                .offset(x: 34, y: heartFloat && !reduceMotion ? -48 : -40)

            Image(systemName: "sparkle")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(FoodLoopColors.accentDeep)
                .offset(x: -36, y: -38)

            // Friendly smiling character (matching Screen 2 aesthetic)
            VStack(spacing: -6) {
                // Hair & Head
                ZStack {
                    Circle()
                        .fill(Color(hex: 0x263238))
                        .frame(width: 54, height: 50)
                        .offset(y: -2)
                    Circle()
                        .fill(Color(hex: 0xFCD6B5))
                        .frame(width: 40, height: 40)
                        .offset(y: 2)
                    // Hair bangs
                    Capsule()
                        .fill(Color(hex: 0x263238))
                        .frame(width: 42, height: 14)
                        .offset(y: -14)
                    // Rosy cheeks
                    HStack(spacing: 18) {
                        Circle().fill(Color(hex: 0xF79B8E).opacity(0.55)).frame(width: 7, height: 5)
                        Circle().fill(Color(hex: 0xF79B8E).opacity(0.55)).frame(width: 7, height: 5)
                    }
                    .offset(y: 6)
                    // Cute happy eyes & smile
                    VStack(spacing: 4) {
                        HStack(spacing: 12) {
                            Circle().fill(Color(hex: 0x263238)).frame(width: 4.5, height: 4.5)
                            Circle().fill(Color(hex: 0x263238)).frame(width: 4.5, height: 4.5)
                        }
                        SmileArcShape()
                            .stroke(Color(hex: 0xB84E3A), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .frame(width: 11, height: 5)
                    }
                    .offset(y: 3)
                }

                // Mint shirt torso & kraft food box overflowing with veggies/bread
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(hex: 0x62C97D))
                        .frame(width: 56, height: 34)
                        .offset(y: -16)

                    // Fresh food peeking out of kraft box
                    HStack(spacing: -4) {
                        Circle().fill(Color(hex: 0x35A853)).frame(width: 18, height: 18)
                        Capsule().fill(Color(hex: 0xE5A44D)).frame(width: 18, height: 22).rotationEffect(.degrees(-12))
                        Circle().fill(Color(hex: 0xF25444)).frame(width: 15, height: 15)
                        Circle().fill(Color(hex: 0x56C76D)).frame(width: 16, height: 16)
                    }
                    .offset(y: -22)

                    // Kraft food box with tiny leaf mark
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: 0xE6A964), Color(hex: 0xC98842)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 68, height: 34)
                        .overlay(
                            Image(systemName: "leaf.fill")
                                .font(.caption2.bold())
                                .foregroundStyle(Color.white.opacity(0.85))
                        )
                        .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
                }
            }
            .floatingMotion(amplitude: 3.5, duration: 2.6)
        }
        .frame(width: 118, height: 114)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                heartFloat = true
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 4. Pickup Pass Celebratory Cityscape Footer (PDF Screen 4)

public struct PickupPassCityscapeFooter: View {
    public init() {}

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack(alignment: .bottom) {
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.0),
                        FoodLoopColors.mint.opacity(0.5),
                        Color(hex: 0xC5EBD0).opacity(0.9)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // Soft pastel skyline silhouette
                HStack(alignment: .bottom, spacing: 8) {
                    RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0xC3DFEE)).frame(width: 34, height: h * 0.56)
                    RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0xD6EBF5)).frame(width: 46, height: h * 0.70)
                    Spacer()
                    RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0xD6EBF5)).frame(width: 40, height: h * 0.62)
                    RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0xF3DFC1)).frame(width: 32, height: h * 0.48)
                }
                .padding(.horizontal, 12)
                .offset(y: -h * 0.12)

                // Lush park canopy & green meadow base constrained cleanly inside width
                HStack {
                    Circle().fill(Color(hex: 0x4EC064)).frame(width: 72, height: 72).offset(x: -18, y: 8)
                    Spacer()
                    Circle().fill(Color(hex: 0x35A853)).frame(width: 78, height: 78).offset(x: 20, y: 8)
                }
                .frame(width: w)

                MeadowArchShape()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x7ED980), Color(hex: 0x43B65B)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: w, height: h * 0.42)
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 5. Appetizing Editorial Thai Food Dish Artwork (PDF Screens 2 & 3)

/// Rich sunlit tabletop culinary artwork tailored per dish/category when using local pilot listings,
/// seamlessly replaced by live Storage photography whenever an `http(s)` photo URL is present.
public struct AppetizingFoodArtwork: View {
    let category: FoodCategory
    let imagePath: String?

    public init(category: FoodCategory, imagePath: String?) {
        self.category = category
        self.imagePath = imagePath
    }

    private enum DishStyle {
        case khaoManGai
        case mangoStickyRice
        case krapow
        case thaiTea
        case generic(FoodCategory)
    }

    private var dishStyle: DishStyle {
        let lower = (imagePath ?? "").lowercased()
        if lower.contains("khaomangai") { return .khaoManGai }
        if lower.contains("mango") { return .mangoStickyRice }
        if lower.contains("krapow") { return .krapow }
        if lower.contains("thaitea") { return .thaiTea }
        return .generic(category)
    }

    public var body: some View {
        ZStack {
            // Warm sunlit café wood tabletop background
            LinearGradient(
                colors: tableColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Soft diagonal sunlight beams & café bokeh
            Circle()
                .fill(Color.white.opacity(0.24))
                .frame(width: 140, height: 140)
                .blur(radius: 16)
                .offset(x: -95, y: -55)

            Circle()
                .fill(Color(hex: 0xFFE8B6).opacity(0.32))
                .frame(width: 110, height: 110)
                .blur(radius: 14)
                .offset(x: 110, y: 40)

            switch dishStyle {
            case .khaoManGai:
                khaoManGaiBowlArt
            case .mangoStickyRice:
                mangoStickyRiceArt
            case .krapow:
                krapowLunchboxArt
            case .thaiTea:
                thaiTeaBottlesArt
            case .generic(let cat):
                genericDishBowlArt(category: cat)
            }
        }
    }

    private var tableColors: [Color] {
        switch dishStyle {
        case .khaoManGai: return [Color(hex: 0x7A5739), Color(hex: 0xC89C6D), Color(hex: 0xE7C59B)]
        case .mangoStickyRice: return [Color(hex: 0xD8A86E), Color(hex: 0xF0D29C), Color(hex: 0xFFF3D6)]
        case .krapow: return [Color(hex: 0x8A5630), Color(hex: 0xC98D57), Color(hex: 0xE5B682)]
        case .thaiTea: return [Color(hex: 0x5C785E), Color(hex: 0xB8946D), Color(hex: 0xE6CCA8)]
        case .generic: return [Color(hex: 0x5F8D6A), Color(hex: 0xA8C99E), Color(hex: 0xE8F1DF)]
        }
    }

    /// Matches Screen 2 & Screen 3 hero dish: kraft eco-bowl of golden roasted chicken rice, greens & cherry tomatoes!
    private var khaoManGaiBowlArt: some View {
        ZStack {
            // Side small sauce bowl
            Circle()
                .fill(Color(hex: 0xFFF8EE))
                .frame(width: 44, height: 44)
                .overlay(Circle().fill(Color(hex: 0x8A3A1E)).frame(width: 32, height: 32))
                .shadow(color: .black.opacity(0.2), radius: 6, y: 4)
                .offset(x: 84, y: 34)

            // Main round eco kraft bowl
            ZStack {
                Circle()
                    .fill(Color(hex: 0xC89963))
                    .frame(width: 150, height: 150)
                    .shadow(color: .black.opacity(0.28), radius: 14, y: 8)
                Circle()
                    .fill(Color(hex: 0xF8F0DF))
                    .frame(width: 134, height: 134)

                // Fresh emerald greens on upper rim
                HStack(spacing: -8) {
                    Circle().fill(Color(hex: 0x2F7E39)).frame(width: 34, height: 34)
                    Circle().fill(Color(hex: 0x45A34E)).frame(width: 30, height: 30)
                    Circle().fill(Color(hex: 0x2A7134)).frame(width: 32, height: 32)
                }
                .offset(x: 4, y: -38)

                // Fluffy jasmine rice bed
                Ellipse()
                    .fill(Color(hex: 0xFFFBF2))
                    .frame(width: 112, height: 74)
                    .offset(y: 12)

                // Golden-glazed chicken slices arranged neatly
                VStack(spacing: -6) {
                    Capsule()
                        .fill(LinearGradient(colors: [Color(hex: 0xD9822B), Color(hex: 0xA35316)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 78, height: 22)
                        .rotationEffect(.degrees(-14))
                    Capsule()
                        .fill(LinearGradient(colors: [Color(hex: 0xE69A42), Color(hex: 0xB8621E)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 82, height: 22)
                        .rotationEffect(.degrees(-8))
                    Capsule()
                        .fill(LinearGradient(colors: [Color(hex: 0xDDA052), Color(hex: 0xAA5A1C)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 70, height: 20)
                        .rotationEffect(.degrees(-4))
                }
                .offset(x: -14, y: -4)

                // Glossy red cherry tomatoes
                ZStack {
                    Circle().fill(Color(hex: 0xE53935)).frame(width: 24, height: 24).offset(x: 34, y: -6)
                    Circle().fill(Color.white.opacity(0.6)).frame(width: 6, height: 6).offset(x: 30, y: -11)
                    Circle().fill(Color(hex: 0xD32F2F)).frame(width: 20, height: 20).offset(x: 42, y: 12)
                    Circle().fill(Color.white.opacity(0.55)).frame(width: 5, height: 5).offset(x: 39, y: 8)
                }

                // Fresh coriander sprigs
                Image(systemName: "leaf.fill")
                    .font(.caption)
                    .foregroundStyle(Color(hex: 0x2E8B45))
                    .offset(x: -4, y: -2)
            }
        }
    }

    private var mangoStickyRiceArt: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(hex: 0xD1A26B))
                .frame(width: 176, height: 124)
                .shadow(color: .black.opacity(0.22), radius: 12, y: 8)

            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(hex: 0xFAF6EC))
                .frame(width: 160, height: 108)

            HStack(spacing: 10) {
                // Golden Nam Dok Mai mango cheek
                ZStack {
                    Ellipse()
                        .fill(LinearGradient(colors: [Color(hex: 0xFFD93D), Color(hex: 0xF59F00)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 66, height: 82)
                    VStack(spacing: 12) {
                        Capsule().fill(Color(hex: 0xE08400).opacity(0.45)).frame(width: 48, height: 2)
                        Capsule().fill(Color(hex: 0xE08400).opacity(0.45)).frame(width: 54, height: 2)
                        Capsule().fill(Color(hex: 0xE08400).opacity(0.45)).frame(width: 48, height: 2)
                    }
                }

                // Creamy coconut sticky rice + crispy mung beans + pandan leaf
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 68, height: 68)
                        .shadow(color: .black.opacity(0.06), radius: 4, y: 2)
                    Circle()
                        .fill(Color(hex: 0xFFF4D2))
                        .frame(width: 42, height: 42)
                    Image(systemName: "leaf.fill")
                        .font(.subheadline)
                        .foregroundStyle(FoodLoopColors.leaf)
                        .offset(x: 20, y: -22)
                }
            }
        }
    }

    private var krapowLunchboxArt: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(hex: 0xC8955E))
                .frame(width: 176, height: 124)
                .shadow(color: .black.opacity(0.24), radius: 12, y: 8)

            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(hex: 0xF7EFE2))
                .frame(width: 160, height: 108)

            HStack(spacing: 8) {
                // Savory basil stir-fry chicken
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color(hex: 0x8F491E))
                        .frame(width: 72, height: 82)
                    Image(systemName: "leaf.fill").foregroundStyle(Color(hex: 0x3CB043)).offset(x: -14, y: -14)
                    Image(systemName: "leaf.fill").foregroundStyle(Color(hex: 0x2A7E35)).rotationEffect(.degrees(60)).offset(x: 16, y: 12)
                    Circle().fill(Color(hex: 0xE53935)).frame(width: 8, height: 8).offset(x: 10, y: -16)
                    Circle().fill(Color(hex: 0xE53935)).frame(width: 7, height: 7).offset(x: -12, y: 18)
                }

                // Jasmine rice topped with sunny-side-up egg
                ZStack {
                    Circle().fill(Color.white).frame(width: 68, height: 68)
                    Circle()
                        .fill(Color.white)
                        .frame(width: 56, height: 56)
                        .overlay(Circle().stroke(Color(hex: 0xD9963B), lineWidth: 3))
                    Circle()
                        .fill(LinearGradient(colors: [Color(hex: 0xFFC107), Color(hex: 0xFF8F00)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 26, height: 26)
                    Circle().fill(Color.white.opacity(0.75)).frame(width: 6, height: 6).offset(x: -6, y: -5)
                }
            }
        }
    }

    private var thaiTeaBottlesArt: some View {
        HStack(spacing: 18) {
            thaiTeaBottle.rotationEffect(.degrees(-4))
            thaiTeaBottle.rotationEffect(.degrees(5)).offset(y: 6)
        }
    }

    private var thaiTeaBottle: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(FoodLoopColors.forest)
                .frame(width: 24, height: 10)
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.9))
                    .frame(width: 54, height: 102)
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xFFF3E0), Color(hex: 0xF58426), Color(hex: 0xCC4B10)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 48, height: 84)
                    .padding(.bottom, 3)
                Capsule()
                    .fill(Color.white.opacity(0.4))
                    .frame(width: 6, height: 54)
                    .offset(x: -14, y: -14)
            }
            .shadow(color: .black.opacity(0.22), radius: 10, y: 6)
        }
    }

    private func genericDishBowlArt(category: FoodCategory) -> some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.92))
                .frame(width: 112, height: 112)
                .shadow(color: .black.opacity(0.15), radius: 10, y: 6)
            VStack(spacing: 6) {
                Image(systemName: category.systemImage)
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(FoodLoopColors.forest)
                Text(category.displayNameTh)
                    .font(.caption2.bold())
                    .foregroundStyle(FoodLoopColors.inkSecondary)
            }
        }
    }
}

// MARK: - Helper Custom Shapes

private struct BowlShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addCurve(
            to: CGPoint(x: rect.midX, y: rect.maxY),
            control1: CGPoint(x: rect.maxX, y: rect.maxY * 0.72),
            control2: CGPoint(x: rect.maxX * 0.75, y: rect.maxY)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX, y: rect.minY),
            control1: CGPoint(x: rect.maxX * 0.25, y: rect.maxY),
            control2: CGPoint(x: rect.minX, y: rect.maxY * 0.72)
        )
        path.closeSubpath()
        return path
    }
}

private struct TriangleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct MeadowArchShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.28))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.24),
            control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.16)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct SmileArcShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.midX, y: rect.maxY * 1.4)
        )
        return path
    }
}
