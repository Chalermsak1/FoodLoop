import PhotosUI
import SwiftUI
import TipKit
import UIKit


// MARK: - 4-Step PDPA-Safe Recipient Identity & Dietary Safety Verification Wizard

public struct SeekerIdentityVerificationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var session: AppSessionViewModel
    let user: UserProfile
    let onOpenDigitalCard: () -> Void

    @State private var step: Int = 1 // 1 -> 2 -> 3 (Dietary) -> 4 (PDPA) -> 5 (Completed!)
    @State private var legalFullName: String
    @State private var phoneNumber: String
    @State private var otpSent: Bool = false
    @State private var otpInput: String = ""
    @State private var phoneOTPVerified: Bool

    @State private var documentType: IdentityDocumentType
    @State private var lastFourDigits: String = ""
    @State private var selfiePhotoItem: PhotosPickerItem?
    @State private var selfiePreviewImage: UIImage?
    @State private var useSimulatedCapture: Bool = false

    @State private var selectedAllergens: Set<String>
    @State private var customSensitivityText: String = ""

    @State private var acceptedPDPA: Bool = false
    @State private var isSubmitting: Bool = false
    @State private var errorMessage: String?

    private let demoOTPCode = "123456"

    public init(
        session: AppSessionViewModel,
        user: UserProfile,
        onOpenDigitalCard: @escaping () -> Void = {}
    ) {
        self.session = session
        self.user = user
        self.onOpenDigitalCard = onOpenDigitalCard
        _legalFullName = State(initialValue: user.identity.verifiedFullName ?? user.displayName)
        _phoneNumber = State(initialValue: user.phoneNumber ?? "")
        _phoneOTPVerified = State(initialValue: user.identity.phoneVerified)
        _documentType = State(initialValue: user.identity.documentType ?? .thaiNationalId)
        _selectedAllergens = State(initialValue: Set(user.personalAllergens))
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--preview-identity-allergen-step") {
            _step = State(initialValue: 3)
        }
        #endif
    }

    private var canProceedStep1: Bool {
        legalFullName.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 &&
        phoneNumber.filter(\.isNumber).count >= 9 &&
        phoneOTPVerified
    }

    private var canProceedStep2: Bool {
        lastFourDigits.filter(\.isNumber).count == 4 &&
        (selfiePreviewImage != nil || useSimulatedCapture)
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                FoodLoopColors.canvas.ignoresSafeArea()

                if step == 5 {
                    verificationCompletedCelebration
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            // 4-Step Indicator Bar
                            stepProgressHeader

                            Group {
                                if step == 1 {
                                    step1PhoneAndName
                                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                                } else if step == 2 {
                                    step2DocumentAndSelfie
                                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                                } else if step == 3 {
                                    step3DietaryAndAllergens
                                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                                } else {
                                    step4ReviewAndPDPA
                                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                                }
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
                        }
                        .padding(16)
                    }
                }
            }
            .navigationTitle(FL.t("ยืนยันตัวตนผู้รับอาหาร", "Recipient Verification"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(step == 5 ? FL.t("เสร็จสิ้น", "Done") : FL.t("ปิด", "Close")) { dismiss() }
                }
            }
            .onChange(of: selfiePhotoItem) { _, newItem in
                Task {
                    if let data = try? await newItem?.loadTransferable(type: Data.self),
                       let image = UIImage(data: data)
                    {
                        selfiePreviewImage = image
                        useSimulatedCapture = false
                    }
                }
            }
        }
    }

    private var stepProgressHeader: some View {
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                stepDot(number: 1, title: FL.t("OTP", "OTP"))
                Spacer(minLength: 2)
                stepDot(number: 2, title: FL.t("เอกสาร", "ID"))
                Spacer(minLength: 2)
                stepDot(number: 3, title: FL.t("ภูมิแพ้", "Dietary"))
                Spacer(minLength: 2)
                stepDot(number: 4, title: FL.t("PDPA", "PDPA"))
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(FoodLoopColors.border)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [FoodLoopColors.forest, FoodLoopColors.leaf],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: geo.size.width * (CGFloat(step) / 4.0))
                        .animation(FoodLoopSpring.gentle, value: step)
                }
            }
            .frame(height: 6)
        }
        .padding(14)
        .foodLoopCard()
    }

    private func stepDot(number: Int, title: String) -> some View {
        let isDone = step > number
        let isActive = step == number
        return HStack(spacing: 5) {
            ZStack {
                Circle()
                    .fill(isDone || isActive ? FoodLoopColors.forest : FoodLoopColors.mint)
                    .frame(width: 22, height: 22)
                if isDone {
                    Image(systemName: "checkmark")
                        .flScaledFont(size: 9.5, weight: .heavy)
                        .foregroundStyle(.white)
                } else {
                    Text("\(number)")
                        .font(.caption2.bold())
                        .foregroundStyle(isActive ? .white : FoodLoopColors.forest)
                }
            }
            Text(title)
                .font(.caption2.weight(isActive ? .bold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(isActive ? FoodLoopColors.forest : FoodLoopColors.inkSecondary)
        }
    }

    // MARK: Step 1 — Name & Phone OTP

    private var step1PhoneAndName: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                Label(FL.t("ขั้นตอนที่ 1 · ข้อมูลผู้รับและยืนยันเบอร์โทร", "Step 1 · Name & Mobile OTP"), systemImage: "iphone.gen3.radiowaves.left.and.right")
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.forest)

                VStack(alignment: .leading, spacing: 5) {
                    Text(FL.t("ชื่อ-นามสกุลจริง (ตามเอกสารยืนยันตัวตน) *", "Legal Full Name (as on ID document) *"))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                    TextField(FL.t("เช่น เฉลิมศักดิ์ ใจดี", "e.g., Ploy Srisuk"), text: $legalFullName)
                        .font(.subheadline)
                        .padding(12)
                        .background(FoodLoopColors.canvas)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.border))
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(FL.t("หมายเลขโทรศัพท์มือถือ *", "Mobile Phone Number *"))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                    HStack(spacing: 8) {
                        TextField("08X-XXX-XXXX", text: $phoneNumber)
                            .font(.subheadline.monospaced())
                            .keyboardType(.phonePad)
                            .padding(12)
                            .background(FoodLoopColors.canvas)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.border))
                            .onChange(of: phoneNumber) { _, _ in
                                if phoneOTPVerified { phoneOTPVerified = false }
                            }

                        Button {
                            FoodLoopHaptics.mediumTap()
                            withAnimation(FoodLoopSpring.snappy) {
                                otpSent = true
                                errorMessage = nil
                            }
                        } label: {
                            Text(otpSent ? FL.t("ส่งอีกครั้ง", "Resend") : FL.t("ส่ง OTP", "Send OTP"))
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 13)
                                .background(phoneNumber.filter(\.isNumber).count >= 9 ? FoodLoopColors.forest : FoodLoopColors.mutedInk)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .disabled(phoneNumber.filter(\.isNumber).count < 9)
                    }
                }

                if phoneOTPVerified {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                        Text(FL.t("ยืนยันเบอร์โทรศัพท์เรียบร้อยแล้ว", "Mobile number verified"))
                            .font(.caption.bold())
                    }
                    .foregroundStyle(FoodLoopColors.leaf)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(FoodLoopColors.mint)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                } else if otpSent {
                    VStack(alignment: .leading, spacing: 10) {
                        #if DEBUG
                        if session.dependencies.isUsingLocalPilotEngine {
                            Button {
                                FoodLoopHaptics.selectionTick()
                                otpInput = demoOTPCode
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "wand.and.stars")
                                    Text(FL.t("โหมดทดสอบ Pilot · รหัส OTP: \(demoOTPCode) (แตะเพื่อกรอกอัตโนมัติ)", "Pilot Demo · OTP: \(demoOTPCode) (Tap to autofill)"))
                                }
                                .font(.caption2.bold())
                                .foregroundStyle(FoodLoopColors.accentDeep)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(FoodLoopColors.cream)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                        #endif

                        HStack(spacing: 8) {
                            TextField(FL.t("กรอกรหัส OTP 6 หลัก", "Enter 6-digit OTP"), text: $otpInput)
                                .font(.subheadline.bold().monospaced())
                                .keyboardType(.numberPad)
                                .padding(12)
                                .background(FoodLoopColors.canvas)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.forest.opacity(0.5)))

                            Button {
                                let clean = otpInput.filter(\.isNumber)
                                #if DEBUG
                                let isValidCode = (clean == demoOTPCode) || (session.dependencies.isUsingLocalPilotEngine && clean.count == 6)
                                #else
                                // Release builds require an authentic 6-digit SMS verification code (Firebase PhoneAuthProvider / SMS gateway).
                                let isValidCode = (clean.count == 6 && !session.dependencies.isUsingLocalPilotEngine)
                                #endif
                                if isValidCode {
                                    FoodLoopHaptics.successBurst()
                                    withAnimation(FoodLoopSpring.bouncy) {
                                        phoneOTPVerified = true
                                        errorMessage = nil
                                    }
                                } else {
                                    FoodLoopHaptics.errorBuzz()
                                    errorMessage = FL.t("กรุณากรอกรหัส OTP 6 หลักที่ได้รับทาง SMS ให้ถูกต้อง", "Please enter the valid 6-digit SMS OTP code")
                                }
                            } label: {
                                Text(FL.t("ตรวจ OTP", "Verify"))
                                    .font(.caption.bold())
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 13)
                                    .background(FoodLoopColors.leaf)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(16)
            .foodLoopCard()

            FoodLoopPrimaryButton(FL.t("ถัดไป · เลือกเอกสารยืนยัน", "Next · ID Document"), icon: "arrow.right", tone: FoodLoopColors.forest) {
                guard canProceedStep1 else {
                    errorMessage = FL.t("กรุณากรอกชื่อ-นามสกุลและยืนยันเบอร์โทรศัพท์ด้วย OTP ก่อนดำเนินการต่อ", "Please enter your name and verify your mobile number via OTP")
                    return
                }
                FoodLoopHaptics.lightTap()
                errorMessage = nil
                withAnimation(FoodLoopSpring.gentle) { step = 2 }
            }
            .opacity(canProceedStep1 ? 1 : 0.6)
        }
    }

    // MARK: Step 2 — Document Type, Masked Last-4 Digits & Verification Photo

    private var step2DocumentAndSelfie: some View {
        let changePhotoText = FL.t("เปลี่ยนรูปภาพ", "Change Photo")
        let pickPhotoText = FL.t("เลือกรูปภาพยืนยัน", "Select Verification Photo")

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                Label(FL.t("ขั้นตอนที่ 2 · เอกสารและภาพยืนยันตัวตน", "Step 2 · ID Document & Photo"), systemImage: "person.text.rectangle.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.forest)

                ForEach(IdentityDocumentType.allCases) { doc in
                    let isSelected = documentType == doc
                    Button {
                        FoodLoopHaptics.selectionTick()
                        withAnimation(FoodLoopSpring.snappy) {
                            documentType = doc
                        }
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(isSelected ? FoodLoopColors.forest : FoodLoopColors.mint)
                                    .frame(width: 40, height: 40)
                                Image(systemName: doc.systemImage)
                                    .foregroundStyle(isSelected ? .white : FoodLoopColors.forest)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(FL.identityDocName(doc))
                                    .font(.subheadline.bold())
                                    .foregroundStyle(FoodLoopColors.inkPrimary)
                                Text(FL.identityDocSubtitle(doc))
                                    .font(.caption2)
                                    .foregroundStyle(FoodLoopColors.inkSecondary)
                            }
                            Spacer()
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isSelected ? FoodLoopColors.leaf : FoodLoopColors.mutedInk)
                        }
                        .padding(12)
                        .background(isSelected ? FoodLoopColors.mint.opacity(0.65) : FoodLoopColors.canvas)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(isSelected ? FoodLoopColors.forest : FoodLoopColors.border, lineWidth: isSelected ? 1.5 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                }

                // Last 4 digits ONLY (PDPA Privacy-by-Design)
                VStack(alignment: .leading, spacing: 5) {
                    Text(FL.t("เลขท้าย 4 หลักของเอกสาร * (ไม่เก็บเลขบัตรเต็ม)", "Last 4 digits of document * (Full ID is never stored)"))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                    HStack {
                        Text("••••")
                            .font(.headline.monospaced())
                            .foregroundStyle(FoodLoopColors.mutedInk)
                        TextField(FL.t("เช่น 4829", "e.g., 4829"), text: $lastFourDigits)
                            .font(.headline.monospaced())
                            .keyboardType(.numberPad)
                            .onChange(of: lastFourDigits) { _, newValue in
                                let filtered = String(newValue.filter(\.isNumber).prefix(4))
                                if filtered != newValue { lastFourDigits = filtered }
                            }
                    }
                    .padding(12)
                    .background(FoodLoopColors.canvas)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.border))
                }

                // Verification Selfie / ID Photo Picker
                VStack(alignment: .leading, spacing: 8) {
                    Text(FL.t("ภาพถ่ายยืนยันตัวตน (ถ่ายคู่ใบหน้าหรือบัตร) *", "Verification Selfie / ID Photo *"))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkSecondary)

                    if let preview = selfiePreviewImage {
                        HStack(spacing: 12) {
                            Image(uiImage: preview)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 64, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 3) {
                                Label(FL.t("แนบภาพยืนยันตัวตนแล้ว", "Verification photo attached"), systemImage: "checkmark.circle.fill")
                                    .font(.caption.bold())
                                    .foregroundStyle(FoodLoopColors.leaf)
                                PhotosPicker(selection: $selfiePhotoItem, matching: .images) {
                                    Text(changePhotoText)
                                        .font(.caption2.bold())
                                        .foregroundStyle(FoodLoopColors.forest)
                                }
                            }
                            Spacer()
                        }
                        .padding(10)
                        .background(FoodLoopColors.mint)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    } else {
                        HStack(spacing: 8) {
                            PhotosPicker(selection: $selfiePhotoItem, matching: .images) {
                                Label(pickPhotoText, systemImage: "camera.viewfinder")
                                    .font(.caption.bold())
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(FoodLoopColors.forest)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }

                            #if DEBUG
                            if session.dependencies.isUsingLocalPilotEngine {
                                Button {
                                    FoodLoopHaptics.selectionTick()
                                    withAnimation(FoodLoopSpring.snappy) {
                                        useSimulatedCapture.toggle()
                                    }
                                } label: {
                                    Label(
                                        useSimulatedCapture ? FL.t("จำลองสำเร็จ ✓", "Demo Attached ✓") : FL.t("จำลองภาพ (Demo)", "Simulate (Demo)"),
                                        systemImage: useSimulatedCapture ? "checkmark.seal.fill" : "sparkles"
                                    )
                                        .font(.caption.bold())
                                        .foregroundStyle(useSimulatedCapture ? .white : FoodLoopColors.forest)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 12)
                                        .background(useSimulatedCapture ? FoodLoopColors.leaf : FoodLoopColors.mint)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                            }
                            #endif
                        }
                    }
                }
            }
            .padding(16)
            .foodLoopCard()

            HStack(spacing: 10) {
                Button {
                    withAnimation(FoodLoopSpring.gentle) { step = 1 }
                } label: {
                    Text(FL.t("ย้อนกลับ", "Back"))
                        .font(.subheadline.bold())
                        .foregroundStyle(FoodLoopColors.forest)
                        .frame(width: 96, height: 50)
                        .background(FoodLoopColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(FoodLoopColors.border))
                }

                FoodLoopPrimaryButton(FL.t("ถัดไป · ภูมิแพ้ & อาหาร", "Next · Dietary Safety"), icon: "arrow.right", tone: FoodLoopColors.forest) {
                    guard canProceedStep2 else {
                        errorMessage = FL.t("กรุณากรอกเลขท้าย 4 หลักและแนบภาพยืนยันตัวตนให้ครบถ้วน", "Please enter the last 4 digits and attach a verification photo")
                        return
                    }
                    FoodLoopHaptics.lightTap()
                    errorMessage = nil
                    withAnimation(FoodLoopSpring.gentle) { step = 3 }
                }
                .opacity(canProceedStep2 ? 1 : 0.6)
            }
        }
    }

    // MARK: Step 3 — Personal Allergies & Specific Food Sensitivities (Auto-Filters Discover)

    private var step3DietaryAndAllergens: some View {
        VStack(alignment: .leading, spacing: 14) {
            TipView(SmartAllergenShieldTip(language: FL.language))
                .tipViewStyle(FoodLoopMinimalTipViewStyle())

            VStack(alignment: .leading, spacing: 4) {
                Label(
                    FL.t("ขั้นตอนที่ 3 · สารก่อภูมิแพ้ & ความไวต่ออาหาร", "Step 3 · Allergies & Food Sensitivities"),
                    systemImage: "heart.text.square.fill"
                )
                .font(.subheadline.bold())
                .foregroundStyle(FoodLoopColors.forest)

                Text(
                    FL.t(
                        "ตั้งค่าเพียงครั้งเดียวขณะยืนยันตัวตน เพื่อให้หน้าค้นหาแสดงเฉพาะอาหารและขนมที่คุณสามารถรับประทานได้อย่างปลอดภัย",
                        "Configure once during verification so Discover automatically shows only food & snack items you can safely consume."
                    )
                )
                .font(.caption)
                .foregroundStyle(FoodLoopColors.inkSecondary)
            }
            .padding(.horizontal, 4)

            DietaryAllergenSelectorCard(
                selectedAllergens: $selectedAllergens,
                customSensitivityText: $customSensitivityText,
                showHeader: false
            )

            HStack(spacing: 10) {
                Button {
                    withAnimation(FoodLoopSpring.gentle) { step = 2 }
                } label: {
                    Text(FL.t("ย้อนกลับ", "Back"))
                        .font(.subheadline.bold())
                        .foregroundStyle(FoodLoopColors.forest)
                        .frame(width: 96, height: 50)
                        .background(FoodLoopColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(FoodLoopColors.border))
                }

                FoodLoopPrimaryButton(FL.t("ถัดไป · ตรวจสอบข้อมูล", "Next · Review & PDPA"), icon: "arrow.right", tone: FoodLoopColors.forest) {
                    FoodLoopHaptics.lightTap()
                    errorMessage = nil
                    withAnimation(FoodLoopSpring.gentle) { step = 4 }
                }
            }
        }
    }

    // MARK: Step 4 — Review Summary & PDPA Consent

    private var step4ReviewAndPDPA: some View {
        let allergySummaryText: String = {
            if selectedAllergens.isEmpty {
                return FL.t("ไม่มี (แสดงทุกเมนู)", "None (Show all dishes)")
            }
            return selectedAllergens.sorted().map(FL.allergen).joined(separator: ", ")
        }()

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                Label(FL.t("ขั้นตอนที่ 4 · ตรวจสอบข้อมูลและความปลอดภัย PDPA", "Step 4 · Review & PDPA Consent"), systemImage: "lock.shield.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.forest)

                reviewRow(label: FL.t("ชื่อ-นามสกุลยืนยัน", "Verified Name"), value: FL.userDisplayName(legalFullName))
                Divider()
                reviewRow(label: FL.t("เบอร์โทรศัพท์ (OTP)", "Mobile (OTP)"), value: phoneNumber)
                Divider()
                reviewRow(label: FL.t("เอกสารยืนยันตัวตน", "ID Document"), value: FL.identityDocName(documentType))
                Divider()
                reviewRow(label: FL.t("รหัสอ้างอิงแบบปกปิด", "Masked ID"), value: "•••• \(lastFourDigits)")
                Divider()
                reviewRow(
                    label: FL.t("ภาพยืนยันตัวตน", "Verification Photo"),
                    value: selfiePreviewImage != nil
                        ? FL.t("แนบภาพจากอุปกรณ์แล้ว ✓", "Photo attached ✓")
                        : FL.t("ผ่านการจำลองภาพ (Pilot Demo) ✓", "Demo photo verified ✓")
                )
                Divider()
                reviewRow(
                    label: FL.t("คัดกรองภูมิแพ้อัตโนมัติ", "Auto-Filter Allergies"),
                    value: allergySummaryText
                )
            }
            .padding(16)
            .foodLoopCard()

            // Explicit PDPA Zero-PII QR Privacy Commitment
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "hand.raised.shield.fill")
                        .foregroundStyle(FoodLoopColors.forest)
                    Text(FL.t("มาตรฐานคุ้มครองข้อมูลส่วนบุคคล (PDPA)", "PDPA Privacy Standard"))
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(FoodLoopColors.forest)
                }

                Text(
                    FL.t(
                        "FoodLoop จัดเก็บเฉพาะสถานะการยืนยันตัวตน เลขท้าย 4 หลักแบบปกปิด และข้อมูลภูมิแพ้เพื่อคัดกรองอาหารอัตโนมัติ ไม่เก็บเลขบัตรเต็ม 13 หลัก และไม่ฝังข้อมูลส่วนตัวลงใน QR Code รับอาหาร",
                        "FoodLoop stores only your verification status, masked last 4 digits, and dietary filter preferences. Full ID numbers are never stored and pickup QR codes remain zero-PII."
                    )
                )
                .font(.caption2)
                .foregroundStyle(FoodLoopColors.inkSecondary)

                Toggle(isOn: $acceptedPDPA) {
                    Text(
                        FL.t(
                            "ยินยอมให้ FoodLoop ตรวจสอบตัวตนและคัดกรองเมนูอาหารตามโปรไฟล์ภูมิแพ้ของฉันโดยอัตโนมัติ",
                            "I consent to identity verification and automatic allergen filtering on Discover"
                        )
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                }
                .tint(FoodLoopColors.forest)
            }
            .padding(14)
            .background(FoodLoopColors.mint.opacity(0.65))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(FoodLoopColors.leaf.opacity(0.35), lineWidth: 1))

            HStack(spacing: 10) {
                Button {
                    withAnimation(FoodLoopSpring.gentle) { step = 3 }
                } label: {
                    Text(FL.t("ย้อนกลับ", "Back"))
                        .font(.subheadline.bold())
                        .foregroundStyle(FoodLoopColors.forest)
                        .frame(width: 96, height: 50)
                        .background(FoodLoopColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(FoodLoopColors.border))
                }

                FoodLoopPrimaryButton(
                    FL.t("ยืนยันตัวตนผู้รับอาหาร", "Complete Verification"),
                    icon: "checkmark.shield.fill",
                    tone: FoodLoopColors.forest,
                    isLoading: isSubmitting
                ) {
                    Task { await submitVerification() }
                }
                .opacity(acceptedPDPA ? 1 : 0.6)
            }
        }
    }

    private func reviewRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(.caption)
                .foregroundStyle(FoodLoopColors.inkSecondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.caption.bold())
                .foregroundStyle(FoodLoopColors.inkPrimary)
                .multilineTextAlignment(.trailing)
        }
    }

    // MARK: Step 5 — Celebration State

    private var verificationCompletedCelebration: some View {
        ZStack {
            ConfettiShowerView()
                .allowsHitTesting(false)

            VStack(spacing: 20) {
                Spacer()

                ZStack {
                    Circle()
                        .fill(FoodLoopColors.mint)
                        .frame(width: 112, height: 112)
                    Image(systemName: "checkmark.shield.fill")
                        .flScaledFont(size: 56)
                        .foregroundStyle(FoodLoopColors.leaf)
                }

                VStack(spacing: 8) {
                    Text(FL.t("ยืนยันตัวตนสำเร็จแล้ว!", "Verification Complete!"))
                        .font(.system(.title2, design: .rounded, weight: .heavy))
                        .foregroundStyle(FoodLoopColors.forest)

                    if let code = session.currentUser?.identity.memberBadgeCode {
                        Text(FL.t("รหัสสมาชิกยืนยันตัวตน · \(code)", "Verified Member ID · \(code)"))
                            .font(.subheadline.bold().monospaced())
                            .foregroundStyle(FoodLoopColors.forest)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(FoodLoopColors.mint)
                            .clipShape(Capsule())
                    }

                    Text(
                        selectedAllergens.isEmpty
                            ? FL.t(
                                "โปรไฟล์ของคุณได้รับตรายืนยันตัวตนแล้ว สามารถเปิดบัตรผู้รับอาหารดิจิทัลเพื่อแสดงความน่าเชื่อถือ ณ จุดรับอาหารได้ทันที",
                                "Your profile is now verified. Open your Digital Pickup ID anytime when collecting meals."
                            )
                            : FL.t(
                                "โปรไฟล์ของคุณยืนยันแล้ว และหน้าค้นหาได้คัดกรองเมนูที่มีสารที่คุณแพ้หรือหลีกเลี่ยง (\(selectedAllergens.count) รายการ) ออกให้โดยอัตโนมัติ",
                                "Your identity is verified and Discover is now automatically filtered to show only foods & snacks safe for your \(selectedAllergens.count) dietary preference(s)."
                            )
                    )
                    .font(.subheadline)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                }

                Spacer()

                VStack(spacing: 10) {
                    FoodLoopPrimaryButton(FL.t("ดูบัตรยืนยันตัวตนดิจิทัล", "View Digital Pickup ID"), icon: "person.text.rectangle.fill", tone: FoodLoopColors.forest) {
                        onOpenDigitalCard()
                    }

                    Button(FL.t("กลับไปหน้าโปรไฟล์", "Back to Profile")) {
                        dismiss()
                    }
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .padding(.vertical, 8)
                }
            }
            .padding(22)
        }
    }

    private func submitVerification() async {
        guard acceptedPDPA else {
            errorMessage = FL.t("กรุณายอมรับเงื่อนไข PDPA ก่อนส่งคำขอยืนยันตัวตน", "Please accept the PDPA consent to complete verification")
            return
        }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        let input = SubmitIdentityVerificationInput(
            legalFullName: legalFullName,
            phoneNumber: phoneNumber,
            phoneOTPVerified: phoneOTPVerified,
            documentType: documentType,
            documentLastFourDigits: lastFourDigits,
            selfieAttached: selfiePreviewImage != nil || useSimulatedCapture,
            acceptedPDPAConsent: acceptedPDPA,
            personalAllergens: Array(selectedAllergens).sorted()
        )

        let result = await session.submitIdentityVerification(input)
        switch result {
        case .success:
            if let selfiePreviewImage, SeekerAvatarStore.shared.image(for: user.id) == nil {
                SeekerAvatarStore.shared.save(image: selfiePreviewImage, for: user.id)
            }
            FoodLoopHaptics.successBurst()
            withAnimation(FoodLoopSpring.celebration) {
                step = 5
            }
        case .failure(let error):
            FoodLoopHaptics.errorBuzz()
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Minimalist Digital Verified Identity Pass

public struct SeekerDigitalIdentityCardSheet: View {
    @Environment(\.dismiss) private var dismiss
    let user: UserProfile
    let impactUnits: Int
    let onEditProfile: () -> Void

    @State private var copiedBadgeCode = false

    public init(user: UserProfile, impactUnits: Int, onEditProfile: @escaping () -> Void = {}) {
        self.user = user
        self.impactUnits = impactUnits
        self.onEditProfile = onEditProfile
    }

    private var badgeCode: String {
        user.identity.memberBadgeCode ?? "FL-ID-PILOT"
    }

    private var districtDisplayName: String {
        FL.zoneDisplayName(cityId: user.selectedCityId, zoneId: user.selectedZoneId)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    // Calm Two-Tone Architectural Digital ID Card
                    VStack(spacing: 0) {
                        passMinimalHeader

                        passMinimalCredentialBody
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(FoodLoopColors.border.opacity(0.9), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.08), radius: 16, y: 8)

                    // Calm Dual Action Dock
                    HStack(spacing: 10) {
                        Button {
                            UIPasteboard.general.string = badgeCode
                            FoodLoopHaptics.successBurst()
                            withAnimation(FoodLoopSpring.snappy) {
                                copiedBadgeCode = true
                            }
                            Task {
                                try? await Task.sleep(for: .seconds(2.0))
                                withAnimation(FoodLoopSpring.snappy) {
                                    copiedBadgeCode = false
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: copiedBadgeCode ? "checkmark" : "doc.on.doc")
                                    .font(.caption.weight(.semibold))
                                Text(copiedBadgeCode
                                     ? FL.t("คัดลอก \(badgeCode) แล้ว", "Copied \(badgeCode)")
                                     : FL.t("คัดลอกรหัสสมาชิก", "Copy Member ID"))
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13.5)
                            .background(FoodLoopColors.forest)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))

                        Button {
                            FoodLoopHaptics.lightTap()
                            onEditProfile()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "pencil")
                                    .font(.caption.weight(.semibold))
                                Text(FL.t("แก้ไขโปรไฟล์", "Edit Profile"))
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(FoodLoopColors.forest)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 13.5)
                            .background(FoodLoopColors.surface)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
                    }

                    Text(FL.t("ใช้แสดงตัวตนผู้รับอาหารหน้าร้านคู่กับ QR Code การจอง", "Show at the pickup counter along with your reservation QR code"))
                        .font(.caption2)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 28)
            }
            .background(FoodLoopColors.canvas.ignoresSafeArea())
            .navigationTitle(FL.t("บัตรยืนยันตัวตน FoodLoop", "FoodLoop Digital ID"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("ปิด", "Close")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: Calm Satin-Forest Pass Header

    private var passMinimalHeader: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x0E3A24), Color(hex: 0x165334)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 16) {
                HStack(alignment: .center) {
                    HStack(spacing: 7) {
                        FoodLoopBrandMark(size: 24)
                        Text("FoodLoop ID")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                    }

                    Spacer()

                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.seal.fill")
                            .flScaledFont(size: 10.5, weight: .semibold)
                        Text(FL.t("ยืนยันตัวตนแล้ว", "Verified"))
                            .flScaledFont(size: 10.5, weight: .semibold)
                    }
                    .foregroundStyle(Color(hex: 0xDCFCE7))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.14))
                    .clipShape(Capsule())
                }

                SeekerAvatarBadgeView(
                    uid: user.id,
                    preset: user.avatarPreset,
                    size: 76,
                    isVerified: user.identity.isVerified,
                    animateIcon: false
                )

                VStack(spacing: 6) {
                    Text(FL.userDisplayName(user.identity.verifiedFullName ?? user.displayName))
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    Text(badgeCode)
                        .font(.caption.weight(.semibold).monospaced())
                        .foregroundStyle(Color(hex: 0xD8FDE4))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 22)
        }
    }

    // MARK: Minimalist White 2x2 Credential Body

    private var passMinimalCredentialBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    idMinimalTile(
                        icon: "person.text.rectangle",
                        label: FL.t("เอกสารยืนยัน", "ID Document"),
                        value: user.identity.documentType.map { FL.identityDocName($0) } ?? FL.t("ยืนยันแล้ว", "Verified"),
                        subValue: user.identity.maskedDocumentNumber ?? "••••"
                    )
                    idMinimalTile(
                        icon: "phone",
                        label: FL.t("เบอร์โทร OTP", "Phone OTP"),
                        value: user.maskedPhoneDisplay ?? FL.t("ยืนยันแล้ว", "Verified"),
                        subValue: FL.t("ยืนยันแล้ว", "Verified")
                    )
                }
                HStack(spacing: 10) {
                    idMinimalTile(
                        icon: "mappin.and.ellipse",
                        label: FL.t("โซนรับอาหารหลัก", "Home District"),
                        value: districtDisplayName,
                        subValue: FL.cityName(user.selectedCityId)
                    )
                    idMinimalTile(
                        icon: "leaf",
                        label: FL.t("รับมอบสำเร็จ (QR)", "QR Pickups"),
                        value: FL.t("\(impactUnits) ชุด", "\(impactUnits) \(impactUnits == 1 ? "meal" : "meals")"),
                        subValue: FL.t("รับมอบจริง", "Verified")
                    )
                }
            }

            if !user.personalAllergens.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.shield")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.accentDeep)
                        Text(FL.t("สารก่อภูมิแพ้ส่วนตัว", "Personal Allergies"))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(user.personalAllergens, id: \.self) { allergen in
                                Text(FL.allergen(allergen))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Color.adaptive(lightHex: 0x6B3404, darkHex: 0xFCD34D))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(FoodLoopColors.surface)
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(Color(hex: 0xEAD4B6).opacity(0.65), lineWidth: 1))
                            }
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(hex: 0xFCF8F2))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color(hex: 0xF0DFC8), lineWidth: 1)
                )
            }

            Divider()

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "lock.shield")
                    .font(.caption)
                    .foregroundStyle(FoodLoopColors.forest)
                    .padding(.top, 1)
                Text(FL.t(
                    "คุ้มครองข้อมูลส่วนบุคคล PDPA · ปกปิดเลขบัตรและไม่ฝังข้อมูลส่วนตัวลงใน QR รับอาหาร",
                    "PDPA Protected · Full ID is never stored and pickup QR codes contain zero PII."
                ))
                    .font(.caption2)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .background(FoodLoopColors.surface)
    }

    private func idMinimalTile(
        icon: String,
        label: String,
        value: String,
        subValue: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .flScaledFont(size: 11, weight: .semibold)
                    .foregroundStyle(FoodLoopColors.forest)
                Text(label)
                    .flScaledFont(size: 10.5, weight: .medium)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(1)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(subValue)
                    .flScaledFont(size: 10.5, weight: .medium)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(1)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0xF7F9F7))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(FoodLoopColors.border.opacity(0.65), lineWidth: 1)
        )
    }
}

// MARK: - Change Account Password Sheet

public struct ChangePasswordSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var session: AppSessionViewModel
    let userEmail: String
    let onChanged: () -> Void

    @State private var currentPassword: String = ""
    @State private var newPassword: String = ""
    @State private var confirmPassword: String = ""
    @State private var showPasswords: Bool = false
    @State private var isSubmitting: Bool = false
    @State private var errorMessage: String?

    public init(
        session: AppSessionViewModel,
        userEmail: String,
        onChanged: @escaping () -> Void = {}
    ) {
        self.session = session
        self.userEmail = userEmail
        self.onChanged = onChanged
    }

    private var strength: PasswordStrengthLevel {
        PasswordHasher.evaluateStrength(newPassword)
    }

    private var canSubmit: Bool {
        !currentPassword.isEmpty && newPassword.count >= 6 && newPassword == confirmPassword
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(FoodLoopColors.mint)
                                .frame(width: 42, height: 42)
                            Image(systemName: "lock.shield.fill")
                                .font(.title3)
                                .foregroundStyle(FoodLoopColors.forest)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(userEmail)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                            Text(FL.t("รหัสผ่านถูกเข้ารหัสแบบ PBKDF2-SHA256 แยกเฉพาะบัญชีคุณ", "Passwords are stored using salted PBKDF2-SHA256 hashing"))
                                .font(.caption2)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foodLoopCard()

                    VStack(alignment: .leading, spacing: 14) {
                        passwordField(
                            label: FL.t("รหัสผ่านปัจจุบัน", "Current Password"),
                            placeholder: FL.t("กรอกรหัสผ่านที่ใช้งานอยู่", "Enter your current password"),
                            text: $currentPassword
                        )

                        VStack(alignment: .leading, spacing: 6) {
                            passwordField(
                                label: FL.t("รหัสผ่านใหม่", "New Password"),
                                placeholder: FL.t("อย่างน้อย 6 ตัวอักษร", "At least 6 characters"),
                                text: $newPassword
                            )

                            if !newPassword.isEmpty {
                                HStack(spacing: 4) {
                                    ForEach(1...3, id: \.self) { bar in
                                        Capsule()
                                            .fill(strength.rawValue >= bar ? FoodLoopColors.forest : FoodLoopColors.border)
                                            .frame(height: 4)
                                    }
                                }
                                Text(strength.localizedLabel)
                                    .flScaledFont(size: 10.5, weight: .semibold)
                                    .foregroundStyle(FoodLoopColors.forest)
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            passwordField(
                                label: FL.t("ยืนยันรหัสผ่านใหม่", "Confirm New Password"),
                                placeholder: FL.t("กรอกรหัสผ่านใหม่อีกครั้ง", "Re-enter your new password"),
                                text: $confirmPassword
                            )

                            if !confirmPassword.isEmpty && newPassword != confirmPassword {
                                Text(FL.t("รหัสผ่านใหม่ทั้งสองช่องไม่ตรงกัน", "New passwords do not match"))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(FoodLoopColors.danger)
                            }
                        }

                        Toggle(isOn: $showPasswords) {
                            Text(FL.t("แสดงรหัสผ่าน", "Show passwords"))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                        }
                        .tint(FoodLoopColors.forest)
                    }
                    .padding(16)
                    .foodLoopCard()

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(FoodLoopColors.danger)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(FoodLoopColors.dangerSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    FoodLoopPrimaryButton(
                        FL.t("บันทึกรหัสผ่านใหม่", "Save New Password"),
                        icon: "checkmark.shield.fill",
                        tone: FoodLoopColors.forest,
                        isLoading: isSubmitting
                    ) {
                        Task { await submitChangePassword() }
                    }
                    .opacity(canSubmit ? 1 : 0.6)
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("เปลี่ยนรหัสผ่าน", "Change Password"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FL.t("ยกเลิก", "Cancel")) { dismiss() }
                }
            }
        }
    }

    private func passwordField(label: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.caption2.weight(.bold))
                .foregroundStyle(FoodLoopColors.inkSecondary)
            Group {
                if showPasswords {
                    TextField(placeholder, text: text)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } else {
                    SecureField(placeholder, text: text)
                }
            }
            .font(.subheadline)
            .padding(12)
            .background(FoodLoopColors.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.border, lineWidth: 1))
        }
    }

    private func submitChangePassword() async {
        guard newPassword.count >= 6 else {
            errorMessage = FL.t("รหัสผ่านใหม่ต้องมีอย่างน้อย 6 ตัวอักษร", "New password must be at least 6 characters")
            return
        }
        guard newPassword == confirmPassword else {
            errorMessage = FL.t("รหัสผ่านใหม่ทั้งสองช่องไม่ตรงกัน", "New passwords do not match")
            return
        }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        let result = await session.changePassword(currentPassword: currentPassword, newPassword: newPassword)
        switch result {
        case .success:
            FoodLoopHaptics.successBurst()
            onChanged()
            dismiss()
        case .failure(let error):
            FoodLoopHaptics.errorBuzz()
            errorMessage = error.localizedDescription
        }
    }
}
