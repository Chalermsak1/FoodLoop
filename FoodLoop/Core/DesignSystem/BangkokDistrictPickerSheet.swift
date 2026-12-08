import SwiftUI

/// Searchable, 6-region-grouped Bangkok 50-District Picker Sheet.
/// Allows instant search by Thai district name, English name, or popular neighborhood landmarks
/// (e.g., "สยาม", "เยาวราช", "อารีย์", "ทองหล่อ", "บางนา", "ไอคอนสยาม").
public struct BangkokDistrictPickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    let title: String?
    let allowAllDistricts: Bool
    let selectedZoneId: String?
    let storeCountsByZone: [String: Int]
    let onSelect: (PilotZone?) -> Void

    @State private var searchQuery: String = ""
    @State private var selectedGroup: BangkokDistrictGroup? = nil

    public init(
        title: String? = nil,
        allowAllDistricts: Bool = true,
        selectedZoneId: String?,
        storeCountsByZone: [String: Int] = [:],
        onSelect: @escaping (PilotZone?) -> Void
    ) {
        self.title = title
        self.allowAllDistricts = allowAllDistricts
        self.selectedZoneId = selectedZoneId.map(PilotCity.canonicalZoneId)
        self.storeCountsByZone = storeCountsByZone
        self.onSelect = onSelect
    }

    private var resolvedTitle: String {
        if let title, !title.isEmpty { return title }
        return FL.t("เลือกเขตในกรุงเทพมหานคร (50 เขต)", "Bangkok Districts (50 Zones)")
    }

    private var filteredGroups: [(group: BangkokDistrictGroup, zones: [PilotZone])] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let groupsToScan = selectedGroup.map { [$0] } ?? BangkokDistrictGroup.allCases

        return groupsToScan.compactMap { group in
            let zones = PilotCity.zones(in: group).filter { zone in
                guard !q.isEmpty else { return true }
                return zone.nameTh.localizedCaseInsensitiveContains(q)
                    || zone.nameEn.localizedCaseInsensitiveContains(q)
                    || zone.landmarkHintTh.localizedCaseInsensitiveContains(q)
                    || group.displayNameTh.localizedCaseInsensitiveContains(q)
            }
            return zones.isEmpty ? nil : (group, zones)
        }
    }

    private var totalStoreCount: Int {
        storeCountsByZone.values.reduce(0, +)
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Search Bar + 6 BMA District Group Filter Chips
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(FoodLoopColors.mutedInk)
                        TextField(FL.t("ค้นหา 50 เขต หรือย่าน เช่น สยาม, เยาวราช, บางนา...", "Search 50 districts (e.g., Siam, Ari, Bang Na)..."), text: $searchQuery)
                            .font(.subheadline)
                            .autocorrectionDisabled()
                        if !searchQuery.isEmpty {
                            Button {
                                searchQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(FoodLoopColors.mutedInk)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(FoodLoopColors.surface)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            groupChip(group: nil, label: FL.t("ทั้งหมด (50 เขต)", "All (50)"), icon: "map.fill")
                            ForEach(BangkokDistrictGroup.allCases) { group in
                                let cnt = PilotCity.zones(in: group).count
                                groupChip(group: group, label: "\(FL.districtGroup(group)) (\(cnt))", icon: group.systemImage)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 10)
                .background(FoodLoopColors.canvas)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if allowAllDistricts && searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            allDistrictsCard
                        }

                        if filteredGroups.isEmpty {
                            FoodLoopStateView(
                                icon: "mappin.slash",
                                title: FL.t("ไม่พบเขตที่ค้นหา", "No Matching Districts"),
                                message: FL.t(
                                    "ลองค้นด้วยชื่อเขตหรือย่านใกล้เคียง เช่น ปทุมวัน, อารีย์, บางนา, ลาดกระบัง หรือ บางแค",
                                    "Try searching by district name such as Pathum Wan, Ari, Silom, or Bang Na"
                                ),
                                actionTitle: FL.t("แสดงครบ 50 เขต", "Show All 50 Districts")
                            ) {
                                searchQuery = ""
                                selectedGroup = nil
                            }
                            .padding(.top, 20)
                        } else {
                            ForEach(filteredGroups, id: \.group.id) { section in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 6) {
                                        Image(systemName: section.group.systemImage)
                                            .font(.caption.bold())
                                            .foregroundStyle(FoodLoopColors.leaf)
                                        Text(FL.isEnglish ? FL.districtGroup(section.group) : "กลุ่ม\(section.group.displayNameTh)")
                                            .font(.caption.weight(.heavy))
                                            .foregroundStyle(FoodLoopColors.forest)
                                        Spacer()
                                        Text(FL.t("\(section.zones.count) เขต", "\(section.zones.count) districts"))
                                            .font(.caption2.bold())
                                            .foregroundStyle(FoodLoopColors.inkSecondary)
                                    }
                                    .padding(.horizontal, 4)

                                    VStack(spacing: 8) {
                                        ForEach(section.zones) { zone in
                                            districtRow(zone)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 28)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(resolvedTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FL.t("ปิด", "Close")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.large])
    }

    private var allDistrictsCard: some View {
        let isSelected = selectedZoneId == nil
        return Button {
            FoodLoopHaptics.selectionTick()
            onSelect(nil)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(isSelected ? FoodLoopColors.forest : FoodLoopColors.mint)
                        .frame(width: 40, height: 40)
                    Image(systemName: "globe.asia.australia.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(isSelected ? .white : FoodLoopColors.forest)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("ทุกเขตในกรุงเทพมหานคร (ครบ 50 เขต)", "All Bangkok Districts (50 Zones)"))
                        .font(.subheadline.bold())
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Text(totalStoreCount > 0
                         ? FL.t("ครอบคลุม 6 กลุ่มเขต · \(totalStoreCount) ร้านค้าพันธมิตรพร้อมรับวันนี้", "6 BMA zones · \(totalStoreCount) verified partner stores today")
                         : FL.t("ครอบคลุมครบทั้ง 50 เขต 6 กลุ่มเขตทั่วกรุงเทพฯ", "Full coverage across all 50 Bangkok districts"))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: isSelected ? "checkmark.circle.fill" : "chevron.right")
                    .font(.subheadline.bold())
                    .foregroundStyle(isSelected ? FoodLoopColors.forest : FoodLoopColors.mutedInk)
            }
            .padding(14)
            .background(isSelected ? FoodLoopColors.mint.opacity(0.65) : Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(isSelected ? FoodLoopColors.forest : FoodLoopColors.border, lineWidth: isSelected ? 1.6 : 1)
            )
            .shadow(color: FoodLoopColors.forest.opacity(0.05), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
    }

    private func groupChip(group: BangkokDistrictGroup?, label: String, icon: String) -> some View {
        let isSelected = selectedGroup == group
        return Button {
            FoodLoopHaptics.selectionTick()
            withAnimation(FoodLoopSpring.snappy) {
                selectedGroup = group
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .flScaledFont(size: 10.5, weight: .bold)
                Text(label)
                    .font(.caption2.weight(.bold))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? .white : FoodLoopColors.forest)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(isSelected ? FoodLoopColors.forest : Color.white)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(isSelected ? .clear : FoodLoopColors.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func districtRow(_ zone: PilotZone) -> some View {
        let isSelected = selectedZoneId == zone.id
        let storeCount = storeCountsByZone[zone.id] ?? 0
        return Button {
            FoodLoopHaptics.selectionTick()
            onSelect(zone)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isSelected ? FoodLoopColors.forest : FoodLoopColors.mint.opacity(0.85))
                        .frame(width: 38, height: 38)
                    Image(systemName: "mappin.and.ellipse")
                        .font(.caption.bold())
                        .foregroundStyle(isSelected ? .white : FoodLoopColors.forest)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(FL.isEnglish ? zone.nameEn : zone.nameTh)
                            .font(.subheadline.bold())
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.9)
                            .layoutPriority(1)
                        Text(FL.isEnglish ? zone.nameTh : zone.nameEn)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(FoodLoopColors.mutedInk)
                            .lineLimit(1)
                    }
                    if !FL.isEnglish && !zone.landmarkHintTh.isEmpty {
                        Text(zone.landmarkHintTh)
                            .font(.caption2)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                if storeCount > 0 {
                    Text(FL.t("\(storeCount) ร้าน", storeCount == 1 ? "1 store" : "\(storeCount) stores"))
                        .flScaledFont(size: 10.5, weight: .bold)
                        .foregroundStyle(FoodLoopColors.forest)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(FoodLoopColors.mint)
                        .clipShape(Capsule())
                }

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(FoodLoopColors.forest)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(isSelected ? FoodLoopColors.mint.opacity(0.45) : Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isSelected ? FoodLoopColors.forest : FoodLoopColors.border, lineWidth: isSelected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
    }
}
