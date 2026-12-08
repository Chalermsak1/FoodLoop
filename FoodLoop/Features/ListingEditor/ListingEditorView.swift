import PhotosUI
import SwiftUI
import TipKit
import UIKit

/// Create Food Listing (`เพิ่มรายการอาหาร`) adhering strictly to UX/UI Concept Pack v1.0 (Page 3)
/// & Spec Sections 5.1, 5.2, 12.1 (Int satang pricing, storage attestation, tri-state allergen disclosure).
public struct ListingEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var session: AppSessionViewModel
    let provider: ProviderProfile
    let initialTemplate: MerchantListingTemplate?

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedPhotoImage: UIImage?
    @State private var compressedPhotoData: Data?

    @State private var title: String
    @State private var descriptionText: String
    @State private var category: FoodCategory
    @State private var priceMode: PriceMode
    @State private var originalPriceText: String
    @State private var offerPriceText: String
    @State private var totalQuantity: Int

    @State private var preparedAt: Date
    @State private var pickupStartAt: Date
    @State private var pickupEndAt: Date

    @State private var storageMethod: StorageMethod
    @State private var storageAttestation: Bool = false
    @State private var selectedAllergens: Set<String>
    @State private var allergenUnknown: Bool

    @State private var isPublishing: Bool = false
    @State private var validationErrors: [String] = []
    @State private var serverError: String?
    @State private var isScanningVision: Bool = false
    @State private var visionResult: VisionAllergenScanResult?

    public init(
        session: AppSessionViewModel,
        provider: ProviderProfile,
        initialTemplate: MerchantListingTemplate? = nil
    ) {
        self.session = session
        self.provider = provider
        self.initialTemplate = initialTemplate

        let now = Date()
        if let tpl = initialTemplate {
            _title = State(initialValue: tpl.title)
            _descriptionText = State(initialValue: tpl.description)
            _category = State(initialValue: tpl.category)
            _priceMode = State(initialValue: tpl.priceMode)
            _originalPriceText = State(initialValue: tpl.originalPriceSatang.map { String($0 / 100) } ?? "")
            _offerPriceText = State(initialValue: tpl.offerPriceSatang > 0 ? String(tpl.offerPriceSatang / 100) : "")
            _totalQuantity = State(initialValue: tpl.defaultQuantity)
            _preparedAt = State(initialValue: now.addingTimeInterval(-20 * 60))
            _pickupStartAt = State(initialValue: now.addingTimeInterval(15 * 60))
            _pickupEndAt = State(initialValue: now.addingTimeInterval(TimeInterval(tpl.pickupWindowMinutes * 60)))
            _storageMethod = State(initialValue: tpl.storageMethod)
            _selectedAllergens = State(initialValue: Set(tpl.allergenDisclosure))
            _allergenUnknown = State(initialValue: tpl.allergenUnknown)
        } else {
            let isEn = FoodLoopLanguageManager.currentLanguageThreadSafe == .english
            _title = State(initialValue: "")
            _descriptionText = State(
                initialValue: isEn
                    ? "Freshly prepared today and sealed in clean food-grade packaging."
                    : "อาหารปรุงสดใหม่วันนี้ บรรจุภาชนะสะอาดปิดมิดชิด"
            )
            _category = State(initialValue: .cookedMeal)
            _priceMode = State(initialValue: .free)
            _originalPriceText = State(initialValue: "")
            _offerPriceText = State(initialValue: "")
            _totalQuantity = State(initialValue: 5)
            _preparedAt = State(initialValue: now.addingTimeInterval(-30 * 60))
            _pickupStartAt = State(initialValue: now.addingTimeInterval(15 * 60))
            _pickupEndAt = State(initialValue: now.addingTimeInterval(150 * 60))
            _storageMethod = State(initialValue: .chilledBelow5C)
            _selectedAllergens = State(initialValue: [])
            _allergenUnknown = State(initialValue: false)
        }
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Photo picker card with `เปลี่ยนรูป` button (PDF Page 3)
                    photoPickerHeader

                    // On-Device Apple Vision + NaturalLanguage Allergen & Category Assistant
                    TipView(VisionAllergenScanTip(language: FL.language))
                        .tipViewStyle(FoodLoopMinimalTipViewStyle())

                    visionAllergenAssistantCard

                    // Food Title & Category
                    VStack(alignment: .leading, spacing: 10) {
                        fieldLabel(FL.t("ชื่ออาหาร *", "Dish Title *"))
                        TextField(FL.t("เช่น ข้าวกะเพราไก่ไข่ดาว", "e.g., Fresh Butter Croissant Box"), text: $title)
                            .padding(12)
                            .background(FoodLoopColors.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.border))

                        fieldLabel(FL.t("หมวดหมู่อาหาร", "Category"))
                        Picker(FL.t("หมวดหมู่", "Category"), selection: $category) {
                            ForEach(FoodCategory.allCases) { cat in
                                Label(FL.category(cat), systemImage: cat.systemImage).tag(cat)
                            }
                        }
                        .pickerStyle(.menu)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(FoodLoopColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.border))

                        fieldLabel(FL.t("คำอธิบายสั้นๆ *", "Short Description *"))
                        TextField(FL.t("รายละเอียดอาหาร / คำแนะนำการอุ่นหรือบริโภค", "Dish details & reheating notes"), text: $descriptionText, axis: .vertical)
                            .lineLimit(2...4)
                            .padding(12)
                            .background(FoodLoopColors.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.border))
                    }

                    // Offer Type 2-Card Toggle (`แจกฟรี` vs `ราคาพิเศษ`) matching PDF Page 3
                    VStack(alignment: .leading, spacing: 10) {
                        fieldLabel(FL.t("ประเภทการส่งต่อ *", "Offer Type *"))
                        HStack(spacing: 12) {
                            priceModeCard(mode: .free, icon: "gift.fill", title: FL.t("แจกฟรี", "Free ฿0"))
                            priceModeCard(mode: .discounted, icon: "tag.fill", title: FL.t("ราคาพิเศษ", "Discounted"))
                        }

                        if priceMode == .discounted {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 6) {
                                    fieldLabel(FL.t("ราคาเดิม (ถ้ามี)", "Original Price (Optional)"))
                                    HStack {
                                        Text("฿").foregroundStyle(FoodLoopColors.inkSecondary)
                                        TextField(FL.t("เช่น 60", "e.g., 60"), text: $originalPriceText)
                                            .keyboardType(.decimalPad)
                                    }
                                    .padding(12)
                                    .background(FoodLoopColors.surface)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.border))
                                }

                                VStack(alignment: .leading, spacing: 6) {
                                    fieldLabel(FL.t("ราคาพิเศษ *", "Offer Price *"))
                                    HStack {
                                        Text("฿").foregroundStyle(FoodLoopColors.forest).bold()
                                        TextField(FL.t("เช่น 39", "e.g., 39"), text: $offerPriceText)
                                            .keyboardType(.decimalPad)
                                    }
                                    .padding(12)
                                    .background(FoodLoopColors.surface)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.forest.opacity(0.6)))
                                }
                            }

                            if let orig = THBFormatter.parseBahtStringToSatang(originalPriceText),
                               let offer = THBFormatter.parseBahtStringToSatang(offerPriceText),
                               orig > offer, offer > 0
                            {
                                let pct = Int(((Double(orig - offer) / Double(orig)) * 100.0).rounded())
                                HStack(spacing: 6) {
                                    Image(systemName: "sparkles")
                                        .font(.caption2.bold())
                                    Text(FL.t(
                                        "ระบบจะแสดงป้ายส่วนลด \"ลด \(pct)%\" อัตโนมัติ (ประหยัด \(THBFormatter.format(satang: orig - offer)))",
                                        "Auto discount badge \"-\(pct)%\" (Save \(THBFormatter.format(satang: orig - offer)))"
                                    ))
                                        .font(.caption2.bold())
                                }
                                .foregroundStyle(FoodLoopColors.forest)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(FoodLoopColors.mint)
                                .clipShape(Capsule())
                            }

                            Text(FL.t(
                                "รองรับการชำระเงินผ่านพร้อมเพย์ QR (PromptPay) และบันทึกหน่วยเป็นสตางค์แบบจำนวนเต็ม",
                                "Supports PromptPay QR checkout; stored in integer satang for exact accounting."
                            ))
                                .font(.caption2)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                        }
                    }

                    // Quantity Stepper + Quick Presets (1...50)
                    VStack(spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                fieldLabel(FL.t("จำนวนที่เปิดรับ *", "Available Portions *"))
                                Text(FL.t("สูงสุด \(PilotPolicy.maxUnitsPerListing) ชุดต่อรายการ", "Up to \(PilotPolicy.maxUnitsPerListing) sets per listing"))
                                    .font(.caption2)
                                    .foregroundStyle(FoodLoopColors.inkSecondary)
                            }
                            Spacer()
                            HStack(spacing: 14) {
                                Button {
                                    if totalQuantity > 1 {
                                        FoodLoopHaptics.selectionTick()
                                        totalQuantity -= 1
                                    }
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .font(.title2)
                                        .foregroundStyle(totalQuantity > 1 ? FoodLoopColors.forest : FoodLoopColors.border)
                                }
                                Text(FL.t("\(totalQuantity) ชุด", totalQuantity == 1 ? "1 set" : "\(totalQuantity) sets"))
                                    .font(.headline.monospacedDigit())
                                    .contentTransition(.numericText())
                                    .frame(minWidth: 56)
                                Button {
                                    if totalQuantity < PilotPolicy.maxUnitsPerListing {
                                        FoodLoopHaptics.selectionTick()
                                        totalQuantity += 1
                                    }
                                } label: {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.title2)
                                        .foregroundStyle(FoodLoopColors.forest)
                                }
                            }
                        }

                        HStack(spacing: 8) {
                            ForEach([3, 5, 10, 15], id: \.self) { preset in
                                let isChosen = totalQuantity == preset
                                Button {
                                    FoodLoopHaptics.selectionTick()
                                    withAnimation(FoodLoopSpring.snappy) {
                                        totalQuantity = preset
                                    }
                                } label: {
                                    Text(FL.t("\(preset) ชุด", "\(preset) sets"))
                                        .font(.caption.bold())
                                        .foregroundStyle(isChosen ? .white : FoodLoopColors.forest)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 7)
                                        .background(isChosen ? FoodLoopColors.forest : FoodLoopColors.mint)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                            }
                        }
                    }
                    .padding(14)
                    .foodLoopCard()

                    // Preparation Time & Pickup Window Pickers + Quick Duration Presets
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            fieldLabel(FL.t("เวลาเตรียมอาหารและช่วงเวลารับ *", "Prep Time & Pickup Window *"))
                            Spacer()
                            HStack(spacing: 6) {
                                ForEach([1, 2, 3], id: \.self) { hours in
                                    Button {
                                        FoodLoopHaptics.selectionTick()
                                        pickupStartAt = Date().addingTimeInterval(10 * 60)
                                        pickupEndAt = pickupStartAt.addingTimeInterval(TimeInterval(hours * 3600))
                                    } label: {
                                        Text(FL.t("+\(hours) ชม.", "+\(hours)h"))
                                            .font(.caption2.bold())
                                            .foregroundStyle(FoodLoopColors.forest)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(FoodLoopColors.mint)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.93, enableHaptic: false))
                                }
                            }
                        }
                        DatePicker(FL.t("เวลาเตรียมอาหาร", "Prepared At"), selection: $preparedAt, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                            .font(.subheadline)
                        Divider()
                        DatePicker(FL.t("เริ่มรับอาหารได้", "Pickup Opens"), selection: $pickupStartAt, displayedComponents: [.date, .hourAndMinute])
                            .font(.subheadline)
                        DatePicker(FL.t("รับอาหารได้ถึง", "Pickup Ends"), selection: $pickupEndAt, in: pickupStartAt..., displayedComponents: [.date, .hourAndMinute])
                            .font(.subheadline)
                    }
                    .padding(14)
                    .foodLoopCard()

                    // Storage Method & Mandatory Food Safety Attestation (Spec 5.2 & 12.1)
                    VStack(alignment: .leading, spacing: 12) {
                        fieldLabel(FL.t("วิธีการเก็บรักษา *", "Storage Method *"))
                        Picker(FL.t("วิธีการเก็บรักษา", "Storage Method"), selection: $storageMethod) {
                            ForEach(StorageMethod.allCases) { method in
                                Label(FL.storageMethod(method), systemImage: method.systemImage).tag(method)
                            }
                        }
                        .pickerStyle(.menu)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(FoodLoopColors.canvas)
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                        Toggle(isOn: $storageAttestation) {
                            Text(FL.t(
                                "ยืนยันว่าอาหารปรุงและเก็บรักษาโดยร้านค้าเอง ไม่เคยผ่านการเสิร์ฟหรือสัมผัสจากผู้บริโภคอื่น และอยู่ในสภาพเหมาะสมต่อการส่งต่อ",
                                "I confirm this food was prepared and stored by our store, never served to customers, and is safe to share."
                            ))
                                .font(.caption)
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                        }
                        .tint(FoodLoopColors.forest)
                    }
                    .padding(14)
                    .foodLoopCard()

                    // Allergen Disclosure (T-12: NEVER defaults to allergen-free!)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(FoodLoopColors.accentDeep)
                            fieldLabel(FL.t("ข้อมูลสารก่อภูมิแพ้ *", "Allergen Disclosure *"))
                        }

                        Toggle(isOn: $allergenUnknown) {
                            Text(FL.t("ไม่ทราบ / ไม่สามารถยืนยันสารก่อภูมิแพ้ได้", "Unknown / cannot confirm allergens"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(FoodLoopColors.accentDeep)
                        }
                        .tint(FoodLoopColors.accent)
                        .padding(10)
                        .background(FoodLoopColors.cream)
                        .clipShape(RoundedRectangle(cornerRadius: 10))

                        if !allergenUnknown {
                            Text(FL.t(
                                "เลือกสารก่อภูมิแพ้ที่มีในอาหาร (ห้ามปล่อยว่างหากไม่ยืนยัน)",
                                "Select all allergens present (required unless marked unknown)"
                            ))
                                .font(.caption2)
                                .foregroundStyle(FoodLoopColors.inkSecondary)

                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
                                ForEach(PilotPolicy.commonAllergens, id: \.self) { allergen in
                                    let isSelected = selectedAllergens.contains(allergen)
                                    Button {
                                        if isSelected { selectedAllergens.remove(allergen) }
                                        else { selectedAllergens.insert(allergen) }
                                    } label: {
                                        Text(FL.allergen(allergen))
                                            .font(.caption.weight(isSelected ? .bold : .medium))
                                            .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 8)
                                            .frame(maxWidth: .infinity)
                                            .background(isSelected ? FoodLoopColors.forest : FoodLoopColors.canvas)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(14)
                    .foodLoopCard()

                    // Validation / Error display
                    if !validationErrors.isEmpty || serverError != nil {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(validationErrors, id: \.self) { err in
                                Text("• \(err)").font(.caption)
                            }
                            if let serverError {
                                Text("• \(serverError)").font(.caption)
                            }
                        }
                        .foregroundStyle(FoodLoopColors.danger)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(FoodLoopColors.dangerSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    // Forest green Publish CTA (`เผยแพร่รายการ`) matching PDF Page 3
                    FoodLoopPrimaryButton(
                        FL.t("เผยแพร่รายการ", "Publish Listing"),
                        icon: "paperplane.fill",
                        tone: FoodLoopColors.forest,
                        isLoading: isPublishing
                    ) {
                        Task { await publish() }
                    }
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("เพิ่มรายการอาหาร", "New Surplus Listing"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FL.t("ยกเลิก", "Cancel")) { dismiss() }
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                Task {
                    if let data = try? await newItem?.loadTransferable(type: Data.self),
                       let image = UIImage(data: data)
                    {
                        selectedPhotoImage = image
                        compressedPhotoData = image.jpegData(compressionQuality: 0.72)
                        await runVisionScan(on: image)
                    }
                }
            }
            .onAppear {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--preview-vision-editor") && visionResult == nil {
                    Task {
                        let sample = SmartAllergenVisionScanner.makeDemoIngredientLabelImage()
                        selectedPhotoImage = sample
                        await runVisionScan(on: sample)
                    }
                }
                #endif
            }
        }
    }

    private var visionAllergenAssistantCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(FoodLoopColors.mint)
                        .frame(width: 36, height: 36)
                    if isScanningVision {
                        ProgressView()
                            .tint(FoodLoopColors.forest)
                    } else {
                        Image(systemName: "text.viewfinder")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(FoodLoopColors.forest)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("สแกนสารก่อภูมิแพ้ด้วย Vision AI", "On-Device Vision + NL Allergen Scan"))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(
                        isScanningVision
                            ? FL.t("กำลังวิเคราะห์รูปและฉลากส่วนผสมบนเครื่อง...", "Analyzing photo & ingredient text on-device...")
                            : FL.t("ตรวจจับสารก่อภูมิแพ้และหมวดหมู่จากรูปถ่ายอัตโนมัติ (ออฟไลน์ 100%)", "Auto-detects allergens & dish category offline via Apple Vision")
                    )
                    .flScaledFont(size: 10.5, weight: .medium)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                }

                Spacer(minLength: 4)

                Button {
                    FoodLoopHaptics.mediumTap()
                    Task {
                        let target = selectedPhotoImage ?? SmartAllergenVisionScanner.makeDemoIngredientLabelImage()
                        if selectedPhotoImage == nil {
                            selectedPhotoImage = target
                        }
                        await runVisionScan(on: target)
                    }
                } label: {
                    Text(selectedPhotoImage == nil ? FL.t("ลองสแกนฉลาก", "Sample Scan") : FL.t("สแกนซ้ำ", "Rescan"))
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(FoodLoopColors.forest)
                        .clipShape(Capsule())
                        .fixedSize()
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                .disabled(isScanningVision)
                .accessibilityLabel(FL.t("สแกนรูปอาหารหรือฉลากส่วนผสมด้วย Vision AI", "Scan dish photo or sample label with Vision AI"))
            }

            if let scan = visionResult {
                Divider()

                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption2.bold())
                            .foregroundStyle(FoodLoopColors.leaf)
                        Text(
                            scan.detectedAllergens.isEmpty
                                ? FL.t("อ่านข้อความแล้ว (\(scan.recognizedTextLines.count) บรรทัด) — โปรดตรวจสอบสารก่อภูมิแพ้ด้วยตนเอง", "OCR complete (\(scan.recognizedTextLines.count) lines) — verify allergens manually")
                                : FL.t("พบสารก่อภูมิแพ้ \(scan.detectedAllergens.count) รายการ · เลือกให้อัตโนมัติแล้ว", "Detected \(scan.detectedAllergens.count) allergen(s) · auto-selected below")
                        )
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FoodLoopColors.forest)
                    }

                    if !scan.detectedAllergens.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(scan.detectedAllergens, id: \.self) { allergen in
                                    Text(FL.allergen(allergen))
                                        .flScaledFont(size: 10.5, weight: .bold)
                                        .foregroundStyle(FoodLoopColors.accentDeep)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(FoodLoopColors.cream)
                                        .clipShape(Capsule())
                                }
                                if let cat = scan.suggestedCategory {
                                    Label(FL.category(cat), systemImage: cat.systemImage)
                                        .flScaledFont(size: 10.5, weight: .bold)
                                        .foregroundStyle(FoodLoopColors.forest)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(FoodLoopColors.mint)
                                        .clipShape(Capsule())
                                }
                            }
                        }
                    }

                    if let previewLine = scan.recognizedTextLines.first {
                        Text("OCR: \"\(previewLine)\"")
                            .flScaledFont(size: 10, weight: .medium, design: .monospaced)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(13)
        .foodLoopCard()
    }

    private func runVisionScan(on image: UIImage) async {
        isScanningVision = true
        let result = await SmartAllergenVisionScanner.analyze(image: image)
        isScanningVision = false
        withAnimation(FoodLoopSpring.snappy) {
            visionResult = result
            if !result.detectedAllergens.isEmpty {
                allergenUnknown = false
                for allergen in result.detectedAllergens {
                    selectedAllergens.insert(allergen)
                }
            }
            if let suggested = result.suggestedCategory {
                category = suggested
            }
            if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let firstLine = result.recognizedTextLines.first,
               firstLine.count <= 48
            {
                title = firstLine.capitalized
            }
        }
        FoodLoopHaptics.successBurst()
        if !result.detectedAllergens.isEmpty {
            let names = result.detectedAllergens.map(FL.allergen).joined(separator: ", ")
            FoodLoopSpeechAccessibilityManager.announce(
                FL.t("Vision AI ตรวจพบสารก่อภูมิแพ้: \(names)", "Vision AI detected allergens: \(names)")
            )
        }
    }

    private var photoPickerHeader: some View {
        let photoButtonLabel = selectedPhotoImage == nil
            ? FL.t("เลือกรูปอาหาร", "Choose Photo")
            : FL.t("เปลี่ยนรูป", "Change Photo")
        return ZStack(alignment: .bottomTrailing) {
            if let uiImage = selectedPhotoImage {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 185)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else {
                FoodListingImageView(category: category, imagePath: nil, height: 185)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                Label(photoButtonLabel, systemImage: "camera.fill")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.65))
                    .clipShape(Capsule())
            }
            .padding(12)
        }
    }

    private func priceModeCard(mode: PriceMode, icon: String, title: String) -> some View {
        let isSelected = priceMode == mode
        return Button {
            priceMode = mode
            if mode == .free {
                originalPriceText = ""
                offerPriceText = ""
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                Text(title)
                    .font(.subheadline.bold())
            }
            .foregroundStyle(isSelected ? .white : FoodLoopColors.forest)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(isSelected ? FoodLoopColors.forest : Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isSelected ? FoodLoopColors.forest : FoodLoopColors.border, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(FoodLoopColors.inkPrimary)
    }

    private func publish() async {
        validationErrors = []
        serverError = nil

        let offerSatang: Int
        let originalSatang: Int?
        if priceMode == .free {
            offerSatang = 0
            originalSatang = nil
        } else {
            offerSatang = THBFormatter.parseBahtStringToSatang(offerPriceText) ?? 0
            originalSatang = THBFormatter.parseBahtStringToSatang(originalPriceText)
        }

        // Validate textual & time invariants BEFORE uploading image bytes to Firebase Storage
        let draftPaths = [initialTemplate?.imagePath ?? "demo/store_upload.jpg"]
        let preflightInput = CreateListingInput(
            providerId: provider.id,
            title: title,
            description: descriptionText,
            category: category,
            imagePaths: draftPaths,
            priceMode: priceMode,
            originalPriceSatang: originalSatang,
            offerPriceSatang: offerSatang,
            totalQuantity: totalQuantity,
            preparedAt: preparedAt,
            pickupStartAt: pickupStartAt,
            pickupEndAt: pickupEndAt,
            storageMethod: storageMethod,
            storageAttestation: storageAttestation,
            allergenDisclosure: allergenUnknown ? [] : Array(selectedAllergens).sorted(),
            allergenUnknown: allergenUnknown
        )

        let errs = ListingValidator.validate(preflightInput)
        if !errs.isEmpty {
            validationErrors = errs
            return
        }

        isPublishing = true
        defer { isPublishing = false }

        var imagePaths = draftPaths
        if let photoData = compressedPhotoData, let uid = session.currentUser?.id {
            do {
                let uploadedPath = try await session.dependencies.listingRepository.uploadListingPhoto(
                    ownerUid: uid,
                    jpegData: photoData
                )
                imagePaths = [uploadedPath]
            } catch {
                if !session.dependencies.isUsingLocalPilotEngine {
                    serverError = FL.t(
                        "อัปโหลดรูปภาพอาหารไม่สำเร็จ กรุณาลองใหม่อีกครั้ง (\(error.localizedDescription))",
                        "Could not upload dish photo. Please try again (\(error.localizedDescription))."
                    )
                    return
                }
            }
        }

        let input = CreateListingInput(
            providerId: provider.id,
            title: title,
            description: descriptionText,
            category: category,
            imagePaths: imagePaths,
            priceMode: priceMode,
            originalPriceSatang: originalSatang,
            offerPriceSatang: offerSatang,
            totalQuantity: totalQuantity,
            preparedAt: preparedAt,
            pickupStartAt: pickupStartAt,
            pickupEndAt: pickupEndAt,
            storageMethod: storageMethod,
            storageAttestation: storageAttestation,
            allergenDisclosure: allergenUnknown ? [] : Array(selectedAllergens).sorted(),
            allergenUnknown: allergenUnknown
        )

        do {
            _ = try await session.dependencies.publishListingUseCase.execute(input)
            MerchantTemplateStore.shared.saveTemplate(
                from: input,
                isSurpriseBag: initialTemplate?.isSurpriseBag ?? false
            )
            dismiss()
        } catch {
            serverError = FirebaseBootstrap.mapError(error).localizedDescription
        }
    }
}
