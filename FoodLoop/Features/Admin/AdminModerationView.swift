import SwiftUI

/// Restricted Admin Moderation Console (Spec Sections 3, 4.1 MOD-01, 6.3, T-01, T-13).
/// Accessible ONLY when server-verified `user.role == .admin`.
public struct AdminModerationView: View {
    @Bindable var session: AppSessionViewModel

    @State private var providers: [ProviderProfile] = []
    @State private var openReports: [SafetyReport] = []
    @State private var cityImpact: ImpactSummary = .empty
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var statusBanner: String?

    public init(session: AppSessionViewModel) {
        self.session = session
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let statusBanner {
                        Label(statusBanner, systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.forest)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(FoodLoopColors.mint)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(FoodLoopColors.danger)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(FoodLoopColors.dangerSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    // City Pilot Metrics
                    HStack(spacing: 12) {
                        adminStat(
                            title: FL.t("ส่งมอบสำเร็จ (กทม.)", "Bangkok Rescued"),
                            value: FL.t("\(cityImpact.totalUnits) ชุด", "\(cityImpact.totalUnits) meals")
                        )
                        adminStat(
                            title: FL.t("ร้านรอตรวจสอบ", "Pending Stores"),
                            value: FL.t(
                                "\(providers.filter { $0.verificationStatus == .pending }.count) ร้าน",
                                "\(providers.filter { $0.verificationStatus == .pending }.count)"
                            )
                        )
                        adminStat(
                            title: FL.t("รายงานเปิดอยู่", "Open Reports"),
                            value: FL.t("\(openReports.count) เรื่อง", "\(openReports.count)")
                        )
                    }

                    // Provider Verification Queue (PROV-01 / T-01 / T-13)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(FL.t("การอนุมัติและจัดการร้านค้าพันธมิตร", "Partner Store Verification"))
                            .font(.headline)
                            .foregroundStyle(FoodLoopColors.inkPrimary)

                        if providers.isEmpty && !isLoading {
                            FoodLoopStateView(
                                icon: "storefront",
                                title: FL.t("ไม่พบข้อมูลร้านค้า", "No Partner Stores Found"),
                                message: FL.t("ใบสมัครร้านค้าพันธมิตรใหม่จะปรากฏที่นี่", "New partner store applications will appear here.")
                            )
                        } else {
                            ForEach(providers) { prov in
                                providerModerationRow(prov)
                            }
                        }
                    }

                    // Safety Reports Queue (MOD-01)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(FL.t("รายงานปัญหาอาหาร / ร้านค้า (Open Reports)", "Open Safety & Quality Reports"))
                            .font(.headline)
                            .foregroundStyle(FoodLoopColors.inkPrimary)

                        if openReports.isEmpty {
                            Text(FL.t("ไม่มีรายงานปัญหาที่รอตรวจสอบ", "No open safety reports pending review."))
                                .font(.caption)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .foodLoopCard()
                        } else {
                            ForEach(openReports) { rep in
                                reportRow(rep)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("คอนโซลผู้ดูแลระบบ", "Admin Moderation"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(FL.t("มุมมองผู้รับ", "Diner View")) {
                        session.activeWorkspace = .seeker
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(FL.t("ออกจากระบบ", "Sign Out"), role: .destructive) {
                        Task { await session.signOut() }
                    }
                }
            }
            .task {
                await reload()
            }
            .refreshable {
                await reload()
            }
        }
    }

    private func adminStat(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.title3.bold().monospacedDigit())
                .foregroundStyle(FoodLoopColors.forest)
            Text(title)
                .font(.caption2)
                .foregroundStyle(FoodLoopColors.inkSecondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foodLoopCard()
    }

    private func providerModerationRow(_ prov: ProviderProfile) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.providerName(prov.name))
                        .font(.headline)
                    Text("\(FL.zoneDisplayName(cityId: prov.cityId, zoneId: prov.zoneId)) · \(prov.phone)")
                        .font(.caption)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
                Spacer()
                Text(FL.verificationStatus(prov.verificationStatus))
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(prov.isApproved ? FoodLoopColors.mint : FoodLoopColors.cream)
                    .foregroundStyle(prov.isApproved ? FoodLoopColors.forest : FoodLoopColors.accentDeep)
                    .clipShape(Capsule())
            }

            Text(prov.pickupAddress)
                .font(.caption)
                .foregroundStyle(FoodLoopColors.inkSecondary)

            HStack(spacing: 10) {
                if prov.verificationStatus != .approved {
                    Button(FL.t("อนุมัติร้านค้า", "Approve Store")) {
                        Task { await moderate(prov, decision: .approved, reason: "Approved after admin review") }
                    }
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(FoodLoopColors.leaf)
                    .clipShape(Capsule())
                }

                if prov.verificationStatus == .approved {
                    Button(FL.t("ระงับร้าน (Suspend)", "Suspend Store")) {
                        Task { await pauseTarget(type: "provider", id: prov.id, reason: "Suspended by moderator audit") }
                    }
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(FoodLoopColors.danger)
                    .clipShape(Capsule())
                }
            }
        }
        .padding(14)
        .foodLoopCard()
    }

    private func reportRow(_ rep: SafetyReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(rep.reason)
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.danger)
                Spacer()
                Text(rep.targetType.uppercased())
                    .font(.caption2.bold())
                    .foregroundStyle(FoodLoopColors.inkSecondary)
            }
            Text(rep.description)
                .font(.caption)
                .foregroundStyle(FoodLoopColors.inkPrimary)

            if rep.targetType == "listing" || rep.targetType == "provider" {
                Button(FL.t("หยุดพักรายการ/ร้านนี้ทันที (Pause)", "Pause Target Immediately")) {
                    Task { await pauseTarget(type: rep.targetType, id: rep.targetId, reason: "Incident report \(rep.id): \(rep.reason)") }
                }
                .font(.caption.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(FoodLoopColors.danger)
                .clipShape(Capsule())
                .padding(.top, 4)
            }
        }
        .padding(14)
        .foodLoopCard()
    }

    private func reload() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            providers = try await session.dependencies.providerRepository.fetchAllProvidersForAdmin()
            openReports = try await session.dependencies.reportRepository.fetchOpenReports()
            cityImpact = try await session.dependencies.impactRepository.fetchCityImpact(cityId: PilotCity.bangkok.id)
        } catch {
            errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
    }

    private func moderate(_ prov: ProviderProfile, decision: VerificationStatus, reason: String) async {
        do {
            _ = try await session.dependencies.providerRepository.approveProvider(
                providerId: prov.id,
                decision: decision,
                reason: reason
            )
            statusBanner = FL.t(
                "อัปเดตสถานะร้าน \(prov.name) เป็น \(FL.verificationStatus(decision)) พร้อมบันทึก Audit Log แล้ว",
                "Updated \(FL.providerName(prov.name)) to \(FL.verificationStatus(decision)) and recorded audit log."
            )
            await reload()
        } catch {
            errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
    }

    private func pauseTarget(type: String, id: String, reason: String) async {
        do {
            try await session.dependencies.reportRepository.pauseTarget(targetType: type, targetId: id, reason: reason)
            statusBanner = FL.t(
                "ระงับ \(type) (\(id)) เรียบร้อยแล้ว และบันทึก Audit Trail แล้ว",
                "Paused \(type) (\(id)) and recorded audit trail."
            )
            await reload()
        } catch {
            errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
    }
}
