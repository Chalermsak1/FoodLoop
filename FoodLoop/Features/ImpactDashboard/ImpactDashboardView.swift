import Charts
import SwiftUI

public enum ImpactDashboardScope: Hashable {
    case city(cityId: String)
    case provider(providerId: String)
    case seeker(uid: String)

    @MainActor
    var title: String {
        switch self {
        case .city: return FL.t("ผลกระทบระดับเมือง (กรุงเทพฯ)", "Bangkok Community Impact")
        case .provider: return FL.t("ผลกระทบของร้าน", "Store Rescue Impact")
        case .seeker: return FL.t("ผลกระทบของคุณ", "Your Rescue Impact")
        }
    }
}

/// Evidence-based Impact Dashboard (Spec IMPACT-01 & Section 2.2).
/// Counts strictly backend-verified `PICKED_UP` units split into FREE vs DISCOUNTED,
/// alongside a transparently labeled FAO/WRAP CO₂e estimate (`FoodLoopImpactMath`).
public struct ImpactDashboardView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var session: AppSessionViewModel
    let scope: ImpactDashboardScope
    @State private var summary: ImpactSummary = .empty
    @State private var isLoading: Bool = true
    @State private var haloSpin: Bool = false
    @State private var showShareCardSheet: Bool = false
    @State private var showMethodologyAlert: Bool = false

    public init(session: AppSessionViewModel, scope: ImpactDashboardScope) {
        self.session = session
        self.scope = scope
    }

    private var freeRatio: CGFloat {
        guard summary.totalUnits > 0 else { return 0.5 }
        return min(1, max(0, CGFloat(summary.freeUnits) / CGFloat(summary.totalUnits)))
    }

    private var sharePayload: ShareableImpactCardPayload {
        switch scope {
        case .city(let cityId):
            return ShareableImpactCardPayload(
                displayTitle: FL.t("กรุงเทพมหานคร ครบ 50 เขต", "\(FL.cityName(cityId)) · 50 Districts"),
                scopeBadgeTh: "ผลกระทบระดับเมือง",
                scopeBadgeEn: "Citywide Impact",
                totalUnits: summary.totalUnits,
                freeUnits: summary.freeUnits,
                discountedUnits: summary.discountedUnits,
                completedPickups: summary.completedPickups,
                activeProvidersCount: summary.activeProvidersCount
            )
        case .provider:
            let storeName = session.myProvider.map { FL.providerName($0.name) }
                ?? FL.t("ร้านค้าพันธมิตร FoodLoop", "FoodLoop Partner Store")
            return ShareableImpactCardPayload(
                displayTitle: storeName,
                scopeBadgeTh: "ร้านค้าพันธมิตรยืนยันจริง",
                scopeBadgeEn: "Verified Partner Store",
                totalUnits: summary.totalUnits,
                freeUnits: summary.freeUnits,
                discountedUnits: summary.discountedUnits,
                completedPickups: summary.completedPickups,
                activeProvidersCount: 0
            )
        case .seeker:
            let memberName = session.currentUser.map { FL.userDisplayName($0.displayName) }
                ?? FL.t("สมาชิก FoodLoop", "FoodLoop Member")
            return ShareableImpactCardPayload(
                displayTitle: memberName,
                scopeBadgeTh: "ผู้ร่วมลดขยะอาหารชุมชน",
                scopeBadgeEn: "Community Food Rescuer",
                totalUnits: summary.totalUnits,
                freeUnits: summary.freeUnits,
                discountedUnits: summary.discountedUnits,
                completedPickups: summary.completedPickups,
                activeProvidersCount: 0
            )
        }
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                // Radiant Bangkok Botanical Emerald-to-Gold Verified Handoffs Hero Card
                VStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .stroke(
                                Color(hex: 0xFFE57A).opacity(0.42),
                                style: StrokeStyle(lineWidth: 1.4, dash: [5, 6])
                            )
                            .frame(width: 82, height: 82)
                            .rotationEffect(.degrees(haloSpin ? 360 : 0))

                        Circle()
                            .fill(Color.white.opacity(0.16))
                            .frame(width: 66, height: 66)

                        Image(systemName: "leaf.circle.fill")
                            .flScaledFont(size: 38)
                            .foregroundStyle(Color(hex: 0x99FBB6))
                    }

                    Text(FL.t("\(summary.totalUnits) ชุด", "\(summary.totalUnits) meals"))
                        .flScaledFont(size: 44, weight: .heavy, design: .rounded, monospacedDigit: true)
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())

                    Text(FL.t("จำนวนหน่วยอาหารที่ยืนยันการรับมอบสำเร็จด้วย QR", "QR-Verified Surplus Meals Rescued"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .multilineTextAlignment(.center)

                    // Transparent Unified CO₂e Estimate Pill with Methodology Info
                    Button {
                        FoodLoopHaptics.lightTap()
                        showMethodologyAlert = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "leaf.fill")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color(hex: 0x7CFF9E))
                            Text(
                                FL.t(
                                    "ประมาณการลดคาร์บอน \(FoodLoopImpactMath.shortCO2eBadge(forMeals: summary.totalUnits))",
                                    "Est. \(FoodLoopImpactMath.shortCO2eBadge(forMeals: summary.totalUnits)) avoided"
                                )
                            )
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(Color(hex: 0xFFE57A))
                            Image(systemName: "info.circle")
                                .font(.caption2)
                                .foregroundStyle(Color.white.opacity(0.75))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.14))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    // Evidence-based split bar (FREE vs DISCOUNTED verified PICKED_UP units)
                    if summary.totalUnits > 0 {
                        VStack(spacing: 6) {
                            GeometryReader { geo in
                                HStack(spacing: 3) {
                                    Capsule()
                                        .fill(Color(hex: 0x7CFF9E))
                                        .frame(width: max(8, (geo.size.width - 3) * freeRatio))
                                    Capsule()
                                        .fill(Color(hex: 0xFFD97D))
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            .frame(height: 7)

                            HStack {
                                Label(FL.t("แจกฟรี \(summary.freeUnits) ชุด", "Free \(summary.freeUnits)"), systemImage: "gift.fill")
                                    .foregroundStyle(Color(hex: 0xD4FCE0))
                                Spacer()
                                Label(FL.t("ราคาพิเศษ \(summary.discountedUnits) ชุด", "Discounted \(summary.discountedUnits)"), systemImage: "tag.fill")
                                    .foregroundStyle(Color(hex: 0xFFE6A7))
                            }
                            .font(.caption2.bold())
                        }
                        .padding(.top, 4)
                    }

                    // Evidence-based disclaimer badge (Spec Section 1.4 & 2.2)
                    Text(FL.t("นับเฉพาะรายการที่สแกน QR รับมอบสำเร็จ (PICKED_UP) จากระบบหลังบ้านเท่านั้น", "Counts only backend-verified PICKED_UP QR handovers"))
                        .flScaledFont(size: 10.5, weight: .semibold)
                        .foregroundStyle(Color(hex: 0xD8FDE4))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Capsule())
                }
                .padding(20)
                .frame(maxWidth: .infinity)
                .background(
                    FoodLoopColors.emeraldSignatureGradient
                        .overlay(alignment: .topTrailing) {
                            Circle()
                                .fill(FoodLoopColors.marigold.opacity(0.30))
                                .frame(width: 210, height: 210)
                                .blur(radius: 42)
                                .offset(x: 60, y: -60)
                        }
                        .overlay(alignment: .bottomLeading) {
                            Circle()
                                .fill(Color(hex: 0x7CFF9E).opacity(0.18))
                                .frame(width: 180, height: 180)
                                .blur(radius: 36)
                                .offset(x: -60, y: 60)
                        }
                        .clipped()
                )
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .shadow(color: FoodLoopColors.forestDeep.opacity(0.24), radius: 18, y: 9)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel(
                    FL.t(
                        "ส่งมอบอาหารสำเร็จแล้ว \(summary.totalUnits) ชุด แบ่งเป็นแจกฟรี \(summary.freeUnits) ชุด และราคาพิเศษ \(summary.discountedUnits) ชุด ประมาณการลดคาร์บอน \(FoodLoopImpactMath.shortCO2eBadge(forMeals: summary.totalUnits))",
                        "\(summary.totalUnits) QR-verified surplus meals rescued: \(summary.freeUnits) free and \(summary.discountedUnits) discounted. Estimated \(FoodLoopImpactMath.shortCO2eBadge(forMeals: summary.totalUnits)) avoided."
                    )
                )
                .alert(
                    FL.t("วิธีคำนวณค่าประมาณการ CO₂e", "CO₂e Estimate Methodology"),
                    isPresented: $showMethodologyAlert
                ) {
                    Button(FL.t("เข้าใจแล้ว", "Got It"), role: .cancel) {}
                } message: {
                    Text(
                        FL.t(
                            "ตัวเลขชุดอาหารนับจากการสแกน QR รับมอบจริง (PICKED_UP) เท่านั้น ส่วนค่าประมาณการคาร์บอนอ้างอิงเกณฑ์อาหารส่วนเกินเขตเมือง (FAO/WRAP: ~0.35 กก./ชุด × ~2.3 กก. CO₂e/กก. ≈ 0.8 กก. CO₂e ต่อมื้อ)",
                            "Meal counts come strictly from backend-verified PICKED_UP QR scans. Estimated CO₂e follows the conservative FAO/WRAP urban retail surplus baseline (~0.35 kg/meal × ~2.3 kg CO₂e/kg ≈ 0.8 kg CO₂e per meal)."
                        )
                    )
                }

                // Interactive Apple RealityKit 3D Growth Visualization + Shareable Impact Card Trigger
                FoodRescueRealityCard(
                    totalUnits: summary.totalUnits,
                    freeUnits: summary.freeUnits,
                    discountedUnits: summary.discountedUnits,
                    scopeTitle: scope.title,
                    onOpenShareCard: {
                        showShareCardSheet = true
                    }
                )

                // Breakdown Grid: Free Units / Discounted Units / Completed Pickups
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 12)], spacing: 12) {
                    metricTile(
                        title: FL.t("แจกฟรีสำเร็จ", "Free Rescued"),
                        value: FL.t("\(summary.freeUnits) ชุด", "\(summary.freeUnits) meals"),
                        icon: "gift.fill",
                        tint: FoodLoopColors.leaf,
                        bg: FoodLoopColors.mint
                    )
                    metricTile(
                        title: FL.t("ราคาพิเศษสำเร็จ", "Deals Rescued"),
                        value: FL.t("\(summary.discountedUnits) ชุด", "\(summary.discountedUnits) meals"),
                        icon: "tag.fill",
                        tint: FoodLoopColors.accentDeep,
                        bg: FoodLoopColors.cream
                    )
                    metricTile(
                        title: FL.t("ครั้งที่ส่งมอบสำเร็จ", "QR Handovers"),
                        value: FL.t("\(summary.completedPickups) ครั้ง", "\(summary.completedPickups)"),
                        icon: "qrcode.viewfinder",
                        tint: FoodLoopColors.forest,
                        bg: FoodLoopColors.mint
                    )
                    if summary.activeProvidersCount > 0 {
                        metricTile(
                            title: FL.t("ร้านค้าพันธมิตร", "Partner Stores"),
                            value: FL.t("\(summary.activeProvidersCount) ร้าน", "\(summary.activeProvidersCount)"),
                            icon: "storefront.fill",
                            tint: FoodLoopColors.forest,
                            bg: FoodLoopColors.mint
                        )
                    }
                }

                // Weekly Handoff Chart matching PDF Page 4 rounded green bar aesthetic
                WeeklyImpactBarChartCard(summary: summary)

                // Partner Store Business & ESG CSV Export Card
                if case .provider = scope {
                    merchantESGExportCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 90)
        }
        .background(FoodLoopColors.canvas)
        .navigationTitle(scope.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    FoodLoopHaptics.lightTap()
                    showShareCardSheet = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                        Text(FL.t("แชร์", "Share"))
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(FoodLoopColors.forest)
                }
                .accessibilityLabel(FL.t("แชร์การ์ดผลกระทบยืนยันจริง", "Share verified impact card"))
            }
        }
        .sheet(isPresented: $showShareCardSheet) {
            ShareableImpactCardSheet(payload: sharePayload)
        }
        .onAppear {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--preview-impact-share-card") && !showShareCardSheet {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                    showShareCardSheet = true
                }
            }
            #endif
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 24).repeatForever(autoreverses: false)) {
                haloSpin = true
            }
        }
        .task(id: scope) {
            await loadImpact()
        }
        .refreshable {
            await loadImpact()
        }
    }

    private var merchantESGExportCard: some View {
        let storeName = session.myProvider?.name ?? "FoodLoop Partner"
        let csvContent = MerchantAutomationStore.makeBusinessAndESGReportCSV(
            providerName: storeName,
            listings: [],
            reservations: [],
            impact: summary,
            simStore: FoodPreparationSimulationStore.shared,
            engagementStore: DinerEngagementStore.shared
        )
        let csvURL = MerchantAutomationStore.writeReportCSVToTempFile(
            csv: csvContent,
            providerName: storeName
        )

        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(FoodLoopColors.mint)
                    .frame(width: 42, height: 42)
                Image(systemName: "doc.text.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.forest)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(FL.t("ส่งออกรายงาน ESG & ยอดขาย (CSV)", "Export Partner ESG & Sales Report"))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                Text(
                    FL.t(
                        "รวมสถิติอาหารที่ช่วยไว้, Vision OCR และกล่อง BYOC พร้อมเปิดใน Excel / Numbers",
                        "Includes verified rescued units, Vision OCR checks & BYOC stats (UTF-8 CSV)"
                    )
                )
                .font(.caption2)
                .foregroundStyle(FoodLoopColors.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if let csvURL {
                ShareLink(item: csvURL) {
                    Text(FL.t("ส่งออก", "Export"))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(FoodLoopColors.forest)
                        .clipShape(Capsule())
                }
            }
        }
        .padding(14)
        .foodLoopCard()
    }

    private func metricTile(title: String, value: String, icon: String, tint: Color, bg: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                Circle()
                    .fill(bg)
                    .frame(width: 38, height: 38)
                Image(systemName: icon)
                    .font(.subheadline.bold())
                    .foregroundStyle(tint)
            }
            Text(value)
                .font(.title3.bold().monospacedDigit())
                .foregroundStyle(FoodLoopColors.inkPrimary)
                .contentTransition(.numericText())
            Text(title)
                .font(.caption)
                .foregroundStyle(FoodLoopColors.inkSecondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foodLoopCard()
    }

    private func loadImpact() async {
        isLoading = true
        defer { isLoading = false }
        switch scope {
        case .city(let cityId):
            summary = (try? await session.dependencies.impactRepository.fetchCityImpact(cityId: cityId)) ?? .empty
        case .provider(let providerId):
            summary = (try? await session.dependencies.impactRepository.fetchProviderImpact(providerId: providerId)) ?? .empty
        case .seeker(let uid):
            summary = (try? await session.dependencies.impactRepository.fetchSeekerImpact(seekerUid: uid)) ?? .empty
        }
    }
}

/// Interactive monthly weekly bar chart card matching PDF Page 4 (`สถิติผลกระทบประจำเดือน`).
/// Tap any bar to highlight it with a bouncing callout bubble showing exact verified units.
public struct WeeklyImpactBarChartCard: View {
    let summary: ImpactSummary
    @State private var selectedWeekId: String?

    public init(summary: ImpactSummary) {
        self.summary = summary
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("สถิติผลกระทบประจำเดือน", "Monthly Rescue Trend"))
                        .font(.headline)
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.t("แตะแท่งกราฟเพื่อดูยอดรับมอบสำเร็จรายสัปดาห์", "Tap a bar to inspect verified weekly handovers"))
                        .font(.caption)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
                Spacer()
                Text(FL.t("รวม \(summary.totalUnits) ชุด", "Total \(summary.totalUnits)"))
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(FoodLoopColors.leaf)
                    .clipShape(Capsule())
                    .contentTransition(.numericText())
            }

            if summary.weeklyUnits.isEmpty || summary.totalUnits == 0 {
                Text(FL.t("ยังไม่มีสถิติการรับมอบสำเร็จในช่วงเวลานี้", "No verified handovers recorded for this period yet."))
                    .font(.caption)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else {
                Chart(summary.weeklyUnits) { point in
                    let isSelected = selectedWeekId == nil || selectedWeekId == point.id
                    BarMark(
                        x: .value(FL.t("สัปดาห์", "Week"), localizedWeekLabel(point.label)),
                        y: .value(FL.t("จำนวนชุด", "Meals"), point.units)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: isSelected
                                ? [FoodLoopColors.leaf, FoodLoopColors.forest]
                                : [FoodLoopColors.mint, FoodLoopColors.leaf.opacity(0.4)],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .cornerRadius(8)
                    .annotation(position: .top) {
                        Text("\(point.units)")
                            .font(.caption2.bold().monospacedDigit())
                            .foregroundStyle(selectedWeekId == point.id ? .white : FoodLoopColors.forest)
                            .padding(.horizontal, selectedWeekId == point.id ? 7 : 0)
                            .padding(.vertical, selectedWeekId == point.id ? 2 : 0)
                            .background(selectedWeekId == point.id ? FoodLoopColors.forest : Color.clear)
                            .clipShape(Capsule())
                    }
                }
                .chartYAxis(.hidden)
                .frame(height: 175)
                .chartOverlay { proxy in
                    GeometryReader { _ in
                        Rectangle()
                            .fill(.clear)
                            .contentShape(Rectangle())
                            .onTapGesture { location in
                                if let label: String = proxy.value(atX: location.x),
                                   let matched = summary.weeklyUnits.first(where: { localizedWeekLabel($0.label) == label })
                                {
                                    FoodLoopHaptics.selectionTick()
                                    withAnimation(FoodLoopSpring.bouncy) {
                                        selectedWeekId = (selectedWeekId == matched.id) ? nil : matched.id
                                    }
                                }
                            }
                    }
                }
            }
        }
        .padding(16)
        .foodLoopCard()
    }

    private func localizedWeekLabel(_ raw: String) -> String {
        guard FL.isEnglish else { return raw }
        return raw
            .replacingOccurrences(of: "สัปดาห์ ", with: "Wk ")
            .replacingOccurrences(of: "สัปดาห์", with: "Wk ")
    }
}
