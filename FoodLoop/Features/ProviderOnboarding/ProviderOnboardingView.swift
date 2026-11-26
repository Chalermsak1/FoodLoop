import SwiftUI

/// Provider onboarding application form (PROV-01).
public struct ProviderApplicationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var session: AppSessionViewModel

    @State private var storeName = ""
    @State private var contactName = ""
    @State private var phone = ""
    @State private var selectedZoneId = "pathumwan"
    @State private var showDistrictPicker = false
    @State private var pickupAddress = ""
    @State private var pickupInstructions = FoodLoopLanguageManager.currentLanguageThreadSafe == .english
        ? "Show pickup QR code at the front counter"
        : "แสดง QR Code ที่เคาน์เตอร์หน้าร้าน"
    @State private var openingHours = FoodLoopLanguageManager.currentLanguageThreadSafe == .english
        ? "10:00 – 20:00"
        : "10:00 – 20:00 น."
    @State private var acceptedFoodSafetySOP = false
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    public var body: some View {
        NavigationStack {
            Form {
                Section(FL.t("ข้อมูลร้านค้าและผู้ดูแล", "Store & Contact Details")) {
                    TextField(FL.t("ชื่อร้านอาหาร / คาเฟ่ *", "Restaurant / Café Name *"), text: $storeName)
                    TextField(FL.t("ชื่อผู้ติดต่อหลัก *", "Primary Contact Name *"), text: $contactName)
                    TextField(FL.t("เบอร์โทรศัพท์ร้าน *", "Store Phone Number *"), text: $phone)
                        .keyboardType(.phonePad)
                }

                Section(FL.t("พื้นที่และจุดรับอาหาร (กรุงเทพมหานคร ครบ 50 เขต)", "Location & Pickup Point (All 50 Bangkok Districts)")) {
                    Button {
                        showDistrictPicker = true
                    } label: {
                        HStack {
                            Text(FL.t("เขตพื้นที่", "District"))
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                            Spacer()
                            Text(FL.zoneDisplayName(cityId: "bangkok", zoneId: selectedZoneId))
                                .foregroundStyle(FoodLoopColors.forest)
                                .fontWeight(.semibold)
                            Image(systemName: "chevron.right")
                                .font(.caption2.bold())
                                .foregroundStyle(FoodLoopColors.mutedInk)
                        }
                    }
                    .sheet(isPresented: $showDistrictPicker) {
                        BangkokDistrictPickerSheet(
                            title: FL.t("เลือกเขตร้านค้า (50 เขต กทม.)", "Select Store District (Bangkok)"),
                            allowAllDistricts: false,
                            selectedZoneId: selectedZoneId
                        ) { chosen in
                            if let chosen { selectedZoneId = chosen.id }
                        }
                    }
                    TextField(FL.t("ที่อยู่จุดรับอาหารหน้าร้าน *", "Pickup Counter Address *"), text: $pickupAddress)
                    TextField(FL.t("คำแนะนำจุดรับอาหาร", "Pickup Instructions"), text: $pickupInstructions)
                    TextField(FL.t("เวลาเปิด-ปิด", "Opening Hours"), text: $openingHours)
                }

                Section(FL.t("เงื่อนไขสุขลักษณะอาหาร (Pilot SOP)", "Food Safety Standards (Pilot SOP)")) {
                    Toggle(isOn: $acceptedFoodSafetySOP) {
                        Text(FL.t(
                            "ยืนยันว่าอาหารที่ลงประกาศปรุงและจัดเก็บโดยร้านค้าเอง ไม่ใช่อาหารเหลือจากจานลูกค้า และยินดีให้ผู้ดูแลระบบตรวจสอบข้อมูลร้านก่อนอนุมัติ",
                            "I confirm all listed food is prepared and stored by our store, never plate leftovers, and agree to admin verification before approval."
                        ))
                            .font(.caption)
                    }
                    .tint(FoodLoopColors.forest)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(FoodLoopColors.danger)
                    }
                }
            }
            .navigationTitle(FL.t("สมัครร้านค้าพันธมิตร", "Partner Store Application"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FL.t("ยกเลิก", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("ส่งใบสมัคร", "Submit")) {
                        Task { await submitApplication() }
                    }
                    .disabled(isSubmitting || !acceptedFoodSafetySOP || storeName.count < 2 || pickupAddress.count < 5)
                }
            }
        }
    }

    private func submitApplication() async {
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        let zone = PilotCity.bangkok.zones.first(where: { $0.id == selectedZoneId }) ?? PilotCity.bangkok.zones[0]
        let input = ProviderApplicationInput(
            name: storeName,
            contactName: contactName,
            phone: phone,
            cityId: PilotCity.bangkok.id,
            zoneId: selectedZoneId,
            pickupAddress: pickupAddress,
            pickupInstructions: pickupInstructions,
            openingHours: openingHours,
            coordinate: GeoCoordinate(latitude: zone.latitude, longitude: zone.longitude)
        )

        do {
            _ = try await session.dependencies.providerRepository.submitApplication(input)
            await session.refreshProviderProfile()
            dismiss()
        } catch {
            errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
    }
}
