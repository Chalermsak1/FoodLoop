import PhotosUI
import SwiftUI
import UIKit

// MARK: - 1-Tap "Repeat Yesterday" & Surprise Bag ("ถุงสุ่มอาหารดี") Quick-Post Sheet

public struct MerchantQuickPostSheet: View {
    public enum Mode: String, CaseIterable, Identifiable {
        case repeatYesterday = "ลงซ้ำจากเมื่อวาน"
        case surpriseBag = "ถุงสุ่มอาหารดี"

        public var id: String { rawValue }

        @MainActor
        var localizedTitle: String {
            switch self {
            case .repeatYesterday: return FL.t("ลงซ้ำจากเมื่อวาน", "Repeat Yesterday")
            case .surpriseBag: return FL.t("ถุงสุ่มอาหารดี", "Surprise Bag")
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Bindable var session: AppSessionViewModel
    @Bindable var workspaceVM: ProviderWorkspaceViewModel
    let provider: ProviderProfile
    let onPublished: (FoodListing) -> Void
    let onCustomizeTemplate: (MerchantListingTemplate) -> Void

    @State private var selectedMode: Mode
    @State private var templateStore = MerchantTemplateStore.shared
    @State private var quantities: [String: Int] = [:]
    @State private var pickupWindowMinutes: Int = 120
    @State private var storageAttested: Bool = true
    @State private var publishingTemplateId: String?
    @State private var errorMessage: String?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var pickedPhotoImage: UIImage?
    @State private var pickedPhotoJPEGData: Data?

    private let durationMinutesChoices: [Int] = [60, 120, 180]

    public init(
        session: AppSessionViewModel,
        workspaceVM: ProviderWorkspaceViewModel,
        provider: ProviderProfile,
        initialMode: Mode = .repeatYesterday,
        onPublished: @escaping (FoodListing) -> Void = { _ in },
        onCustomizeTemplate: @escaping (MerchantListingTemplate) -> Void = { _ in }
    ) {
        self.session = session
        self.workspaceVM = workspaceVM
        self.provider = provider
        _selectedMode = State(initialValue: initialMode)
        self.onPublished = onPublished
        self.onCustomizeTemplate = onCustomizeTemplate
    }

    private var activeTemplates: [MerchantListingTemplate] {
        switch selectedMode {
        case .repeatYesterday:
            return templateStore.repeatYesterdayTemplates(
                for: provider.id,
                existingListings: workspaceVM.listings
            )
        case .surpriseBag:
            return templateStore.surpriseBagTemplates(for: provider.id)
        }
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Clean Minimalist Segmented Switcher
                    HStack(spacing: 6) {
                        ForEach(Mode.allCases) { mode in
                            let isSelected = selectedMode == mode
                            Button {
                                FoodLoopHaptics.selectionTick()
                                withAnimation(FoodLoopSpring.snappy) {
                                    selectedMode = mode
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: mode == .repeatYesterday ? "clock.arrow.circlepath" : "gift.fill")
                                        .font(.caption.weight(.semibold))
                                    Text(mode.localizedTitle)
                                        .font(.caption.weight(.bold))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background {
                                    if isSelected {
                                        if mode == .surpriseBag {
                                            FoodLoopColors.marigoldGoldGradient
                                        } else {
                                            FoodLoopColors.emeraldSignatureGradient
                                        }
                                    } else {
                                        Color.clear
                                    }
                                }
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(4)
                    .background(FoodLoopColors.surface)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))

                    if selectedMode == .surpriseBag {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(Color.white.opacity(0.20))
                                    .frame(width: 44, height: 44)
                                Image(systemName: "gift.fill")
                                    .font(.title3.bold())
                                    .foregroundStyle(Color(hex: 0xFFE57A))
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(FL.t("ถุงสุ่มอาหารดี · เปลี่ยนของเหลือเป็นรายได้ทันที", "Surprise Bags · Zero Waste, Instant Revenue"))
                                    .font(.caption.weight(.heavy))
                                    .foregroundStyle(.white)
                                Text(FL.t("ไม่ต้องถ่ายรูปทีละชิ้น คละเมนูสดท้ายวันลงถุงเดียว รับเต็มไม่หัก GP!", "Bundle fresh closing items in 10 seconds with 0% commission."))
                                    .font(.caption2)
                                    .foregroundStyle(Color.white.opacity(0.88))
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            FoodLoopColors.emeraldSignatureGradient
                                .overlay(alignment: .topTrailing) {
                                    Circle()
                                        .fill(FoodLoopColors.marigold.opacity(0.35))
                                        .frame(width: 140, height: 140)
                                        .blur(radius: 28)
                                        .offset(x: 34, y: -38)
                                }
                                .clipped()
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }

                    // Pickup Duration & Mandatory Food-Safety Attestation Card (Spec Section 5.2)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label(FL.t("เปิดรับนาน", "Pickup Window"), systemImage: "clock")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                            Spacer()
                            HStack(spacing: 6) {
                                ForEach(durationMinutesChoices, id: \.self) { mins in
                                    let selected = pickupWindowMinutes == mins
                                    Button {
                                        FoodLoopHaptics.selectionTick()
                                        pickupWindowMinutes = mins
                                    } label: {
                                        Text(FL.t("\(mins / 60) ชม.", "\(mins / 60)h"))
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(selected ? .white : FoodLoopColors.forest)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5.5)
                                            .background(selected ? FoodLoopColors.forest : FoodLoopColors.mint.opacity(0.75))
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Divider()

                        Toggle(isOn: $storageAttested) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(FL.t("ยืนยันความปลอดภัยอาหารวันนี้ *", "Today's Food Safety Attestation *"))
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(FoodLoopColors.inkPrimary)
                                Text(FL.t(
                                    "อาหารปรุงสุกใหม่วันนี้ ยังไม่ผ่านการเสิร์ฟ และเก็บรักษาในอุณหภูมิสะอาดปลอดภัย",
                                    "Freshly prepared today, never served to customers, and stored at safe temperatures."
                                ))
                                    .font(.caption2)
                                    .foregroundStyle(FoodLoopColors.inkSecondary)
                            }
                        }
                        .tint(FoodLoopColors.forest)
                    }
                    .padding(14)
                    .foodLoopCard()

                    // Optional 1-Tap Fresh Photo Picker (Boosts diner trust & uploads straight to Storage)
                    quickPhotoUploadCard

                    if let errorMessage {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text(errorMessage)
                                .font(.caption.weight(.medium))
                        }
                        .foregroundStyle(FoodLoopColors.danger)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(FoodLoopColors.dangerSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    // Template / Surprise Bag Cards
                    if activeTemplates.isEmpty {
                        FoodLoopStateView(
                            icon: "clock.arrow.circlepath",
                            title: FL.t("ยังไม่มีแม่แบบรายการเมื่อวาน", "No Saved Templates Yet"),
                            message: FL.t(
                                "เมื่อร้านลงรายการอาหาร ระบบจะบันทึกเป็นแม่แบบให้ลงซ้ำได้ใน 1 แตะ หรือเลือกใช้ \"ถุงสุ่มอาหารดี\" ได้ทันที",
                                "Posted dishes are saved here for 1-tap reuse—or switch to Surprise Bag presets right away."
                            )
                        )
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(activeTemplates) { template in
                                templateQuickCard(template)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("ลงรายการด่วน (10 วินาที)", "10-Sec Quick Post"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FL.t("ปิด", "Close")) { dismiss() }
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let rawData = try? await newItem.loadTransferable(type: Data.self),
                       let uiImage = UIImage(data: rawData)
                    {
                        let jpeg = uiImage.jpegData(compressionQuality: 0.78) ?? rawData
                        await MainActor.run {
                            withAnimation(FoodLoopSpring.snappy) {
                                pickedPhotoImage = uiImage
                                pickedPhotoJPEGData = jpeg
                            }
                            FoodLoopHaptics.successBurst()
                        }
                    }
                }
            }
        }
    }

    private var quickPhotoUploadCard: some View {
        HStack(spacing: 12) {
            if let pickedPhotoImage {
                Image(uiImage: pickedPhotoImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .stroke(FoodLoopColors.leaf.opacity(0.65), lineWidth: 1.5)
                    )
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(FoodLoopColors.mint)
                        .frame(width: 56, height: 56)
                    Image(systemName: "camera.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.forest)
                }
            }

            VStack(alignment: .leading, spacing: 2.5) {
                Text(
                    pickedPhotoImage != nil
                        ? FL.t("แนบรูปอาหารสดวันนี้แล้ว ✓", "Today's Fresh Dish Photo Attached ✓")
                        : FL.t("แนบรูปอาหารจริง (ไม่บังคับ)", "Attach Real Dish Photo (Optional)")
                )
                .font(.caption.weight(.bold))
                .foregroundStyle(FoodLoopColors.inkPrimary)

                Text(
                    pickedPhotoImage != nil
                        ? FL.t("รูปนี้จะถูกอัปโหลดทันทีเมื่อกด \"ลงทันที\"", "Uploads automatically when you tap Post Now")
                        : FL.t("ภาพอาหารจริงช่วยเพิ่มอัตราการจองได้ถึง 2 เท่า", "Real food photos double diner booking conversion")
                )
                .font(.caption2)
                .foregroundStyle(FoodLoopColors.inkSecondary)
                .lineLimit(2)
            }

            Spacer(minLength: 4)

            if pickedPhotoImage != nil {
                Button {
                    FoodLoopHaptics.lightTap()
                    withAnimation(FoodLoopSpring.snappy) {
                        selectedPhotoItem = nil
                        pickedPhotoImage = nil
                        pickedPhotoJPEGData = nil
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(FoodLoopColors.mutedInk)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(FL.t("ลบรูปที่แนบ", "Remove attached photo"))
            } else {
                let addPhotoLabel = FL.t("เลือกรูป", "Add Photo")
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Text(addPhotoLabel)
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(FoodLoopColors.forest)
                        .clipShape(Capsule())
                        .fixedSize()
                }
                .accessibilityLabel(FL.t("เลือกรูปอาหารจริงจากคลังภาพ", "Choose a real dish photo from library"))
            }
        }
        .padding(12)
        .foodLoopCard()
    }

    private func quantityFor(_ template: MerchantListingTemplate) -> Int {
        quantities[template.id] ?? template.defaultQuantity
    }

    private func localizedTemplateTitle(_ template: MerchantListingTemplate) -> String {
        guard FL.isEnglish else { return template.title }
        switch template.title {
        case "ถุงสุ่มเบเกอรี่อาหารดี (Surprise Bag)":
            return "Bakery Surplus Surprise Bag"
        case "ถุงสุ่มอาหารปรุงสดประจำวัน (Surprise Bag)":
            return "Daily Fresh Meal Surprise Bag"
        case "ถุงสุ่มแบ่งปันอาหารดี (แจกฟรีชุมชน)":
            return "Community Free Surplus Bag"
        default:
            return FL.listingTitle(template.title)
        }
    }

    private func localizedTemplateDescription(_ template: MerchantListingTemplate) -> String {
        guard FL.isEnglish else { return template.description }
        switch template.description {
        case "รวมเบเกอรี่อบสดใหม่วันนี้ 3–4 ชิ้น คัดคุณภาพดีก่อนปิดร้าน (ไม่สามารถเลือกชนิดล่วงหน้าได้)":
            return "3–4 freshly baked pastries & breads curated before closing (assorted daily items)."
        case "เมนูปรุงสุกใหม่ประจำวัน 1–2 กล่อง บรรจุสะอาดพร้อมอุ่นรับประทาน (รายการเปลี่ยนตามวัตถุดิบคงเหลือ)":
            return "1–2 freshly cooked daily dishes sealed safely and ready to reheat (varies by kitchen surplus)."
        case "อาหารคุณภาพดีปรุงสุกวันนี้ แบ่งปันให้ผู้รับอาหารใกล้ร้านโดยไม่มีค่าใช้จ่าย":
            return "Quality freshly prepared meals shared free with nearby community members."
        default:
            let hasThai = template.description.unicodeScalars.contains { (0x0E00...0x0E7F).contains($0.value) }
            if hasThai {
                return "Freshly prepared surplus meal from today's kitchen, sealed in clean food-grade packaging."
            }
            return template.description
        }
    }

    private func templateQuickCard(_ template: MerchantListingTemplate) -> some View {
        let qty = quantityFor(template)
        let isPublishing = publishingTemplateId == template.id
        let localizedAllergens = template.allergenDisclosure.map(FL.allergen).joined(separator: ", ")

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                FoodListingImageView(
                    category: template.category,
                    imagePath: template.imagePath,
                    height: 68
                )
                .frame(width: 68, height: 68)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        if template.isSurpriseBag {
                            Text(FL.t("ถุงสุ่มอาหารดี", "Surprise Bag"))
                                .flScaledFont(size: 9.5, weight: .bold)
                                .foregroundStyle(FoodLoopColors.forest)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(FoodLoopColors.mint)
                                .clipShape(Capsule())
                        } else if template.useCount > 1 {
                            Text(FL.t("ลงแล้ว \(template.useCount) ครั้ง", "Posted \(template.useCount)×"))
                                .flScaledFont(size: 9.5, weight: .semibold)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(FoodLoopColors.canvas)
                                .clipShape(Capsule())
                        }

                        Spacer()

                        if template.priceMode == .free {
                            Text(FL.t("แจกฟรี ฿0", "Free ฿0"))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(FoodLoopColors.leaf)
                        } else {
                            HStack(spacing: 4) {
                                Text(THBFormatter.format(satang: template.offerPriceSatang))
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(FoodLoopColors.inkPrimary)
                                if let orig = template.originalPriceSatang, orig > template.offerPriceSatang {
                                    Text(THBFormatter.format(satang: orig))
                                        .font(.caption2)
                                        .strikethrough()
                                        .foregroundStyle(FoodLoopColors.mutedInk)
                                }
                            }
                        }
                    }

                    Text(localizedTemplateTitle(template))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                        .lineLimit(2)

                    Text(localizedTemplateDescription(template))
                        .font(.caption2)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .lineLimit(2)
                }
            }

            // Storage & T-12 Allergen Disclosure Micro-Line
            HStack(spacing: 8) {
                Label(FL.storageMethod(template.storageMethod), systemImage: template.storageMethod.systemImage)
                    .flScaledFont(size: 10.5, weight: .medium)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(1)
                Text("·")
                    .foregroundStyle(FoodLoopColors.mutedInk)
                Text(
                    template.allergenUnknown
                        ? FL.t("ภูมิแพ้: สอบถามหน้าร้าน", "Allergens: Ask staff")
                        : FL.t("ภูมิแพ้: \(localizedAllergens)", "Allergens: \(localizedAllergens)")
                )
                .flScaledFont(size: 10.5, weight: .medium)
                .foregroundStyle(template.allergenUnknown ? FoodLoopColors.accentDeep : FoodLoopColors.forest)
                .lineLimit(1)
            }

            Divider()

            // Inline Quantity Stepper + 1-Tap Instant Publish CTA
            HStack(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        if qty > 1 {
                            FoodLoopHaptics.selectionTick()
                            quantities[template.id] = qty - 1
                        }
                    } label: {
                        Image(systemName: "minus")
                            .font(.caption.bold())
                            .foregroundStyle(qty > 1 ? FoodLoopColors.inkPrimary : FoodLoopColors.mutedInk.opacity(0.4))
                            .frame(width: 28, height: 28)
                    }
                    .disabled(qty <= 1)
                    .accessibilityLabel(FL.t("ลดจำนวนชุด", "Decrease quantity"))

                    Text(FL.t("\(qty) ชุด", qty == 1 ? "1 set" : "\(qty) sets"))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                        .frame(minWidth: 38)

                    Button {
                        if qty < PilotPolicy.maxUnitsPerListing {
                            FoodLoopHaptics.selectionTick()
                            quantities[template.id] = qty + 1
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.caption.bold())
                            .foregroundStyle(qty < PilotPolicy.maxUnitsPerListing ? FoodLoopColors.inkPrimary : FoodLoopColors.mutedInk.opacity(0.4))
                            .frame(width: 28, height: 28)
                    }
                    .disabled(qty >= PilotPolicy.maxUnitsPerListing)
                    .accessibilityLabel(FL.t("เพิ่มจำนวนชุด", "Increase quantity"))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(FoodLoopColors.canvas)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))

                Button {
                    FoodLoopHaptics.lightTap()
                    var custom = template
                    custom.defaultQuantity = qty
                    custom.pickupWindowMinutes = pickupWindowMinutes
                    dismiss()
                    onCustomizeTemplate(custom)
                } label: {
                    Text(FL.t("ปรับแต่ง", "Edit"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.forest)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(FoodLoopColors.mint.opacity(0.7))
                        .clipShape(Capsule())
                        .fixedSize()
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))

                Button {
                    Task { await publishTemplate(template, quantity: qty) }
                } label: {
                    HStack(spacing: 5) {
                        if isPublishing {
                            ProgressView().tint(.white).controlSize(.mini)
                        } else {
                            Image(systemName: "bolt.fill")
                                .font(.caption2.bold())
                        }
                        Text(isPublishing ? FL.t("กำลังลง...", "Posting...") : FL.t("ลงทันที", "Post Now"))
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9.5)
                    .background(storageAttested ? FoodLoopColors.forest : FoodLoopColors.forest.opacity(0.4))
                    .clipShape(Capsule())
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
                .disabled(!storageAttested || publishingTemplateId != nil)
                .accessibilityLabel(FL.t("ลงรายการ \(localizedTemplateTitle(template)) จำนวน \(qty) ชุดทันที", "Post \(qty) sets of \(localizedTemplateTitle(template)) now"))
            }
        }
        .padding(14)
        .foodLoopCard()
    }

    private func publishTemplate(_ template: MerchantListingTemplate, quantity: Int) async {
        guard storageAttested else {
            errorMessage = FL.t(
                "กรุณายืนยันความปลอดภัยและวิธีเก็บรักษาอาหารก่อนลงประกาศ",
                "Please confirm today's food safety and storage attestation before publishing."
            )
            return
        }
        publishingTemplateId = template.id
        errorMessage = nil
        defer { publishingTemplateId = nil }

        do {
            var templateToPublish = template
            if let jpegData = pickedPhotoJPEGData {
                let uploadedURL = try await session.dependencies.listingRepository.uploadListingPhoto(
                    ownerUid: provider.ownerUid,
                    jpegData: jpegData
                )
                templateToPublish.imagePath = uploadedURL
            }
            let published = try await workspaceVM.quickPublishFromTemplate(
                templateToPublish,
                providerId: provider.id,
                quantity: quantity,
                pickupWindowMinutes: pickupWindowMinutes,
                storageAttestation: storageAttested,
                templateStore: templateStore
            )
            FoodLoopHaptics.successBurst()
            onPublished(published)
            dismiss()
        } catch {
            FoodLoopHaptics.errorBuzz()
            errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
    }
}
