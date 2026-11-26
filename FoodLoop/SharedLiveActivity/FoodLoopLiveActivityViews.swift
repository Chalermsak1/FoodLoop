import SwiftUI

// MARK: - Shared Live Activity & Dynamic Island Design Palette (Zero Main-App Coupling)

public enum FoodLoopLiveActivityPalette {
    public static let deepForest = Color(red: 0.06, green: 0.25, blue: 0.16)      // #0F4029
    public static let richEmerald = Color(red: 0.09, green: 0.37, blue: 0.23)     // #175E3A
    public static let luminousMint = Color(red: 0.42, green: 0.96, blue: 0.56)    // #6BF58F
    public static let softMintPill = Color(red: 0.85, green: 0.97, blue: 0.89)    // #D9F7E3
    public static let warmGold = Color(red: 0.98, green: 0.75, blue: 0.28)        // #FABF47
    public static let urgentCoral = Color(red: 1.0, green: 0.52, blue: 0.36)      // #FF855C
    public static let trackIdle = Color.white.opacity(0.20)
}

// MARK: - 1. Lock Screen / StandBy Live Activity Banner

public struct FoodLoopLockScreenBannerView: View {
    public let attributes: FoodLoopPickupActivityAttributes
    public let state: FoodLoopPickupActivityAttributes.ContentState
    public let referenceDate: Date

    public init(
        attributes: FoodLoopPickupActivityAttributes,
        state: FoodLoopPickupActivityAttributes.ContentState,
        referenceDate: Date = Date()
    ) {
        self.attributes = attributes
        self.state = state
        self.referenceDate = referenceDate
    }

    private var accentColor: Color {
        if state.isCompleted { return FoodLoopLiveActivityPalette.luminousMint }
        if state.isCancelledOrExpired { return FoodLoopLiveActivityPalette.urgentCoral }
        if state.stage == .readyAtCounter { return FoodLoopLiveActivityPalette.luminousMint }
        if attributes.isUrgentWindow(referenceDate: referenceDate) { return FoodLoopLiveActivityPalette.urgentCoral }
        return FoodLoopLiveActivityPalette.warmGold
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            // Top Brand + Booking Ref + Live Ticking Countdown
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .fill(FoodLoopLiveActivityPalette.luminousMint.opacity(0.22))
                            .frame(width: 24, height: 24)
                        Image(systemName: "leaf.fill")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(FoodLoopLiveActivityPalette.luminousMint)
                    }

                    Text("FoodLoop")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .fixedSize()

                    Text(attributes.isFreeMeal
                         ? (state.isThai ? "ฟรี" : "FREE")
                         : (state.isThai ? "ลดพิเศษ" : "DEAL"))
                        .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(FoodLoopLiveActivityPalette.deepForest)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(attributes.isFreeMeal
                                    ? FoodLoopLiveActivityPalette.luminousMint
                                    : FoodLoopLiveActivityPalette.warmGold)
                        .clipShape(Capsule())
                        .lineLimit(1)
                        .fixedSize()

                    Text(attributes.shortReferenceCode)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.84))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 4)

                countdownCapsule
            }

            // Dish Title + Store & Pickup Counter Details + Current Stage Badge
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(state.listingTitle)
                        .font(.system(size: 15.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        Image(systemName: "storefront.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(FoodLoopLiveActivityPalette.luminousMint.opacity(0.9))
                        Text(subtitleText)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.84))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                HStack(spacing: 4) {
                    Image(systemName: state.stage.systemImage)
                        .font(.system(size: 10.5, weight: .bold))
                    Text(state.stage.shortBadge(isThai: state.isThai))
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                }
                .foregroundStyle(FoodLoopLiveActivityPalette.deepForest)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(accentColor)
                .clipShape(Capsule())
                .fixedSize()
            }

            // 5-Step Kitchen-to-Counter Progress Track
            FoodLoopPickupProgressTrack(
                currentStage: state.stage,
                isThai: state.isThai,
                accentColor: accentColor,
                compact: false
            )

            // Bottom Footer: Live Stage Guidance + Offline QR Tap Cue
            HStack(spacing: 6) {
                Text(state.stage.headline(isThai: state.isThai))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Spacer(minLength: 4)

                if !state.isCompleted && !state.isCancelledOrExpired {
                    HStack(spacing: 4) {
                        Image(systemName: "qrcode")
                            .font(.system(size: 10.5, weight: .bold))
                        Text(state.isThai ? "แตะเปิด QR" : "Open QR")
                            .font(.system(size: 10.5, weight: .bold))
                    }
                    .foregroundStyle(FoodLoopLiveActivityPalette.luminousMint)
                    .fixedSize()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            LinearGradient(
                colors: [
                    FoodLoopLiveActivityPalette.deepForest,
                    FoodLoopLiveActivityPalette.richEmerald
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    private var subtitleText: String {
        var parts: [String] = [state.providerName]
        let qtyText = state.isThai ? "\(attributes.quantity) ชุด" : "\(attributes.quantity) set\(attributes.quantity > 1 ? "s" : "")"
        parts.append(qtyText)
        if let eta = state.formattedETA() {
            parts.append(eta)
        } else if !state.pickupInstructions.isEmpty {
            parts.append(state.pickupInstructions)
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var countdownCapsule: some View {
        if state.isCompleted {
            HStack(spacing: 4) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 11, weight: .bold))
                Text(state.isThai ? "+\(attributes.quantity) ชุด" : "+\(attributes.quantity) rescued")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
            }
            .foregroundStyle(FoodLoopLiveActivityPalette.deepForest)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(FoodLoopLiveActivityPalette.luminousMint)
            .clipShape(Capsule())
        } else if state.isCancelledOrExpired {
            Text(state.status == .cancelled
                 ? (state.isThai ? "ยกเลิกแล้ว" : "Cancelled")
                 : (state.isThai ? "หมดเวลา" : "Expired"))
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(FoodLoopLiveActivityPalette.urgentCoral.opacity(0.85))
                .clipShape(Capsule())
        } else if let range = attributes.safeCountdownRange(referenceDate: referenceDate) {
            HStack(spacing: 4) {
                Image(systemName: "clock.fill")
                    .font(.system(size: 10, weight: .bold))
                Text(timerInterval: range, countsDown: true)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .frame(minWidth: 38, maxWidth: 62, alignment: .trailing)
            }
            .foregroundStyle(attributes.isUrgentWindow(referenceDate: referenceDate)
                             ? FoodLoopLiveActivityPalette.urgentCoral
                             : FoodLoopLiveActivityPalette.luminousMint)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Color.black.opacity(0.28))
            .clipShape(Capsule())
        } else {
            Text(state.isThai ? "ใกล้หมดเวลา" : "Closing")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(FoodLoopLiveActivityPalette.urgentCoral)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.28))
                .clipShape(Capsule())
        }
    }
}

// MARK: - 2. Dynamic Island Compact Leading / Trailing / Minimal Views

public struct FoodLoopDynamicIslandCompactLeading: View {
    public let state: FoodLoopPickupActivityAttributes.ContentState

    public init(state: FoodLoopPickupActivityAttributes.ContentState) {
        self.state = state
    }

    public var body: some View {
        HStack(spacing: 4) {
            ZStack {
                Circle()
                    .fill(
                        state.stage == .readyAtCounter || state.isCompleted
                            ? FoodLoopLiveActivityPalette.luminousMint
                            : FoodLoopLiveActivityPalette.richEmerald
                    )
                    .frame(width: 22, height: 22)
                Image(systemName: state.stage.systemImage)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(
                        state.stage == .readyAtCounter || state.isCompleted
                            ? FoodLoopLiveActivityPalette.deepForest
                            : FoodLoopLiveActivityPalette.luminousMint
                    )
            }
        }
    }
}

public struct FoodLoopDynamicIslandCompactTrailing: View {
    public let attributes: FoodLoopPickupActivityAttributes
    public let state: FoodLoopPickupActivityAttributes.ContentState
    public let referenceDate: Date

    public init(
        attributes: FoodLoopPickupActivityAttributes,
        state: FoodLoopPickupActivityAttributes.ContentState,
        referenceDate: Date = Date()
    ) {
        self.attributes = attributes
        self.state = state
        self.referenceDate = referenceDate
    }

    public var body: some View {
        if state.isCompleted {
            HStack(spacing: 2) {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .black))
                Text("+\(attributes.quantity)")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
            }
            .foregroundStyle(FoodLoopLiveActivityPalette.luminousMint)
        } else if state.isCancelledOrExpired {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(FoodLoopLiveActivityPalette.urgentCoral)
        } else if let range = attributes.safeCountdownRange(referenceDate: referenceDate) {
            Text(timerInterval: range, countsDown: true)
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(
                    attributes.isUrgentWindow(referenceDate: referenceDate)
                        ? FoodLoopLiveActivityPalette.urgentCoral
                        : FoodLoopLiveActivityPalette.luminousMint
                )
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(minWidth: 34, maxWidth: 52, alignment: .trailing)
        } else {
            Text(state.stage.shortBadge(isThai: state.isThai))
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(FoodLoopLiveActivityPalette.luminousMint)
                .lineLimit(1)
        }
    }
}

public struct FoodLoopDynamicIslandMinimalView: View {
    public let state: FoodLoopPickupActivityAttributes.ContentState

    public init(state: FoodLoopPickupActivityAttributes.ContentState) {
        self.state = state
    }

    public var body: some View {
        ZStack {
            Circle()
                .stroke(FoodLoopLiveActivityPalette.trackIdle, lineWidth: 2.2)
            Circle()
                .trim(from: 0, to: state.progressFraction)
                .stroke(
                    FoodLoopLiveActivityPalette.luminousMint,
                    style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            Image(systemName: state.stage.systemImage)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(FoodLoopLiveActivityPalette.luminousMint)
        }
        .frame(width: 22, height: 22)
    }
}

// MARK: - 3. Dynamic Island Expanded Regions

public struct FoodLoopDynamicIslandExpandedLeading: View {
    public let attributes: FoodLoopPickupActivityAttributes
    public let state: FoodLoopPickupActivityAttributes.ContentState

    public init(
        attributes: FoodLoopPickupActivityAttributes,
        state: FoodLoopPickupActivityAttributes.ContentState
    ) {
        self.attributes = attributes
        self.state = state
    }

    public var body: some View {
        HStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(FoodLoopLiveActivityPalette.richEmerald)
                    .frame(width: 28, height: 28)
                Image(systemName: "leaf.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(FoodLoopLiveActivityPalette.luminousMint)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(attributes.shortReferenceCode)
                    .font(.system(size: 12, weight: .heavy, design: .monospaced))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(state.isThai ? "\(attributes.quantity) ชุด" : "\(attributes.quantity) set\(attributes.quantity > 1 ? "s" : "")")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(FoodLoopLiveActivityPalette.luminousMint)
            }
        }
    }
}

public struct FoodLoopDynamicIslandExpandedTrailing: View {
    public let attributes: FoodLoopPickupActivityAttributes
    public let state: FoodLoopPickupActivityAttributes.ContentState
    public let referenceDate: Date

    public init(
        attributes: FoodLoopPickupActivityAttributes,
        state: FoodLoopPickupActivityAttributes.ContentState,
        referenceDate: Date = Date()
    ) {
        self.attributes = attributes
        self.state = state
        self.referenceDate = referenceDate
    }

    public var body: some View {
        VStack(alignment: .trailing, spacing: 1) {
            if state.isCompleted {
                HStack(spacing: 3) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text(state.isThai ? "สำเร็จ" : "Done")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                }
                .foregroundStyle(FoodLoopLiveActivityPalette.luminousMint)
            } else if let range = attributes.safeCountdownRange(referenceDate: referenceDate) {
                Text(timerInterval: range, countsDown: true)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(
                        attributes.isUrgentWindow(referenceDate: referenceDate)
                            ? FoodLoopLiveActivityPalette.urgentCoral
                            : FoodLoopLiveActivityPalette.luminousMint
                    )
                    .multilineTextAlignment(.trailing)
                    .frame(minWidth: 42, maxWidth: 64, alignment: .trailing)
                Text(state.isThai ? "เวลารับที่เหลือ" : "pickup left")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.68))
            } else {
                Text(state.stage.shortBadge(isThai: state.isThai))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(FoodLoopLiveActivityPalette.warmGold)
            }
        }
    }
}

public struct FoodLoopDynamicIslandExpandedCenter: View {
    public let state: FoodLoopPickupActivityAttributes.ContentState

    public init(state: FoodLoopPickupActivityAttributes.ContentState) {
        self.state = state
    }

    public var body: some View {
        VStack(spacing: 1) {
            Text(state.listingTitle)
                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
            Text(state.providerName)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
        }
    }
}

public struct FoodLoopDynamicIslandExpandedBottom: View {
    public let attributes: FoodLoopPickupActivityAttributes
    public let state: FoodLoopPickupActivityAttributes.ContentState
    public let enableInteractiveLink: Bool

    public init(
        attributes: FoodLoopPickupActivityAttributes,
        state: FoodLoopPickupActivityAttributes.ContentState,
        enableInteractiveLink: Bool = true
    ) {
        self.attributes = attributes
        self.state = state
        self.enableInteractiveLink = enableInteractiveLink
    }

    private var accentColor: Color {
        state.stage == .readyAtCounter || state.isCompleted
            ? FoodLoopLiveActivityPalette.luminousMint
            : FoodLoopLiveActivityPalette.warmGold
    }

    public var body: some View {
        VStack(spacing: 8) {
            FoodLoopPickupProgressTrack(
                currentStage: state.stage,
                isThai: state.isThai,
                accentColor: accentColor,
                compact: true
            )

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(state.stage.headline(isThai: state.isThai))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.94))
                        .lineLimit(1)
                    if !state.pickupInstructions.isEmpty {
                        Text(state.pickupInstructions)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                if !state.isCompleted && !state.isCancelledOrExpired {
                    if enableInteractiveLink {
                        Link(destination: attributes.deepLinkURL) {
                            qrButtonPill
                        }
                    } else {
                        qrButtonPill
                    }
                }
            }
        }
        .padding(.top, 2)
    }

    private var qrButtonPill: some View {
        HStack(spacing: 4) {
            Image(systemName: "qrcode")
                .font(.system(size: 10.5, weight: .bold))
            Text(state.isThai ? "เปิด QR" : "Show QR")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
        }
        .foregroundStyle(FoodLoopLiveActivityPalette.deepForest)
        .padding(.horizontal, 10)
        .padding(.vertical, 5.5)
        .background(FoodLoopLiveActivityPalette.luminousMint)
        .clipShape(Capsule())
        .fixedSize()
    }
}

// MARK: - Shared 5-Step Kitchen-to-Counter Progress Track

public struct FoodLoopPickupProgressTrack: View {
    public let currentStage: FoodLoopPickupActivityStage
    public let isThai: Bool
    public let accentColor: Color
    public let compact: Bool

    public init(
        currentStage: FoodLoopPickupActivityStage,
        isThai: Bool,
        accentColor: Color,
        compact: Bool
    ) {
        self.currentStage = currentStage
        self.isThai = isThai
        self.accentColor = accentColor
        self.compact = compact
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(FoodLoopPickupActivityStage.allCases) { step in
                let isReached = step.rawValue <= currentStage.rawValue
                let isCurrent = step == currentStage
                VStack(spacing: compact ? 3 : 4) {
                    ZStack {
                        Circle()
                            .fill(isReached ? accentColor : FoodLoopLiveActivityPalette.trackIdle)
                            .frame(width: isCurrent ? (compact ? 22 : 24) : (compact ? 18 : 20),
                                   height: isCurrent ? (compact ? 22 : 24) : (compact ? 18 : 20))
                        Image(systemName: step.systemImage)
                            .font(.system(size: isCurrent ? (compact ? 9.5 : 10.5) : (compact ? 8 : 9), weight: .bold))
                            .foregroundStyle(isReached ? FoodLoopLiveActivityPalette.deepForest : .white.opacity(0.62))
                    }
                    .frame(height: compact ? 22 : 24)

                    if !compact {
                        Text(step.stepMicroLabel(isThai: isThai))
                            .font(.system(size: 9, weight: isCurrent ? .heavy : .medium))
                            .foregroundStyle(isCurrent ? accentColor : .white.opacity(0.68))
                            .lineLimit(1)
                    }
                }
                .frame(minWidth: compact ? 24 : 34)

                if step.rawValue < FoodLoopPickupActivityStage.handedOver.rawValue {
                    Capsule()
                        .fill(step.rawValue < currentStage.rawValue
                              ? accentColor
                              : FoodLoopLiveActivityPalette.trackIdle)
                        .frame(height: 2.5)
                        .frame(maxWidth: .infinity)
                        .padding(.top, compact ? 10 : 11)
                        .padding(.horizontal, 2)
                }
            }
        }
    }
}
