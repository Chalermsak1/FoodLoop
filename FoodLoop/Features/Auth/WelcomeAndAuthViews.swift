import SwiftUI
import TipKit

public enum AuthPortalPreference: String, Sendable {
    case seeker
    case merchant
}

/// 01 · Flagship Silent Editorial Welcome & Role-Entry Screen:
/// Full-bleed swipeable 3-scene Bangkok culinary photography (zero marketing text clutter),
/// sculptural frosted liquid-glass FoodLoop brand crest + tactile story indicators,
/// and an architectural minimalist sign-in dock.
public struct WelcomeView: View {
    private struct AuthSheetLaunchRequest: Identifiable {
        let id = UUID()
        let initialSignUp: Bool
        let portal: AuthPortalPreference
    }

    private let heroSlides: [String] = [
        "WelcomeHeroEditorial",
        "WelcomeHeroKitchen",
        "WelcomeHeroPickup"
    ]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Namespace private var portalNamespace
    @Bindable var session: AppSessionViewModel

    @State private var authSheetRequest: AuthSheetLaunchRequest?
    @State private var socialAuthTarget: SocialAuthProvider?
    @State private var showLearnMoreSheet = false
    @State private var selectedPortal: AuthPortalPreference = .seeker
    @State private var activeSlideIndex: Int = 0
    @State private var slideProgress: CGFloat = 0
    @State private var didInitializePortal = false
    @State private var heroAppeared = false
    @State private var dockAppeared = false
    @State private var ambientZoom = false
    @State private var auraPulse = false

    private let slideIntervalSeconds: Double = 5.2

    public init(session: AppSessionViewModel) {
        self.session = session
    }

    private var isSeeker: Bool {
        selectedPortal == .seeker
    }

    public var body: some View {
        GeometryReader { geo in
            let isRegularWidth = horizontalSizeClass == .regular
            let heroImageHeight = max(460, geo.size.height * (isRegularWidth ? 0.68 : 0.66))

            ZStack(alignment: .bottom) {
                // Warm dark espresso-walnut canvas behind bottom sheet corners
                Color(hex: 0x16120E)
                    .ignoresSafeArea()

                // 1. Full-Bleed Swipeable 3-Scene Bangkok Culinary Hero Gallery with Living Golden-Hour Atmosphere
                VStack(spacing: 0) {
                    ZStack(alignment: .bottom) {
                        TabView(selection: $activeSlideIndex) {
                            ForEach(Array(heroSlides.enumerated()), id: \.offset) { index, assetName in
                                Color.clear
                                    .frame(width: geo.size.width, height: heroImageHeight)
                                    .overlay {
                                        Image(assetName)
                                            .resizable()
                                            .scaledToFill()
                                            .offset(
                                                x: ambientZoom && !reduceMotion ? (index.isMultiple(of: 2) ? 10 : -10) : (index.isMultiple(of: 2) ? -6 : 6),
                                                y: index == 2 ? -24 : -42
                                            )
                                            .scaleEffect(ambientZoom && !reduceMotion ? 1.075 : 1.01)
                                    }
                                    .clipped()
                                    .tag(index)
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: .never))
                        .frame(width: geo.size.width, height: heroImageHeight)

                        // Cinema-grade living sunlit atmosphere: drifting morning sunbeams, warm aroma wisps & golden bokeh motes
                        WelcomeEditorialAtmosphereOverlay(
                            slideIndex: activeSlideIndex,
                            reduceMotion: reduceMotion
                        )
                        .frame(width: geo.size.width, height: heroImageHeight)
                        .allowsHitTesting(false)

                        // Soft sunlit top mist so the iOS status bar stays razor-sharp
                        VStack(spacing: 0) {
                            LinearGradient(
                                colors: [
                                    Color(hex: 0xFAF8F3).opacity(0.76),
                                    Color(hex: 0xFAF8F3).opacity(0.26),
                                    .clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: geo.safeAreaInsets.top + 56)
                            .allowsHitTesting(false)

                            Spacer()
                        }

                        // Seamless warm espresso vignette strictly beneath the counter lip
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: Color(hex: 0x16120E).opacity(0.24), location: 0.28),
                                .init(color: Color(hex: 0x16120E).opacity(0.80), location: 0.66),
                                .init(color: Color(hex: 0x16120E).opacity(0.97), location: 0.90),
                                .init(color: Color(hex: 0x16120E), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: heroImageHeight * 0.44)
                        .allowsHitTesting(false)
                    }
                    .frame(width: geo.size.width, height: heroImageHeight)
                    .ignoresSafeArea(edges: .top)

                    Spacer(minLength: 0)
                }

                // 2. Foreground Minimal Stack (Top-Right Language Pill + Silent Brand Crest + Action Dock)
                VStack(spacing: 0) {
                    topEditorialBar
                        .opacity(heroAppeared || reduceMotion ? 1 : 0)
                        .offset(y: (heroAppeared || reduceMotion) ? 0 : -6)

                    Spacer(minLength: 16)

                    // Sculptural Minimalist Brand Signature & Silent Story Indicator (Zero Overlap on Counter)
                    silentBrandSignatureAndIndicators
                        .opacity(heroAppeared || reduceMotion ? 1 : 0)
                        .offset(y: (heroAppeared || reduceMotion) ? 0 : 10)
                        .padding(.bottom, 16)

                    // 3. Architectural Minimalist Action Dock
                    bottomActionDock
                        .offset(y: (dockAppeared || reduceMotion) ? 0 : 22)
                        .opacity(dockAppeared || reduceMotion ? 1 : 0)
                }
            }
        }
        .onAppear {
            if !didInitializePortal {
                #if DEBUG
                let args = ProcessInfo.processInfo.arguments
                if args.contains("--preview-welcome-merchant") {
                    selectedPortal = .merchant
                    activeSlideIndex = 1
                } else {
                    selectedPortal = horizontalSizeClass == .regular ? .merchant : .seeker
                }
                if args.contains("--preview-welcome-slide=1") { activeSlideIndex = 1 }
                else if args.contains("--preview-welcome-slide=2") { activeSlideIndex = 2 }
                #else
                selectedPortal = horizontalSizeClass == .regular ? .merchant : .seeker
                #endif
                didInitializePortal = true
            }
        }
        .onChange(of: selectedPortal) { _, newPortal in
            withAnimation(reduceMotion ? .easeInOut(duration: 0.25) : .easeInOut(duration: 0.55)) {
                activeSlideIndex = newPortal == .merchant ? 1 : 0
            }
        }
        .task {
            if reduceMotion {
                heroAppeared = true
                dockAppeared = true
                slideProgress = 1
                return
            }
            withAnimation(FoodLoopSpring.gentle) {
                heroAppeared = true
            }
            withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) {
                ambientZoom = true
            }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) {
                auraPulse = true
            }
            try? await Task.sleep(for: .milliseconds(80))
            withAnimation(FoodLoopSpring.snappy) {
                dockAppeared = true
            }
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if args.contains("--preview-auth-idle") || args.contains("--preview-auth-revving") {
                selectedPortal = .seeker
                WelcomeQuickStartTip(language: FL.language).invalidate(reason: .actionPerformed)
                authSheetRequest = AuthSheetLaunchRequest(initialSignUp: false, portal: .seeker)
            } else if args.contains("--preview-signup-auth") || args.contains("--preview-thai-keyboard") {
                selectedPortal = .seeker
                WelcomeQuickStartTip(language: FL.language).invalidate(reason: .actionPerformed)
                authSheetRequest = AuthSheetLaunchRequest(initialSignUp: true, portal: .seeker)
            } else if args.contains("--preview-social-google") {
                selectedPortal = .seeker
                try? await Task.sleep(for: .milliseconds(300))
                socialAuthTarget = .google
            }
            #endif
        }
        .task(id: activeSlideIndex) {
            // Smooth filling story progress bar + gentle automatic gallery advance
            guard !reduceMotion else {
                slideProgress = 1
                return
            }
            slideProgress = 0
            withAnimation(.linear(duration: slideIntervalSeconds)) {
                slideProgress = 1
            }
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if args.contains("--preview-welcome") || args.contains("--preview-welcome-merchant") || args.contains("--preview-social-google") {
                return
            }
            #endif
            try? await Task.sleep(for: .seconds(slideIntervalSeconds))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.72)) {
                activeSlideIndex = (activeSlideIndex + 1) % heroSlides.count
            }
        }
        .sheet(item: $authSheetRequest) { req in
            AuthSheetView(
                session: session,
                initialSignUp: req.initialSignUp,
                preferredPortal: req.portal
            )
        }
        .sheet(item: $socialAuthTarget) { provider in
            SocialSignInConfirmSheet(
                provider: provider,
                portal: selectedPortal,
                session: session
            )
        }
        .sheet(isPresented: $showLearnMoreSheet) {
            WelcomeLearnMoreSheet()
        }
    }

    // MARK: - 1. Whisper-Minimal Top Bar (Smoked-Glass Language Pill — Harmonizes Over Sunlit Photos)

    private var topEditorialBar: some View {
        let langManager = FoodLoopLanguageManager.shared
        return HStack {
            Spacer()

            HStack(spacing: 2) {
                ForEach(AppLanguage.allCases) { option in
                    let isSelected = langManager.language == option
                    Button {
                        FoodLoopHaptics.selectionTick()
                        withAnimation(FoodLoopSpring.snappy) {
                            langManager.set(option)
                        }
                    } label: {
                        Text(option.shortCode)
                            .flScaledFont(size: 11, weight: isSelected ? .bold : .medium, maxSize: 13.5)
                            .foregroundStyle(isSelected ? .white : Color.white.opacity(0.76))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(Color.white.opacity(0.26))
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option == .thai ? "เปลี่ยนเป็นภาษาไทย" : "Switch to English")
                }
            }
            .padding(2.5)
            .background(.ultraThinMaterial)
            .background(Color.black.opacity(0.28))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.28), lineWidth: 0.75))
            .shadow(color: Color.black.opacity(0.14), radius: 8, y: 2)
        }
        .frame(maxWidth: 460)
        .padding(.horizontal, 20)
        .padding(.top, 4)
    }

    // MARK: - 2. Luminous Animated Brand Signature & Live Progress Story Tracks

    private var silentBrandSignatureAndIndicators: some View {
        VStack(spacing: 11) {
            // Bare Architectural Light Emblem + Breathing Emerald-Gold Ambient Halo
            ZStack {
                if !reduceMotion {
                    Ellipse()
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color(hex: 0x7CFF9E).opacity(auraPulse ? 0.24 : 0.11),
                                    Color(hex: 0xFFE3A8).opacity(auraPulse ? 0.10 : 0.04),
                                    .clear
                                ],
                                center: .center,
                                startRadius: 6,
                                endRadius: 96
                            )
                        )
                        .frame(width: 210, height: 64)
                        .scaleEffect(auraPulse ? 1.08 : 0.94)
                        .blur(radius: 10)
                        .allowsHitTesting(false)
                }

                HStack(spacing: 8) {
                    FoodLoopVectorLogo(
                        size: 28,
                        animateEntrance: true,
                        continuousLoopMotion: true,
                        onDark: true
                    )

                    Text("FoodLoop")
                        .flScaledFont(size: 27, weight: .semibold, maxSize: 33)
                        .tracking(0.6)
                        .foregroundStyle(.white)
                }
            }
            .shadow(color: Color.black.opacity(0.38), radius: 10, y: 2)
            .accessibilityAddTraits(.isHeader)
            .accessibilityLabel(FL.t("FoodLoop แอปส่งต่ออาหารส่วนเกินคุณภาพดีในกรุงเทพฯ", "FoodLoop, Bangkok surplus food sharing app"))

            // Animated Filling Story Progress Bars (interactive tap or swipe)
            HStack(spacing: 6) {
                ForEach(0..<heroSlides.count, id: \.self) { idx in
                    let isActive = activeSlideIndex == idx
                    Button {
                        FoodLoopHaptics.selectionTick()
                        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : FoodLoopSpring.snappy) {
                            activeSlideIndex = idx
                        }
                    } label: {
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.28))
                                .frame(width: isActive ? 28 : 8, height: 3)

                            if isActive {
                                Capsule()
                                    .fill(Color.white)
                                    .frame(width: max(6, 28 * (reduceMotion ? 1 : slideProgress)), height: 3)
                            }
                        }
                        .padding(.vertical, 5)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(FL.t("ภาพที่ \(idx + 1)", "Photo \(idx + 1)"))
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 3. Refined Editorial Action Dock (Minimal Underline Tabs · Shimmer CTA · Apple/Google/LINE)

    private var bottomActionDock: some View {
        VStack(spacing: 0) {
            // 1. Minimalist Editorial Underline Role Switcher
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    welcomePortalTab(
                        portal: .seeker,
                        title: FL.t("ผู้รับอาหาร", "Diner")
                    )
                    welcomePortalTab(
                        portal: .merchant,
                        title: FL.t("ร้านค้าพันธมิตร", "Merchant")
                    )
                }
                .popoverTip(WelcomeQuickStartTip(language: FL.language), arrowEdge: .bottom)

                Rectangle()
                    .fill(Color(hex: 0xEAE7E1))
                    .frame(height: 1)
            }
            .padding(.top, 16)
            .padding(.bottom, 16)

            // 2. Sculptural Capsule Button Stack (Primary Shimmer CTA + Secondary Porcelain CTA)
            VStack(spacing: 10) {
                primaryHeroButton(
                    title: isSeeker
                        ? FL.t("เข้าสู่ระบบผู้รับอาหาร", "Sign In as Diner")
                        : FL.t("เข้าสู่ระบบร้านค้า", "Sign In as Merchant")
                ) {
                    FoodLoopHaptics.mediumTap()
                    WelcomeQuickStartTip(language: FL.language).invalidate(reason: .actionPerformed)
                    authSheetRequest = AuthSheetLaunchRequest(initialSignUp: false, portal: selectedPortal)
                }
                .id("cta_\(selectedPortal.rawValue)_\(FL.language.rawValue)")
                .transition(.opacity)

                Button {
                    FoodLoopHaptics.mediumTap()
                    WelcomeQuickStartTip(language: FL.language).invalidate(reason: .actionPerformed)
                    authSheetRequest = AuthSheetLaunchRequest(initialSignUp: true, portal: selectedPortal)
                } label: {
                    Text(isSeeker
                         ? FL.t("สมัครสมาชิกฟรี", "Create Free Account")
                         : FL.t("สมัครร้านค้าใหม่", "Join as Partner"))
                        .flSingleLineCardTitle(size: 14.5, weight: .semibold)
                        .foregroundStyle(Color(hex: 0x1A241E))
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Color(hex: 0xF1EFEA))
                        .clipShape(Capsule())
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.98, enableHaptic: false))
                .id("signup_\(selectedPortal.rawValue)_\(FL.language.rawValue)")
                .transition(.opacity)
            }

            // 3. Federated Social Sign-In Strip (Apple · Google · LINE)
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Rectangle()
                        .fill(Color(hex: 0xE7E4DD))
                        .frame(height: 1)
                    Text(FL.t("หรือเข้าสู่ระบบด้วย", "or continue with"))
                        .flSingleLineMeta(size: 11.5, weight: .medium)
                        .foregroundStyle(Color(hex: 0x8A918C))
                        .fixedSize()
                    Rectangle()
                        .fill(Color(hex: 0xE7E4DD))
                        .frame(height: 1)
                }
                .padding(.top, 14)

                SocialAuthButtonRow { provider in
                    FoodLoopHaptics.mediumTap()
                    WelcomeQuickStartTip(language: FL.language).invalidate(reason: .actionPerformed)
                    socialAuthTarget = provider
                }
            }

            // 4. Quiet Borderless Utility Row (1-Tap Instant Demo + Safety Standards)
            HStack(spacing: 16) {
                Button {
                    FoodLoopHaptics.mediumTap()
                    if session.dependencies.isUsingLocalPilotEngine {
                        Task {
                            await session.launchInstantDemo(for: selectedPortal)
                        }
                    } else {
                        session.continueAsGuest(animateRiderOnIPhone: true)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(isSeeker
                             ? FL.t("ทดลองใช้ทันที", "Instant Demo")
                             : FL.t("ลองโหมดร้านค้า", "Merchant Demo"))
                            .flSingleLineMeta(size: 12.5, weight: .semibold)
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(FoodLoopColors.forest)
                    .padding(.vertical, 5)
                }
                .buttonStyle(.plain)
                .disabled(session.isAuthBusy)

                Rectangle()
                    .fill(Color(hex: 0xDCD8D0))
                    .frame(width: 1, height: 12)

                Button {
                    FoodLoopHaptics.lightTap()
                    showLearnMoreSheet = true
                } label: {
                    Text(FL.t("มาตรฐานความปลอดภัย", "Safety & Info"))
                        .flSingleLineMeta(size: 12.5, weight: .medium)
                        .foregroundStyle(Color(hex: 0x6B746E))
                        .padding(.vertical, 5)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 12)
            .padding(.bottom, 2)
        }
        .frame(maxWidth: 440)
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background {
            let sheetShape = UnevenRoundedRectangle(
                topLeadingRadius: 32,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 32
            )
            sheetShape
                .fill(Color(hex: 0xFCFBFA))
                .shadow(color: Color.black.opacity(0.20), radius: 24, y: -6)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func welcomePortalTab(
        portal: AuthPortalPreference,
        title: String
    ) -> some View {
        let isSelected = selectedPortal == portal
        return Button {
            FoodLoopHaptics.selectionTick()
            withAnimation(FoodLoopSpring.snappy) {
                selectedPortal = portal
            }
        } label: {
            VStack(spacing: 11) {
                Text(title)
                    .font(.subheadline.weight(isSelected ? .bold : .medium))
                    .foregroundStyle(isSelected ? Color(hex: 0x10281B) : Color(hex: 0x7A847D))
                    .lineLimit(1)

                ZStack {
                    Color.clear.frame(height: 2.5)
                    if isSelected {
                        Capsule()
                            .fill(Color(hex: 0x0F4C29))
                            .frame(width: 64, height: 2.5)
                            .matchedGeometryEffect(id: "welcomePortalUnderline", in: portalNamespace)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityHint(
            portal == .seeker
                ? FL.t("เลือกบทบาทผู้รับอาหารเพื่อจองอาหารฟรีหรือลดราคา", "Select Diner role to reserve free or discounted surplus meals")
                : FL.t("เลือกบทบาทร้านค้าเพื่อจัดการอาหารส่วนเกินและสแกน QR", "Select Merchant role to post surplus meals and scan pickup QR")
        )
    }

    private func primaryHeroButton(
        title: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .flSingleLineCardTitle(size: 15, weight: .bold)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(
                    LinearGradient(
                        colors: [Color(hex: 0x135931), Color(hex: 0x0C3F22)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .clipShape(Capsule())
                .shimmerSweep()
                .shadow(color: Color(hex: 0x0F4C29).opacity(0.24), radius: 12, y: 5)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.98, enableHaptic: false))
    }
}

// MARK: - Living Golden-Hour Editorial Atmosphere (Sunbeams · Warm Aroma Wisps · Drifting Bokeh)

private struct WelcomeEditorialAtmosphereOverlay: View {
    let slideIndex: Int
    let reduceMotion: Bool

    var body: some View {
        if reduceMotion {
            EmptyView()
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    let w = size.width
                    let h = size.height

                    // 1. Soft Golden-Hour Morning Sunbeams sweeping subtly across upper canopy
                    for beamIndex in 0..<2 {
                        let phase = t * (0.28 + Double(beamIndex) * 0.11) + Double(slideIndex) * 1.1
                        let sway = CGFloat(sin(phase)) * w * 0.08
                        let beamAlpha = 0.08 + 0.045 * sin(phase * 1.3 + Double(beamIndex))
                        let originX = w * (beamIndex == 0 ? 0.22 : 0.72) + sway
                        let spreadTop = w * (beamIndex == 0 ? 0.18 : 0.14)
                        let spreadBottom = w * (beamIndex == 0 ? 0.44 : 0.34)

                        var beam = Path()
                        beam.move(to: CGPoint(x: originX - spreadTop * 0.5, y: -20))
                        beam.addLine(to: CGPoint(x: originX + spreadTop * 0.5, y: -20))
                        beam.addLine(to: CGPoint(x: originX + spreadBottom * 0.65 + w * 0.06, y: h * 0.74))
                        beam.addLine(to: CGPoint(x: originX - spreadBottom * 0.35 + w * 0.06, y: h * 0.74))
                        beam.closeSubpath()

                        let gradient = Gradient(colors: [
                            Color(hex: 0xFFF3D4).opacity(beamAlpha),
                            Color(hex: 0xFFE6B0).opacity(beamAlpha * 0.45),
                            Color.clear
                        ])
                        context.fill(
                            beam,
                            with: .linearGradient(
                                gradient,
                                startPoint: CGPoint(x: originX, y: 0),
                                endPoint: CGPoint(x: originX + w * 0.08, y: h * 0.74)
                            )
                        )
                    }

                    // 2. Delicate Rising Warm Culinary Aroma Wisps above center counter
                    for wispIndex in 0..<3 {
                        let cycle = (t * (0.20 + Double(wispIndex) * 0.05) + Double(wispIndex) * 0.37).truncatingRemainder(dividingBy: 1.0)
                        let baseX = w * (0.36 + CGFloat(wispIndex) * 0.14)
                        let startY = h * 0.60 - CGFloat(cycle) * (h * 0.16)
                        let driftX = CGFloat(sin(cycle * .pi * 2.2 + Double(wispIndex))) * 14
                        let fade = sin(cycle * .pi)
                        let opacity = 0.11 * fade

                        var steam = Path()
                        steam.move(to: CGPoint(x: baseX, y: startY + 34))
                        steam.addCurve(
                            to: CGPoint(x: baseX + driftX, y: startY - 36),
                            control1: CGPoint(x: baseX - 16, y: startY + 12),
                            control2: CGPoint(x: baseX + 18, y: startY - 14)
                        )

                        context.stroke(
                            steam,
                            with: .color(Color(hex: 0xFFF9EE).opacity(opacity)),
                            style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                        )
                    }

                    // 3. Luminous Floating Golden-Sage Bokeh Motes (organic rising sunlight dust)
                    let moteCount = 16
                    for i in 0..<moteCount {
                        let seed = Double(i) * 1.6180339 + Double(slideIndex) * 0.7
                        let speed = 0.045 + Double(i % 5) * 0.012
                        let progress = (t * speed + seed.truncatingRemainder(dividingBy: 1.0)).truncatingRemainder(dividingBy: 1.0)
                        let xNorm = (0.08 + 0.84 * ((sin(seed * 3.7) + 1) * 0.5)) + sin(t * 0.55 + seed) * 0.035
                        let yNorm = 0.88 - progress * 0.74
                        let radius = CGFloat(2.0 + Double(i % 4) * 1.65)
                        let twinkle = 0.45 + 0.55 * sin(t * (1.3 + Double(i % 3) * 0.45) + seed * 2.0)
                        let edgeFade = sin(progress * .pi)
                        let alpha = 0.34 * twinkle * edgeFade

                        let center = CGPoint(x: w * CGFloat(xNorm), y: h * CGFloat(yNorm))
                        let color: Color = i.isMultiple(of: 3)
                            ? Color(hex: 0xA8F7BF)
                            : Color(hex: 0xFFEAC2)

                        let haloRect = CGRect(
                            x: center.x - radius * 2.3,
                            y: center.y - radius * 2.3,
                            width: radius * 4.6,
                            height: radius * 4.6
                        )
                        context.fill(
                            Path(ellipseIn: haloRect),
                            with: .radialGradient(
                                Gradient(colors: [color.opacity(alpha * 0.85), color.opacity(alpha * 0.25), .clear]),
                                center: center,
                                startRadius: 0,
                                endRadius: radius * 2.3
                            )
                        )

                        let coreRect = CGRect(
                            x: center.x - radius * 0.55,
                            y: center.y - radius * 0.55,
                            width: radius * 1.1,
                            height: radius * 1.1
                        )
                        context.fill(Path(ellipseIn: coreRect), with: .color(.white.opacity(alpha * 0.9)))
                    }
                }
            }
            .accessibilityHidden(true)
        }
    }
}

// MARK: - Precision Vector Social Login Buttons (Apple · Google · LINE)

private struct SocialAuthButtonRow: View {
    let onSelect: (SocialAuthProvider) -> Void

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Array(SocialAuthProvider.allCases.enumerated()), id: \.element.id) { index, provider in
                Button {
                    onSelect(provider)
                } label: {
                    HStack(spacing: 6) {
                        SocialProviderBrandMark(provider: provider, size: 17)
                        Text(provider.displayName)
                            .flSingleLineMeta(size: 13, weight: .semibold)
                            .foregroundStyle(Color(hex: 0x1A241E))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Color.white)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(Color(hex: 0xE5E1D9), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.03), radius: 5, y: 2)
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.95, enableHaptic: false))
                .staggeredEntrance(index: index, offsetY: 10)
                .accessibilityLabel(FL.t("เข้าสู่ระบบด้วย \(provider.displayName)", "Continue with \(provider.displayName)"))
            }
        }
    }
}

private struct SocialProviderBrandMark: View {
    let provider: SocialAuthProvider
    var size: CGFloat = 18

    var body: some View {
        switch provider {
        case .apple:
            Image(systemName: "apple.logo")
                .font(.system(size: size * 0.96, weight: .semibold))
                .foregroundStyle(Color(hex: 0x141414))
                .frame(width: size, height: size)

        case .google:
            // Precision 4-color Google "G" vector emblem
            Canvas { context, canvasSize in
                let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
                let radius = min(canvasSize.width, canvasSize.height) * 0.41
                let strokeWidth = radius * 0.42

                func arcPath(startDeg: Double, endDeg: Double) -> Path {
                    var p = Path()
                    p.addArc(
                        center: center,
                        radius: radius,
                        startAngle: .degrees(startDeg),
                        endAngle: .degrees(endDeg),
                        clockwise: false
                    )
                    return p
                }

                // Red (top)
                context.stroke(arcPath(startDeg: 215, endDeg: 325), with: .color(Color(hex: 0xEA4335)), style: StrokeStyle(lineWidth: strokeWidth, lineCap: .butt))
                // Yellow (left)
                context.stroke(arcPath(startDeg: 140, endDeg: 220), with: .color(Color(hex: 0xFBBC05)), style: StrokeStyle(lineWidth: strokeWidth, lineCap: .butt))
                // Green (bottom)
                context.stroke(arcPath(startDeg: 40, endDeg: 145), with: .color(Color(hex: 0x34A853)), style: StrokeStyle(lineWidth: strokeWidth, lineCap: .butt))
                // Blue (right + crossbar)
                context.stroke(arcPath(startDeg: -6, endDeg: 45), with: .color(Color(hex: 0x4285F4)), style: StrokeStyle(lineWidth: strokeWidth, lineCap: .butt))

                var bar = Path()
                bar.move(to: CGPoint(x: center.x - radius * 0.04, y: center.y))
                bar.addLine(to: CGPoint(x: center.x + radius + strokeWidth * 0.48, y: center.y))
                context.stroke(bar, with: .color(Color(hex: 0x4285F4)), style: StrokeStyle(lineWidth: strokeWidth * 0.92, lineCap: .butt))
            }
            .frame(width: size, height: size)

        case .line:
            // Official LINE green speech-bubble emblem
            ZStack {
                Image(systemName: "message.fill")
                    .font(.system(size: size * 0.98, weight: .bold))
                    .foregroundStyle(Color(hex: 0x06C755))
                Text("L")
                    .font(.system(size: size * 0.46, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .offset(y: -0.6)
            }
            .frame(width: size, height: size)
        }
    }
}

// MARK: - Federated Social Sign-In Confirmation Sheet (Apple · Google · LINE)

private struct SocialSignInConfirmSheet: View {
    @Environment(\.dismiss) private var dismiss
    let provider: SocialAuthProvider
    let portal: AuthPortalPreference
    @Bindable var session: AppSessionViewModel

    @State private var displayName: String
    @State private var email: String
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    init(
        provider: SocialAuthProvider,
        portal: AuthPortalPreference,
        session: AppSessionViewModel
    ) {
        self.provider = provider
        self.portal = portal
        self.session = session
        let isMerchant = portal == .merchant
        _displayName = State(initialValue: isMerchant ? provider.defaultMerchantDisplayName : provider.defaultSeekerDisplayName)
        _email = State(initialValue: isMerchant ? provider.defaultMerchantEmail : provider.defaultSeekerEmail)
    }

    private var buttonTone: Color {
        switch provider {
        case .apple: return Color(hex: 0x161618)
        case .google: return Color(hex: 0x0F4C29)
        case .line: return Color(hex: 0x06C755)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                VStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 58, height: 58)
                            .shadow(color: Color.black.opacity(0.08), radius: 12, y: 4)
                        SocialProviderBrandMark(provider: provider, size: 28)
                    }

                    Text(FL.t("ดำเนินการต่อด้วย \(provider.displayName)", "Continue with \(provider.displayName)"))
                        .flSingleLineTitle(size: 19, weight: .bold)
                        .foregroundStyle(FoodLoopColors.inkPrimary)

                    Text(
                        portal == .merchant
                            ? FL.t("เชื่อมบัญชีร้านค้าพันธมิตร FoodLoop", "Link your FoodLoop Partner Merchant account")
                            : FL.t("เข้าสู่ระบบทันทีโดยไม่ต้องจำรหัสผ่าน", "Sign in seamlessly without another password")
                    )
                    .flSingleLineMeta(size: 13)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                }
                .padding(.top, 8)

                // Clean Account Preview & Editable Name Card
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 11) {
                        ZStack {
                            Circle()
                                .fill(FoodLoopColors.mint)
                                .frame(width: 40, height: 40)
                            Text(String(displayName.prefix(1)).uppercased())
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(FoodLoopColors.forest)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            TextField(FL.t("ชื่อที่แสดงในแอป", "Display Name"), text: $displayName)
                                .flSingleLineCardTitle(size: 15, weight: .semibold)
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                            Text(email)
                                .flSingleLineMeta(size: 12.5)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                        }

                        Spacer(minLength: 4)

                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(FoodLoopColors.leaf)
                    }

                    Divider()
                        .overlay(FoodLoopColors.border.opacity(0.7))

                    HStack(spacing: 6) {
                        Image(systemName: "lock.shield.fill")
                            .font(.caption)
                            .foregroundStyle(FoodLoopColors.forest)
                        Text(FL.t("PDPA · ใช้เฉพาะชื่อและอีเมลสำหรับรายการจองของคุณ", "PDPA · Only name & email are shared for your bookings"))
                            .flSingleLineMeta(size: 11.5)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                }
                .padding(15)
                .foodLoopCard()

                if let errorMessage {
                    Text(errorMessage)
                        .flSingleLineMeta(size: 12, weight: .medium)
                        .foregroundStyle(FoodLoopColors.danger)
                }

                Spacer(minLength: 4)

                Button {
                    FoodLoopHaptics.mediumTap()
                    isSubmitting = true
                    errorMessage = nil
                    Task {
                        let ok = await session.signInWithSocialProvider(
                            provider,
                            displayName: displayName,
                            email: email,
                            portal: portal,
                            playRecipientTransition: true
                        )
                        isSubmitting = false
                        if ok {
                            FoodLoopHaptics.successBurst()
                            dismiss()
                        } else {
                            errorMessage = session.authErrorMessage
                            FoodLoopHaptics.errorBuzz()
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        if isSubmitting {
                            ProgressView().tint(.white)
                        }
                        Text(FL.t("ดำเนินการต่อด้วย \(provider.displayName)", "Continue with \(provider.displayName)"))
                            .flSingleLineCardTitle(size: 15, weight: .bold)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(buttonTone)
                    .clipShape(Capsule())
                    .shimmerSweep()
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
                .disabled(isSubmitting)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 20)
            .background(Color(hex: 0xFAFBF9).ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FL.t("ยกเลิก", "Cancel")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Learn More Sheet (`เรียนรู้เพิ่มเติม`)

private struct WelcomeLearnMoreSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        FoodLoopVectorLogo(size: 48, animateEntrance: false, continuousLoopMotion: true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(FL.t("FoodLoop คืออะไร?", "What is FoodLoop?"))
                                .font(.headline.bold())
                                .foregroundStyle(FoodLoopColors.forest)
                            Text(FL.t("แพลตฟอร์มส่งต่ออาหารส่วนเกินคุณภาพดีในกรุงเทพฯ", "Bangkok's surplus food sharing platform"))
                                .font(.caption)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foodLoopCard()

                    learnStepCard(
                        number: "1",
                        icon: "magnifyingglass",
                        title: FL.t("ค้นหาอาหารดีใกล้คุณ", "Find Quality Surplus Nearby"),
                        detail: FL.t(
                            "เลือกดูอาหารแจกฟรีหรือราคาพิเศษจากร้านอาหาร คาเฟ่ และเบเกอรี่ที่ผ่านการตรวจสอบแล้ว 59 ร้าน ครอบคลุมครบทั้ง 50 เขตในกรุงเทพฯ",
                            "Browse free or discounted meals from 59 verified restaurants, cafés, and bakeries across all 50 Bangkok districts."
                        )
                    )
                    learnStepCard(
                        number: "2",
                        icon: "checkmark.shield.fill",
                        title: FL.t("ตรวจสอบความปลอดภัยก่อนจอง", "Verify Food Safety First"),
                        detail: FL.t(
                            "แสดงเวลาเตรียมอาหาร วิธีเก็บรักษา และข้อมูลสารก่อภูมิแพ้อย่างชัดเจนทุกรายการ",
                            "Every listing clearly displays preparation time, storage method, and allergen disclosures."
                        )
                    )
                    learnStepCard(
                        number: "3",
                        icon: "qrcode",
                        title: FL.t("จองและรับ QR แบบใช้ครั้งเดียว", "Reserve & Pick Up with QR"),
                        detail: FL.t(
                            "ฟรีไม่มีค่าใช้จ่าย หรือชำระราคาพิเศษตรงกับร้านค้า ณ จุดรับอาหาร พร้อมยืนยันตัวตนรับมอบด้วย QR Code",
                            "Claim free meals or pay discounted prices via PromptPay or at pickup, confirmed with a single-use QR code."
                        )
                    )
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("เรียนรู้เพิ่มเติม", "Learn More"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("เข้าใจแล้ว", "Got It")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func learnStepCard(number: String, icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle()
                    .fill(FoodLoopColors.mint)
                    .frame(width: 40, height: 40)
                Image(systemName: icon)
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.forest)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("\(number). \(title)")
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foodLoopCard()
    }
}

// MARK: - Living Ambient Aurora Backdrop (Shared for AuthSheetView)

private struct WelcomeAmbientAuroraBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drift = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                LinearGradient(
                    colors: [Color.white, Color(hex: 0xF5FBF7), Color(hex: 0xE6F6EC)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                Circle()
                    .fill(FoodLoopColors.leaf.opacity(0.15))
                    .frame(width: w * 0.85, height: w * 0.85)
                    .blur(radius: 65)
                    .offset(
                        x: drift && !reduceMotion ? -w * 0.25 : -w * 0.42,
                        y: drift && !reduceMotion ? -h * 0.34 : -h * 0.24
                    )

                Circle()
                    .fill(FoodLoopColors.accent.opacity(0.15))
                    .frame(width: w * 0.78, height: w * 0.78)
                    .blur(radius: 68)
                    .offset(
                        x: drift && !reduceMotion ? w * 0.38 : w * 0.24,
                        y: drift && !reduceMotion ? -h * 0.04 : h * 0.08
                    )
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 7.5).repeatForever(autoreverses: true)) {
                drift = true
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Role-Aware Animated Login / Sign-Up Sheet (AUTH-01)

/// Email/Password authentication sheet with portal-aware visual header (Recipient motorcycle preview
/// vs Merchant storefront badge), sliding pill mode switcher, focus-glowing input fields, and
/// mandatory terms/food safety consent before sign-up (AUTH-01).
public struct AuthSheetView: View {
    private enum FocusedField: Hashable {
        case displayName, email, password, confirmPassword
    }

    @Environment(\.dismiss) private var dismiss
    @Bindable var session: AppSessionViewModel

    let preferredPortal: AuthPortalPreference

    @State private var isSignUp: Bool
    @State private var displayName: String = ""
    @State private var email: String = ""
    @State private var password: String = ""
    @State private var confirmPassword: String = ""
    @State private var showPassword: Bool = false
    @State private var acceptedConsent: Bool = false
    @State private var localValidationError: String?
    @State private var throttleBurst: Double = 0
    @State private var throttleDecayTask: Task<Void, Never>?
    @State private var isLaunchingRider: Bool = false
    @State private var socialAuthTarget: SocialAuthProvider?
    @FocusState private var focusedField: FocusedField?
    @Namespace private var modeNamespace

    private var typedCharacterCount: Int {
        email.count + password.count + (isSignUp ? displayName.count + confirmPassword.count : 0)
    }

    private var passwordStrength: PasswordStrengthLevel {
        PasswordHasher.evaluateStrength(password)
    }

    private var passwordsMatch: Bool {
        !confirmPassword.isEmpty && password == confirmPassword
    }

    private var isFormReadyToLaunch: Bool {
        let emailOK = PasswordHasher.isValidEmail(email)
        let passOK = password.count >= 6
        if isSignUp {
            let nameOK = displayName.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2
            return emailOK && passOK && passwordsMatch && nameOK && acceptedConsent
        }
        return emailOK && passOK
    }

    private var displayedErrorMessage: String? {
        localValidationError ?? session.authErrorMessage
    }

    public init(
        session: AppSessionViewModel,
        initialSignUp: Bool = false,
        preferredPortal: AuthPortalPreference = .seeker
    ) {
        self.session = session
        self.preferredPortal = preferredPortal
        _isSignUp = State(initialValue: initialSignUp)
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                WelcomeAmbientAuroraBackdrop()
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        // Role-Aware Visual Header
                        VStack(spacing: 8) {
                            if preferredPortal == .seeker {
                                AuthRiderLaunchStage(
                                    isFieldFocused: focusedField != nil,
                                    typedCharacterCount: typedCharacterCount,
                                    isFormReady: isFormReadyToLaunch,
                                    throttleBurst: throttleBurst,
                                    isLaunching: isLaunchingRider
                                )
                            } else {
                                FoodLoopVectorLogo(size: 56, animateEntrance: true, continuousLoopMotion: true)
                            }

                            HStack(spacing: 5) {
                                Image(systemName: preferredPortal == .merchant ? "storefront.fill" : "person.fill")
                                    .font(.caption2.bold())
                                Text(
                                    preferredPortal == .merchant
                                        ? FL.t("พอร์ทัลร้านค้าพันธมิตร", "Partner Merchant Portal")
                                        : FL.t("สำหรับผู้รับอาหาร / ผู้ใช้ทั่วไป", "For Diners & Recipients")
                                )
                                .font(.caption2.weight(.heavy))
                            }
                            .foregroundStyle(FoodLoopColors.forest)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(FoodLoopColors.mint)
                            .clipShape(Capsule())

                            Text(
                                isSignUp
                                    ? FL.t("สร้างบัญชี FoodLoop", "Create FoodLoop Account")
                                    : (preferredPortal == .merchant
                                        ? FL.t("เข้าสู่ระบบร้านค้า", "Merchant Sign In")
                                        : FL.t("ยินดีต้อนรับกลับมา", "Welcome Back"))
                            )
                            .font(.system(.title2, design: .rounded, weight: .heavy))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                            .contentTransition(.interpolate)

                            Text(
                                isSignUp
                                    ? FL.t(
                                        "ตั้งรหัสผ่านของคุณเพื่อเชื่อมข้อมูลส่วนตัว ภูมิแพ้ และการจองทั้งหมดเข้ากับบัญชีของคุณโดยเฉพาะ",
                                        "Create your own password to securely link your profile, allergies, favorites, and pickup history"
                                    )
                                    : (preferredPortal == .merchant
                                        ? FL.t("จัดการรายการอาหารส่วนเกินและสแกน QR รับมอบหน้าร้าน", "Manage surplus listings and scan pickup QR codes")
                                        : FL.t("เข้าสู่ระบบด้วยอีเมลและรหัสผ่านที่ลงทะเบียนไว้เพื่อเรียกข้อมูลส่วนตัวของคุณ", "Sign in with your registered email & password to load your personal data"))
                            )
                            .font(.caption.weight(.medium))
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                            .multilineTextAlignment(.center)
                        }
                        .padding(.top, 2)

                        // Custom Sliding Pill Mode Switcher (`matchedGeometryEffect`)
                        HStack(spacing: 4) {
                            modePill(title: FL.t("เข้าสู่ระบบ", "Sign In"), targetSignUp: false)
                            modePill(title: FL.t("สมัครสมาชิก", "Register"), targetSignUp: true)
                        }
                        .padding(4)
                        .background(Color.white.opacity(0.85))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))
                        .shadow(color: .black.opacity(0.04), radius: 8, y: 3)

                        // Glass Form Card with Animated Focus Rings
                        VStack(spacing: 14) {
                            if isSignUp {
                                authInputRow(
                                    label: FL.t("ชื่อที่แสดง", "Display Name"),
                                    icon: "person.fill",
                                    isFocused: focusedField == .displayName
                                ) {
                                    TextField(FL.t("เช่น คุณพลอย", "e.g., Ploy"), text: $displayName)
                                        .textContentType(.name)
                                        .focused($focusedField, equals: .displayName)
                                }
                                .transition(.move(edge: .top).combined(with: .opacity))
                            }

                            authInputRow(
                                label: FL.t("อีเมล", "Email"),
                                icon: "envelope.fill",
                                isFocused: focusedField == .email
                            ) {
                                TextField(preferredPortal == .merchant ? "merchant@foodloop.app" : "name@example.com", text: $email)
                                    .textInputAutocapitalization(.never)
                                    .keyboardType(.emailAddress)
                                    .textContentType(.emailAddress)
                                    .autocorrectionDisabled()
                                    .focused($focusedField, equals: .email)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                authInputRow(
                                    label: isSignUp ? FL.t("ตั้งรหัสผ่านของคุณ", "Create Password") : FL.t("รหัสผ่าน", "Password"),
                                    icon: "lock.fill",
                                    isFocused: focusedField == .password
                                ) {
                                    HStack {
                                        if showPassword {
                                            TextField(FL.t("อย่างน้อย 6 ตัวอักษร", "At least 6 characters"), text: $password)
                                                .textInputAutocapitalization(.never)
                                                .autocorrectionDisabled()
                                                .textContentType(isSignUp ? .newPassword : .password)
                                                .focused($focusedField, equals: .password)
                                        } else {
                                            SecureField(FL.t("อย่างน้อย 6 ตัวอักษร", "At least 6 characters"), text: $password)
                                                .textContentType(isSignUp ? .newPassword : .password)
                                                .focused($focusedField, equals: .password)
                                        }
                                        Button {
                                            FoodLoopHaptics.lightTap()
                                            showPassword.toggle()
                                        } label: {
                                            Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                                                .font(.subheadline)
                                                .foregroundStyle(FoodLoopColors.inkSecondary)
                                        }
                                        .accessibilityLabel(showPassword ? FL.t("ซ่อนรหัสผ่าน", "Hide password") : FL.t("แสดงรหัสผ่าน", "Show password"))
                                    }
                                }

                                if isSignUp && !password.isEmpty {
                                    passwordStrengthMeter(level: passwordStrength)
                                        .transition(.opacity)
                                }
                            }

                            if isSignUp {
                                VStack(alignment: .leading, spacing: 5) {
                                    authInputRow(
                                        label: FL.t("ยืนยันรหัสผ่าน", "Confirm Password"),
                                        icon: "lock.rotation",
                                        isFocused: focusedField == .confirmPassword
                                    ) {
                                        HStack {
                                            if showPassword {
                                                TextField(FL.t("กรอกรหัสผ่านเดิมอีกครั้ง", "Re-enter your password"), text: $confirmPassword)
                                                    .textInputAutocapitalization(.never)
                                                    .autocorrectionDisabled()
                                                    .textContentType(.newPassword)
                                                    .focused($focusedField, equals: .confirmPassword)
                                            } else {
                                                SecureField(FL.t("กรอกรหัสผ่านเดิมอีกครั้ง", "Re-enter your password"), text: $confirmPassword)
                                                    .textContentType(.newPassword)
                                                    .focused($focusedField, equals: .confirmPassword)
                                            }
                                            if !confirmPassword.isEmpty {
                                                Image(systemName: passwordsMatch ? "checkmark.circle.fill" : "xmark.circle.fill")
                                                    .font(.subheadline)
                                                    .foregroundStyle(passwordsMatch ? FoodLoopColors.leaf : FoodLoopColors.danger)
                                            }
                                        }
                                    }

                                    if !confirmPassword.isEmpty && !passwordsMatch {
                                        Text(FL.t("รหัสผ่านทั้งสองช่องไม่ตรงกัน", "Passwords do not match"))
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(FoodLoopColors.danger)
                                            .padding(.leading, 4)
                                    }
                                }
                                .transition(.move(edge: .top).combined(with: .opacity))

                                Toggle(isOn: $acceptedConsent) {
                                    Text(
                                        FL.t(
                                            "ฉันยอมรับเงื่อนไขการใช้งานและเข้าใจว่า FoodLoop เป็นช่องทางเชื่อมต่อการส่งต่ออาหาร ไม่ใช่ผู้รับรองความปลอดภัยอาหาร",
                                            "I accept the Terms and understand FoodLoop connects food sharing and does not certify food safety"
                                        )
                                    )
                                    .font(.caption)
                                    .foregroundStyle(FoodLoopColors.inkSecondary)
                                }
                                .tint(FoodLoopColors.forest)
                                .padding(12)
                                .background(FoodLoopColors.mint.opacity(0.65))
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                            }

                            if let err = displayedErrorMessage {
                                HStack(spacing: 8) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                    Text(err)
                                        .font(.caption.weight(.medium))
                                }
                                .foregroundStyle(FoodLoopColors.danger)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(FoodLoopColors.dangerSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .transition(.scale(scale: 0.95).combined(with: .opacity))
                            }

                            Button {
                                FoodLoopHaptics.mediumTap()
                                focusedField = nil
                                localValidationError = nil
                                session.authErrorMessage = nil

                                if let validationError = validateAuthForm() {
                                    withAnimation(FoodLoopSpring.snappy) {
                                        localValidationError = validationError
                                    }
                                    FoodLoopHaptics.errorBuzz()
                                    return
                                }

                                Task {
                                    if preferredPortal == .seeker && isFormReadyToLaunch {
                                        withAnimation(.easeIn(duration: 0.34)) {
                                            isLaunchingRider = true
                                        }
                                        try? await Task.sleep(for: .milliseconds(280))
                                    }
                                    let ok: Bool
                                    if isSignUp {
                                        ok = await session.signUp(
                                            displayName: displayName,
                                            email: email,
                                            password: password,
                                            acceptedTerms: acceptedConsent,
                                            playRecipientTransition: true
                                        )
                                    } else {
                                        ok = await session.signIn(
                                            email: email,
                                            password: password,
                                            playRecipientTransition: true
                                        )
                                    }
                                    if ok {
                                        FoodLoopHaptics.successBurst()
                                        dismiss()
                                    } else {
                                        withAnimation(FoodLoopSpring.bouncy) {
                                            isLaunchingRider = false
                                        }
                                        FoodLoopHaptics.errorBuzz()
                                    }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    if session.isAuthBusy || isLaunchingRider {
                                        ProgressView().tint(.white)
                                    } else {
                                        Image(systemName: isSignUp ? "sparkles" : (preferredPortal == .seeker && isFormReadyToLaunch ? "flame.fill" : "arrow.right.circle.fill"))
                                    }
                                    Text(
                                        isSignUp
                                            ? FL.t("สมัครสมาชิกเลย", "Create Account")
                                            : (preferredPortal == .seeker && isFormReadyToLaunch
                                                ? FL.t("ออกตัวเข้าสู่ระบบ", "Sign In Now")
                                                : FL.t("เข้าสู่ระบบ", "Sign In"))
                                    )
                                    .font(.headline.weight(.bold))
                                }
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                                .background(
                                    LinearGradient(
                                        colors: [FoodLoopColors.leaf, FoodLoopColors.forest],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .clipShape(Capsule())
                                .shimmerSweep()
                                .shadow(color: FoodLoopColors.forest.opacity(0.28), radius: 12, y: 6)
                            }
                            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
                            .disabled(session.isAuthBusy || isLaunchingRider)
                            .padding(.top, 4)
                        }
                        .padding(18)
                        .background(Color.white.opacity(0.92))
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 24).stroke(FoodLoopColors.border, lineWidth: 1))
                        .shadow(color: FoodLoopColors.forest.opacity(0.08), radius: 16, y: 8)
                        .animation(FoodLoopSpring.snappy, value: isSignUp)

                        // Federated Social Sign-In Options (Apple · Google · LINE)
                        VStack(spacing: 10) {
                            HStack(spacing: 10) {
                                Rectangle()
                                    .fill(FoodLoopColors.border)
                                    .frame(height: 1)
                                Text(FL.t("หรือเข้าสู่ระบบด้วย", "or continue with"))
                                    .flSingleLineMeta(size: 11.5, weight: .medium)
                                    .foregroundStyle(FoodLoopColors.inkSecondary)
                                    .fixedSize()
                                Rectangle()
                                    .fill(FoodLoopColors.border)
                                    .frame(height: 1)
                            }

                            SocialAuthButtonRow { provider in
                                FoodLoopHaptics.mediumTap()
                                focusedField = nil
                                socialAuthTarget = provider
                            }
                        }

                        // Staggered Interactive Role Quick-Sign-In Cards (Local Pilot Engine Only)
                        if session.dependencies.isUsingLocalPilotEngine {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack(spacing: 6) {
                                    Image(systemName: "wand.and.stars")
                                        .foregroundStyle(FoodLoopColors.accentDeep)
                                    Text(FL.t("ทดลองใช้งานด่วนตามบทบาท (Pilot Demo)", "Quick Demo Accounts (Pilot)"))
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(FoodLoopColors.forest)
                                }

                                HStack(spacing: 10) {
                                    demoRoleCard(
                                        index: 0,
                                        title: FL.t("ผู้รับอาหาร", "Diner"),
                                        subtitle: "Seeker",
                                        email: "seeker@foodloop.app",
                                        icon: "person.fill",
                                        tint: FoodLoopColors.leaf,
                                        bg: FoodLoopColors.mint,
                                        isHighlighted: preferredPortal == .seeker
                                    )
                                    demoRoleCard(
                                        index: 1,
                                        title: FL.t("ร้านค้าพันธมิตร", "Merchant"),
                                        subtitle: FL.t("Merchant", "Partner"),
                                        email: "merchant@foodloop.app",
                                        icon: "storefront.fill",
                                        tint: FoodLoopColors.forest,
                                        bg: FoodLoopColors.mint,
                                        isHighlighted: preferredPortal == .merchant
                                    )
                                    demoRoleCard(
                                        index: 2,
                                        title: FL.t("ผู้ดูแลระบบ", "Admin"),
                                        subtitle: FL.t("Admin", "Console"),
                                        email: "admin@foodloop.app",
                                        icon: "shield.checkered",
                                        tint: FoodLoopColors.accentDeep,
                                        bg: FoodLoopColors.cream,
                                        isHighlighted: false
                                    )
                                }
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.white.opacity(0.88))
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 20).stroke(FoodLoopColors.border, lineWidth: 1))
                        }
                    }
                    .padding(20)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FL.t("ปิด", "Close")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .sheet(item: $socialAuthTarget) { provider in
                SocialSignInConfirmSheet(
                    provider: provider,
                    portal: preferredPortal,
                    session: session
                )
            }
            .onChange(of: session.isSignedIn) { _, signedIn in
                if signedIn {
                    dismiss()
                }
            }
            .onChange(of: email) { _, _ in
                localValidationError = nil
                triggerThrottleBurst()
            }
            .onChange(of: password) { _, _ in
                localValidationError = nil
                triggerThrottleBurst()
            }
            .onChange(of: confirmPassword) { _, _ in
                localValidationError = nil
                triggerThrottleBurst()
            }
            .onChange(of: displayName) { _, _ in
                localValidationError = nil
                triggerThrottleBurst()
            }
            .onChange(of: focusedField) { _, newValue in
                if newValue != nil {
                    triggerThrottleBurst()
                }
            }
            .onDisappear {
                throttleDecayTask?.cancel()
            }
            #if DEBUG
            .task {
                if ProcessInfo.processInfo.arguments.contains("--preview-auth-revving") {
                    try? await Task.sleep(for: .milliseconds(350))
                    email = "ploy.bkk@foodloop.app"
                    password = "foodloop123"
                    throttleBurst = 1.0
                } else if ProcessInfo.processInfo.arguments.contains("--preview-signup-auth") {
                    try? await Task.sleep(for: .milliseconds(250))
                    displayName = "Ploy Srisuk"
                    email = "ploy.member@foodloop.app"
                    password = "MySafePassword9!"
                    confirmPassword = "MySafePassword9!"
                    acceptedConsent = true
                } else if ProcessInfo.processInfo.arguments.contains("--preview-thai-keyboard") {
                    try? await Task.sleep(for: .milliseconds(350))
                    displayName = FL.t("คุณพลอย กรุงเทพฯ", "Ploy Bangkok")
                    focusedField = .displayName
                }
            }
            #endif
        }
    }

    private func validateAuthForm() -> String? {
        if isSignUp && displayName.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 {
            return FL.t("กรุณากรอกชื่อที่แสดงอย่างน้อย 2 ตัวอักษร", "Please enter a display name (at least 2 characters)")
        }
        guard PasswordHasher.isValidEmail(email) else {
            return FL.t("กรุณากรอกรูปแบบอีเมลให้ถูกต้อง", "Please enter a valid email address")
        }
        guard password.count >= 6 else {
            return FL.t("รหัสผ่านต้องมีอย่างน้อย 6 ตัวอักษร", "Password must be at least 6 characters")
        }
        if isSignUp && password != confirmPassword {
            return FL.t("รหัสผ่านและยืนยันรหัสผ่านไม่ตรงกัน", "Password and confirmation do not match")
        }
        if isSignUp && !acceptedConsent {
            return FL.t("กรุณายอมรับเงื่อนไขการใช้งานก่อนสมัครสมาชิก", "Please accept the terms before registering")
        }
        return nil
    }

    private func passwordStrengthMeter(level: PasswordStrengthLevel) -> some View {
        let tint: Color = {
            switch level {
            case .tooShort: return FoodLoopColors.danger
            case .weak: return FoodLoopColors.accentDeep
            case .good: return FoodLoopColors.leaf
            case .strong: return FoodLoopColors.forest
            }
        }()
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                ForEach(1...3, id: \.self) { bar in
                    Capsule()
                        .fill(level.rawValue >= bar ? tint : FoodLoopColors.border)
                        .frame(height: 4)
                }
            }
            Text(level.localizedLabel)
                .flScaledFont(size: 10.5, weight: .semibold)
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 4)
    }

    private func triggerThrottleBurst() {
        guard preferredPortal == .seeker else { return }
        throttleDecayTask?.cancel()
        withAnimation(.easeOut(duration: 0.12)) {
            throttleBurst = 1.0
        }
        throttleDecayTask = Task {
            try? await Task.sleep(for: .milliseconds(520))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.45)) {
                throttleBurst = 0.0
            }
        }
    }

    private func modePill(title: String, targetSignUp: Bool) -> some View {
        let isSelected = isSignUp == targetSignUp
        return Button {
            FoodLoopHaptics.selectionTick()
            localValidationError = nil
            session.authErrorMessage = nil
            withAnimation(FoodLoopSpring.snappy) {
                isSignUp = targetSignUp
            }
        } label: {
            Text(title)
                .font(.subheadline.weight(isSelected ? .bold : .semibold))
                .foregroundStyle(isSelected ? .white : FoodLoopColors.inkSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(FoodLoopColors.forest)
                            .matchedGeometryEffect(id: "authModePill", in: modeNamespace)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    private func authInputRow<Field: View>(
        label: String,
        icon: String,
        isFocused: Bool,
        @ViewBuilder field: () -> Field
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.caption.weight(.bold))
                .foregroundStyle(isFocused ? FoodLoopColors.forest : FoodLoopColors.inkSecondary)

            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.subheadline)
                    .foregroundStyle(isFocused ? FoodLoopColors.forest : FoodLoopColors.inkSecondary)
                    .frame(width: 20)
                field()
                    .font(.subheadline)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(isFocused ? Color.white : FoodLoopColors.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isFocused ? FoodLoopColors.forest : FoodLoopColors.border, lineWidth: isFocused ? 1.8 : 1)
            )
            .shadow(color: isFocused ? FoodLoopColors.leaf.opacity(0.16) : .clear, radius: 8, y: 3)
            .animation(FoodLoopSpring.snappy, value: isFocused)
        }
    }

    private func demoRoleCard(
        index: Int,
        title: String,
        subtitle: String,
        email: String,
        icon: String,
        tint: Color,
        bg: Color,
        isHighlighted: Bool
    ) -> some View {
        Button {
            FoodLoopHaptics.mediumTap()
            focusedField = nil
            Task {
                if preferredPortal == .seeker && email.hasPrefix("seeker") {
                    withAnimation(.easeIn(duration: 0.34)) {
                        isLaunchingRider = true
                    }
                    try? await Task.sleep(for: .milliseconds(280))
                }
                if await session.signIn(email: email, password: "foodloop123", playRecipientTransition: true) {
                    FoodLoopHaptics.successBurst()
                    dismiss()
                } else {
                    withAnimation(FoodLoopSpring.bouncy) {
                        isLaunchingRider = false
                    }
                }
            }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(bg)
                        .frame(width: 38, height: 38)
                    Image(systemName: icon)
                        .font(.subheadline.bold())
                        .foregroundStyle(tint)
                }
                Text(title)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .lineLimit(1)
                Text(subtitle)
                    .flScaledFont(size: 10, weight: .medium)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 4)
            .background(isHighlighted ? FoodLoopColors.mint.opacity(0.45) : Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(isHighlighted ? FoodLoopColors.forest : FoodLoopColors.border, lineWidth: isHighlighted ? 1.6 : 1)
            )
            .shadow(color: .black.opacity(0.04), radius: 6, y: 3)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.93, enableHaptic: false))
        .staggeredEntrance(index: index, offsetY: 14)
    }
}
