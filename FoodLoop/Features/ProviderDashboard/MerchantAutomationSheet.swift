import SwiftUI

/// Scheduled Recurring Daily Surplus Drops & Last-Hour Smart Auto-Markdown Sheet for Partner Stores
/// (Shared across iPhone Merchant Dashboard & iPad FoodLoop Hub).
public struct MerchantAutomationSheet: View {
    @Environment(\.dismiss) private var dismiss

    let provider: ProviderProfile
    @Bindable var workspaceVM: ProviderWorkspaceViewModel
    let onPublishedDrop: ((FoodListing) -> Void)?

    @State private var automationStore = MerchantAutomationStore.shared
    @State private var markdownConfig: AutoMarkdownConfig
    @State private var runningScheduleId: String?
    @State private var showAddScheduleForm = false
    @State private var newTitle = ""
    @State private var newQuantity = 5
    @State private var newOfferBaht = 49
    @State private var newHour = 19
    @State private var newMinute = 0
    @State private var newIsFree = false
    @State private var toastText: String?

    public init(
        provider: ProviderProfile,
        workspaceVM: ProviderWorkspaceViewModel,
        onPublishedDrop: ((FoodListing) -> Void)? = nil
    ) {
        self.provider = provider
        self.workspaceVM = workspaceVM
        self.onPublishedDrop = onPublishedDrop
        _markdownConfig = State(initialValue: MerchantAutomationStore.shared.markdownConfig(for: provider.id))
    }

    private var schedules: [RecurringDropSchedule] {
        automationStore.schedules(for: provider.id)
    }

    public var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // 1. Smart Last-Hour Auto-Markdown Clearance Card
                        autoMarkdownSection

                        // 2. Scheduled Recurring Daily Surplus Drops
                        recurringDropsSection
                    }
                    .padding(16)
                    .padding(.bottom, 64)
                }
                .background(FoodLoopColors.canvas)

                if let toastText {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                        Text(toastText)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(FoodLoopColors.forest)
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                    .padding(.bottom, 14)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationTitle(FL.t("ตั้งเวลา & ลดราคาอัตโนมัติ", "Auto-Drops & Markdown"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("เสร็จสิ้น", "Done")) {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(FoodLoopColors.forest)
                }
            }
        }
    }

    // MARK: - 1. Last-Hour Smart Auto-Markdown Section

    private var autoMarkdownSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(FoodLoopColors.cream)
                        .frame(width: 36, height: 36)
                    Image(systemName: "tag.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(FoodLoopColors.accentDeep)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("ลดราคาอัตโนมัติโค้งสุดท้าย", "Last-Hour Smart Auto-Markdown"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.t("ปรับราคาลดเพิ่มอัตโนมัติเมื่อยังเหลืออาหารก่อนปิดร้าน เพื่อไม่ให้เหลือทิ้ง", "Automatically steps down unsold closing stock to push daily waste to zero"))
                        .font(.caption2)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Toggle("", isOn: $markdownConfig.isEnabled)
                    .labelsHidden()
                    .tint(FoodLoopColors.forest)
                    .onChange(of: markdownConfig) { _, updated in
                        automationStore.updateMarkdownConfig(updated, for: provider.id)
                    }
            }

            if markdownConfig.isEnabled {
                Divider()

                // Trigger Window Selector
                VStack(alignment: .leading, spacing: 6) {
                    Text(FL.t("เริ่มลดราคาอัตโนมัติก่อนปิดรับ", "Trigger before pickup cutoff"))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    HStack(spacing: 8) {
                        ForEach([20, 30, 45, 60], id: \.self) { mins in
                            let selected = markdownConfig.triggerMinutesBeforeClose == mins
                            Button {
                                FoodLoopHaptics.selectionTick()
                                markdownConfig.triggerMinutesBeforeClose = mins
                            } label: {
                                Text(FL.t("\(mins) นาที", "\(mins)m"))
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(selected ? .white : FoodLoopColors.forest)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                                    .background(selected ? FoodLoopColors.forest : FoodLoopColors.mint.opacity(0.75))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Target Markdown Percentage + Floor Price
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(FL.t("ลดเพิ่มเป็น", "Target Discount"))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                        Picker("", selection: $markdownConfig.targetDiscountPercent) {
                            Text("-50%").tag(50)
                            Text("-60%").tag(60)
                            Text("-70%").tag(70)
                        }
                        .pickerStyle(.segmented)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(FL.t("ราคาขั้นต่ำ (Floor)", "Min Price Floor"))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                        Picker("", selection: $markdownConfig.minimumFloorSatang) {
                            Text("฿15").tag(1500)
                            Text("฿20").tag(2000)
                            Text("฿29").tag(2900)
                        }
                        .pickerStyle(.segmented)
                    }
                }

                Toggle(isOn: $markdownConfig.switchToFreeInFinal15Min) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(FL.t("เปลี่ยนเป็นแจกฟรี ฿0 ใน 15 นาทีสุดท้าย", "Switch to Free ฿0 in final 15 min"))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                        Text(FL.t("ช่วยส่งต่ออาหารที่เหลือชิ้นสุดท้ายให้ชุมชนแทนการทิ้ง", "Donate final unsold sets to neighbors instead of discarding"))
                            .font(.caption2)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                }
                .tint(FoodLoopColors.forest)
            }
        }
        .padding(14)
        .foodLoopCard()
    }

    // MARK: - 2. Scheduled Recurring Daily Drops

    private var recurringDropsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("ตารางปล่อยอาหารประจำวัน", "Recurring Daily Surplus Drops"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.t("ตั้งเวลาปล่อยอาหารส่วนเกินอัตโนมัติตามรอบปิดร้าน พร้อมปุ่มปล่อยทันที 1 แตะ", "Automate predictable closing-hour drops or trigger any schedule in 1 tap"))
                        .font(.caption2)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
                Spacer()
                Button {
                    FoodLoopHaptics.lightTap()
                    withAnimation(FoodLoopSpring.snappy) {
                        showAddScheduleForm.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: showAddScheduleForm ? "xmark" : "plus")
                            .font(.caption2.bold())
                        Text(showAddScheduleForm ? FL.t("ปิด", "Close") : FL.t("เพิ่มรอบ", "Add"))
                            .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6.5)
                    .background(FoodLoopColors.forest)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            if showAddScheduleForm {
                addScheduleFormCard
            }

            ForEach(schedules) { sched in
                scheduleRowCard(sched)
            }
        }
    }

    private var addScheduleFormCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(
                FL.t("ชื่อเมนู / กล่องสุ่ม เช่น กล่องเบเกอรี่ปิดร้าน", "Dish or Surprise Bag name..."),
                text: $newTitle
            )
            .font(.subheadline)
            .padding(10)
            .background(FoodLoopColors.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            HStack(spacing: 12) {
                Stepper(FL.t("จำนวน \(newQuantity) ชุด", "Qty: \(newQuantity)"), value: $newQuantity, in: 1...30)
                    .font(.caption.weight(.bold))
                Toggle(FL.t("แจกฟรี", "Free"), isOn: $newIsFree)
                    .font(.caption.weight(.bold))
                    .tint(FoodLoopColors.forest)
            }

            HStack(spacing: 12) {
                Picker(FL.t("เวลาปล่อย", "Drop Hour"), selection: $newHour) {
                    ForEach([11, 14, 17, 18, 19, 20, 21], id: \.self) { hr in
                        Text(String(format: "%02d:00", hr)).tag(hr)
                    }
                }
                .pickerStyle(.menu)

                if !newIsFree {
                    Stepper(FL.t("฿\(newOfferBaht)", "฿\(newOfferBaht)"), value: $newOfferBaht, in: 15...250, step: 5)
                        .font(.caption.weight(.bold))
                }
            }

            Button {
                let cleanTitle = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleanTitle.isEmpty else { return }
                FoodLoopHaptics.successBurst()
                let created = RecurringDropSchedule(
                    providerId: provider.id,
                    title: cleanTitle,
                    category: .mixedBox,
                    storageMethod: .ambientSealed,
                    priceMode: newIsFree ? .free : .discounted,
                    originalPriceSatang: newIsFree ? nil : (newOfferBaht * 200),
                    offerPriceSatang: newIsFree ? 0 : (newOfferBaht * 100),
                    quantity: newQuantity,
                    dropHour: newHour,
                    dropMinute: newMinute
                )
                withAnimation(FoodLoopSpring.snappy) {
                    automationStore.addSchedule(created)
                    newTitle = ""
                    showAddScheduleForm = false
                }
                showToast(FL.t("เพิ่มตารางปล่อยอาหารแล้ว ✓", "Recurring drop saved ✓"))
            } label: {
                Text(FL.t("บันทึกตารางปล่อยอาหาร", "Save Recurring Drop"))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? FoodLoopColors.mutedInk : FoodLoopColors.forest)
                    .clipShape(Capsule())
            }
            .disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .buttonStyle(.plain)
        }
        .padding(13)
        .background(FoodLoopColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(FoodLoopColors.forest.opacity(0.25), lineWidth: 1))
    }

    private func scheduleRowCard(_ sched: RecurringDropSchedule) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(sched.formattedDropTime)
                            .font(.caption.weight(.heavy).monospacedDigit())
                            .foregroundStyle(sched.isEnabled ? FoodLoopColors.forest : FoodLoopColors.inkSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(sched.isEnabled ? FoodLoopColors.mint : FoodLoopColors.canvas)
                            .clipShape(Capsule())
                        Text(sched.localizedWeekdaySummary)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }

                    Text(sched.localizedTitle)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(
                        FL.t(
                            "\(sched.quantity) ชุด · \(sched.priceMode == .free ? "แจกฟรี ฿0" : THBFormatter.format(satang: sched.offerPriceSatang)) · รับภายใน \(sched.pickupWindowMinutes) นาที",
                            "\(sched.quantity) sets · \(sched.priceMode == .free ? "Free ฿0" : THBFormatter.format(satang: sched.offerPriceSatang)) · \(sched.pickupWindowMinutes)m window"
                        )
                    )
                    .font(.caption2)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                }

                Spacer(minLength: 4)

                Toggle("", isOn: Binding(
                    get: { sched.isEnabled },
                    set: { _ in
                        FoodLoopHaptics.selectionTick()
                        automationStore.toggleSchedule(id: sched.id, providerId: provider.id)
                    }
                ))
                .labelsHidden()
                .tint(FoodLoopColors.forest)
            }

            HStack(spacing: 8) {
                Button {
                    FoodLoopHaptics.mediumTap()
                    Task {
                        runningScheduleId = sched.id
                        defer { runningScheduleId = nil }
                        if let published = try? await workspaceVM.triggerRecurringDrop(
                            sched,
                            providerName: provider.name
                        ) {
                            FoodLoopHaptics.successBurst()
                            onPublishedDrop?(published)
                            showToast(FL.t("ปล่อย \"\(sched.title)\" ลงหน้าร้านแล้ว ✓", "Published \"\(FL.listingTitle(sched.title))\" ✓"))
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        if runningScheduleId == sched.id {
                            ProgressView().tint(.white).controlSize(.mini)
                        } else {
                            Image(systemName: "paperplane.fill")
                                .flScaledFont(size: 10, weight: .bold)
                        }
                        Text(FL.t("ปล่อยลงหน้าร้านตอนนี้", "Run Drop Now"))
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(FoodLoopColors.forest)
                    .clipShape(Capsule())
                }
                .disabled(runningScheduleId == sched.id)
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))

                if let last = sched.lastTriggeredAt {
                    Text(FL.t("ล่าสุด \(FL.timeString(last))", "Last \(FL.timeString(last))"))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
            }
        }
        .padding(14)
        .foodLoopCard()
    }

    private func showToast(_ text: String) {
        withAnimation(FoodLoopSpring.snappy) { toastText = text }
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation(FoodLoopSpring.snappy) {
                if toastText == text { toastText = nil }
            }
        }
    }
}
