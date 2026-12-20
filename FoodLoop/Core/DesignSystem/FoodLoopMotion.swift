import SwiftUI
import UIKit

// MARK: - Calibrated Spring Presets & Haptics

public enum FoodLoopSpring {
    public static let snappy = Animation.spring(response: 0.34, dampingFraction: 0.78)
    public static let bouncy = Animation.spring(response: 0.44, dampingFraction: 0.62)
    public static let gentle = Animation.spring(response: 0.58, dampingFraction: 0.84)
    public static let cardPress = Animation.spring(response: 0.26, dampingFraction: 0.72)
    public static let celebration = Animation.spring(response: 0.52, dampingFraction: 0.56)
}

@MainActor
public enum FoodLoopHaptics {
    public static func lightTap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    public static func mediumTap() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    public static func selectionTick() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    public static func successBurst() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    public static func warningBuzz() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    public static func errorBuzz() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

// MARK: - Tactile Spring Button Style

public struct TactilePressButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.96
    var enableHaptic: Bool = true

    public init(pressedScale: CGFloat = 0.96, enableHaptic: Bool = true) {
        self.pressedScale = pressedScale
        self.enableHaptic = enableHaptic
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1.0)
            .brightness(configuration.isPressed ? -0.02 : 0)
            .animation(FoodLoopSpring.cardPress, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed && enableHaptic {
                    FoodLoopHaptics.lightTap()
                }
            }
    }
}

// MARK: - Organic Floating Motion (Respects Reduce Motion)

public struct FloatingMotionModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var amplitude: CGFloat
    var duration: Double
    var delay: Double
    @State private var isFloating = false

    public func body(content: Content) -> some View {
        content
            .offset(y: (!reduceMotion && isFloating) ? -amplitude : amplitude * 0.4)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(
                    .easeInOut(duration: duration)
                        .repeatForever(autoreverses: true)
                        .delay(delay)
                ) {
                    isFloating = true
                }
            }
    }
}

// MARK: - Staggered Entrance Choreography

public struct StaggeredEntranceModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let index: Int
    var offsetY: CGFloat = 22
    @State private var appeared = false

    public func body(content: Content) -> some View {
        content
            .opacity(appeared || reduceMotion ? 1 : 0.01)
            .offset(y: (appeared || reduceMotion) ? 0 : offsetY)
            .scaleEffect((appeared || reduceMotion) ? 1 : 0.96)
            .task {
                guard !appeared else { return }
                let delayMs = min(index * 55, 280)
                if reduceMotion {
                    appeared = true
                } else {
                    if delayMs > 0 {
                        try? await Task.sleep(for: .milliseconds(delayMs))
                    }
                    withAnimation(FoodLoopSpring.gentle) {
                        appeared = true
                    }
                }
            }
    }
}

// MARK: - Subtle Shimmer Sheen for Primary CTAs

public struct ShimmerSweepModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -1.35

    public func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    GeometryReader { geo in
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .white.opacity(0.06), location: 0.28),
                                .init(color: .white.opacity(0.22), location: 0.50),
                                .init(color: .white.opacity(0.06), location: 0.72),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: geo.size.width * 0.65, height: geo.size.height * 2.2)
                        .rotationEffect(.degrees(18))
                        .offset(x: phase * geo.size.width, y: -geo.size.height * 0.6)
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                }
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(
                    .easeInOut(duration: 2.8)
                        .repeatForever(autoreverses: false)
                        .delay(1.1)
                ) {
                    phase = 1.65
                }
            }
    }
}

// MARK: - Interactive 3D Holographic Tilt Card Modifier (Apple Wallet Pass Feel)

public struct Interactive3DTiltModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragOffset: CGSize = .zero
    var maxDegrees: Double = 9

    public func body(content: Content) -> some View {
        let normX = max(-1, min(1, Double(dragOffset.width / 140)))
        let normY = max(-1, min(1, Double(dragOffset.height / 140)))

        content
            .overlay {
                if !reduceMotion && dragOffset != .zero {
                    LinearGradient(
                        colors: [
                            .clear,
                            Color.white.opacity(0.32),
                            FoodLoopColors.mint.opacity(0.25),
                            .clear
                        ],
                        startPoint: UnitPoint(x: 0.2 + normX * 0.4, y: 0.1 + normY * 0.4),
                        endPoint: UnitPoint(x: 0.8 + normX * 0.4, y: 0.9 + normY * 0.4)
                    )
                    .allowsHitTesting(false)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
            }
            .rotation3DEffect(
                .degrees(reduceMotion ? 0 : normX * maxDegrees),
                axis: (x: 0, y: 1, z: 0),
                perspective: 0.65
            )
            .rotation3DEffect(
                .degrees(reduceMotion ? 0 : -normY * maxDegrees),
                axis: (x: 1, y: 0, z: 0),
                perspective: 0.65
            )
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        guard !reduceMotion else { return }
                        withAnimation(.interactiveSpring(response: 0.25, dampingFraction: 0.8)) {
                            dragOffset = value.translation
                        }
                    }
                    .onEnded { _ in
                        withAnimation(FoodLoopSpring.bouncy) {
                            dragOffset = .zero
                        }
                    }
            )
    }
}

// MARK: - Pulsing Live Urgency Dot

public struct PulsingLiveDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var color: Color = FoodLoopColors.leaf
    var size: CGFloat = 8
    @State private var pulse = false

    public init(color: Color = FoodLoopColors.leaf, size: CGFloat = 8) {
        self.color = color
        self.size = size
    }

    public var body: some View {
        ZStack {
            if !reduceMotion {
                Circle()
                    .fill(color.opacity(0.35))
                    .frame(width: size * 2.2, height: size * 2.2)
                    .scaleEffect(pulse ? 1.2 : 0.6)
                    .opacity(pulse ? 0 : 0.8)
            }
            Circle()
                .fill(color)
                .frame(width: size, height: size)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
    }
}

public extension View {
    func floatingMotion(amplitude: CGFloat = 6, duration: Double = 2.6, delay: Double = 0) -> some View {
        modifier(FloatingMotionModifier(amplitude: amplitude, duration: duration, delay: delay))
    }

    func staggeredEntrance(index: Int, offsetY: CGFloat = 22) -> some View {
        modifier(StaggeredEntranceModifier(index: index, offsetY: offsetY))
    }

    func shimmerSweep() -> some View {
        modifier(ShimmerSweepModifier())
    }

    func interactive3DTilt(maxDegrees: Double = 9) -> some View {
        modifier(Interactive3DTiltModifier(maxDegrees: maxDegrees))
    }
}

// MARK: - Charming Animated Favorite Heart Button

public struct FavoriteHeartButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isFavorite: Bool
    var style: Style = .glassCircle
    let action: () -> Void

    public enum Style {
        case glassCircle
        case compactOutline
    }

    @State private var popScale: CGFloat = 1.0
    @State private var burstProgress: CGFloat = 0
    @State private var showBurst: Bool = false

    public init(isFavorite: Bool, style: Style = .glassCircle, action: @escaping () -> Void) {
        self.isFavorite = isFavorite
        self.style = style
        self.action = action
    }

    public var body: some View {
        Button {
            let willBeFav = !isFavorite
            action()
            if willBeFav {
                FoodLoopHaptics.mediumTap()
            } else {
                FoodLoopHaptics.lightTap()
            }
            guard !reduceMotion else { return }
            withAnimation(FoodLoopSpring.bouncy) {
                popScale = 1.32
            }
            if willBeFav {
                burstProgress = 0
                showBurst = true
                withAnimation(.easeOut(duration: 0.48)) {
                    burstProgress = 1.0
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    showBurst = false
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                withAnimation(FoodLoopSpring.bouncy) {
                    popScale = 1.0
                }
            }
        } label: {
            ZStack {
                if showBurst && !reduceMotion {
                    ForEach(0..<6, id: \.self) { i in
                        let angle = Double(i) * 60.0 * .pi / 180.0
                        let dist = 24 * burstProgress
                        Circle()
                            .fill(i % 2 == 0 ? Color(hex: 0xFF4D58) : FoodLoopColors.accent)
                            .frame(width: 5, height: 5)
                            .offset(x: cos(angle) * dist, y: sin(angle) * dist)
                            .opacity(Double(1.0 - burstProgress))
                    }
                }

                switch style {
                case .glassCircle:
                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                        .flScaledFont(size: 16, weight: .bold)
                        .foregroundStyle(isFavorite ? Color(hex: 0xFF4D58) : .white)
                        .scaleEffect(popScale)
                        .frame(width: 38, height: 38)
                        .background(Color.black.opacity(0.35))
                        .background(.ultraThinMaterial)
                        .clipShape(Circle())
                case .compactOutline:
                    Image(systemName: isFavorite ? "bookmark.fill" : "bookmark")
                        .flScaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(isFavorite ? FoodLoopColors.forest : FoodLoopColors.inkSecondary)
                        .scaleEffect(popScale)
                        .frame(width: 32, height: 32)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isFavorite ? "Remove from Favorites" : "Save to Favorites")
    }
}

// MARK: - Floating Interactive Toast Pill

public struct FoodLoopToastBanner: View {
    let icon: String
    let message: String
    var tint: Color = FoodLoopColors.forest

    public init(icon: String, message: String, tint: Color = FoodLoopColors.forest) {
        self.icon = icon
        self.message = message
        self.tint = tint
    }

    public var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.subheadline.bold())
                .foregroundStyle(tint)
            Text(message)
                .font(.caption.weight(.bold))
                .foregroundStyle(FoodLoopColors.inkPrimary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .background(Color.white.opacity(0.85))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 6)
    }
}

// MARK: - 60fps Canvas Celebratory Confetti Shower (Pickup Pass Confirmation)

public struct ConfettiShowerView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Particle: Identifiable {
        let id: Int
        let startXFraction: Double
        let velocityX: Double
        let velocityY: Double
        let spinSpeed: Double
        let size: Double
        let color: Color
        let isCircle: Bool
    }

    @State private var startDate: Date = Date()
    @State private var isFinished: Bool = false

    private let particles: [Particle] = {
        let palette: [Color] = [
            FoodLoopColors.leaf,
            FoodLoopColors.forest,
            FoodLoopColors.accent,
            Color(hex: 0x62D980),
            Color(hex: 0xFFD166),
            Color(hex: 0xFF6B6B)
        ]
        return (0..<38).map { i in
            let seed = Double(i + 1)
            let spread = sin(seed * 1.73)
            let speedBoost = abs(cos(seed * 2.41))
            return Particle(
                id: i,
                startXFraction: 0.5 + spread * 0.28,
                velocityX: spread * 140,
                velocityY: -180 - speedBoost * 240,
                spinSpeed: (i % 2 == 0 ? 1 : -1) * (160 + speedBoost * 220),
                size: 6 + Double(i % 5) * 1.6,
                color: palette[i % palette.count],
                isCircle: i % 3 == 0
            )
        }
    }()

    public init() {}

    public var body: some View {
        if reduceMotion || isFinished {
            EmptyView()
        } else {
            TimelineView(.animation) { timeline in
                let elapsed = timeline.date.timeIntervalSince(startDate)
                Canvas { context, size in
                    let gravity = 520.0
                    let originY = 90.0
                    for p in particles {
                        let t = max(0, elapsed)
                        let x = size.width * p.startXFraction + p.velocityX * t * 0.72
                        let y = originY + p.velocityY * t + 0.5 * gravity * t * t
                        let fade = max(0, min(1, 1.0 - (t - 1.5) / 1.1))
                        guard y < size.height + 20 && fade > 0.01 else { continue }

                        var ctx = context
                        ctx.opacity = fade
                        ctx.translateBy(x: x, y: y)
                        ctx.rotate(by: .degrees(p.spinSpeed * t))

                        if p.isCircle {
                            let rect = CGRect(x: -p.size / 2, y: -p.size / 2, width: p.size, height: p.size)
                            ctx.fill(Path(ellipseIn: rect), with: .color(p.color))
                        } else {
                            let rect = CGRect(x: -p.size / 2, y: -p.size * 0.35, width: p.size * 1.2, height: p.size * 0.65)
                            ctx.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(p.color))
                        }
                    }
                }
            }
            .allowsHitTesting(false)
            .task {
                startDate = Date()
                try? await Task.sleep(for: .seconds(2.7))
                isFinished = true
            }
        }
    }
}

// MARK: - Pickup Pass Celebration Sparkle Burst (Matching PDF Page 2 Screen 4)

public struct CelebrationCheckmarkHero: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let color: Color
    let icon: String
    let isCelebration: Bool

    @State private var appeared = false
    @State private var ringScale: CGFloat = 0.7
    @State private var sparkleRotation: Double = 0

    public init(color: Color, icon: String, isCelebration: Bool) {
        self.color = color
        self.icon = icon
        self.isCelebration = isCelebration
    }

    public var body: some View {
        ZStack {
            if isCelebration && !reduceMotion {
                Circle()
                    .fill(color.opacity(0.14))
                    .frame(width: 108, height: 108)
                    .scaleEffect(ringScale)

                ForEach(0..<6, id: \.self) { idx in
                    let angle = Double(idx) * 60.0
                    let radius: CGFloat = appeared ? 56 : 16
                    let sparkColor: Color = idx % 2 == 0 ? FoodLoopColors.accent : FoodLoopColors.leaf
                    Image(systemName: idx % 3 == 0 ? "sparkle" : "circle.fill")
                        .font(.system(size: idx % 3 == 0 ? 12 : 6, weight: .bold))
                        .foregroundStyle(sparkColor)
                        .offset(
                            x: CGFloat(cos(angle * .pi / 180)) * radius,
                            y: CGFloat(sin(angle * .pi / 180)) * radius
                        )
                        .opacity(appeared ? 0.9 : 0)
                        .scaleEffect(appeared ? 1.0 : 0.2)
                }
                .rotationEffect(.degrees(sparkleRotation))
            }

            Circle()
                .fill(
                    LinearGradient(
                        colors: [color, color.opacity(0.85)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 74, height: 74)
                .shadow(color: color.opacity(0.32), radius: 14, y: 6)
                .scaleEffect(appeared ? 1.0 : 0.35)

            Image(systemName: icon)
                .flScaledFont(size: 32, weight: .bold)
                .foregroundStyle(.white)
                .scaleEffect(appeared ? 1.0 : 0.2)
        }
        .frame(height: 112)
        .task {
            if reduceMotion {
                appeared = true
                ringScale = 1.0
                return
            }
            withAnimation(FoodLoopSpring.celebration) {
                appeared = true
            }
            if isCelebration {
                FoodLoopHaptics.successBurst()
                withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                    ringScale = 1.12
                }
                withAnimation(.linear(duration: 16).repeatForever(autoreverses: false)) {
                    sparkleRotation = 360
                }
            }
        }
    }
}

// MARK: - Living QR Scan Pulse Frame

public struct LivingQRFrameView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let rawToken: String
    var size: CGFloat = 200
    @State private var scanLineY: CGFloat = -0.45

    public init(rawToken: String, size: CGFloat = 200) {
        self.rawToken = rawToken
        self.size = size
    }

    public var body: some View {
        ZStack {
            PickupQRCodeView(rawToken: rawToken, size: size)

            if !reduceMotion {
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, FoodLoopColors.leaf.opacity(0.24), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: size, height: 26)
                    .offset(y: scanLineY * size)
                    .allowsHitTesting(false)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                scanLineY = 0.45
            }
        }
    }
}
