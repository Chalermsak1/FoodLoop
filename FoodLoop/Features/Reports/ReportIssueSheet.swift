import SwiftUI

/// Report food safety or provider issue modal (MOD-01 & Section 12.4 Incident Response).
public struct ReportIssueSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var session: AppSessionViewModel

    let targetType: String
    let targetId: String
    let targetName: String

    private enum ReportReason: String, CaseIterable, Identifiable, Hashable, Sendable {
        case foodQuality
        case allergenMismatch
        case priceOrTerms
        case storeClosed
        case other

        var id: String { rawValue }

        @MainActor
        var localizedTitle: String {
            switch self {
            case .foodQuality:
                return FL.t("อาหารไม่สด / บรรจุภัณฑ์ชำรุด", "Food not fresh / damaged packaging")
            case .allergenMismatch:
                return FL.t("ข้อมูลสารก่อภูมิแพ้ไม่ถูกต้อง", "Incorrect allergen disclosure")
            case .priceOrTerms:
                return FL.t("ราคาหรือเงื่อนไขไม่ตรงกับที่ประกาศ", "Price or terms differ from listing")
            case .storeClosed:
                return FL.t("ร้านปิดหรือไม่พบจุดรับอาหารตามเวลานัด", "Store closed or pickup spot unavailable")
            case .other:
                return FL.t("อื่นๆ", "Other")
            }
        }
    }

    @State private var selectedReason: ReportReason = .foodQuality
    @State private var details = ""
    @State private var isSubmitting = false
    @State private var submittedSuccess = false
    @State private var errorMessage: String?

    public var body: some View {
        NavigationStack {
            Form {
                Section(FL.t("รายการที่รายงาน", "Reported Item")) {
                    Text(targetName)
                        .font(.headline)
                }

                Section(FL.t("เหตุผลหลัก", "Primary Reason")) {
                    Picker(FL.t("เหตุผล", "Reason"), selection: $selectedReason) {
                        ForEach(ReportReason.allCases) { reason in
                            Text(reason.localizedTitle).tag(reason)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section(FL.t("รายละเอียดเพิ่มเติม", "Additional Details")) {
                    TextEditor(text: $details)
                        .frame(minHeight: 100)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(FoodLoopColors.danger)
                            .font(.caption)
                    }
                }

                if submittedSuccess {
                    Section {
                        Label(
                            FL.t(
                                "ส่งรายงานให้ผู้ดูแลระบบตรวจสอบแล้ว ขอบคุณที่ช่วยดูแลความปลอดภัยชุมชน",
                                "Report submitted for admin review. Thank you for helping keep our community safe."
                            ),
                            systemImage: "checkmark.circle.fill"
                        )
                            .foregroundStyle(FoodLoopColors.forest)
                    }
                }
            }
            .navigationTitle(FL.t("รายงานปัญหาอาหาร / ร้านค้า", "Report Food / Store Issue"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FL.t("ปิด", "Close")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("ส่งรายงาน", "Submit Report")) {
                        Task { await submit() }
                    }
                    .disabled(isSubmitting || submittedSuccess || details.trimmingCharacters(in: .whitespacesAndNewlines).count < 5)
                }
            }
        }
    }

    private func submit() async {
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        do {
            _ = try await session.dependencies.reportRepository.submitReport(
                targetType: targetType,
                targetId: targetId,
                reason: selectedReason.localizedTitle,
                description: details
            )
            submittedSuccess = true
        } catch {
            errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
    }
}
