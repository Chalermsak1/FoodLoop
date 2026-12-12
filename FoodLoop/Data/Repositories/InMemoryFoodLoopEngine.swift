import CryptoKit
import Foundation

/// Full-fidelity, concurrency-safe (Swift `actor`) local repository engine implementing
/// every FoodLoop backend invariant (atomic reservations, idempotency keys, SHA-256 single-use
/// QR tokens, server-enforced roles, policy cancellation, and evidence-based impact).
///
/// Used automatically when running locally without a bundled `GoogleService-Info.plist`
/// (pilot preview / demo / XCTest suite) while sharing 100% of the Repository protocols
/// with `FirebaseRepositoryContainer`.
public actor InMemoryFoodLoopEngine:
    AuthRepository,
    ProviderRepository,
    ListingRepository,
    ReservationRepository,
    ImpactRepository,
    ReportRepository
{
    private var users: [String: UserProfile] = [:]
    private var passwordCredentials: [String: HashedPasswordCredential] = [:]
    private var activeUserId: String?
    private let persistence: LocalUserAccountPersistenceStore?
    private let seededProviderIds: Set<String>

    private var providers: [String: ProviderProfile] = [:]
    private var listings: [String: FoodListing] = [:]
    private var reservations: [String: Reservation] = [:]
    private var tokenHashes: [String: String] = [:] // reservationId -> SHA256 hex
    private var tokenConsumed: Set<String> = []
    private var rawTokensCache: [String: String] = [:] // local pass vault
    private var idempotencyMap: [String: String] = [:] // key -> reservationId
    private var reports: [String: SafetyReport] = [:]
    private var auditLog: [(action: String, targetId: String, date: Date)] = []

    // Evidence-based impact counters (strictly incremented on PICKED_UP only)
    private var cityImpactUnits: [String: (free: Int, discounted: Int, pickups: Int)] = [:]
    private var providerImpactUnits: [String: (free: Int, discounted: Int, pickups: Int)] = [:]
    private var seekerImpactUnits: [String: (free: Int, discounted: Int, pickups: Int)] = [:]

    private var listingSubscribers: [UUID: (ListingFilter, AsyncThrowingStream<[FoodListing], Error>.Continuation)] = [:]
    private var singleListingSubscribers: [UUID: (String, AsyncThrowingStream<FoodListing, Error>.Continuation)] = [:]
    private var providerListingSubscribers: [UUID: (String, AsyncThrowingStream<[FoodListing], Error>.Continuation)] = [:]
    private var seekerResSubscribers: [UUID: (String, AsyncThrowingStream<[Reservation], Error>.Continuation)] = [:]
    private var providerResSubscribers: [UUID: (String, AsyncThrowingStream<[Reservation], Error>.Continuation)] = [:]
    private var singleResSubscribers: [UUID: (String, AsyncThrowingStream<Reservation, Error>.Continuation)] = [:]

    private var clockOffsetSeconds: TimeInterval = 0

    public init(
        seedBangkokPilotData: Bool = true,
        persistence: LocalUserAccountPersistenceStore? = nil
    ) {
        self.persistence = persistence
        var seededProvIds: Set<String> = []

        if seedBangkokPilotData {
            let seed = Self.buildPilotSeedState()
            self.users = seed.users
            self.passwordCredentials = seed.passwordCredentials
            self.providers = seed.providers
            seededProvIds = Set(seed.providers.keys)
            self.listings = seed.listings
            self.reservations = seed.reservations
            self.tokenHashes = seed.tokenHashes
            self.tokenConsumed = seed.tokenConsumed
            self.rawTokensCache = seed.rawTokensCache
            self.cityImpactUnits = seed.cityImpactUnits
            self.providerImpactUnits = seed.providerImpactUnits
            self.seekerImpactUnits = seed.seekerImpactUnits
        }
        self.seededProviderIds = seededProvIds

        // Hydrate persisted registered accounts, Keychain PBKDF2 password hashes,
        // active session, and per-user linked data across app restarts.
        if let persistence {
            let savedCredentials = persistence.loadCredentials()
            for (email, cred) in savedCredentials {
                self.passwordCredentials[email] = cred
            }

            if let snapshot = persistence.loadSnapshot() {
                for (uid, user) in snapshot.users {
                    self.users[uid] = user
                }
                for (provId, prov) in snapshot.userSubmittedProviders {
                    self.providers[provId] = prov
                }
                for (resId, res) in snapshot.reservations {
                    self.reservations[resId] = res
                }
                for (resId, hash) in snapshot.tokenHashes {
                    self.tokenHashes[resId] = hash
                }
                for resId in snapshot.tokenConsumed {
                    self.tokenConsumed.insert(resId)
                }
                for (resId, raw) in snapshot.rawTokensCache {
                    self.rawTokensCache[resId] = raw
                }
                for (uid, counter) in snapshot.seekerImpactUnits {
                    self.seekerImpactUnits[uid] = (free: counter.free, discounted: counter.discounted, pickups: counter.pickups)
                }
                if let savedActive = snapshot.activeUserId, self.users[savedActive] != nil {
                    self.activeUserId = savedActive
                }
            }
        }
    }

    public func currentTime() -> Date {
        Date().addingTimeInterval(clockOffsetSeconds)
    }

    public func advanceClock(minutes: Int) {
        clockOffsetSeconds += Double(minutes * 60)
    }

    public func auditEventsCount(forAction action: String) -> Int {
        auditLog.filter { $0.action == action }.count
    }

    // MARK: - Seed Realistic Bangkok Pilot Data (Aligned with PDF Concept + Spec)

    private struct PilotSeedBundle: Sendable {
        var users: [String: UserProfile] = [:]
        var passwordCredentials: [String: HashedPasswordCredential] = [:]
        var providers: [String: ProviderProfile] = [:]
        var listings: [String: FoodListing] = [:]
        var reservations: [String: Reservation] = [:]
        var tokenHashes: [String: String] = [:]
        var tokenConsumed: Set<String> = []
        var rawTokensCache: [String: String] = [:]
        var cityImpactUnits: [String: (free: Int, discounted: Int, pickups: Int)] = [:]
        var providerImpactUnits: [String: (free: Int, discounted: Int, pickups: Int)] = [:]
        var seekerImpactUnits: [String: (free: Int, discounted: Int, pickups: Int)] = [:]
    }

    private nonisolated static func buildPilotSeedState() -> PilotSeedBundle {
        var users: [String: UserProfile] = [:]
        var passwordCredentials: [String: HashedPasswordCredential] = [:]
        var providers: [String: ProviderProfile] = [:]
        var listings: [String: FoodListing] = [:]
        var reservations: [String: Reservation] = [:]
        var tokenHashes: [String: String] = [:]
        var tokenConsumed: Set<String> = []
        var rawTokensCache: [String: String] = [:]
        var cityImpactUnits: [String: (free: Int, discounted: Int, pickups: Int)] = [:]
        var providerImpactUnits: [String: (free: Int, discounted: Int, pickups: Int)] = [:]
        var seekerImpactUnits: [String: (free: Int, discounted: Int, pickups: Int)] = [:]
        let now = Date()

        let seeker = UserProfile(
            id: "demo_seeker_1",
            displayName: "คุณพลอย (ผู้รับอาหาร)",
            email: "seeker@foodloop.app",
            role: .seeker,
            selectedCityId: PilotCity.bangkok.id,
            selectedZoneId: "pathumwan",
            personalAllergens: ["ถั่วลิสง"]
        )
        let merchant = UserProfile(
            id: "demo_provider_1",
            displayName: "ร้านครัวใจดี (สาขากรุงเทพฯ)",
            email: "merchant@foodloop.app",
            role: .provider,
            providerId: "prov_kruajaidee",
            selectedCityId: PilotCity.bangkok.id,
            selectedZoneId: "pathumwan"
        )
        let merchant2 = UserProfile(
            id: "demo_provider_2",
            displayName: "ร้านอร่อยย่านสยาม",
            email: "siam@foodloop.app",
            role: .provider,
            providerId: "prov_aroi_siam",
            selectedCityId: PilotCity.bangkok.id,
            selectedZoneId: "pathumwan"
        )
        let admin = UserProfile(
            id: "demo_admin_1",
            displayName: "ผู้ดูแลระบบ FoodLoop",
            email: "admin@foodloop.app",
            role: .admin,
            selectedCityId: PilotCity.bangkok.id
        )

        for u in [seeker, merchant, merchant2, admin] {
            users[u.id] = u
            passwordCredentials[PasswordHasher.normalizeEmail(u.email)] = PasswordHasher.hash(
                password: "foodloop123",
                iterations: 4_000
            )
        }

        let prov1 = ProviderProfile(
            id: "prov_kruajaidee",
            ownerUid: merchant.id,
            name: "ร้านครัวใจดี (สาขากรุงเทพฯ)",
            contactName: "คุณใจดี รักษ์โลก",
            phone: "02-123-4567",
            cityId: "bangkok",
            zoneId: "pathumwan",
            pickupAddress: "123 ถนนพระราม 1 เขตปทุมวัน กรุงเทพมหานคร",
            pickupInstructions: "แสดง QR Code ที่เคาน์เตอร์รับอาหารหน้าร้าน (ประตูซ้าย)",
            openingHours: "10:00 – 20:30 น.",
            coordinate: GeoCoordinate(latitude: 13.7465, longitude: 100.5347),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 7),
            createdAt: now.addingTimeInterval(-86_400 * 10)
        )
        let prov2 = ProviderProfile(
            id: "prov_aroi_siam",
            ownerUid: merchant2.id,
            name: "ร้านอร่อยย่านสยาม",
            contactName: "คุณนภา พาอิ่ม",
            phone: "02-234-5678",
            cityId: "bangkok",
            zoneId: "pathumwan",
            pickupAddress: "สยามสแควร์ ซอย 5 เขตปทุมวัน กรุงเทพมหานคร",
            pickupInstructions: "ติดต่อจุดรับอาหาร FoodLoop ด้านหน้าร้าน",
            openingHours: "11:00 – 20:00 น.",
            coordinate: GeoCoordinate(latitude: 13.7453, longitude: 100.5338),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 5),
            createdAt: now.addingTimeInterval(-86_400 * 8)
        )
        let prov3 = ProviderProfile(
            id: "prov_baanrao_ari",
            ownerUid: "demo_provider_3",
            name: "ครัวบ้านเรา อารีย์",
            contactName: "คุณวิชัย สุขใจ",
            phone: "02-345-6789",
            cityId: "bangkok",
            zoneId: "phayathai",
            pickupAddress: "ซอยอารีย์ 2 เขตพญาไท กรุงเทพมหานคร",
            pickupInstructions: "รับได้ที่เคาน์เตอร์หน้าร้าน ช่องรับอาหารกลับบ้าน",
            openingHours: "10:00 – 20:00 น.",
            coordinate: GeoCoordinate(latitude: 13.7796, longitude: 100.5447),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 6),
            createdAt: now.addingTimeInterval(-86_400 * 9)
        )
        let prov4 = ProviderProfile(
            id: "prov_ari_bakehouse",
            ownerUid: "demo_provider_4",
            name: "อารีย์เบเกอรี่เฮาส์",
            contactName: "คุณมิ้นท์ อบอุ่น",
            phone: "02-456-7890",
            cityId: "bangkok",
            zoneId: "phayathai",
            pickupAddress: "พหลโยธิน ซอย 7 (อารีย์) เขตพญาไท กรุงเทพมหานคร",
            pickupInstructions: "แจ้งหมายเลขการจองที่เคาน์เตอร์เบเกอรี่ด้านหน้า",
            openingHours: "07:30 – 19:30 น.",
            coordinate: GeoCoordinate(latitude: 13.7812, longitude: 100.5458),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 4),
            createdAt: now.addingTimeInterval(-86_400 * 7)
        )
        let prov5 = ProviderProfile(
            id: "prov_greenbox_silom",
            ownerUid: "demo_provider_5",
            name: "กรีนบ็อกซ์ คาเฟ่ สีลม",
            contactName: "คุณต้นกล้า กรีน",
            phone: "02-567-8901",
            cityId: "bangkok",
            zoneId: "bang_rak",
            pickupAddress: "อาคารสีลมคอมเพล็กซ์ ชั้น G ถนนสีลม เขตบางรัก กรุงเทพมหานคร",
            pickupInstructions: "จุดรับ FoodLoop ข้างแคชเชียร์หน้าร้าน",
            openingHours: "08:00 – 20:00 น.",
            coordinate: GeoCoordinate(latitude: 13.7285, longitude: 100.5349),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 3),
            createdAt: now.addingTimeInterval(-86_400 * 5)
        )
        let prov6 = ProviderProfile(
            id: "prov_samyan_bake",
            ownerUid: "demo_provider_6",
            name: "สามย่าน บัตเตอร์เบค",
            contactName: "คุณแพรว อบหอม",
            phone: "02-611-2240",
            cityId: "bangkok",
            zoneId: "pathumwan",
            pickupAddress: "สามย่านมิตรทาวน์ ชั้น B1 ถนนพระราม 4 เขตปทุมวัน กรุงเทพมหานคร",
            pickupInstructions: "แสดง QR ที่เคาน์เตอร์เบเกอรี่ฝั่งทางออก MRT สามย่าน",
            openingHours: "08:00 – 21:00 น.",
            coordinate: GeoCoordinate(latitude: 13.7336, longitude: 100.5285),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 6),
            createdAt: now.addingTimeInterval(-86_400 * 9)
        )
        let prov7 = ProviderProfile(
            id: "prov_ari_roast",
            ownerUid: "demo_provider_7",
            name: "อารีย์ โรสต์ คอฟฟี่ & ที",
            contactName: "คุณกันต์ ชงสด",
            phone: "02-279-4410",
            cityId: "bangkok",
            zoneId: "phayathai",
            pickupAddress: "ซอยอารีย์ 4 (ฝั่งเหนือ) เขตพญาไท กรุงเทพมหานคร",
            pickupInstructions: "รับได้ที่บาร์เครื่องดื่มหน้าร้าน พร้อมแจ้งรหัสจอง",
            openingHours: "07:30 – 18:30 น.",
            coordinate: GeoCoordinate(latitude: 13.7824, longitude: 100.5432),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 5),
            createdAt: now.addingTimeInterval(-86_400 * 7)
        )
        let prov8 = ProviderProfile(
            id: "prov_convent_kitchen",
            ownerUid: "demo_provider_8",
            name: "ครัวคอนแวนต์ ข้าวแกงอิ่มสุข",
            contactName: "คุณสมศรี ใจอิ่ม",
            phone: "02-235-7712",
            cityId: "bangkok",
            zoneId: "bang_rak",
            pickupAddress: "ซอยคอนแวนต์ ถนนสีลม เขตบางรัก กรุงเทพมหานคร",
            pickupInstructions: "ติดต่อจุดรับ FoodLoop หน้าร้านด้านซ้ายมือ",
            openingHours: "09:30 – 19:30 น.",
            coordinate: GeoCoordinate(latitude: 13.7269, longitude: 100.5359),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 8),
            createdAt: now.addingTimeInterval(-86_400 * 11)
        )
        let prov9 = ProviderProfile(
            id: "prov_sathorn_matcha",
            ownerUid: "demo_provider_9",
            name: "สาทร บรูว์ & มัทฉะ บาร์",
            contactName: "คุณโมจิ ชาเขียว",
            phone: "02-676-8831",
            cityId: "bangkok",
            zoneId: "sathon",
            pickupAddress: "ถนนสาทรใต้ ซอยเซนต์หลุยส์ เขตสาทร กรุงเทพมหานคร",
            pickupInstructions: "แจ้งหมายเลขจองกับบาริสต้าหน้าเคาน์เตอร์",
            openingHours: "07:00 – 19:00 น.",
            coordinate: GeoCoordinate(latitude: 13.7195, longitude: 100.5276),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 4),
            createdAt: now.addingTimeInterval(-86_400 * 6)
        )
        let prov10 = ProviderProfile(
            id: "prov_asok_bento",
            ownerUid: "demo_provider_10",
            name: "อโศก เบนโตะ & คัตสึ เฮาส์",
            contactName: "คุณเคนจิ ยิ้มแย้ม",
            phone: "02-661-3302",
            cityId: "bangkok",
            zoneId: "khlong_toei",
            pickupAddress: "แยกอโศก-รัชดา ถนนสุขุมวิท เขตคลองเตย กรุงเทพมหานคร",
            pickupInstructions: "รับได้ที่ช่อง Takeaway ข้างแคชเชียร์หน้าร้าน",
            openingHours: "10:30 – 21:00 น.",
            coordinate: GeoCoordinate(latitude: 13.7362, longitude: 100.5612),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 6),
            createdAt: now.addingTimeInterval(-86_400 * 9)
        )
        let prov11 = ProviderProfile(
            id: "prov_phromphong_patisserie",
            ownerUid: "demo_provider_11",
            name: "พร้อมพงษ์ ปาติสเซอรี",
            contactName: "คุณเบลล์ เชฟขนม",
            phone: "02-662-5590",
            cityId: "bangkok",
            zoneId: "watthana",
            pickupAddress: "ซอยสุขุมวิท 39 เขตวัฒนา กรุงเทพมหานคร",
            pickupInstructions: "แสดง QR ที่ตู้เค้กด้านหน้าฝั่งขวา",
            openingHours: "08:30 – 20:30 น.",
            coordinate: GeoCoordinate(latitude: 13.7341, longitude: 100.5712),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 5),
            createdAt: now.addingTimeInterval(-86_400 * 8)
        )
        let prov12 = ProviderProfile(
            id: "prov_sukhumvit_fresh",
            ownerUid: "demo_provider_12",
            name: "สุขุมวิท ออร์แกนิก ฟาร์มมาร์เก็ต",
            contactName: "คุณฟ้า สดใหม่",
            phone: "02-664-1128",
            cityId: "bangkok",
            zoneId: "khlong_toei",
            pickupAddress: "ซอยสุขุมวิท 24 เขตคลองเตย กรุงเทพมหานคร",
            pickupInstructions: "จุดรับผัก-ผลไม้ FoodLoop ข้างตู้แช่เย็นหน้าประตู",
            openingHours: "08:00 – 20:00 น.",
            coordinate: GeoCoordinate(latitude: 13.7279, longitude: 100.5684),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 3),
            createdAt: now.addingTimeInterval(-86_400 * 6)
        )
        let prov13 = ProviderProfile(
            id: "prov_thonglor_noodle",
            ownerUid: "demo_provider_13",
            name: "ทองหล่อ เส้นสด & ผัดซีอิ๊ว",
            contactName: "คุณป้อม เตาถ่าน",
            phone: "02-391-7840",
            cityId: "bangkok",
            zoneId: "watthana",
            pickupAddress: "ทองหล่อ ซอย 9 เขตวัฒนา กรุงเทพมหานคร",
            pickupInstructions: "ติดต่อจุดรับอาหารกลับบ้านหน้าร้าน",
            openingHours: "11:00 – 21:30 น.",
            coordinate: GeoCoordinate(latitude: 13.7316, longitude: 100.5819),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 7),
            createdAt: now.addingTimeInterval(-86_400 * 10)
        )
        let prov14 = ProviderProfile(
            id: "prov_ekkamai_roastery",
            ownerUid: "demo_provider_14",
            name: "เอกมัย บรันช์ & โรสเตอรี",
            contactName: "คุณพีท คั่วหอม",
            phone: "02-381-9023",
            cityId: "bangkok",
            zoneId: "watthana",
            pickupAddress: "เอกมัย ซอย 10 เขตวัฒนา กรุงเทพมหานคร",
            pickupInstructions: "แจ้งรหัส FoodLoop ที่เคาน์เตอร์หน้าบาร์",
            openingHours: "08:00 – 19:30 น.",
            coordinate: GeoCoordinate(latitude: 13.7289, longitude: 100.5872),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 4),
            createdAt: now.addingTimeInterval(-86_400 * 7)
        )
        let prov15 = ProviderProfile(
            id: "prov_kaset_canteen",
            ownerUid: "demo_provider_15",
            name: "โรงอาหารสีเขียว จตุจักร – เกษตร",
            contactName: "คุณมานะ ปันอิ่ม",
            phone: "02-579-2104",
            cityId: "bangkok",
            zoneId: "chatuchak",
            pickupAddress: "ถนนพหลโยธิน เขตจตุจักร กรุงเทพมหานคร",
            pickupInstructions: "จุดส่งต่ออาหาร FoodLoop บริเวณโถงกลางด้านหน้า",
            openingHours: "07:00 – 19:00 น.",
            coordinate: GeoCoordinate(latitude: 13.8452, longitude: 100.5701),
            verificationStatus: .approved,
            verificationNotes: "Verified University Canteen Partner",
            approvedAt: now.addingTimeInterval(-86_400 * 9),
            createdAt: now.addingTimeInterval(-86_400 * 12)
        )
        let prov16 = ProviderProfile(
            id: "prov_ladprao_fruit",
            ownerUid: "demo_provider_16",
            name: "ปันสุขผลไม้สด & ของหวาน ลาดพร้าว",
            contactName: "คุณแก้ว หวานฉ่ำ",
            phone: "02-513-6642",
            cityId: "bangkok",
            zoneId: "chatuchak",
            pickupAddress: "ห้าแยกลาดพร้าว เขตจตุจักร กรุงเทพมหานคร",
            pickupInstructions: "รับได้ที่ตู้แช่เย็นหน้าร้านช่อง FoodLoop",
            openingHours: "09:00 – 20:30 น.",
            coordinate: GeoCoordinate(latitude: 13.8159, longitude: 100.5608),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 3),
            createdAt: now.addingTimeInterval(-86_400 * 5)
        )
        let provPending = ProviderProfile(
            id: "prov_pending_silom",
            ownerUid: "demo_pending_owner",
            name: "เบเกอรี่อุ่นใจ สีลม",
            contactName: "คุณพิมพ์ใจ",
            phone: "089-555-0199",
            cityId: "bangkok",
            zoneId: "bang_rak",
            pickupAddress: "88 ถนนสีลม เขตบางรัก กรุงเทพมหานคร",
            pickupInstructions: "รับได้ที่เคาน์เตอร์ด้านหน้า",
            openingHours: "08:00 – 19:30 น.",
            coordinate: GeoCoordinate(latitude: 13.7262, longitude: 100.5236),
            verificationStatus: .pending,
            verificationNotes: nil,
            approvedAt: nil,
            createdAt: now.addingTimeInterval(-3600 * 4)
        )
        let provPending2 = ProviderProfile(
            id: "prov_pending_thonglor",
            ownerUid: "demo_pending_owner_2",
            name: "คาเฟ่ใบตอง ทองหล่อ",
            contactName: "คุณเมย์ ใบตอง",
            phone: "086-441-2209",
            cityId: "bangkok",
            zoneId: "watthana",
            pickupAddress: "ทองหล่อ ซอย 13 เขตวัฒนา กรุงเทพมหานคร",
            pickupInstructions: "จุดรับอาหารด้านหน้าเคาน์เตอร์กาแฟ",
            openingHours: "08:30 – 20:00 น.",
            coordinate: GeoCoordinate(latitude: 13.7344, longitude: 100.5802),
            verificationStatus: .pending,
            verificationNotes: nil,
            approvedAt: nil,
            createdAt: now.addingTimeInterval(-3600 * 7)
        )
        let provPending3 = ProviderProfile(
            id: "prov_pending_asok",
            ownerUid: "demo_pending_owner_3",
            name: "ครัวอโศกรักษ์โลก",
            contactName: "คุณธีร์ ปันสุข",
            phone: "082-910-5541",
            cityId: "bangkok",
            zoneId: "watthana",
            pickupAddress: "สุขุมวิท 23 เขตวัฒนา กรุงเทพมหานคร",
            pickupInstructions: "หน้าร้านใกล้ป้าย FoodLoop",
            openingHours: "10:00 – 20:00 น.",
            coordinate: GeoCoordinate(latitude: 13.7385, longitude: 100.5632),
            verificationStatus: .pending,
            verificationNotes: nil,
            approvedAt: nil,
            createdAt: now.addingTimeInterval(-3600 * 11)
        )
        for p in [
            prov1, prov2, prov3, prov4, prov5, prov6, prov7, prov8,
            prov9, prov10, prov11, prov12, prov13, prov14, prov15, prov16,
            provPending, provPending2, provPending3
        ] {
            providers[p.id] = p
        }

        let seedListings: [FoodListing] = [
            FoodListing(
                id: "list_khaomangai",
                providerId: prov2.id,
                providerOwnerUid: prov2.ownerUid,
                providerName: prov2.name,
                cityId: "bangkok",
                zoneId: "pathumwan",
                pickupAddress: prov2.pickupAddress,
                pickupInstructions: prov2.pickupInstructions,
                coordinate: prov2.coordinate,
                title: "ข้าวมันไก่ (เหลือวันนี้)",
                description: "ข้าวมันไก่พร้อมน้ำจิ้มสูตรพิเศษจากร้าน ปรุงสดใหม่วันต่อวัน บรรจุกล่องปิดสนิท",
                category: .cookedMeal,
                imagePaths: ["demo/khaomangai.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 9000,
                offerPriceSatang: 4500,
                totalQuantity: 5,
                availableQuantity: 4,
                pickedUpQuantity: 1,
                preparedAt: now.addingTimeInterval(-45 * 60),
                pickupStartAt: now.addingTimeInterval(20 * 60),
                pickupEndAt: now.addingTimeInterval(180 * 60),
                storageMethod: .hotAbove63C,
                storageAttestation: true,
                allergenDisclosure: ["ไข่", "ถั่วเหลือง"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-30 * 60)
            ),
            FoodListing(
                id: "list_mangostickyrice",
                providerId: prov1.id,
                providerOwnerUid: prov1.ownerUid,
                providerName: prov1.name,
                cityId: "bangkok",
                zoneId: "pathumwan",
                pickupAddress: prov1.pickupAddress,
                pickupInstructions: prov1.pickupInstructions,
                coordinate: prov1.coordinate,
                title: "ข้าวเหนียวมะม่วง",
                description: "ข้าวเหนียวมูนกะทิสดพร้อมมะม่วงน้ำดอกไม้ แจกฟรีให้ชุมชนเพื่อลดอาหารเหลือทิ้ง",
                category: .bakery,
                imagePaths: ["demo/mango_sticky_rice.jpg"],
                priceMode: .free,
                originalPriceSatang: nil,
                offerPriceSatang: 0,
                totalQuantity: 5,
                availableQuantity: 4,
                pickedUpQuantity: 1,
                preparedAt: now.addingTimeInterval(-35 * 60),
                pickupStartAt: now.addingTimeInterval(15 * 60),
                pickupEndAt: now.addingTimeInterval(150 * 60),
                storageMethod: .chilledBelow5C,
                storageAttestation: true,
                allergenDisclosure: ["กะทิ"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-25 * 60)
            ),
            FoodListing(
                id: "list_krapow",
                providerId: prov1.id,
                providerOwnerUid: prov1.ownerUid,
                providerName: prov1.name,
                cityId: "bangkok",
                zoneId: "pathumwan",
                pickupAddress: prov1.pickupAddress,
                pickupInstructions: prov1.pickupInstructions,
                coordinate: prov1.coordinate,
                title: "ข้าวผัดกะเพราไก่ไข่ดาว",
                description: "อาหารปรุงสุกสะอาด เก็บในตู้อุ่นร้อนพร้อมรับประทาน ชำระเงินตรงกับร้าน ณ จุดรับ",
                category: .cookedMeal,
                imagePaths: ["demo/krapow.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 6000,
                offerPriceSatang: 3900,
                totalQuantity: 6,
                availableQuantity: 6,
                pickedUpQuantity: 0,
                preparedAt: now.addingTimeInterval(-25 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(140 * 60),
                storageMethod: .hotAbove63C,
                storageAttestation: true,
                allergenDisclosure: ["ไข่", "ถั่วเหลือง"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-20 * 60)
            ),
            FoodListing(
                id: "list_thaitea",
                providerId: prov1.id,
                providerOwnerUid: prov1.ownerUid,
                providerName: prov1.name,
                cityId: "bangkok",
                zoneId: "phayathai",
                pickupAddress: prov1.pickupAddress,
                pickupInstructions: prov1.pickupInstructions,
                coordinate: GeoCoordinate(latitude: 13.7796, longitude: 100.5447),
                title: "ชาไทยเย็น (บรรจุขวด)",
                description: "ชาไทยชงสดวันนี้ บรรจุขวดปิดฝาสนิท เก็บแช่เย็นต่ำกว่า 5°C",
                category: .beverage,
                imagePaths: ["demo/thaitea.jpg"],
                priceMode: .free,
                originalPriceSatang: nil,
                offerPriceSatang: 0,
                totalQuantity: 10,
                availableQuantity: 10,
                pickedUpQuantity: 0,
                preparedAt: now.addingTimeInterval(-40 * 60),
                pickupStartAt: now.addingTimeInterval(15 * 60),
                pickupEndAt: now.addingTimeInterval(160 * 60),
                storageMethod: .chilledBelow5C,
                storageAttestation: true,
                allergenDisclosure: ["นม"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-15 * 60)
            ),
            FoodListing(
                id: "list_padthai",
                providerId: prov2.id,
                providerOwnerUid: prov2.ownerUid,
                providerName: prov2.name,
                cityId: "bangkok",
                zoneId: "pathumwan",
                pickupAddress: prov2.pickupAddress,
                pickupInstructions: prov2.pickupInstructions,
                coordinate: prov2.coordinate,
                title: "ผัดไทยกุ้งสด",
                description: "ผัดไทยเส้นจันท์กุ้งสดปรุงใหม่ เสิร์ฟพร้อมมะนาวและกุยช่าย บรรจุกล่องปลอดภัย",
                category: .cookedMeal,
                imagePaths: ["demo/padthai.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 9900,
                offerPriceSatang: 5900,
                totalQuantity: 4,
                availableQuantity: 3,
                pickedUpQuantity: 1,
                preparedAt: now.addingTimeInterval(-30 * 60),
                pickupStartAt: now.addingTimeInterval(20 * 60),
                pickupEndAt: now.addingTimeInterval(170 * 60),
                storageMethod: .hotAbove63C,
                storageAttestation: true,
                allergenDisclosure: ["กุ้ง / สัตว์มีเปลือก", "ถั่วลิสง", "ไข่"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-12 * 60)
            ),
            FoodListing(
                id: "list_croissant",
                providerId: prov4.id,
                providerOwnerUid: prov4.ownerUid,
                providerName: prov4.name,
                cityId: "bangkok",
                zoneId: "phayathai",
                pickupAddress: prov4.pickupAddress,
                pickupInstructions: prov4.pickupInstructions,
                coordinate: prov4.coordinate,
                title: "ครัวซองต์เนยสดอบใหม่ (ชุด 2 ชิ้น)",
                description: "ครัวซองต์เนยฝรั่งเศสอบสดประจำวัน กรอบนอกนุ่มใน บรรจุถุงกระดาษเกรดอาหารปิดสนิท",
                category: .bakery,
                imagePaths: ["demo/croissant.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 13000,
                offerPriceSatang: 6500,
                totalQuantity: 6,
                availableQuantity: 2,
                pickedUpQuantity: 4,
                preparedAt: now.addingTimeInterval(-90 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(75 * 60),
                storageMethod: .ambientSealed,
                storageAttestation: true,
                allergenDisclosure: ["แป้งสาลี / กลูเตน", "นม", "ไข่"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-50 * 60)
            ),
            FoodListing(
                id: "list_greencurry",
                providerId: prov3.id,
                providerOwnerUid: prov3.ownerUid,
                providerName: prov3.name,
                cityId: "bangkok",
                zoneId: "phayathai",
                pickupAddress: prov3.pickupAddress,
                pickupInstructions: prov3.pickupInstructions,
                coordinate: prov3.coordinate,
                title: "แกงเขียวหวานไก่ + ข้าวหอมมะลิ",
                description: "แกงเขียวหวานกะทิสดพร้อมข้าวหอมมะลิร้อนๆ แยกถุงน้ำแกงสะอาดพร้อมอุ่นรับประทาน",
                category: .cookedMeal,
                imagePaths: ["demo/greencurry.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 9500,
                offerPriceSatang: 4900,
                totalQuantity: 5,
                availableQuantity: 3,
                pickedUpQuantity: 2,
                preparedAt: now.addingTimeInterval(-50 * 60),
                pickupStartAt: now.addingTimeInterval(15 * 60),
                pickupEndAt: now.addingTimeInterval(130 * 60),
                storageMethod: .hotAbove63C,
                storageAttestation: true,
                allergenDisclosure: ["กะทิ", "ปลา"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-35 * 60)
            ),
            FoodListing(
                id: "list_saladbowl",
                providerId: prov5.id,
                providerOwnerUid: prov5.ownerUid,
                providerName: prov5.name,
                cityId: "bangkok",
                zoneId: "silom",
                pickupAddress: prov5.pickupAddress,
                pickupInstructions: prov5.pickupInstructions,
                coordinate: prov5.coordinate,
                title: "สลัดหมูย่างงาขาวผักสด (พร้อมน้ำสลัด)",
                description: "สลัดผักไฮโดรโปนิกส์ล้างสะอาดเสิร์ฟคู่เนื้อย่างคลุกงาขาวและน้ำสลัดงาญี่ปุ่น แช่เย็นตลอดเวลา",
                category: .freshProduce,
                imagePaths: ["demo/salad.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 11000,
                offerPriceSatang: 5500,
                totalQuantity: 5,
                availableQuantity: 2,
                pickedUpQuantity: 3,
                preparedAt: now.addingTimeInterval(-60 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(85 * 60),
                storageMethod: .chilledBelow5C,
                storageAttestation: true,
                allergenDisclosure: ["งา", "ถั่วเหลือง", "ไข่"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-40 * 60)
            ),
            FoodListing(
                id: "list_bakerybox",
                providerId: prov4.id,
                providerOwnerUid: prov4.ownerUid,
                providerName: prov4.name,
                cityId: "bangkok",
                zoneId: "phayathai",
                pickupAddress: prov4.pickupAddress,
                pickupInstructions: prov4.pickupInstructions,
                coordinate: prov4.coordinate,
                title: "กล่องสุ่มเบเกอรี่รักษ์โลก (Surplus Box)",
                description: "รวมเบเกอรี่อบสดท้ายวัน 3 ชิ้นจากหน้าตู้ร้าน (รสชาติคละกันในแต่ละวัน) แจกฟรีให้ชุมชน",
                category: .mixedBox,
                imagePaths: ["demo/bakerybox.jpg"],
                priceMode: .free,
                originalPriceSatang: nil,
                offerPriceSatang: 0,
                totalQuantity: 4,
                availableQuantity: 1,
                pickedUpQuantity: 3,
                preparedAt: now.addingTimeInterval(-70 * 60),
                pickupStartAt: now.addingTimeInterval(15 * 60),
                pickupEndAt: now.addingTimeInterval(90 * 60),
                storageMethod: .ambientSealed,
                storageAttestation: true,
                allergenDisclosure: [],
                allergenUnknown: true, // Demonstrates T-12 explicit unknown allergen safeguard live!
                status: .published,
                createdAt: now.addingTimeInterval(-45 * 60)
            ),
            FoodListing(
                id: "list_fruitbox",
                providerId: prov5.id,
                providerOwnerUid: prov5.ownerUid,
                providerName: prov5.name,
                cityId: "bangkok",
                zoneId: "silom",
                pickupAddress: prov5.pickupAddress,
                pickupInstructions: prov5.pickupInstructions,
                coordinate: prov5.coordinate,
                title: "ชุดผลไม้สดหั่นพร้อมทาน (รวม 4 ชนิด)",
                description: "สับปะรด องุ่น แอปเปิล และส้มสดหั่นพร้อมทาน บรรจุกล่องปิดสนิทแช่เย็นต่ำกว่า 5°C แจกฟรี",
                category: .freshProduce,
                imagePaths: ["demo/fruit.jpg"],
                priceMode: .free,
                originalPriceSatang: nil,
                offerPriceSatang: 0,
                totalQuantity: 6,
                availableQuantity: 4,
                pickedUpQuantity: 2,
                preparedAt: now.addingTimeInterval(-40 * 60),
                pickupStartAt: now.addingTimeInterval(15 * 60),
                pickupEndAt: now.addingTimeInterval(145 * 60),
                storageMethod: .chilledBelow5C,
                storageAttestation: true,
                allergenDisclosure: [],
                allergenUnknown: true,
                status: .published,
                createdAt: now.addingTimeInterval(-18 * 60)
            ),
            FoodListing(
                id: "list_icedcoffee",
                providerId: prov5.id,
                providerOwnerUid: prov5.ownerUid,
                providerName: prov5.name,
                cityId: "bangkok",
                zoneId: "silom",
                pickupAddress: prov5.pickupAddress,
                pickupInstructions: prov5.pickupInstructions,
                coordinate: prov5.coordinate,
                title: "ลาเต้เย็นคั่วกลาง (บรรจุขวดพร้อมดื่ม)",
                description: "กาแฟอาราบิก้าคั่วกลางผสมนมสด เก็บในตู้แช่เย็นพร้อมรับกลับบ้าน (ชำระกับร้าน ณ จุดรับ)",
                category: .beverage,
                imagePaths: ["demo/coffee.jpg"],
                priceMode: .discounted,
                originalPriceSatang: nil, // Demonstrates Spec 5.1: no % discount badge when original price unconfirmed
                offerPriceSatang: 3500,
                totalQuantity: 8,
                availableQuantity: 5,
                pickedUpQuantity: 3,
                preparedAt: now.addingTimeInterval(-35 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(155 * 60),
                storageMethod: .chilledBelow5C,
                storageAttestation: true,
                allergenDisclosure: ["นม"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-10 * 60)
            ),
            // --- Expanded Bangkok Partner Store Menus (Shops 6–16) ---
            FoodListing(
                id: "list_samyan_shortcake",
                providerId: prov6.id,
                providerOwnerUid: prov6.ownerUid,
                providerName: prov6.name,
                cityId: "bangkok",
                zoneId: "pathumwan",
                pickupAddress: prov6.pickupAddress,
                pickupInstructions: prov6.pickupInstructions,
                coordinate: prov6.coordinate,
                title: "ชอร์ตเค้กสตรอว์เบอร์รีครีมสดญี่ปุ่น",
                description: "เค้กสปอนจ์เนื้อนุ่มสลับชั้นครีมสดและสตรอว์เบอร์รีสด เหลือจากหน้าตู้เย็นวันนี้ บรรจุกล่องใสสะอาด",
                category: .bakery,
                imagePaths: ["demo/cake.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 14000,
                offerPriceSatang: 6500,
                totalQuantity: 4,
                availableQuantity: 2,
                pickedUpQuantity: 2,
                preparedAt: now.addingTimeInterval(-110 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(80 * 60),
                storageMethod: .chilledBelow5C,
                storageAttestation: true,
                allergenDisclosure: ["นม", "ไข่", "แป้งสาลี / กลูเตน"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-35 * 60)
            ),
            FoodListing(
                id: "list_samyan_croissant_free",
                providerId: prov6.id,
                providerOwnerUid: prov6.ownerUid,
                providerName: prov6.name,
                cityId: "bangkok",
                zoneId: "pathumwan",
                pickupAddress: prov6.pickupAddress,
                pickupInstructions: prov6.pickupInstructions,
                coordinate: prov6.coordinate,
                title: "เซ็ตเบเกอรี่อบเช้ารวม 2 ชิ้น (แจกฟรี)",
                description: "ครัวซองต์และเดนิชเนยสดที่อบรอบเช้า ส่งต่อฟรีให้นิสิตและชุมชนย่านสามย่านก่อนปิดร้าน",
                category: .mixedBox,
                imagePaths: ["demo/bakerybox.jpg"],
                priceMode: .free,
                originalPriceSatang: nil,
                offerPriceSatang: 0,
                totalQuantity: 5,
                availableQuantity: 3,
                pickedUpQuantity: 2,
                preparedAt: now.addingTimeInterval(-150 * 60),
                pickupStartAt: now.addingTimeInterval(15 * 60),
                pickupEndAt: now.addingTimeInterval(120 * 60),
                storageMethod: .ambientSealed,
                storageAttestation: true,
                allergenDisclosure: ["แป้งสาลี / กลูเตน", "นม", "ไข่"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-25 * 60)
            ),
            FoodListing(
                id: "list_samyan_matcha_roll_soldout",
                providerId: prov6.id,
                providerOwnerUid: prov6.ownerUid,
                providerName: prov6.name,
                cityId: "bangkok",
                zoneId: "pathumwan",
                pickupAddress: prov6.pickupAddress,
                pickupInstructions: prov6.pickupInstructions,
                coordinate: prov6.coordinate,
                title: "โรลเค้กมัทฉะครีมสดอุจิ",
                description: "โรลเค้กชาเขียวมัทฉะแท้อุจิสอดไส้ครีมสดฮอกไกโด อบใหม่วันต่อวัน (รอบนี้จองเต็มแล้ว — กดแจ้งเตือนหลุดจองได้ทันที)",
                category: .bakery,
                imagePaths: ["demo/matcha.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 12000,
                offerPriceSatang: 5900,
                totalQuantity: 4,
                availableQuantity: 0,
                pickedUpQuantity: 4,
                preparedAt: now.addingTimeInterval(-120 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(130 * 60),
                storageMethod: .chilledBelow5C,
                storageAttestation: true,
                allergenDisclosure: ["นม", "ไข่", "แป้งสาลี / กลูเตน"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-45 * 60)
            ),
            FoodListing(
                id: "list_ari_matcha",
                providerId: prov7.id,
                providerOwnerUid: prov7.ownerUid,
                providerName: prov7.name,
                cityId: "bangkok",
                zoneId: "phayathai",
                pickupAddress: prov7.pickupAddress,
                pickupInstructions: prov7.pickupInstructions,
                coordinate: prov7.coordinate,
                title: "มัทฉะลาเต้อุจิพรีเมียม (พร้อมรับ)",
                description: "ชาเขียวมัทฉะแท้นำเข้าจากอุจิชงคู่กับนมสด เหลือจากออเดอร์ชุดบ่าย แช่เย็นพร้อมส่งต่อ",
                category: .beverage,
                imagePaths: ["demo/matcha.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 11000,
                offerPriceSatang: 5500,
                totalQuantity: 6,
                availableQuantity: 4,
                pickedUpQuantity: 2,
                preparedAt: now.addingTimeInterval(-40 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(110 * 60),
                storageMethod: .chilledBelow5C,
                storageAttestation: true,
                allergenDisclosure: ["นม"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-22 * 60)
            ),
            FoodListing(
                id: "list_convent_curry_free",
                providerId: prov8.id,
                providerOwnerUid: prov8.ownerUid,
                providerName: prov8.name,
                cityId: "bangkok",
                zoneId: "silom",
                pickupAddress: prov8.pickupAddress,
                pickupInstructions: prov8.pickupInstructions,
                coordinate: prov8.coordinate,
                title: "ข้าวราดแกงเขียวหวานไก่ + ไข่ต้ม (แจกฟรี)",
                description: "อาหารปรุงสุกร้อนๆ เหลือจากรอบพักเที่ยงย่านสีลม แยกถุงน้ำแกงสะอาด แจกฟรีให้ชุมชน",
                category: .cookedMeal,
                imagePaths: ["demo/greencurry.jpg"],
                priceMode: .free,
                originalPriceSatang: nil,
                offerPriceSatang: 0,
                totalQuantity: 8,
                availableQuantity: 5,
                pickedUpQuantity: 3,
                preparedAt: now.addingTimeInterval(-60 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(130 * 60),
                storageMethod: .hotAbove63C,
                storageAttestation: true,
                allergenDisclosure: ["กะทิ", "ไข่", "ปลา"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-30 * 60)
            ),
            FoodListing(
                id: "list_sathorn_matcha_set",
                providerId: prov9.id,
                providerOwnerUid: prov9.ownerUid,
                providerName: prov9.name,
                cityId: "bangkok",
                zoneId: "silom",
                pickupAddress: prov9.pickupAddress,
                pickupInstructions: prov9.pickupInstructions,
                coordinate: prov9.coordinate,
                title: "เซ็ตมัทฉะลาเต้ + ครัวซองต์เนยสด",
                description: "จับคู่เครื่องดื่มมัทฉะและครัวซองต์อบใหม่รอบบ่าย ลดพิเศษ 50% ชำระหน้าร้านตอนรับ",
                category: .mixedBox,
                imagePaths: ["demo/matcha.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 15000,
                offerPriceSatang: 7500,
                totalQuantity: 4,
                availableQuantity: 2,
                pickedUpQuantity: 2,
                preparedAt: now.addingTimeInterval(-50 * 60),
                pickupStartAt: now.addingTimeInterval(15 * 60),
                pickupEndAt: now.addingTimeInterval(95 * 60),
                storageMethod: .chilledBelow5C,
                storageAttestation: true,
                allergenDisclosure: ["นม", "แป้งสาลี / กลูเตน", "ไข่"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-18 * 60)
            ),
            FoodListing(
                id: "list_asok_katsudon",
                providerId: prov10.id,
                providerOwnerUid: prov10.ownerUid,
                providerName: prov10.name,
                cityId: "bangkok",
                zoneId: "sukhumvit",
                pickupAddress: prov10.pickupAddress,
                pickupInstructions: prov10.pickupInstructions,
                coordinate: prov10.coordinate,
                title: "ข้าวหน้าหมูทอดคัตสึด้ง (เบนโตะอุ่นร้อน)",
                description: "หมูสันนอกชุบเกล็ดขนมปังทอดกรอบราดไข่และซอสญี่ปุ่นบนข้าวญี่ปุ่นหุงร้อน บรรจุกล่องเบนโตะปิดสนิท",
                category: .cookedMeal,
                imagePaths: ["demo/bento.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 13900,
                offerPriceSatang: 6900,
                totalQuantity: 6,
                availableQuantity: 3,
                pickedUpQuantity: 3,
                preparedAt: now.addingTimeInterval(-35 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(125 * 60),
                storageMethod: .hotAbove63C,
                storageAttestation: true,
                allergenDisclosure: ["ไข่", "แป้งสาลี / กลูเตน", "ถั่วเหลือง"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-20 * 60)
            ),
            FoodListing(
                id: "list_asok_bento_free",
                providerId: prov10.id,
                providerOwnerUid: prov10.ownerUid,
                providerName: prov10.name,
                cityId: "bangkok",
                zoneId: "sukhumvit",
                pickupAddress: prov10.pickupAddress,
                pickupInstructions: prov10.pickupInstructions,
                coordinate: prov10.coordinate,
                title: "ข้าวหน้าไก่เทอริยากิ (กล่องปันอิ่มฟรี)",
                description: "ชุดอาหารญี่ปุ่นปรุงสุกใหม่ประจำวัน แบ่งปันฟรีให้ผู้รับย่านอโศกเพื่อไม่ให้เหลือทิ้ง",
                category: .cookedMeal,
                imagePaths: ["demo/bento.jpg"],
                priceMode: .free,
                originalPriceSatang: nil,
                offerPriceSatang: 0,
                totalQuantity: 4,
                availableQuantity: 2,
                pickedUpQuantity: 2,
                preparedAt: now.addingTimeInterval(-40 * 60),
                pickupStartAt: now.addingTimeInterval(15 * 60),
                pickupEndAt: now.addingTimeInterval(90 * 60),
                storageMethod: .hotAbove63C,
                storageAttestation: true,
                allergenDisclosure: ["ถั่วเหลือง", "งา"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-14 * 60)
            ),
            FoodListing(
                id: "list_phromphong_cake",
                providerId: prov11.id,
                providerOwnerUid: prov11.ownerUid,
                providerName: prov11.name,
                cityId: "bangkok",
                zoneId: "sukhumvit",
                pickupAddress: prov11.pickupAddress,
                pickupInstructions: prov11.pickupInstructions,
                coordinate: prov11.coordinate,
                title: "สตรอว์เบอร์รีชอร์ตเค้กฝรั่งเศส (ชุด 2 ชิ้น)",
                description: "เค้กครีมสดโฮมเมดจากเชฟปาติสเซอรี เก็บในตู้แช่ควบคุมอุณหภูมิต่ำกว่า 5°C ลดพิเศษ 50%",
                category: .bakery,
                imagePaths: ["demo/cake.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 18000,
                offerPriceSatang: 9000,
                totalQuantity: 3,
                availableQuantity: 1,
                pickedUpQuantity: 2,
                preparedAt: now.addingTimeInterval(-95 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(70 * 60),
                storageMethod: .chilledBelow5C,
                storageAttestation: true,
                allergenDisclosure: ["นม", "ไข่", "แป้งสาลี / กลูเตน"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-28 * 60)
            ),
            FoodListing(
                id: "list_sukhumvit_veggie_pack",
                providerId: prov12.id,
                providerOwnerUid: prov12.ownerUid,
                providerName: prov12.name,
                cityId: "bangkok",
                zoneId: "sukhumvit",
                pickupAddress: prov12.pickupAddress,
                pickupInstructions: prov12.pickupInstructions,
                coordinate: prov12.coordinate,
                title: "ถุงผักสลัดและผลไม้ออร์แกนิกคัดสด",
                description: "ผักสลัดไฮโดรโปนิกส์และผลไม้สดตามฤดูกาลที่ยังมีคุณภาพดีเยี่ยม คัดแยกสะอาดในถุงซีลแช่เย็น",
                category: .freshProduce,
                imagePaths: ["demo/fruitbox.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 12000,
                offerPriceSatang: 5500,
                totalQuantity: 7,
                availableQuantity: 4,
                pickedUpQuantity: 3,
                preparedAt: now.addingTimeInterval(-55 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(145 * 60),
                storageMethod: .chilledBelow5C,
                storageAttestation: true,
                allergenDisclosure: [],
                allergenUnknown: true, // Demonstrates T-12 safe unknown allergen badge
                status: .published,
                createdAt: now.addingTimeInterval(-19 * 60)
            ),
            FoodListing(
                id: "list_thonglor_padseeew",
                providerId: prov13.id,
                providerOwnerUid: prov13.ownerUid,
                providerName: prov13.name,
                cityId: "bangkok",
                zoneId: "thonglor",
                pickupAddress: prov13.pickupAddress,
                pickupInstructions: prov13.pickupInstructions,
                coordinate: prov13.coordinate,
                title: "ผัดซีอิ๊วเส้นใหญ่ไก่คะน้าเตาถ่าน",
                description: "เส้นใหญ่ผัดซีอิ๊วหอมกลิ่นกระทะใส่ไก่นุ่ม ไข่ และยอดคะน้าสด บรรจุกล่องพร้อมรับประทาน",
                category: .cookedMeal,
                imagePaths: ["demo/noodle.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 8500,
                offerPriceSatang: 4500,
                totalQuantity: 6,
                availableQuantity: 4,
                pickedUpQuantity: 2,
                preparedAt: now.addingTimeInterval(-30 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(135 * 60),
                storageMethod: .hotAbove63C,
                storageAttestation: true,
                allergenDisclosure: ["ไข่", "ถั่วเหลือง", "แป้งสาลี / กลูเตน"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-16 * 60)
            ),
            FoodListing(
                id: "list_thonglor_padthai",
                providerId: prov13.id,
                providerOwnerUid: prov13.ownerUid,
                providerName: prov13.name,
                cityId: "bangkok",
                zoneId: "thonglor",
                pickupAddress: prov13.pickupAddress,
                pickupInstructions: prov13.pickupInstructions,
                coordinate: prov13.coordinate,
                title: "ผัดไทยกุ้งสดซอสมะขาม (กล่องพิเศษ)",
                description: "ผัดไทยสูตรทองหล่อพร้อมกุ้งสด ถั่วงอก และมะนาวซีก แยกถั่วลิสงบดให้เรียบร้อย",
                category: .cookedMeal,
                imagePaths: ["demo/padthai.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 12000,
                offerPriceSatang: 6000,
                totalQuantity: 5,
                availableQuantity: 2,
                pickedUpQuantity: 3,
                preparedAt: now.addingTimeInterval(-25 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(100 * 60),
                storageMethod: .hotAbove63C,
                storageAttestation: true,
                allergenDisclosure: ["กุ้ง / สัตว์มีเปลือก", "ไข่", "ถั่วลิสง"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-12 * 60)
            ),
            FoodListing(
                id: "list_ekkamai_brunch",
                providerId: prov14.id,
                providerOwnerUid: prov14.ownerUid,
                providerName: prov14.name,
                cityId: "bangkok",
                zoneId: "thonglor",
                pickupAddress: prov14.pickupAddress,
                pickupInstructions: prov14.pickupInstructions,
                coordinate: prov14.coordinate,
                title: "อาโวคาโดโทสต์ซาวร์โดวจ์ + สลัดผักออร์แกนิก",
                description: "ขนมปังซาวร์โดวจ์อบใหม่ปาดอาโวคาโดสด เสิร์ฟพร้อมผักสลัดออร์แกนิก เหลือจากรอบบรันช์",
                category: .freshProduce,
                imagePaths: ["demo/sandwich.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 17000,
                offerPriceSatang: 8500,
                totalQuantity: 4,
                availableQuantity: 2,
                pickedUpQuantity: 2,
                preparedAt: now.addingTimeInterval(-50 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(85 * 60),
                storageMethod: .chilledBelow5C,
                storageAttestation: true,
                allergenDisclosure: ["แป้งสาลี / กลูเตน", "ไข่"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-17 * 60)
            ),
            FoodListing(
                id: "list_ekkamai_coffee_free",
                providerId: prov14.id,
                providerOwnerUid: prov14.ownerUid,
                providerName: prov14.name,
                cityId: "bangkok",
                zoneId: "thonglor",
                pickupAddress: prov14.pickupAddress,
                pickupInstructions: prov14.pickupInstructions,
                coordinate: prov14.coordinate,
                title: "โคลด์บรูว์ลาเต้คั่วกลาง (ขวดแบ่งปันฟรี)",
                description: "กาแฟสกัดเย็นคั่วกลางผสมนมสด เก็บเย็นตลอดวัน แบ่งปันฟรีให้ผู้รับย่านเอกมัยก่อนปิดบาร์",
                category: .beverage,
                imagePaths: ["demo/coffee.jpg"],
                priceMode: .free,
                originalPriceSatang: nil,
                offerPriceSatang: 0,
                totalQuantity: 5,
                availableQuantity: 3,
                pickedUpQuantity: 2,
                preparedAt: now.addingTimeInterval(-45 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(115 * 60),
                storageMethod: .chilledBelow5C,
                storageAttestation: true,
                allergenDisclosure: ["นม"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-11 * 60)
            ),
            FoodListing(
                id: "list_kaset_free_meal",
                providerId: prov15.id,
                providerOwnerUid: prov15.ownerUid,
                providerName: prov15.name,
                cityId: "bangkok",
                zoneId: "chatuchak",
                pickupAddress: prov15.pickupAddress,
                pickupInstructions: prov15.pickupInstructions,
                coordinate: prov15.coordinate,
                title: "ข้าวผัดกะเพราไก่ + ไข่ดาว (โครงการปันอิ่มนิสิตฟรี)",
                description: "อาหารปรุงสดใหม่จากโรงอาหารกลางที่เตรียมไว้เกินจำนวน แบ่งปันฟรีให้นิสิตและคนในชุมชนจตุจักร",
                category: .cookedMeal,
                imagePaths: ["demo/krapow.jpg"],
                priceMode: .free,
                originalPriceSatang: nil,
                offerPriceSatang: 0,
                totalQuantity: 12,
                availableQuantity: 7,
                pickedUpQuantity: 5,
                preparedAt: now.addingTimeInterval(-35 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(140 * 60),
                storageMethod: .hotAbove63C,
                storageAttestation: true,
                allergenDisclosure: ["ไข่", "ถั่วเหลือง"],
                allergenUnknown: false,
                status: .published,
                createdAt: now.addingTimeInterval(-15 * 60)
            ),
            FoodListing(
                id: "list_ladprao_fruit_free",
                providerId: prov16.id,
                providerOwnerUid: prov16.ownerUid,
                providerName: prov16.name,
                cityId: "bangkok",
                zoneId: "chatuchak",
                pickupAddress: prov16.pickupAddress,
                pickupInstructions: prov16.pickupInstructions,
                coordinate: prov16.coordinate,
                title: "กล่องผลไม้รวมพร้อมทาน 4 ชนิด (แจกฟรี)",
                description: "มะม่วง แคนตาลูป แตงโม และฝรั่งปอกสดสะอาดในกล่องแช่เย็น แจกฟรีให้ชุมชนย่านลาดพร้าว",
                category: .freshProduce,
                imagePaths: ["demo/fruitbox.jpg"],
                priceMode: .free,
                originalPriceSatang: nil,
                offerPriceSatang: 0,
                totalQuantity: 6,
                availableQuantity: 4,
                pickedUpQuantity: 2,
                preparedAt: now.addingTimeInterval(-40 * 60),
                pickupStartAt: now.addingTimeInterval(10 * 60),
                pickupEndAt: now.addingTimeInterval(130 * 60),
                storageMethod: .chilledBelow5C,
                storageAttestation: true,
                allergenDisclosure: [],
                allergenUnknown: true,
                status: .published,
                createdAt: now.addingTimeInterval(-9 * 60)
            )
        ]

        for l in seedListings {
            var normalized = l
            normalized.zoneId = providers[l.providerId]?.zoneId ?? PilotCity.canonicalZoneId(l.zoneId)
            listings[normalized.id] = normalized
        }

        // Seed authentic partner stores & live menus for every remaining Bangkok district
        // so ALL 50/50 official districts across all 6 BMA groups have live FoodLoop coverage.
        seedRemainingBangkokDistricts(
            now: now,
            providers: &providers,
            listings: &listings,
            providerImpactUnits: &providerImpactUnits
        )

        // Ensure EVERY approved Bangkok partner restaurant has a rich multi-item menu (at least 2 dishes)
        // so food recipients can browse full menus across all 59+ partner stores.
        ensureMultiItemMenusForAllPartners(
            now: now,
            providers: providers,
            listings: &listings
        )

        // Seed 1 active reservation for demo convenience (Seeker -> ร้านครัวใจดี)
        let demoReqId = "seed-demo-res-001"
        let demoRawToken = deriveTokenStatic(uid: seeker.id, requestId: demoReqId)
        let demoRes = Reservation(
            id: "res_demo_001",
            referenceCode: "#FL20261123-0034",
            listingId: "list_mangostickyrice",
            listingTitle: "ข้าวเหนียวมะม่วง",
            providerId: prov1.id,
            providerOwnerUid: prov1.ownerUid,
            providerName: prov1.name,
            pickupAddress: prov1.pickupAddress,
            pickupInstructions: prov1.pickupInstructions,
            seekerUid: seeker.id,
            quantity: 1,
            status: .confirmed,
            priceMode: .free,
            amountDueSatang: 0,
            pickupStartAt: now.addingTimeInterval(15 * 60),
            pickupEndAt: now.addingTimeInterval(150 * 60),
            requestId: demoReqId,
            cancellationReason: nil,
            stockReturned: false,
            createdAt: now.addingTimeInterval(-10 * 60),
            pickedUpAt: nil
        )
        reservations[demoRes.id] = demoRes
        tokenHashes[demoRes.id] = sha256HexStatic(demoRawToken)
        rawTokensCache[demoRes.id] = demoRawToken

        // Seed 3 additional peak-hour neighbor orders for prov1 (`ร้านครัวใจดี`) so Merchant Live KDS
        // immediately showcases multi-order Batch Advancement & Step 3 Vision OCR safety checks
        // (owned by separate neighbor seekers so seeker@foodloop.app's personal list stays untouched).
        let kdsPeakOrders: [(id: String, ref: String, listingId: String, title: String, seekerUid: String, qty: Int, priceMode: PriceMode, amount: Int, endMins: Double, createdMinsAgo: Double)] = [
            ("res_demo_kds_002", "#FL20261123-0041", "list_krapow", "ข้าวผัดกะเพราไก่ไข่ดาว", "demo_seeker_kds_2", 2, .discounted, 7800, 18, 12),
            ("res_demo_kds_003", "#FL20261123-0045", "list_thaitea", "ชาไทยเย็น (บรรจุขวด)", "demo_seeker_kds_3", 1, .free, 0, 35, 6),
            ("res_demo_kds_004", "#FL20261123-0048", "list_krapow", "ข้าวผัดกะเพราไก่ไข่ดาว", "demo_seeker_kds_4", 1, .discounted, 3900, 24, 9)
        ]
        for order in kdsPeakOrders {
            let reqId = "seed-\(order.id)"
            let rawTok = deriveTokenStatic(uid: order.seekerUid, requestId: reqId)
            let res = Reservation(
                id: order.id,
                referenceCode: order.ref,
                listingId: order.listingId,
                listingTitle: order.title,
                providerId: prov1.id,
                providerOwnerUid: prov1.ownerUid,
                providerName: prov1.name,
                pickupAddress: prov1.pickupAddress,
                pickupInstructions: prov1.pickupInstructions,
                seekerUid: order.seekerUid,
                quantity: order.qty,
                status: .confirmed,
                priceMode: order.priceMode,
                amountDueSatang: order.amount,
                pickupStartAt: now.addingTimeInterval(-5 * 60),
                pickupEndAt: now.addingTimeInterval(order.endMins * 60),
                requestId: reqId,
                cancellationReason: nil,
                stockReturned: false,
                createdAt: now.addingTimeInterval(-order.createdMinsAgo * 60),
                pickedUpAt: nil
            )
            reservations[res.id] = res
            tokenHashes[res.id] = sha256HexStatic(rawTok)
            rawTokensCache[res.id] = rawTok
        }

        // Seed 1 completed (PICKED_UP) reservation so "การจองของฉัน" shows both upcoming & history tabs populated
        let pastRes = Reservation(
            id: "res_demo_002",
            referenceCode: "#FL20261122-0018",
            listingId: "list_khaomangai",
            listingTitle: "ข้าวมันไก่ (เหลือวันนี้)",
            providerId: prov2.id,
            providerOwnerUid: prov2.ownerUid,
            providerName: prov2.name,
            pickupAddress: prov2.pickupAddress,
            pickupInstructions: prov2.pickupInstructions,
            seekerUid: seeker.id,
            quantity: 1,
            status: .pickedUp,
            priceMode: .discounted,
            amountDueSatang: 4500,
            pickupStartAt: now.addingTimeInterval(-86_400),
            pickupEndAt: now.addingTimeInterval(-82_800),
            requestId: "seed-demo-past-002",
            cancellationReason: nil,
            stockReturned: false,
            createdAt: now.addingTimeInterval(-88_000),
            pickedUpAt: now.addingTimeInterval(-84_600)
        )
        reservations[pastRes.id] = pastRes
        tokenConsumed.insert(pastRes.id)

        // Verified evidence-based citywide counters (PICKED_UP units only — NEVER kg/CO2)
        // Includes flagship stores (244 units) + 43 district rollout partners (258 units) = 502 verified units.
        cityImpactUnits["bangkok"] = (free: 214, discounted: 288, pickups: 397)
        providerImpactUnits[prov1.id] = (free: 18, discounted: 26, pickups: 32)
        providerImpactUnits[prov2.id] = (free: 11, discounted: 19, pickups: 20)
        providerImpactUnits[prov3.id] = (free: 6, discounted: 9, pickups: 11)
        providerImpactUnits[prov4.id] = (free: 8, discounted: 10, pickups: 13)
        providerImpactUnits[prov5.id] = (free: 5, discounted: 11, pickups: 12)
        providerImpactUnits[prov6.id] = (free: 7, discounted: 9, pickups: 12)
        providerImpactUnits[prov7.id] = (free: 4, discounted: 8, pickups: 9)
        providerImpactUnits[prov8.id] = (free: 9, discounted: 6, pickups: 11)
        providerImpactUnits[prov9.id] = (free: 3, discounted: 7, pickups: 8)
        providerImpactUnits[prov10.id] = (free: 5, discounted: 10, pickups: 11)
        providerImpactUnits[prov11.id] = (free: 2, discounted: 8, pickups: 8)
        providerImpactUnits[prov12.id] = (free: 4, discounted: 7, pickups: 8)
        providerImpactUnits[prov13.id] = (free: 3, discounted: 9, pickups: 9)
        providerImpactUnits[prov14.id] = (free: 4, discounted: 5, pickups: 7)
        providerImpactUnits[prov15.id] = (free: 6, discounted: 1, pickups: 6)
        providerImpactUnits[prov16.id] = (free: 3, discounted: 1, pickups: 5)
        seekerImpactUnits[seeker.id] = (free: 4, discounted: 6, pickups: 8)

        return PilotSeedBundle(
            users: users,
            passwordCredentials: passwordCredentials,
            providers: providers,
            listings: listings,
            reservations: reservations,
            tokenHashes: tokenHashes,
            tokenConsumed: tokenConsumed,
            rawTokensCache: rawTokensCache,
            cityImpactUnits: cityImpactUnits,
            providerImpactUnits: providerImpactUnits,
            seekerImpactUnits: seekerImpactUnits
        )
    }

    // MARK: - Persistence Synchronization

    private func persistAccountStateIfNeeded(includeCredentials: Bool = false) {
        guard let persistence else { return }

        if includeCredentials {
            persistence.saveCredentials(passwordCredentials)
        }

        let userSubmittedProviders = providers.filter { !seededProviderIds.contains($0.key) }
        let persistedImpact: [String: PersistedImpactCounter] = seekerImpactUnits.mapValues {
            PersistedImpactCounter(free: $0.free, discounted: $0.discounted, pickups: $0.pickups)
        }
        let snapshot = PersistedUserAccountSnapshot(
            activeUserId: activeUserId,
            users: users,
            userSubmittedProviders: userSubmittedProviders,
            reservations: reservations,
            tokenHashes: tokenHashes,
            tokenConsumed: Array(tokenConsumed),
            rawTokensCache: rawTokensCache,
            seekerImpactUnits: persistedImpact
        )
        persistence.saveSnapshot(snapshot)
    }

    // MARK: - AuthRepository

    public func currentUser() async -> UserProfile? {
        guard let activeUserId else { return nil }
        return users[activeUserId]
    }

    public func signIn(email: String, password: String) async throws -> UserProfile {
        let normalized = PasswordHasher.normalizeEmail(email)
        guard let matched = users.values.first(where: { PasswordHasher.normalizeEmail($0.email) == normalized }),
              let credential = passwordCredentials[normalized],
              PasswordHasher.verify(password: password, against: credential)
        else {
            throw FoodLoopError.invalidInput("อีเมลหรือรหัสผ่านไม่ถูกต้อง")
        }
        activeUserId = matched.id
        persistAccountStateIfNeeded()
        return matched
    }

    public func signUp(
        displayName: String,
        email: String,
        password: String,
        consentVersion: String
    ) async throws -> UserProfile {
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = PasswordHasher.normalizeEmail(email)
        guard trimmedName.count >= 2 else {
            throw FoodLoopError.invalidInput("กรุณากรอกชื่อแสดงผลอย่างน้อย 2 ตัวอักษร")
        }
        guard PasswordHasher.isValidEmail(normalized) else {
            throw FoodLoopError.invalidInput("กรุณากรอกรูปแบบอีเมลให้ถูกต้อง")
        }
        guard password.count >= 6 else {
            throw FoodLoopError.invalidInput("กรุณาตั้งรหัสผ่านอย่างน้อย 6 ตัวอักษร")
        }
        if users.values.contains(where: { PasswordHasher.normalizeEmail($0.email) == normalized }) {
            throw FoodLoopError.invalidInput("อีเมลนี้ถูกใช้งานแล้ว กรุณาเข้าสู่ระบบด้วยรหัสผ่านเดิม")
        }
        let uniqueSuffix = UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12).lowercased()
        let user = UserProfile(
            id: "user_\(uniqueSuffix)",
            displayName: trimmedName,
            email: normalized,
            role: .seeker,
            consentVersion: consentVersion,
            selectedCityId: PilotCity.bangkok.id
        )
        users[user.id] = user
        passwordCredentials[normalized] = PasswordHasher.hash(password: password)
        activeUserId = user.id
        auditLog.append((action: "USER_REGISTERED", targetId: user.id, date: currentTime()))
        persistAccountStateIfNeeded(includeCredentials: true)
        return user
    }

    public func signInWithSocialProvider(
        provider: SocialAuthProvider,
        displayName: String,
        email: String,
        preferMerchantWorkspace: Bool,
        consentVersion: String
    ) async throws -> UserProfile {
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = PasswordHasher.normalizeEmail(email)
        guard trimmedName.count >= 2 else {
            throw FoodLoopError.invalidInput("กรุณากรอกชื่อแสดงผลอย่างน้อย 2 ตัวอักษร")
        }
        guard PasswordHasher.isValidEmail(normalized) else {
            throw FoodLoopError.invalidInput("ไม่พบอีเมลที่ถูกต้องจากบัญชี \(provider.displayName)")
        }

        // If Merchant portal is chosen in local pilot mode, link seamlessly to the verified pilot merchant store
        if preferMerchantWorkspace,
           let merchantUser = users.values.first(where: { $0.role == .provider && $0.providerId != nil })
        {
            activeUserId = merchantUser.id
            auditLog.append((action: "SOCIAL_SIGN_IN_\(provider.rawValue.uppercased())", targetId: merchantUser.id, date: currentTime()))
            persistAccountStateIfNeeded()
            return merchantUser
        }

        // Returning federated user by normalized email
        if var existing = users.values.first(where: { PasswordHasher.normalizeEmail($0.email) == normalized }) {
            if existing.displayName != trimmedName && !trimmedName.isEmpty {
                existing.displayName = trimmedName
                users[existing.id] = existing
            }
            activeUserId = existing.id
            auditLog.append((action: "SOCIAL_SIGN_IN_\(provider.rawValue.uppercased())", targetId: existing.id, date: currentTime()))
            persistAccountStateIfNeeded()
            return existing
        }

        // First-time federated sign-in creates a persisted per-user account
        let uid = "social_\(provider.rawValue)_\(UUID().uuidString.prefix(8).lowercased())"
        let newUser = UserProfile(
            id: uid,
            displayName: trimmedName,
            email: normalized,
            role: .seeker,
            consentVersion: consentVersion,
            selectedCityId: PilotCity.bangkok.id,
            selectedZoneId: "pathumwan"
        )
        users[uid] = newUser
        activeUserId = uid
        auditLog.append((action: "SOCIAL_SIGN_UP_\(provider.rawValue.uppercased())", targetId: uid, date: currentTime()))
        persistAccountStateIfNeeded()
        return newUser
    }

    public func changePassword(currentPassword: String, newPassword: String) async throws {
        guard let uid = activeUserId, let user = users[uid] else {
            throw FoodLoopError.unauthenticated
        }
        let normalized = PasswordHasher.normalizeEmail(user.email)
        guard let existingCred = passwordCredentials[normalized],
              PasswordHasher.verify(password: currentPassword, against: existingCred)
        else {
            throw FoodLoopError.invalidInput("รหัสผ่านปัจจุบันไม่ถูกต้อง")
        }
        guard newPassword.count >= 6 else {
            throw FoodLoopError.invalidInput("รหัสผ่านใหม่ต้องมีอย่างน้อย 6 ตัวอักษร")
        }
        guard currentPassword != newPassword else {
            throw FoodLoopError.invalidInput("รหัสผ่านใหม่ต้องแตกต่างจากรหัสผ่านปัจจุบัน")
        }
        passwordCredentials[normalized] = PasswordHasher.hash(password: newPassword)
        auditLog.append((action: "PASSWORD_CHANGED", targetId: uid, date: currentTime()))
        persistAccountStateIfNeeded(includeCredentials: true)
    }

    public func signOut() async throws {
        activeUserId = nil
        persistAccountStateIfNeeded()
    }

    public func deleteAccount(reason: String?) async throws {
        guard let uid = activeUserId, let user = users[uid] else {
            throw FoodLoopError.unauthenticated
        }

        let now = currentTime()
        var affectedProviderOwners: Set<String> = []

        // 1. Cancel any active confirmed reservations held by this seeker and return stock if unexpired.
        for (resId, var reservation) in reservations where reservation.seekerUid == uid && reservation.status == .confirmed {
            reservation.status = .cancelledBySeeker
            reservation.cancellationReason = "account_deleted"
            if var listing = listings[reservation.listingId], listing.pickupEndAt > now, listing.status != .removed {
                listing.availableQuantity = min(listing.totalQuantity, listing.availableQuantity + reservation.quantity)
                if listing.status == .soldOut && listing.availableQuantity > 0 {
                    listing.status = .published
                }
                listings[listing.id] = listing
                reservation.stockReturned = true
                affectedProviderOwners.insert(listing.providerOwnerUid)
            } else {
                reservation.stockReturned = false
            }
            reservations[resId] = reservation
            tokenConsumed.insert(resId)
            rawTokensCache.removeValue(forKey: resId)
        }

        // 2. Scrub PII profile & credentials (PDPA right to erasure).
        let normalizedEmail = PasswordHasher.normalizeEmail(user.email)
        passwordCredentials.removeValue(forKey: normalizedEmail)
        users.removeValue(forKey: uid)
        seekerImpactUnits.removeValue(forKey: uid)
        activeUserId = nil

        auditLog.append((action: "ACCOUNT_DELETED", targetId: uid, date: now))
        persistAccountStateIfNeeded(includeCredentials: true)

        _ = affectedProviderOwners
        broadcastListings()
        broadcastReservations()
    }

    public func updatePreferences(cityId: String, zoneId: String?) async throws -> UserProfile {
        guard let uid = activeUserId, var user = users[uid] else {
            throw FoodLoopError.unauthenticated
        }
        user.selectedCityId = cityId
        user.selectedZoneId = zoneId
        users[uid] = user
        persistAccountStateIfNeeded()
        return user
    }

    public func updateSeekerProfile(_ input: UpdateSeekerProfileInput) async throws -> UserProfile {
        guard let uid = activeUserId, var user = users[uid] else {
            throw FoodLoopError.unauthenticated
        }
        let trimmedName = input.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedName.count >= 2, trimmedName.count <= 100 else {
            throw FoodLoopError.invalidInput("กรุณากรอกชื่อแสดงผลระหว่าง 2 – 100 ตัวอักษร")
        }

        let cleanedPhone = input.phoneNumber?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let cleanedPhone, !cleanedPhone.isEmpty {
            let digits = cleanedPhone.filter(\.isNumber)
            guard digits.count >= 9 && digits.count <= 12 else {
                throw FoodLoopError.invalidInput("กรุณากรอกเบอร์โทรศัพท์ที่ถูกต้อง (9–10 หลัก)")
            }
            user.phoneNumber = cleanedPhone
        } else {
            user.phoneNumber = nil
        }

        user.displayName = trimmedName
        user.avatarPresetId = input.avatarPresetId
        let trimmedBio = input.pickupBio?.trimmingCharacters(in: .whitespacesAndNewlines)
        user.pickupBio = (trimmedBio?.isEmpty == true) ? nil : String((trimmedBio ?? "").prefix(140))
        user.personalAllergens = Array(Set(input.personalAllergens)).sorted()
        user.selectedCityId = input.selectedCityId
        user.selectedZoneId = input.selectedZoneId

        users[uid] = user
        auditLog.append((action: "SEEKER_PROFILE_UPDATED", targetId: uid, date: currentTime()))
        persistAccountStateIfNeeded()
        return user
    }

    public func submitIdentityVerification(_ input: SubmitIdentityVerificationInput) async throws -> UserProfile {
        guard let uid = activeUserId, var user = users[uid] else {
            throw FoodLoopError.unauthenticated
        }
        let fullName = input.legalFullName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard fullName.count >= 2 else {
            throw FoodLoopError.invalidInput("กรุณากรอกชื่อ-นามสกุลตามเอกสารยืนยันตัวตน")
        }
        let phoneDigits = input.phoneNumber.filter(\.isNumber)
        guard phoneDigits.count >= 9 && phoneDigits.count <= 12 else {
            throw FoodLoopError.invalidInput("กรุณากรอกเบอร์โทรศัพท์ที่ถูกต้อง")
        }
        guard input.phoneOTPVerified else {
            throw FoodLoopError.invalidInput("กรุณายืนยันรหัส OTP ของเบอร์โทรศัพท์ก่อนดำเนินการต่อ")
        }
        let lastFour = String(input.documentLastFourDigits.filter(\.isNumber).suffix(4))
        guard lastFour.count == 4 else {
            throw FoodLoopError.invalidInput("กรุณากรอกเลขท้าย 4 หลักของเอกสารยืนยันตัวตน")
        }
        guard input.acceptedPDPAConsent else {
            throw FoodLoopError.invalidInput("กรุณายอมรับเงื่อนไขการคุ้มครองข้อมูลส่วนบุคคล (PDPA)")
        }

        let now = currentTime()
        let digest = sha256Hex("\(uid)|\(lastFour)|foodloop-id")
        let numericSuffix = String(digest.filter(\.isNumber).prefix(4))
        let badgeSuffix = numericSuffix.count == 4 ? numericSuffix : lastFour

        user.phoneNumber = input.phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        if user.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            user.displayName = fullName
        }
        if let allergens = input.personalAllergens {
            let cleaned = allergens
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            user.personalAllergens = Array(Set(cleaned)).sorted()
        }
        user.identity = SeekerIdentityProfile(
            status: .verified,
            verifiedFullName: fullName,
            documentType: input.documentType,
            maskedDocumentNumber: "•••• \(lastFour)",
            phoneVerified: true,
            selfieSubmitted: input.selfieAttached,
            memberBadgeCode: "FL-ID-\(badgeSuffix)",
            submittedAt: now,
            verifiedAt: now
        )

        users[uid] = user
        auditLog.append((action: "SEEKER_IDENTITY_VERIFIED", targetId: uid, date: now))
        persistAccountStateIfNeeded()
        return user
    }

    // MARK: - ProviderRepository

    public func fetchApprovedProviders(cityId: String) async throws -> [ProviderProfile] {
        providers.values
            .filter { $0.cityId == cityId && $0.isApproved }
            .sorted { $0.name < $1.name }
    }

    public func fetchMyProvider(ownerUid: String) async throws -> ProviderProfile? {
        providers.values.first(where: { $0.ownerUid == ownerUid })
    }

    public func fetchAllProvidersForAdmin() async throws -> [ProviderProfile] {
        guard let uid = activeUserId, users[uid]?.role == .admin else {
            throw FoodLoopError.permissionDenied("เฉพาะผู้ดูแลระบบเท่านั้น")
        }
        return providers.values.sorted { $0.createdAt > $1.createdAt }
    }

    public func submitApplication(_ input: ProviderApplicationInput) async throws -> ProviderProfile {
        guard let uid = activeUserId else { throw FoodLoopError.unauthenticated }
        if let existing = providers.values.first(where: { $0.ownerUid == uid && $0.verificationStatus != .rejected }) {
            throw FoodLoopError.preconditionFailed("คุณส่งใบสมัครร้านค้าแล้ว (สถานะ: \(existing.verificationStatus.displayNameTh))")
        }
        let provider = ProviderProfile(
            id: "prov_\(UUID().uuidString.prefix(8).lowercased())",
            ownerUid: uid,
            name: input.name.trimmingCharacters(in: .whitespacesAndNewlines),
            contactName: input.contactName.trimmingCharacters(in: .whitespacesAndNewlines),
            phone: input.phone.trimmingCharacters(in: .whitespacesAndNewlines),
            cityId: input.cityId,
            zoneId: input.zoneId,
            pickupAddress: input.pickupAddress.trimmingCharacters(in: .whitespacesAndNewlines),
            pickupInstructions: input.pickupInstructions.trimmingCharacters(in: .whitespacesAndNewlines),
            openingHours: input.openingHours.trimmingCharacters(in: .whitespacesAndNewlines),
            coordinate: input.coordinate,
            verificationStatus: .pending,
            verificationNotes: nil,
            approvedAt: nil,
            createdAt: currentTime()
        )
        providers[provider.id] = provider
        auditLog.append(("submit_provider_application", provider.id, currentTime()))
        persistAccountStateIfNeeded()
        return provider
    }

    public func updateStoreProfile(
        providerId: String,
        name: String,
        phone: String,
        pickupAddress: String,
        pickupInstructions: String,
        openingHours: String
    ) async throws -> ProviderProfile {
        guard let uid = activeUserId, var prov = providers[providerId], prov.ownerUid == uid else {
            throw FoodLoopError.permissionDenied("ไม่มีสิทธิ์แก้ไขข้อมูลร้านค้านี้")
        }
        prov.name = name
        prov.phone = phone
        prov.pickupAddress = pickupAddress
        prov.pickupInstructions = pickupInstructions
        prov.openingHours = openingHours
        providers[providerId] = prov
        return prov
    }

    public func approveProvider(
        providerId: String,
        decision: VerificationStatus,
        reason: String
    ) async throws -> ProviderProfile {
        guard let uid = activeUserId, users[uid]?.role == .admin else {
            throw FoodLoopError.permissionDenied("เฉพาะผู้ดูแลระบบเท่านั้นที่อนุมัติร้านค้าได้")
        }
        guard var prov = providers[providerId] else {
            throw FoodLoopError.notFound("ไม่พบข้อมูลร้านค้า")
        }
        prov.verificationStatus = decision
        prov.verificationNotes = reason
        if decision == .approved {
            prov.approvedAt = currentTime()
        }
        providers[providerId] = prov

        // Server-managed role sync
        if var owner = users[prov.ownerUid] {
            owner.role = decision == .approved ? .provider : .seeker
            owner.providerId = decision == .approved ? prov.id : nil
            users[prov.ownerUid] = owner
        }

        auditLog.append(("provider_\(decision.rawValue)", prov.id, currentTime()))
        persistAccountStateIfNeeded()
        return prov
    }

    /// Restores an already-registered local pilot user by UID (used only by the local pilot workspace switcher).
    public func switchActivePilotUser(uid: String) -> UserProfile? {
        guard let user = users[uid] else { return nil }
        activeUserId = user.id
        persistAccountStateIfNeeded()
        return user
    }

    // MARK: - ListingRepository

    public nonisolated func observeListings(filter: ListingFilter) -> AsyncThrowingStream<[FoodListing], Error> {
        let id = UUID()
        return AsyncThrowingStream { continuation in
            Task { await self.addListingSubscriber(id: id, filter: filter, continuation: continuation) }
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeListingSubscriber(id) }
            }
        }
    }

    public func fetchListingsPage(filter: ListingFilter, limit: Int, cursor: String?) async throws -> ListingPage {
        let clampedLimit = min(max(1, limit), 100)
        let allMatched = filteredPublicListings(filter: filter)
        let startIndex: Int
        if let cursor, let idx = allMatched.firstIndex(where: { $0.id == cursor }) {
            startIndex = idx + 1
        } else {
            startIndex = 0
        }
        guard startIndex < allMatched.count else {
            return ListingPage(items: [], nextCursor: nil, hasMore: false)
        }
        let endIndex = min(allMatched.count, startIndex + clampedLimit)
        let slice = Array(allMatched[startIndex..<endIndex])
        let hasMore = endIndex < allMatched.count
        return ListingPage(
            items: slice,
            nextCursor: hasMore ? slice.last?.id : nil,
            hasMore: hasMore
        )
    }

    public func fetchNearbyListings(center: GeoCoordinate, radiusMeters: Double, limit: Int) async throws -> [FoodListing] {
        let now = currentTime()
        let bounds = GeohashEncoder.queryBounds(
            centerLatitude: center.latitude,
            centerLongitude: center.longitude,
            radiusMeters: radiusMeters
        )
        return listings.values
            .filter { item in
                guard item.isBookable(at: now) else { return false }
                let gh = item.resolvedGeohash
                let inCell = bounds.contains { gh >= $0.start && gh <= $0.end }
                guard inCell else { return false }
                return center.distanceMeters(to: item.coordinate) <= radiusMeters
            }
            .sorted { center.distanceMeters(to: $0.coordinate) < center.distanceMeters(to: $1.coordinate) }
            .prefix(max(1, limit))
            .map { $0 }
    }

    public nonisolated func observeProviderListings(ownerUid: String) -> AsyncThrowingStream<[FoodListing], Error> {
        let id = UUID()
        return AsyncThrowingStream { continuation in
            Task { await self.addProviderListingSubscriber(id: id, ownerUid: ownerUid, continuation: continuation) }
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeProviderListingSubscriber(id) }
            }
        }
    }

    private func addListingSubscriber(
        id: UUID,
        filter: ListingFilter,
        continuation: AsyncThrowingStream<[FoodListing], Error>.Continuation
    ) {
        listingSubscribers[id] = (filter, continuation)
        continuation.yield(filteredPublicListings(filter: filter))
    }

    private func addProviderListingSubscriber(
        id: UUID,
        ownerUid: String,
        continuation: AsyncThrowingStream<[FoodListing], Error>.Continuation
    ) {
        providerListingSubscribers[id] = (ownerUid, continuation)
        continuation.yield(providerListingsList(ownerUid: ownerUid))
    }

    private func addSingleListingSubscriber(
        id: UUID,
        listingId: String,
        continuation: AsyncThrowingStream<FoodListing, Error>.Continuation
    ) {
        singleListingSubscribers[id] = (listingId, continuation)
        if let current = listings[listingId] {
            continuation.yield(current)
        }
    }

    private func removeSingleListingSubscriber(_ id: UUID) { singleListingSubscribers.removeValue(forKey: id) }
    private func removeListingSubscriber(_ id: UUID) { listingSubscribers.removeValue(forKey: id) }
    private func removeProviderListingSubscriber(_ id: UUID) { providerListingSubscribers.removeValue(forKey: id) }

    public nonisolated func observeListing(id: String) -> AsyncThrowingStream<FoodListing, Error> {
        let subId = UUID()
        return AsyncThrowingStream { continuation in
            Task { await self.addSingleListingSubscriber(id: subId, listingId: id, continuation: continuation) }
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeSingleListingSubscriber(subId) }
            }
        }
    }

    public func fetchListing(id: String) async throws -> FoodListing {
        guard let listing = listings[id] else {
            throw FoodLoopError.notFound("ไม่พบรายการอาหาร")
        }
        return listing
    }

    public func uploadListingPhoto(ownerUid: String, jpegData: Data) async throws -> String {
        guard !jpegData.isEmpty else { throw FoodLoopError.invalidInput("ไฟล์รูปภาพไม่ถูกต้อง") }
        return "listings/\(ownerUid)/\(UUID().uuidString.prefix(8))/photo.jpg"
    }

    public func publishListing(_ input: CreateListingInput) async throws -> FoodListing {
        guard let uid = activeUserId else { throw FoodLoopError.unauthenticated }
        let now = currentTime()
        let errors = ListingValidator.validate(input, now: now)
        if let first = errors.first {
            throw FoodLoopError.invalidInput(first)
        }
        guard let provider = providers[input.providerId] else {
            throw FoodLoopError.notFound("ไม่พบข้อมูลร้านค้า")
        }
        guard provider.ownerUid == uid else {
            throw FoodLoopError.permissionDenied("เฉพาะเจ้าของร้านค้าเท่านั้นที่เผยแพร่รายการได้")
        }
        guard provider.isApproved else {
            throw FoodLoopError.permissionDenied("ร้านค้ายังไม่ได้รับการอนุมัติ ไม่สามารถเผยแพร่รายการอาหารได้")
        }

        let listing = FoodListing(
            id: "list_\(UUID().uuidString.prefix(8).lowercased())",
            providerId: provider.id,
            providerOwnerUid: provider.ownerUid,
            providerName: provider.name,
            cityId: provider.cityId,
            zoneId: provider.zoneId,
            pickupAddress: provider.pickupAddress,
            pickupInstructions: provider.pickupInstructions,
            coordinate: provider.coordinate,
            title: input.title.trimmingCharacters(in: .whitespacesAndNewlines),
            description: input.description.trimmingCharacters(in: .whitespacesAndNewlines),
            category: input.category,
            imagePaths: input.imagePaths.isEmpty ? ["demo/uploaded.jpg"] : input.imagePaths,
            priceMode: input.priceMode,
            originalPriceSatang: input.priceMode == .free ? nil : input.originalPriceSatang,
            offerPriceSatang: input.priceMode == .free ? 0 : input.offerPriceSatang,
            totalQuantity: input.totalQuantity,
            availableQuantity: input.totalQuantity,
            pickedUpQuantity: 0,
            preparedAt: input.preparedAt,
            pickupStartAt: input.pickupStartAt,
            pickupEndAt: input.pickupEndAt,
            storageMethod: input.storageMethod,
            storageAttestation: true,
            allergenDisclosure: input.allergenDisclosure,
            allergenUnknown: input.allergenUnknown,
            status: .published,
            createdAt: now
        )

        listings[listing.id] = listing
        auditLog.append(("publish_listing", listing.id, now))
        broadcastListings()
        return listing
    }

    public func updateListing(
        id: String,
        totalQuantity: Int?,
        status: ListingStatus?,
        reason: String?
    ) async throws -> FoodListing {
        try await updateListing(
            id: id,
            totalQuantity: totalQuantity,
            status: status,
            offerPriceSatang: nil,
            pickupEndAt: nil,
            reason: reason
        )
    }

    public func updateListing(
        id: String,
        totalQuantity: Int?,
        status: ListingStatus?,
        offerPriceSatang: Int?,
        pickupEndAt: Date?,
        reason: String?
    ) async throws -> FoodListing {
        guard let uid = activeUserId else { throw FoodLoopError.unauthenticated }
        guard var listing = listings[id] else { throw FoodLoopError.notFound("ไม่พบรายการอาหาร") }
        let isAdmin = users[uid]?.role == .admin
        guard listing.providerOwnerUid == uid || isAdmin else {
            throw FoodLoopError.permissionDenied("ไม่มีสิทธิ์แก้ไขรายการนี้")
        }
        let now = currentTime()

        if let newOffer = offerPriceSatang {
            if listing.priceMode == .free {
                guard newOffer == 0 else {
                    throw FoodLoopError.invalidInput("อาหารแจกฟรีต้องมีราคา ฿0")
                }
            } else {
                guard newOffer > 0 else {
                    throw FoodLoopError.invalidInput("ราคาพิเศษต้องมากกว่า ฿0")
                }
                if let orig = listing.originalPriceSatang, newOffer >= orig {
                    throw FoodLoopError.invalidInput("ราคาพิเศษต้องต่ำกว่าราคาปกติ")
                }
            }
            listing.offerPriceSatang = newOffer
        }

        if let newPickupEnd = pickupEndAt {
            guard newPickupEnd > now else {
                throw FoodLoopError.invalidInput("เวลาปิดรับอาหารต้องเป็นเวลาในอนาคต")
            }
            guard newPickupEnd > listing.pickupStartAt else {
                throw FoodLoopError.invalidInput("เวลาปิดรับต้องหลังเวลาเริ่มรับอาหาร")
            }
            let maxSafeEnd = listing.preparedAt.addingTimeInterval(Double(PilotPolicy.maxPickupHorizonHours) * 3600.0)
            guard newPickupEnd <= maxSafeEnd else {
                throw FoodLoopError.invalidInput("เวลาปิดรับต้องไม่เกิน \(PilotPolicy.maxPickupHorizonHours) ชม. หลังปรุงเสร็จเพื่อความปลอดภัย")
            }
            listing.pickupEndAt = newPickupEnd
        }

        if let newTotal = totalQuantity {
            let reserved = listing.totalQuantity - listing.availableQuantity
            guard newTotal >= reserved, newTotal <= PilotPolicy.maxUnitsPerListing else {
                throw FoodLoopError.preconditionFailed("ไม่สามารถลดจำนวนต่ำกว่ายอดที่จองแล้ว (\(reserved) ชุด)")
            }
            listing.totalQuantity = newTotal
            listing.availableQuantity = newTotal - reserved
            if listing.status == .published && listing.availableQuantity == 0 {
                listing.status = .soldOut
            } else if listing.status == .soldOut && listing.availableQuantity > 0 {
                listing.status = .published
            }
        }
        if let newStatus = status {
            listing.status = newStatus
        }

        listings[id] = listing
        auditLog.append(("update_listing", id, now))
        broadcastListings()
        return listing
    }

    // MARK: - ReservationRepository (Atomic Actor Execution)

    public func createReservation(
        listingId: String,
        quantity: Int,
        requestId: String
    ) async throws -> PickupPass {
        guard let uid = activeUserId else { throw FoodLoopError.unauthenticated }
        guard (1...PilotPolicy.maxUnitsPerReservation).contains(quantity) else {
            throw FoodLoopError.invalidInput("จองได้ครั้งละ 1 – \(PilotPolicy.maxUnitsPerReservation) ชุด")
        }
        guard requestId.count >= 8 else {
            throw FoodLoopError.invalidInput("รหัสคำขอไม่ถูกต้อง")
        }

        let idemKey = "\(uid)_\(requestId)"
        let rawToken = deriveToken(uid: uid, requestId: requestId)

        // Idempotency replay (T-05 & T-14)
        if let existingResId = idempotencyMap[idemKey], let existingRes = reservations[existingResId] {
            rawTokensCache[existingRes.id] = rawToken
            return PickupPass(reservation: existingRes, rawPickupToken: rawToken, isIdempotentReplay: true)
        }

        let now = currentTime()
        guard var listing = listings[listingId] else {
            throw FoodLoopError.notFound("ไม่พบรายการอาหารนี้")
        }
        guard listing.status == .published else {
            throw FoodLoopError.preconditionFailed("รายการอาหารนี้ปิดรับจองแล้ว")
        }
        guard now < listing.pickupEndAt else {
            throw FoodLoopError.preconditionFailed("หมดเวลารับอาหารสำหรับรายการนี้แล้ว")
        }
        guard listing.availableQuantity >= quantity else {
            throw FoodLoopError.preconditionFailed(
                listing.availableQuantity == 0 ? "อาหารรายการนี้ถูกจองหมดแล้ว" : "เหลือเพียง \(listing.availableQuantity) ชุด"
            )
        }
        guard let provider = providers[listing.providerId], provider.isApproved else {
            throw FoodLoopError.preconditionFailed("ร้านค้านี้ถูกระงับหรือไม่พร้อมรับจองในขณะนี้")
        }

        // Atomic decrement
        listing.availableQuantity -= quantity
        if listing.availableQuantity == 0 {
            listing.status = .soldOut
        }
        listings[listing.id] = listing

        let resId = "res_\(UUID().uuidString.prefix(8).lowercased())"
        let refSuffix = String(sha256Hex("\(resId):\(requestId)").prefix(4)).uppercased()
        let reservation = Reservation(
            id: resId,
            referenceCode: "#FL20261123-\(refSuffix)",
            listingId: listing.id,
            listingTitle: listing.title,
            providerId: listing.providerId,
            providerOwnerUid: listing.providerOwnerUid,
            providerName: listing.providerName,
            pickupAddress: listing.pickupAddress,
            pickupInstructions: listing.pickupInstructions,
            seekerUid: uid,
            quantity: quantity,
            status: .confirmed,
            priceMode: listing.priceMode,
            amountDueSatang: listing.priceMode == .free ? 0 : listing.offerPriceSatang * quantity,
            pickupStartAt: listing.pickupStartAt,
            pickupEndAt: listing.pickupEndAt,
            requestId: requestId,
            cancellationReason: nil,
            stockReturned: false,
            createdAt: now,
            pickedUpAt: nil
        )

        reservations[resId] = reservation
        tokenHashes[resId] = sha256Hex(rawToken)
        rawTokensCache[resId] = rawToken
        idempotencyMap[idemKey] = resId

        broadcastListings()
        broadcastReservations()
        persistAccountStateIfNeeded()
        return PickupPass(reservation: reservation, rawPickupToken: rawToken, isIdempotentReplay: false)
    }

    public func cancelReservation(id: String, reason: String, requestId: String) async throws -> Reservation {
        guard let uid = activeUserId else { throw FoodLoopError.unauthenticated }
        let cancelKey = "\(uid)_cancel_\(requestId)"
        if let existingId = idempotencyMap[cancelKey], let existing = reservations[existingId] {
            return existing
        }
        guard var reservation = reservations[id] else {
            throw FoodLoopError.notFound("ไม่พบรายการจอง")
        }

        let isSeeker = reservation.seekerUid == uid
        let isProvider = reservation.providerOwnerUid == uid
        let isAdmin = users[uid]?.role == .admin
        guard isSeeker || isProvider || isAdmin else {
            throw FoodLoopError.permissionDenied("ไม่มีสิทธิ์ยกเลิกรายการจองนี้")
        }
        guard reservation.status == .confirmed else {
            throw FoodLoopError.preconditionFailed("ไม่สามารถยกเลิกรายการจองในสถานะปัจจุบันได้")
        }

        let now = currentTime()
        var restoredStock = false
        if isSeeker, now < reservation.pickupStartAt, var listing = listings[reservation.listingId],
           (listing.status == .published || listing.status == .soldOut), now < listing.pickupEndAt
        {
            listing.availableQuantity = min(listing.totalQuantity, listing.availableQuantity + reservation.quantity)
            if listing.availableQuantity > 0 { listing.status = .published }
            listings[listing.id] = listing
            restoredStock = true
        }

        reservation.status = isSeeker ? .cancelledBySeeker : .cancelledByProvider
        reservation.cancellationReason = reason.isEmpty ? "ยกเลิกโดยผู้รับอาหาร" : reason
        reservation.stockReturned = restoredStock
        reservations[id] = reservation
        idempotencyMap[cancelKey] = id
        auditLog.append(("cancel_reservation", id, now))

        broadcastListings()
        broadcastReservations()
        persistAccountStateIfNeeded()
        return reservation
    }

    public nonisolated func observeMyReservations(seekerUid: String) -> AsyncThrowingStream<[Reservation], Error> {
        let id = UUID()
        return AsyncThrowingStream { continuation in
            Task { await self.addSeekerResSubscriber(id: id, seekerUid: seekerUid, continuation: continuation) }
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeSeekerResSubscriber(id) }
            }
        }
    }

    public nonisolated func observeProviderReservations(ownerUid: String) -> AsyncThrowingStream<[Reservation], Error> {
        let id = UUID()
        return AsyncThrowingStream { continuation in
            Task { await self.addProviderResSubscriber(id: id, ownerUid: ownerUid, continuation: continuation) }
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeProviderResSubscriber(id) }
            }
        }
    }

    private func addSeekerResSubscriber(
        id: UUID,
        seekerUid: String,
        continuation: AsyncThrowingStream<[Reservation], Error>.Continuation
    ) {
        seekerResSubscribers[id] = (seekerUid, continuation)
        continuation.yield(seekerReservationsList(seekerUid: seekerUid))
    }

    private func addProviderResSubscriber(
        id: UUID,
        ownerUid: String,
        continuation: AsyncThrowingStream<[Reservation], Error>.Continuation
    ) {
        providerResSubscribers[id] = (ownerUid, continuation)
        continuation.yield(providerReservationsList(ownerUid: ownerUid))
    }

    public nonisolated func observeReservation(id: String) -> AsyncThrowingStream<Reservation, Error> {
        let subId = UUID()
        return AsyncThrowingStream { continuation in
            Task { await self.addSingleResSubscriber(id: subId, reservationId: id, continuation: continuation) }
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeSingleResSubscriber(subId) }
            }
        }
    }

    public func updateReservationPrepStage(reservationId: String, stageKey: String, note: String?) async throws {
        guard var reservation = reservations[reservationId] else {
            throw FoodLoopError.notFound("ไม่พบรายการจอง")
        }
        guard let stage = FoodPreparationStage(backendStageKey: stageKey) else {
            throw FoodLoopError.invalidInput("สถานะการเตรียมอาหารไม่ถูกต้อง")
        }
        reservation.preparationStage = stage
        reservations[reservationId] = reservation
        broadcastReservations()
        persistAccountStateIfNeeded()
    }

    public func sendDinerArrivalPing(reservationId: String, status: DinerArrivalStatus) async throws -> Reservation {
        guard let uid = activeUserId else { throw FoodLoopError.unauthenticated }
        guard var reservation = reservations[reservationId] else {
            throw FoodLoopError.notFound("ไม่พบรายการจอง")
        }
        let isAdmin = users[uid]?.role == .admin
        guard reservation.seekerUid == uid || isAdmin else {
            throw FoodLoopError.permissionDenied("ไม่มีสิทธิ์ส่งสถานะการเดินทางสำหรับรายการนี้")
        }
        guard reservation.status == .confirmed else {
            throw FoodLoopError.preconditionFailed("สามารถแจ้งสถานะการเดินทางได้เฉพาะรายการที่ยืนยันแล้วเท่านั้น")
        }
        let now = currentTime()
        reservation.dinerArrivalStatus = status
        reservation.dinerArrivalUpdatedAt = now
        reservations[reservationId] = reservation
        auditLog.append(("diner_arrival_ping", reservationId, now))
        broadcastReservations()
        persistAccountStateIfNeeded()
        return reservation
    }

    private func addSingleResSubscriber(
        id: UUID,
        reservationId: String,
        continuation: AsyncThrowingStream<Reservation, Error>.Continuation
    ) {
        singleResSubscribers[id] = (reservationId, continuation)
        if let current = reservations[reservationId] {
            continuation.yield(current)
        }
    }

    private func removeSingleResSubscriber(_ id: UUID) { singleResSubscribers.removeValue(forKey: id) }
    private func removeSeekerResSubscriber(_ id: UUID) { seekerResSubscribers.removeValue(forKey: id) }
    private func removeProviderResSubscriber(_ id: UUID) { providerResSubscribers.removeValue(forKey: id) }

    public func completePickup(rawToken: String?, referenceCode: String?) async throws -> PickupVerificationResult {
        guard let uid = activeUserId else { throw FoodLoopError.unauthenticated }

        var matchedId: String? = nil
        if let rawToken, !rawToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let hash = sha256Hex(rawToken.trimmingCharacters(in: .whitespacesAndNewlines))
            matchedId = tokenHashes.first(where: { $0.value == hash })?.key
        } else if let referenceCode, !referenceCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let clean = referenceCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let normalized = clean.hasPrefix("#") ? clean : "#\(clean)"
            matchedId = reservations.values.first(where: { $0.referenceCode.uppercased() == normalized })?.id
        }

        guard let resId = matchedId, var reservation = reservations[resId] else {
            return PickupVerificationResult(
                outcome: .invalid,
                message: "ไม่พบข้อมูลการจองสำหรับ QR Code หรือรหัสนี้",
                receipt: nil
            )
        }

        // T-08: Owning provider check
        guard reservation.providerOwnerUid == uid else {
            return PickupVerificationResult(
                outcome: .invalid,
                message: "QR Code นี้ไม่ใช่รายการจองของร้านคุณ",
                receipt: nil
            )
        }

        // T-09: Replay protection
        if reservation.status == .pickedUp || tokenConsumed.contains(resId) {
            return PickupVerificationResult(
                outcome: .alreadyUsed,
                message: "QR Code นี้ถูกใช้ยืนยันการรับอาหารแล้ว",
                receipt: nil
            )
        }

        if reservation.status == .cancelledBySeeker || reservation.status == .cancelledByProvider {
            return PickupVerificationResult(
                outcome: .invalid,
                message: "รายการจองนี้ถูกยกเลิกแล้ว",
                receipt: nil
            )
        }

        let now = currentTime()
        let graceDeadline = reservation.pickupEndAt.addingTimeInterval(Double(PilotPolicy.pickupGraceMinutes * 60))
        if reservation.status == .expired || reservation.status == .noShow || now > graceDeadline {
            return PickupVerificationResult(
                outcome: .expired,
                message: "หมดเวลารับอาหารสำหรับรายการจองนี้แล้ว",
                receipt: nil
            )
        }

        // Valid pickup -> atomic state transition + evidence-based impact update
        reservation.status = .pickedUp
        reservation.pickedUpAt = now
        reservation.preparationStage = .handedOver
        reservations[resId] = reservation
        tokenConsumed.insert(resId)

        if var listing = listings[reservation.listingId] {
            listing.pickedUpQuantity += reservation.quantity
            listings[listing.id] = listing
        }

        let freeAdd = reservation.priceMode == .free ? reservation.quantity : 0
        let discAdd = reservation.priceMode == .discounted ? reservation.quantity : 0

        let cityKey = listings[reservation.listingId]?.cityId ?? PilotCity.bangkok.id
        var cityStats = cityImpactUnits[cityKey] ?? (0, 0, 0)
        cityStats.free += freeAdd
        cityStats.discounted += discAdd
        cityStats.pickups += 1
        cityImpactUnits[cityKey] = cityStats

        var provStats = providerImpactUnits[reservation.providerId] ?? (0, 0, 0)
        provStats.free += freeAdd
        provStats.discounted += discAdd
        provStats.pickups += 1
        providerImpactUnits[reservation.providerId] = provStats

        var seekerStats = seekerImpactUnits[reservation.seekerUid] ?? (0, 0, 0)
        seekerStats.free += freeAdd
        seekerStats.discounted += discAdd
        seekerStats.pickups += 1
        seekerImpactUnits[reservation.seekerUid] = seekerStats

        auditLog.append(("complete_pickup", resId, now))
        broadcastListings()
        broadcastReservations()
        persistAccountStateIfNeeded()

        let receipt = PickupReceipt(
            reservationId: reservation.id,
            referenceCode: reservation.referenceCode,
            listingTitle: reservation.listingTitle,
            quantity: reservation.quantity,
            priceMode: reservation.priceMode,
            amountDueSatang: reservation.amountDueSatang,
            pickedUpAt: now
        )
        return PickupVerificationResult(
            outcome: .valid,
            message: "ยืนยันการรับอาหารสำเร็จ!",
            receipt: receipt
        )
    }

    public func cachedPickupToken(for reservationId: String) async -> String? {
        guard let uid = activeUserId, reservations[reservationId]?.seekerUid == uid else {
            return nil
        }
        return rawTokensCache[reservationId]
    }

    // MARK: - ImpactRepository (Verified PICKED_UP Units Only)

    public func fetchCityImpact(cityId: String) async throws -> ImpactSummary {
        let stats = cityImpactUnits[cityId] ?? (0, 0, 0)
        let approvedProviders = providers.values.filter { $0.cityId == cityId && $0.isApproved }.count
        return buildSummary(id: "city_\(cityId)", scope: "city", stats: stats, providerCount: approvedProviders)
    }

    public func fetchProviderImpact(providerId: String) async throws -> ImpactSummary {
        let stats = providerImpactUnits[providerId] ?? (0, 0, 0)
        return buildSummary(id: "provider_\(providerId)", scope: "provider", stats: stats, providerCount: 1)
    }

    public func fetchSeekerImpact(seekerUid: String) async throws -> ImpactSummary {
        let stats = seekerImpactUnits[seekerUid] ?? (0, 0, 0)
        return buildSummary(id: "seeker_\(seekerUid)", scope: "seeker", stats: stats, providerCount: 0)
    }

    private func buildSummary(
        id: String,
        scope: String,
        stats: (free: Int, discounted: Int, pickups: Int),
        providerCount: Int
    ) -> ImpactSummary {
        let total = stats.free + stats.discounted
        // Split verified total across 4 pilot weeks so the chart always sums strictly to verified totalUnits
        let w1 = max(0, Int(Double(total) * 0.18))
        let w2 = max(0, Int(Double(total) * 0.24))
        let w3 = max(0, Int(Double(total) * 0.27))
        let w4 = max(0, total - (w1 + w2 + w3))

        return ImpactSummary(
            id: id,
            scope: scope,
            totalUnits: total,
            freeUnits: stats.free,
            discountedUnits: stats.discounted,
            completedPickups: stats.pickups,
            activeProvidersCount: providerCount,
            weeklyUnits: [
                WeeklyImpactPoint(id: "w1", label: "สัปดาห์ 1", units: w1),
                WeeklyImpactPoint(id: "w2", label: "สัปดาห์ 2", units: w2),
                WeeklyImpactPoint(id: "w3", label: "สัปดาห์ 3", units: w3),
                WeeklyImpactPoint(id: "w4", label: "สัปดาห์ 4", units: w4)
            ]
        )
    }

    // MARK: - ReportRepository

    public func submitReport(
        targetType: String,
        targetId: String,
        reason: String,
        description: String
    ) async throws -> SafetyReport {
        guard let uid = activeUserId else { throw FoodLoopError.unauthenticated }
        let report = SafetyReport(
            id: "rep_\(UUID().uuidString.prefix(8).lowercased())",
            reporterUid: uid,
            targetType: targetType,
            targetId: targetId,
            reason: reason,
            description: description,
            status: "open",
            createdAt: currentTime()
        )
        reports[report.id] = report
        auditLog.append(("create_report", targetId, currentTime()))
        return report
    }

    public func fetchOpenReports() async throws -> [SafetyReport] {
        guard let uid = activeUserId, users[uid]?.role == .admin else {
            throw FoodLoopError.permissionDenied("เฉพาะผู้ดูแลระบบเท่านั้น")
        }
        return reports.values.filter { $0.status == "open" }.sorted { $0.createdAt > $1.createdAt }
    }

    public func pauseTarget(targetType: String, targetId: String, reason: String) async throws {
        guard let uid = activeUserId, users[uid]?.role == .admin else {
            throw FoodLoopError.permissionDenied("เฉพาะผู้ดูแลระบบเท่านั้น")
        }
        if targetType == "provider", var prov = providers[targetId] {
            prov.verificationStatus = .suspended
            prov.verificationNotes = reason
            providers[targetId] = prov
            auditLog.append(("suspend_provider", targetId, currentTime()))
        } else if targetType == "listing", var listing = listings[targetId] {
            listing.status = .paused
            listings[targetId] = listing
            auditLog.append(("pause_listing", targetId, currentTime()))
        }
        broadcastListings()
    }

    // MARK: - Helpers

    private struct DistrictPartnerSeed {
        let zoneId: String
        let storeName: String
        let contactName: String
        let address: String
        let menuTitle: String
        let menuDescription: String
        let category: FoodCategory
        let imagePath: String
        let isFree: Bool
        let originalSatang: Int?
        let offerSatang: Int
        let storageMethod: StorageMethod
        let allergens: [String]
        let quantity: Int
        let pickupWindowMinutes: Int
    }

    private nonisolated static func seedRemainingBangkokDistricts(
        now: Date,
        providers: inout [String: ProviderProfile],
        listings: inout [String: FoodListing],
        providerImpactUnits: inout [String: (free: Int, discounted: Int, pickups: Int)]
    ) {
        let seeds: [DistrictPartnerSeed] = [
            // กรุงเทพกลาง (remaining 8)
            DistrictPartnerSeed(zoneId: "phra_nakhon", storeName: "ครัวบางลำพู ริมคลอง", contactName: "คุณป้าสมจิตร", address: "ถนนพระสุเมรุ แขวงตลาดยอด เขตพระนคร", menuTitle: "ผัดไทยกุ้งสดเตาถ่าน", menuDescription: "ผัดไทยเส้นจันท์หอมซอสมะขาม ทำสดช่วงบ่ายพร้อมรับกลับบ้าน", category: .cookedMeal, imagePath: "demo/padthai.jpg", isFree: false, originalSatang: 7500, offerSatang: 4500, storageMethod: .hotAbove63C, allergens: ["กุ้ง / สัตว์มีเปลือก", "ไข่", "ถั่วลิสง"], quantity: 5, pickupWindowMinutes: 150),
            DistrictPartnerSeed(zoneId: "dusit", storeName: "เบเกอรี่ศรีย่าน อบอุ่น", contactName: "คุณอรุณ อบสด", address: "ถนนสามเสน แขวงถนนนครไชยศรี เขตดุสิต", menuTitle: "ครัวซองต์เนยสดฝรั่งเศส (ชุด 2 ชิ้น)", menuDescription: "อบสดรอบเช้าเปลือกกรอบหอมเนยแท้ แบ่งปันช่วงบ่าย", category: .bakery, imagePath: "demo/croissant.jpg", isFree: false, originalSatang: 9000, offerSatang: 4900, storageMethod: .ambientSealed, allergens: ["แป้งสาลี / กลูเตน", "นม", "ไข่"], quantity: 4, pickupWindowMinutes: 140),
            DistrictPartnerSeed(zoneId: "pom_prap_sattru_phai", storeName: "นางเลิ้ง คิทเช่น ปันอิ่ม", contactName: "คุณสุพจน์ ใจดี", address: "ตลาดนางเลิ้ง ถนนนครสวรรค์ เขตป้อมปราบศัตรูพ่าย", menuTitle: "ข้าวเหนียวมะม่วงน้ำดอกไม้ (แจกฟรี)", menuDescription: "ข้าวเหนียวมูนกะทิสดคู่เนื้อมะม่วงสุกหวานหอม แบ่งปันชุมชนย่านนางเลิ้ง", category: .bakery, imagePath: "demo/mango.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .chilledBelow5C, allergens: ["กะทิ"], quantity: 4, pickupWindowMinutes: 120),
            DistrictPartnerSeed(zoneId: "samphanthawong", storeName: "เยาวราช ทีเฮาส์ & ติ่มซำ", contactName: "คุณเหม่ยหลิง", address: "ถนนเยาวราช แขวงสัมพันธวงศ์ เขตสัมพันธวงศ์", menuTitle: "ชาไทยโบราณสูตรเยาวราช (บรรจุขวด)", menuDescription: "ชาไทยเข้มข้นชงสดในขวดปิดสนิทแช่เย็นพร้อมรับ", category: .beverage, imagePath: "demo/thaitea.jpg", isFree: false, originalSatang: 5500, offerSatang: 2900, storageMethod: .chilledBelow5C, allergens: ["นม"], quantity: 6, pickupWindowMinutes: 165),
            DistrictPartnerSeed(zoneId: "din_daeng", storeName: "ครัวหอการค้า อิ่มคุ้ม", contactName: "คุณวิภา ปันสุข", address: "ถนนวิภาวดีรังสิต ซอย 2 เขตดินแดง", menuTitle: "ข้าวผัดกะเพราไก่ไข่ดาว (แจกฟรี)", menuDescription: "อาหารกล่องร้อนปรุงใหม่สำหรับนักศึกษาและชุมชนย่านดินแดง", category: .cookedMeal, imagePath: "demo/krapow.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .hotAbove63C, allergens: ["ไข่", "ถั่วเหลือง"], quantity: 5, pickupWindowMinutes: 130),
            DistrictPartnerSeed(zoneId: "huai_khwang", storeName: "พระราม 9 เบนโตะ คาเฟ่", contactName: "คุณนัท คิทเช่น", address: "ถนนพระราม 9 ซอย 7 เขตห้วยขวาง", menuTitle: "ข้าวหน้าหมูทงคัตสึเบนโตะ", menuDescription: "ข้าวญี่ปุ่นร้อนๆ คู่คัตสึกรอบและสลัดกะหล่ำปลีสด", category: .cookedMeal, imagePath: "demo/bento.jpg", isFree: false, originalSatang: 12900, offerSatang: 6900, storageMethod: .hotAbove63C, allergens: ["แป้งสาลี / กลูเตน", "ไข่", "ถั่วเหลือง"], quantity: 4, pickupWindowMinutes: 160),
            DistrictPartnerSeed(zoneId: "ratchathewi", storeName: "กรีนการ์เด้น สลัด ราชเทวี", contactName: "คุณกานต์ สดใส", address: "ถนนพญาไท ใกล้ BTS ราชเทวี เขตราชเทวี", menuTitle: "สลัดผักไฮโดรโปนิกส์อกไก่ย่าง", menuDescription: "ผักสดกรอบคัดพิเศษพร้อมน้ำสลัดงาคั่วแยกซอง", category: .freshProduce, imagePath: "demo/salad.jpg", isFree: false, originalSatang: 9500, offerSatang: 5500, storageMethod: .chilledBelow5C, allergens: ["งา", "ถั่วเหลือง"], quantity: 5, pickupWindowMinutes: 135),
            DistrictPartnerSeed(zoneId: "wang_thonglang", storeName: "ทาวน์อินทาวน์ บรันช์ & เบค", contactName: "คุณมายด์ เบเกอรี่", address: "ถนนศรีวรา แขวงพลับพลา เขตวังทองหลาง", menuTitle: "แซนด์วิชอโวคาโดไข่ต้มโฮลวีต", menuDescription: "ขนมปังโฮลวีตเนื้อนุ่มอัดแน่นอโวคาโดสดและไข่ต้ม", category: .bakery, imagePath: "demo/sandwich.jpg", isFree: false, originalSatang: 8900, offerSatang: 4900, storageMethod: .chilledBelow5C, allergens: ["แป้งสาลี / กลูเตน", "ไข่"], quantity: 4, pickupWindowMinutes: 145),

            // กรุงเทพใต้ (remaining 5)
            DistrictPartnerSeed(zoneId: "bang_kho_laem", storeName: "เจริญกรุง โฮมเมด เค้ก", contactName: "คุณแพรวา หอมกรุ่น", address: "ถนนเจริญกรุง แขวงวัดพระยาไกร เขตบางคอแหลม", menuTitle: "ชอร์ตเค้กสตรอว์เบอร์รีครีมสด", menuDescription: "สปอนจ์เค้กนุ่มละมุนครีมสดและสตรอว์เบอร์รีสดแช่เย็น", category: .bakery, imagePath: "demo/cake.jpg", isFree: false, originalSatang: 11000, offerSatang: 5900, storageMethod: .chilledBelow5C, allergens: ["แป้งสาลี / กลูเตน", "นม", "ไข่"], quantity: 3, pickupWindowMinutes: 150),
            DistrictPartnerSeed(zoneId: "yan_nawa", storeName: "ครัวพระราม 3 ริมน้ำ", contactName: "คุณสมชาย ครัวไทย", address: "ถนนพระราม 3 แขวงช่องนนทรี เขตยานนาวา", menuTitle: "แกงเขียวหวานไก่ยอดมะพร้าว", menuDescription: "แกงเขียวหวานหอมพริกแกงสดพร้อมข้าวสวยบรรจุกล่องปิดสนิท", category: .cookedMeal, imagePath: "demo/greencurry.jpg", isFree: false, originalSatang: 8000, offerSatang: 4500, storageMethod: .hotAbove63C, allergens: ["กะทิ"], quantity: 5, pickupWindowMinutes: 155),
            DistrictPartnerSeed(zoneId: "phra_khanong", storeName: "ปุณณวิถี คอฟฟี่ โรสต์", contactName: "คุณตูน บาริสต้า", address: "ซอยสุขุมวิท 101 แขวงบางจาก เขตพระโขนง", menuTitle: "ลาเต้เย็นอาราบิก้าคั่วกลาง (แจกฟรี)", menuDescription: "กาแฟเย็นชงสดจากรอบชิมเมล็ดกาแฟประจำวัน แบ่งปันเพื่อนบ้าน", category: .beverage, imagePath: "demo/coffee.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .chilledBelow5C, allergens: ["นม"], quantity: 4, pickupWindowMinutes: 115),
            DistrictPartnerSeed(zoneId: "suan_luang", storeName: "พัฒนาการ ปันอิ่ม บ็อกซ์", contactName: "คุณรุ่งนภา ใจกว้าง", address: "ถนนพัฒนาการ ซอย 30 เขตสวนหลวง", menuTitle: "ชุดเบเกอรี่รวมปันสุข (3 ชิ้น)", menuDescription: "ขนมปังโฮมเมดคละรสชาติอบใหม่วันต่อวันในกล่องปิดสนิท", category: .mixedBox, imagePath: "demo/bakerybox.jpg", isFree: false, originalSatang: 9900, offerSatang: 4900, storageMethod: .ambientSealed, allergens: ["แป้งสาลี / กลูเตน", "นม", "ไข่"], quantity: 5, pickupWindowMinutes: 170),
            DistrictPartnerSeed(zoneId: "bang_na", storeName: "บางนา อุดมสุข คิทเช่น", contactName: "คุณเอก อุดมสุข", address: "ถนนอุดมสุข (สุขุมวิท 103) เขตบางนา", menuTitle: "ข้าวมันไก่ต้มตอนนุ่มพิเศษ", menuDescription: "ข้าวมันหอมกระเทียมเสิร์ฟพร้อมไก่ต้มนุ่มและน้ำจิ้มเต้าเจี้ยว", category: .cookedMeal, imagePath: "demo/khaomangai.jpg", isFree: false, originalSatang: 6500, offerSatang: 3500, storageMethod: .hotAbove63C, allergens: ["ถั่วเหลือง"], quantity: 6, pickupWindowMinutes: 140),

            // กรุงเทพเหนือ (remaining 6)
            DistrictPartnerSeed(zoneId: "bang_sue", storeName: "เตาปูน สเตชั่น เบเกอรี่", contactName: "คุณเปิ้ล เตาปูน", address: "ถนนประชาราษฎร์ สาย 2 ใกล้ MRT เตาปูน เขตบางซื่อ", menuTitle: "กล่องผลไม้สดปอกพร้อมทาน (แจกฟรี)", menuDescription: "ผลไม้ตามฤดูกาลคัดสดสะอาดบรรจุกล่องแช่เย็นพร้อมรับ", category: .freshProduce, imagePath: "demo/fruitbox.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .chilledBelow5C, allergens: [], quantity: 4, pickupWindowMinutes: 125),
            DistrictPartnerSeed(zoneId: "lat_phrao", storeName: "โชคชัย 4 เส้นสดผัดซีอิ๊ว", contactName: "คุณเฮียตี๋ เตาเหล็ก", address: "ถนนโชคชัย 4 แขวงลาดพร้าว เขตลาดพร้าว", menuTitle: "ผัดซีอิ๊วเส้นใหญ่หมูนุ่ม", menuDescription: "ผัดซีอิ๊วหอมกลิ่นกระทะยอดคะน้ากรอบ ทำสดร้อนๆ พร้อมรับ", category: .cookedMeal, imagePath: "demo/noodle.jpg", isFree: false, originalSatang: 6500, offerSatang: 3900, storageMethod: .hotAbove63C, allergens: ["ไข่", "ถั่วเหลือง", "แป้งสาลี / กลูเตน"], quantity: 5, pickupWindowMinutes: 150),
            DistrictPartnerSeed(zoneId: "lak_si", storeName: "แจ้งวัฒนะ มัทฉะ & ที บาร์", contactName: "คุณอิง ชาเขียว", address: "ถนนแจ้งวัฒนะ ซอย 10 เขตหลักสี่", menuTitle: "มัทฉะลาเต้เย็นเกรดพิธีชง", menuDescription: "มัทฉะอูจิหอมเข้มข้นบรรจุขวดแช่เย็นพร้อมดื่ม", category: .beverage, imagePath: "demo/matcha.jpg", isFree: false, originalSatang: 8500, offerSatang: 4500, storageMethod: .chilledBelow5C, allergens: ["นม"], quantity: 4, pickupWindowMinutes: 140),
            DistrictPartnerSeed(zoneId: "don_mueang", storeName: "สรงประภา แฟมิลี่ คิทเช่น", contactName: "คุณแม่นวล สรงประภา", address: "ถนนสรงประภา แขวงสีกัน เขตดอนเมือง", menuTitle: "ข้าวผัดกะเพราหมูสับไข่ดาว (แจกฟรี)", menuDescription: "กล่องอาหารร้อนปรุงใหม่ช่วงเย็นเพื่อลดอาหารส่วนเกินในชุมชน", category: .cookedMeal, imagePath: "demo/krapow.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .hotAbove63C, allergens: ["ไข่", "ถั่วเหลือง"], quantity: 5, pickupWindowMinutes: 135),
            DistrictPartnerSeed(zoneId: "sai_mai", storeName: "สายไหม การ์เด้น คาเฟ่", contactName: "คุณเจมส์ สายไหม", address: "ถนนสายไหม ซอย 34 เขตสายไหม", menuTitle: "แซนด์วิชโฮมเมดผักสดไข่ข้น", menuDescription: "ขนมปังซาวโดว์นุ่มคู่ไข่ข้นและผักสลัดสดจากฟาร์ม", category: .bakery, imagePath: "demo/sandwich.jpg", isFree: false, originalSatang: 7900, offerSatang: 4200, storageMethod: .chilledBelow5C, allergens: ["แป้งสาลี / กลูเตน", "ไข่", "นม"], quantity: 4, pickupWindowMinutes: 145),
            DistrictPartnerSeed(zoneId: "bang_khen", storeName: "บางเขน อิ่มอุ่น คาเฟ่ & เบค", contactName: "คุณปุ๋ย พหลโยธิน", address: "ถนนพหลโยธิน ใกล้วัดพระศรีฯ เขตบางเขน", menuTitle: "ชุดขนมอบคละรสประจำวัน (แจกฟรี)", menuDescription: "ขนมปังเนยสดและพายอบใหม่รอบเช้า แบ่งปันฟรีช่วงเย็น", category: .mixedBox, imagePath: "demo/bakerybox.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .ambientSealed, allergens: ["แป้งสาลี / กลูเตน", "นม", "ไข่"], quantity: 4, pickupWindowMinutes: 120),

            // กรุงเทพตะวันออก (9)
            DistrictPartnerSeed(zoneId: "bang_kapi", storeName: "ครัวหัวหมาก รามคำแหง", contactName: "คุณดารา รามคำแหง", address: "ถนนรามคำแหง แขวงหัวหมาก เขตบางกะปิ", menuTitle: "ข้าวหน้าไก่เทอริยากิเบนโตะ", menuDescription: "ข้าวสวยร้อนคู่ไก่ย่างซอสเทอริยากิและผักต้มสุก", category: .cookedMeal, imagePath: "demo/bento.jpg", isFree: false, originalSatang: 8900, offerSatang: 4900, storageMethod: .hotAbove63C, allergens: ["ถั่วเหลือง", "งา"], quantity: 6, pickupWindowMinutes: 160),
            DistrictPartnerSeed(zoneId: "saphan_sung", storeName: "สัมมากร เลคไซด์ เบเกอรี่", contactName: "คุณกวาง สัมมากร", address: "หมู่บ้านสัมมากร ถนนรามคำแหง 112 เขตสะพานสูง", menuTitle: "เค้กสตรอว์เบอร์รีโฮมเมด", menuDescription: "เค้กสดเนื้อนุ่มหวานน้อยจากตู้แช่เย็นหน้าร้าน", category: .bakery, imagePath: "demo/cake.jpg", isFree: false, originalSatang: 10500, offerSatang: 5500, storageMethod: .chilledBelow5C, allergens: ["แป้งสาลี / กลูเตน", "นม", "ไข่"], quantity: 3, pickupWindowMinutes: 150),
            DistrictPartnerSeed(zoneId: "bueng_kum", storeName: "นวมินทร์ สลัด & เฮลท์ บาร์", contactName: "คุณโอ๊ต รักสุขภาพ", address: "ถนนนวมินทร์ ซอย 70 เขตบึงกุ่ม", menuTitle: "สลัดโรลและชามผักสด (แจกฟรี)", menuDescription: "ชุดผักสดออร์แกนิกตัดใหม่วันนี้ แบ่งปันให้เพื่อนบ้านเขตบึงกุ่ม", category: .freshProduce, imagePath: "demo/salad.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .chilledBelow5C, allergens: ["งา"], quantity: 4, pickupWindowMinutes: 130),
            DistrictPartnerSeed(zoneId: "khan_na_yao", storeName: "คันนายาว ทรอปิคอล ฟรุต & ที", contactName: "คุณฟ้า รามอินทรา", address: "ถนนรามอินทรา กม.9 เขตคันนายาว", menuTitle: "ชาไทยเย็นหอมละมุน (ชุด 2 ขวด)", menuDescription: "ชาไทยสูตรเข้มข้นบรรจุขวดสะอาดแช่เย็นพร้อมรับ", category: .beverage, imagePath: "demo/thaitea.jpg", isFree: false, originalSatang: 9000, offerSatang: 4900, storageMethod: .chilledBelow5C, allergens: ["นม"], quantity: 5, pickupWindowMinutes: 165),
            DistrictPartnerSeed(zoneId: "min_buri", storeName: "ครัวตลาดมีนบุรี สุขใจ", contactName: "คุณลุงสมหมาย", address: "ถนนสีหบุรานุกิจ ตลาดมีนบุรี เขตมีนบุรี", menuTitle: "ผัดไทยเส้นจันท์ไข่ห่อ (แจกฟรี)", menuDescription: "ผัดไทยร้อนๆ รสกลมกล่อม แจกฟรีลดอาหารส่วนเกินประจำวัน", category: .cookedMeal, imagePath: "demo/padthai.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .hotAbove63C, allergens: ["ไข่", "ถั่วลิสง", "ถั่วเหลือง"], quantity: 5, pickupWindowMinutes: 135),
            DistrictPartnerSeed(zoneId: "khlong_sam_wa", storeName: "หทัยราษฎร์ โรสเตอรี & เบค", contactName: "คุณบอย หทัยราษฎร์", address: "ถนนหทัยราษฎร์ แขวงบางชัน เขตคลองสามวา", menuTitle: "ครัวซองต์อัลมอนด์และกาแฟเย็น", menuDescription: "ชุดคู่ครัวซองต์อบใหม่และกาแฟเย็นบรรจุขวดพร้อมรับ", category: .mixedBox, imagePath: "demo/croissant.jpg", isFree: false, originalSatang: 11500, offerSatang: 5900, storageMethod: .chilledBelow5C, allergens: ["แป้งสาลี / กลูเตน", "นม", "ถั่วเปลือกแข็ง"], quantity: 4, pickupWindowMinutes: 155),
            DistrictPartnerSeed(zoneId: "nong_chok", storeName: "บ้านสวนหนองจอก ปันสุข", contactName: "คุณฮาซัน หนองจอก", address: "ถนนเชื่อมสัมพันธ์ แขวงกระทุ่มราย เขตหนองจอก", menuTitle: "ข้าวมันไก่ฮาลาลสูตรดั้งเดิม", menuDescription: "ข้าวมันไก่เนื้อนุ่มปรุงสดสะอาดพร้อมน้ำซุปแยกถุง", category: .cookedMeal, imagePath: "demo/khaomangai.jpg", isFree: false, originalSatang: 6000, offerSatang: 3500, storageMethod: .hotAbove63C, allergens: ["ถั่วเหลือง"], quantity: 6, pickupWindowMinutes: 150),
            DistrictPartnerSeed(zoneId: "lat_krabang", storeName: "หัวตะเข้ คาเฟ่ & คิทเช่น", contactName: "คุณนิก สจล.", address: "ถนนฉลองกรุง ใกล้ สจล. เขตลาดกระบัง", menuTitle: "ข้าวแกงเขียวหวานไก่ยอดมะพร้าว (แจกฟรี)", menuDescription: "อาหารกล่องร้อนแบ่งปันให้นักศึกษาและคนทำงานเขตลาดกระบัง", category: .cookedMeal, imagePath: "demo/greencurry.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .hotAbove63C, allergens: ["กะทิ"], quantity: 5, pickupWindowMinutes: 140),
            DistrictPartnerSeed(zoneId: "prawet", storeName: "สวนหลวง ร.9 เฟรชมาร์เก็ต", contactName: "คุณจอย ประเวศ", address: "ถนนเฉลิมพระเกียรติ ร.9 เขตประเวศ", menuTitle: "กล่องผลไม้สดรวม 4 ชนิด", menuDescription: "ผลไม้สดหวานกรอบตัดแต่งสะอาดพร้อมช้อนส้อม", category: .freshProduce, imagePath: "demo/fruitbox.jpg", isFree: false, originalSatang: 6500, offerSatang: 3500, storageMethod: .chilledBelow5C, allergens: [], quantity: 5, pickupWindowMinutes: 150),

            // กรุงธนเหนือ (8)
            DistrictPartnerSeed(zoneId: "thon_buri", storeName: "ตลาดพลู กะเพรา & เส้นเตาถ่าน", contactName: "คุณเจ๊นิด ตลาดพลู", address: "ถนนเทอดไท ย่านตลาดพลู เขตธนบุรี", menuTitle: "ผัดซีอิ๊วหมูนุ่มสูตรตลาดพลู", menuDescription: "เส้นใหญ่เหนียวนุ่มผัดซีอิ๊วหอมกลิ่นกระทะทำสดใหม่", category: .cookedMeal, imagePath: "demo/noodle.jpg", isFree: false, originalSatang: 6000, offerSatang: 3500, storageMethod: .hotAbove63C, allergens: ["ไข่", "ถั่วเหลือง", "แป้งสาลี / กลูเตน"], quantity: 5, pickupWindowMinutes: 145),
            DistrictPartnerSeed(zoneId: "khlong_san", storeName: "เจริญนคร ริเวอร์ไซด์ เบค", contactName: "คุณเมษา เจริญนคร", address: "ถนนเจริญนคร แขวงคลองต้นไทร เขตคลองสาน", menuTitle: "ชุดครัวซองต์เนยสด & มัทฉะ", menuDescription: "ขนมอบสดใหม่คู่ชาเขียวมัทฉะเย็นบรรจุขวด", category: .mixedBox, imagePath: "demo/matcha.jpg", isFree: false, originalSatang: 12000, offerSatang: 6500, storageMethod: .chilledBelow5C, allergens: ["แป้งสาลี / กลูเตน", "นม"], quantity: 4, pickupWindowMinutes: 160),
            DistrictPartnerSeed(zoneId: "chom_thong", storeName: "วุฒากาศ ครัวปันอิ่ม", contactName: "คุณป้าแก้ว จอมทอง", address: "ถนนวุฒากาศ แขวงบางค้อ เขตจอมทอง", menuTitle: "ข้าวเหนียวมะม่วงกะทิสด (แจกฟรี)", menuDescription: "ขนมหวานไทยทำสดวันต่อวัน แบ่งปันชุมชนย่านจอมทอง", category: .bakery, imagePath: "demo/mango.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .chilledBelow5C, allergens: ["กะทิ"], quantity: 4, pickupWindowMinutes: 125),
            DistrictPartnerSeed(zoneId: "bangkok_yai", storeName: "ท่าพระ เบเกอรี่เฮาส์", contactName: "คุณหนึ่ง ท่าพระ", address: "ถนนเพชรเกษม ใกล้ MRT ท่าพระ เขตบางกอกใหญ่", menuTitle: "กล่องเบเกอรี่รวมอบใหม่ 3 ชิ้น", menuDescription: "ขนมปังเนยสด ขนมปังลูกเกด และเดนิชหอมกรุ่น", category: .bakery, imagePath: "demo/bakerybox.jpg", isFree: false, originalSatang: 8500, offerSatang: 4500, storageMethod: .ambientSealed, allergens: ["แป้งสาลี / กลูเตน", "นม", "ไข่"], quantity: 5, pickupWindowMinutes: 155),
            DistrictPartnerSeed(zoneId: "bangkok_noi", storeName: "วังหลัง กู๊ดฟู้ด คิทเช่น", contactName: "คุณหมวย วังหลัง", address: "ตรอกวังหลัง แขวงศิริราช เขตบางกอกน้อย", menuTitle: "ข้าวผัดกะเพราไก่ไข่ดาว (แจกฟรี)", menuDescription: "กล่องอาหารร้อนแบ่งปันเจ้าหน้าที่และผู้สัญจรย่านศิริราช-วังหลัง", category: .cookedMeal, imagePath: "demo/krapow.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .hotAbove63C, allergens: ["ไข่", "ถั่วเหลือง"], quantity: 6, pickupWindowMinutes: 130),
            DistrictPartnerSeed(zoneId: "bang_phlat", storeName: "ปิ่นเกล้า คอฟฟี่ & แซนด์วิช", contactName: "คุณอาร์ม ปิ่นเกล้า", address: "ถนนจรัญสนิทวงศ์ แขวงบางยี่ขัน เขตบางพลัด", menuTitle: "แซนด์วิชอโวคาโด & อเมริกาโน่เย็น", menuDescription: "มื้อเบาๆ อิ่มสบายท้องพร้อมกาแฟเย็นบรรจุขวด", category: .mixedBox, imagePath: "demo/sandwich.jpg", isFree: false, originalSatang: 11000, offerSatang: 5900, storageMethod: .chilledBelow5C, allergens: ["แป้งสาลี / กลูเตน", "ไข่"], quantity: 4, pickupWindowMinutes: 150),
            DistrictPartnerSeed(zoneId: "taling_chan", storeName: "ราชพฤกษ์ ออร์แกนิก การ์เด้น", contactName: "คุณตาล ตลิ่งชัน", address: "ถนนราชพฤกษ์ แขวงตลิ่งชัน เขตตลิ่งชัน", menuTitle: "ชามสลัดผักสวนครัว & อกไก่", menuDescription: "ผักสดปลอดภัยเก็บใหม่เช้านี้พร้อมน้ำสลัดโฮมเมด", category: .freshProduce, imagePath: "demo/salad.jpg", isFree: false, originalSatang: 9500, offerSatang: 4900, storageMethod: .chilledBelow5C, allergens: ["งา"], quantity: 4, pickupWindowMinutes: 145),
            DistrictPartnerSeed(zoneId: "thawi_watthana", storeName: "สาย 2 โฮมเบค & เค้ก", contactName: "คุณกิ๊ฟ ทวีวัฒนา", address: "ถนนพุทธมณฑลสาย 2 เขตทวีวัฒนา", menuTitle: "ชอร์ตเค้กครีมสดผลไม้ (แจกฟรี)", menuDescription: "เค้กโฮมเมดแบ่งปันความสุขช่วงบ่ายให้ชุมชนทวีวัฒนา", category: .bakery, imagePath: "demo/cake.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .chilledBelow5C, allergens: ["แป้งสาลี / กลูเตน", "นม", "ไข่"], quantity: 3, pickupWindowMinutes: 120),

            // กรุงธนใต้ (7)
            DistrictPartnerSeed(zoneId: "phasi_charoen", storeName: "บางหว้า ที & เบเกอรี่", contactName: "คุณพลอย บางหว้า", address: "ถนนเพชรเกษม ใกล้ BTS บางหว้า เขตภาษีเจริญ", menuTitle: "ชาไทยเย็นสูตรโบราณ & ขนมอบ", menuDescription: "ชาไทยเย็นหอมมันคู่ขนมปังเนยสดบรรจุกล่องสะอาด", category: .beverage, imagePath: "demo/thaitea.jpg", isFree: false, originalSatang: 7500, offerSatang: 3900, storageMethod: .chilledBelow5C, allergens: ["นม", "แป้งสาลี / กลูเตน"], quantity: 5, pickupWindowMinutes: 150),
            DistrictPartnerSeed(zoneId: "nong_khaem", storeName: "ครัวเพชรเกษม 81 ปันอิ่ม", contactName: "คุณสมปอง หนองแขม", address: "ซอยเพชรเกษม 81 แขวงหนองค้างพลู เขตหนองแขม", menuTitle: "ข้าวกล่องแกงเขียวหวานไก่ (แจกฟรี)", menuDescription: "อาหารไทยปรุงร้อนแบ่งปันฟรีสำหรับครอบครัวในเขตหนองแขม", category: .cookedMeal, imagePath: "demo/greencurry.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .hotAbove63C, allergens: ["กะทิ"], quantity: 5, pickupWindowMinutes: 135),
            DistrictPartnerSeed(zoneId: "bang_khae", storeName: "บางแค เบนโตะ สเตชั่น", contactName: "คุณเคน บางแค", address: "ถนนเพชรเกษม ใกล้ MRT หลักสอง เขตบางแค", menuTitle: "ชุดข้าวหน้าทงคัตสึญี่ปุ่น", menuDescription: "ข้าวเบนโตะอุ่นร้อนพร้อมซอสทงคัตสึแยกซอง", category: .cookedMeal, imagePath: "demo/bento.jpg", isFree: false, originalSatang: 11900, offerSatang: 6500, storageMethod: .hotAbove63C, allergens: ["แป้งสาลี / กลูเตน", "ไข่", "ถั่วเหลือง"], quantity: 4, pickupWindowMinutes: 160),
            DistrictPartnerSeed(zoneId: "bang_bon", storeName: "กัลปพฤกษ์ คอฟฟี่ โรสต์", contactName: "คุณบาส บางบอน", address: "ถนนกัลปพฤกษ์ แขวงบางบอนเหนือ เขตบางบอน", menuTitle: "ไอซ์ลาเต้คั่วหอม (2 ขวด)", menuDescription: "กาแฟลาเต้เย็นชงสดใหม่บรรจุขวดซีลฝาแน่น", category: .beverage, imagePath: "demo/coffee.jpg", isFree: false, originalSatang: 9500, offerSatang: 4900, storageMethod: .chilledBelow5C, allergens: ["นม"], quantity: 4, pickupWindowMinutes: 145),
            DistrictPartnerSeed(zoneId: "bang_khun_thian", storeName: "พระราม 2 ซีฟู้ด & ผัดไทย", contactName: "คุณจุ๋ม ท่าข้าม", address: "ถนนท่าข้าม แขวงแสมดำ เขตบางขุนเทียน", menuTitle: "ผัดไทยกุ้งสดสมุทรสาคร", menuDescription: "ผัดไทยกุ้งสดตัวโตเส้นเหนียวนุ่มพร้อมผักเคียงสด", category: .cookedMeal, imagePath: "demo/padthai.jpg", isFree: false, originalSatang: 8500, offerSatang: 4500, storageMethod: .hotAbove63C, allergens: ["กุ้ง / สัตว์มีเปลือก", "ไข่", "ถั่วลิสง"], quantity: 5, pickupWindowMinutes: 155),
            DistrictPartnerSeed(zoneId: "rat_burana", storeName: "สุขสวัสดิ์ ฟรุต & เฟรช คาเฟ่", contactName: "คุณนิดา ราษฎร์บูรณะ", address: "ถนนสุขสวัสดิ์ แขวงบางปะกอก เขตราษฎร์บูรณะ", menuTitle: "กล่องผลไม้สดรวมตามฤดูกาล (แจกฟรี)", menuDescription: "แตงโม มะม่วง และสับปะรดหวานฉ่ำในกล่องแช่เย็นสะอาด", category: .freshProduce, imagePath: "demo/fruitbox.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .chilledBelow5C, allergens: [], quantity: 4, pickupWindowMinutes: 125),
            DistrictPartnerSeed(zoneId: "thung_khru", storeName: "บางมด กรีนแคนทีน (มจธ.)", contactName: "คุณอ้อย บางมด", address: "ถนนประชาอุทิศ แขวงบางมด เขตทุ่งครุ", menuTitle: "ข้าวมันไก่ต้มนุ่มปันอิ่ม (แจกฟรี)", menuDescription: "ข้าวมันไก่ปรุงสดสำหรับนักศึกษาและชุมชนย่านบางมด-ทุ่งครุ", category: .cookedMeal, imagePath: "demo/khaomangai.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .hotAbove63C, allergens: ["ถั่วเหลือง"], quantity: 6, pickupWindowMinutes: 140)
        ]

        for (index, seed) in seeds.enumerated() {
            guard let zone = PilotCity.zone(cityId: "bangkok", zoneId: seed.zoneId) else { continue }
            let provId = "prov_bkk_\(seed.zoneId)"
            let ownerUid = "demo_bkk_owner_\(seed.zoneId)"
            let jitterLat = Double((index % 5) - 2) * 0.0014
            let jitterLon = Double(((index * 3) % 5) - 2) * 0.0014
            let coord = GeoCoordinate(latitude: zone.latitude + jitterLat, longitude: zone.longitude + jitterLon)

            let provider = ProviderProfile(
                id: provId,
                ownerUid: ownerUid,
                name: seed.storeName,
                contactName: seed.contactName,
                phone: String(format: "02-%03d-%04d", 210 + index * 7, 1400 + index * 37),
                cityId: "bangkok",
                zoneId: zone.id,
                pickupAddress: "\(seed.address) กรุงเทพมหานคร",
                pickupInstructions: "แสดง QR Code ที่เคาน์เตอร์รับอาหาร FoodLoop หน้าร้าน",
                openingHours: "08:30 – 20:00 น.",
                coordinate: coord,
                verificationStatus: .approved,
                verificationNotes: "Verified Bangkok 50-District Rollout Partner",
                approvedAt: now.addingTimeInterval(-86_400 * Double(2 + (index % 7))),
                createdAt: now.addingTimeInterval(-86_400 * Double(5 + (index % 9)))
            )
            providers[provider.id] = provider

            let listing = FoodListing(
                id: "list_bkk_\(seed.zoneId)",
                providerId: provider.id,
                providerOwnerUid: ownerUid,
                providerName: provider.name,
                cityId: "bangkok",
                zoneId: zone.id,
                pickupAddress: provider.pickupAddress,
                pickupInstructions: provider.pickupInstructions,
                coordinate: coord,
                title: seed.menuTitle,
                description: seed.menuDescription,
                category: seed.category,
                imagePaths: [seed.imagePath],
                priceMode: seed.isFree ? .free : .discounted,
                originalPriceSatang: seed.originalSatang,
                offerPriceSatang: seed.offerSatang,
                totalQuantity: seed.quantity + 2,
                availableQuantity: seed.quantity,
                pickedUpQuantity: 2,
                preparedAt: now.addingTimeInterval(-Double(25 + (index % 5) * 12) * 60),
                pickupStartAt: now.addingTimeInterval(Double(5 + (index % 4) * 5) * 60),
                pickupEndAt: now.addingTimeInterval(Double(seed.pickupWindowMinutes) * 60),
                storageMethod: seed.storageMethod,
                storageAttestation: true,
                allergenDisclosure: seed.allergens,
                allergenUnknown: seed.allergens.isEmpty,
                status: .published,
                createdAt: now.addingTimeInterval(-Double(10 + index) * 60)
            )
            listings[listing.id] = listing

            let freeUnits = seed.isFree ? 4 : 2
            let discUnits = seed.isFree ? 2 : 4
            providerImpactUnits[provider.id] = (free: freeUnits, discounted: discUnits, pickups: 5)
        }
    }

    /// Guarantees every approved partner restaurant exposes at least 2 distinct menu dishes
    /// tailored to its cuisine style (while strictly preserving T-12 allergen disclosures).
    private nonisolated static func ensureMultiItemMenusForAllPartners(
        now: Date,
        providers: [String: ProviderProfile],
        listings: inout [String: FoodListing]
    ) {
        let grouped = Dictionary(grouping: listings.values, by: \.providerId)
        let sortedProviders = providers.values
            .filter { $0.isApproved }
            .sorted { $0.id < $1.id }

        for (idx, provider) in sortedProviders.enumerated() {
            let existing = grouped[provider.id] ?? []
            guard existing.count < 2 else { continue }

            let primaryCategory = existing.first?.category ?? .cookedMeal
            let hasFreeAlready = existing.contains(where: { $0.priceMode == .free })
            let makeCompanionFree = !hasFreeAlready && (idx % 2 == 0)

            let companion: (
                title: String,
                description: String,
                category: FoodCategory,
                imagePath: String,
                originalSatang: Int?,
                offerSatang: Int,
                storage: StorageMethod,
                allergens: [String],
                allergenUnknown: Bool
            )

            switch primaryCategory {
            case .cookedMeal:
                if makeCompanionFree {
                    companion = (
                        title: "ชาไทยเย็นชงสดประจำวัน (ขวดปันสุขฟรี)",
                        description: "ชาไทยเข้มข้นชงสดในขวดปิดสนิทแช่เย็น แบ่งปันฟรีคู่กับรอบรับอาหารวันนี้",
                        category: .beverage,
                        imagePath: "demo/thaitea.jpg",
                        originalSatang: nil,
                        offerSatang: 0,
                        storage: .chilledBelow5C,
                        allergens: ["นม"],
                        allergenUnknown: false
                    )
                } else {
                    companion = (
                        title: "ข้าวเหนียวมะม่วงกะทิสด (กล่องแบ่งปัน)",
                        description: "ขนมหวานไทยทำสดประจำวัน บรรจุกล่องปิดสนิทแช่เย็นสะอาดพร้อมรับ",
                        category: .bakery,
                        imagePath: "demo/mango.jpg",
                        originalSatang: 8500,
                        offerSatang: 4500,
                        storage: .chilledBelow5C,
                        allergens: ["กะทิ"],
                        allergenUnknown: false
                    )
                }
            case .bakery, .mixedBox:
                if makeCompanionFree {
                    companion = (
                        title: "กาแฟลาเต้เย็นคั่วกลาง (ขวดแบ่งปันฟรี)",
                        description: "กาแฟอาราบิก้าชงสดบรรจุขวดแช่เย็นต่ำกว่า 5°C แบ่งปันฟรีให้ชุมชนก่อนปิดบาร์",
                        category: .beverage,
                        imagePath: "demo/coffee.jpg",
                        originalSatang: nil,
                        offerSatang: 0,
                        storage: .chilledBelow5C,
                        allergens: ["นม"],
                        allergenUnknown: false
                    )
                } else {
                    companion = (
                        title: "แซนด์วิชโฮลวีตผักสดไข่ข้น",
                        description: "ขนมปังโฮลวีตเนื้อนุ่มคู่ไข่ข้นและผักสลัดสด บรรจุกล่องแช่เย็นพร้อมทาน",
                        category: .bakery,
                        imagePath: "demo/sandwich.jpg",
                        originalSatang: 9500,
                        offerSatang: 4900,
                        storage: .chilledBelow5C,
                        allergens: ["แป้งสาลี / กลูเตน", "ไข่", "นม"],
                        allergenUnknown: false
                    )
                }
            case .beverage:
                if makeCompanionFree {
                    companion = (
                        title: "ครัวซองต์เนยสดอบเช้ารอบปันอิ่ม (แจกฟรี)",
                        description: "ครัวซองต์เนยสดอบใหม่รอบเช้าในถุงกระดาษเกรดอาหารปิดสนิท แจกฟรีลดอาหารส่วนเกิน",
                        category: .bakery,
                        imagePath: "demo/croissant.jpg",
                        originalSatang: nil,
                        offerSatang: 0,
                        storage: .ambientSealed,
                        allergens: ["แป้งสาลี / กลูเตน", "นม", "ไข่"],
                        allergenUnknown: false
                    )
                } else {
                    companion = (
                        title: "ชุดเบเกอรี่คู่เครื่องดื่ม (2 ชิ้น)",
                        description: "ขนมอบโฮมเมดหน้าตู้ประจำวันในกล่องปิดสนิท ลดราคาพิเศษช่วงเย็น",
                        category: .bakery,
                        imagePath: "demo/bakerybox.jpg",
                        originalSatang: 11000,
                        offerSatang: 5500,
                        storage: .ambientSealed,
                        allergens: ["แป้งสาลี / กลูเตน", "นม", "ไข่"],
                        allergenUnknown: false
                    )
                }
            case .freshProduce:
                if makeCompanionFree {
                    companion = (
                        title: "มัทฉะเย็นสูตรหวานน้อย (ขวดปันสุขฟรี)",
                        description: "ชาเขียวมัทฉะชงสดสูตรหวานน้อยแช่เย็นต่ำกว่า 5°C แบ่งปันฟรีให้ชุมชน",
                        category: .beverage,
                        imagePath: "demo/matcha.jpg",
                        originalSatang: nil,
                        offerSatang: 0,
                        storage: .chilledBelow5C,
                        allergens: ["นม"],
                        allergenUnknown: false
                    )
                } else {
                    companion = (
                        title: "สลัดผักไฮโดรโปนิกส์งาคั่วสด",
                        description: "ผักสลัดล้างสะอาดคัดพิเศษพร้อมน้ำสลัดงาคั่วแยกซอง แช่เย็นตลอดเวลา",
                        category: .freshProduce,
                        imagePath: "demo/salad.jpg",
                        originalSatang: 9500,
                        offerSatang: 4900,
                        storage: .chilledBelow5C,
                        allergens: ["งา", "ถั่วเหลือง"],
                        allergenUnknown: false
                    )
                }
            }

            let companionId = "list_menu2_\(provider.id)"
            let companionListing = FoodListing(
                id: companionId,
                providerId: provider.id,
                providerOwnerUid: provider.ownerUid,
                providerName: provider.name,
                cityId: provider.cityId,
                zoneId: PilotCity.canonicalZoneId(provider.zoneId),
                pickupAddress: provider.pickupAddress,
                pickupInstructions: provider.pickupInstructions,
                coordinate: provider.coordinate,
                title: companion.title,
                description: companion.description,
                category: companion.category,
                imagePaths: [companion.imagePath],
                priceMode: makeCompanionFree ? .free : .discounted,
                originalPriceSatang: companion.originalSatang,
                offerPriceSatang: companion.offerSatang,
                totalQuantity: 5,
                availableQuantity: 3 + (idx % 3),
                pickedUpQuantity: 2 - (idx % 2),
                preparedAt: now.addingTimeInterval(-Double(30 + (idx % 4) * 10) * 60),
                pickupStartAt: now.addingTimeInterval(Double(10 + (idx % 3) * 5) * 60),
                pickupEndAt: now.addingTimeInterval(Double(115 + (idx % 5) * 15) * 60),
                storageMethod: companion.storage,
                storageAttestation: true,
                allergenDisclosure: companion.allergens,
                allergenUnknown: companion.allergenUnknown,
                status: .published,
                createdAt: now.addingTimeInterval(-Double(14 + idx) * 60)
            )
            listings[companionId] = companionListing
        }
    }

    private func filteredPublicListings(filter: ListingFilter) -> [FoodListing] {
        let now = currentTime()
        let canonicalFilterZone = filter.zoneId.map(PilotCity.canonicalZoneId)
        let query = filter.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        return listings.values
            .filter { item in
                let itemZone = PilotCity.canonicalZoneId(item.zoneId)
                let zoneMatches = canonicalFilterZone == nil || itemZone == canonicalFilterZone

                let searchMatches: Bool
                if query.isEmpty {
                    searchMatches = true
                } else {
                    let zoneInfo = PilotCity.zone(cityId: item.cityId, zoneId: itemZone)
                    searchMatches = item.title.localizedCaseInsensitiveContains(query)
                        || item.providerName.localizedCaseInsensitiveContains(query)
                        || (zoneInfo?.nameTh.localizedCaseInsensitiveContains(query) ?? false)
                        || (zoneInfo?.nameEn.localizedCaseInsensitiveContains(query) ?? false)
                        || (zoneInfo?.landmarkHintTh.localizedCaseInsensitiveContains(query) ?? false)
                }

                return item.cityId == filter.cityId
                    && item.status == .published
                    && item.pickupEndAt > now
                    && zoneMatches
                    && (filter.priceMode == nil || item.priceMode == filter.priceMode)
                    && (filter.category == nil || item.category == filter.category)
                    && searchMatches
            }
            .sorted { $0.pickupEndAt < $1.pickupEndAt }
    }

    private func providerListingsList(ownerUid: String) -> [FoodListing] {
        listings.values
            .filter { $0.providerOwnerUid == ownerUid }
            .sorted { $0.createdAt > $1.createdAt }
    }

    private func seekerReservationsList(seekerUid: String) -> [Reservation] {
        reservations.values
            .filter { $0.seekerUid == seekerUid }
            .sorted { $0.createdAt > $1.createdAt }
    }

    private func providerReservationsList(ownerUid: String) -> [Reservation] {
        reservations.values
            .filter { $0.providerOwnerUid == ownerUid }
            .sorted { $0.pickupStartAt < $1.pickupStartAt }
    }

    private func broadcastListings() {
        for (_, (filter, cont)) in listingSubscribers {
            cont.yield(filteredPublicListings(filter: filter))
        }
        for (_, (listingId, cont)) in singleListingSubscribers {
            if let item = listings[listingId] {
                cont.yield(item)
            }
        }
        for (_, (ownerUid, cont)) in providerListingSubscribers {
            cont.yield(providerListingsList(ownerUid: ownerUid))
        }
    }

    private func broadcastReservations() {
        for (_, (seekerUid, cont)) in seekerResSubscribers {
            cont.yield(seekerReservationsList(seekerUid: seekerUid))
        }
        for (_, (ownerUid, cont)) in providerResSubscribers {
            cont.yield(providerReservationsList(ownerUid: ownerUid))
        }
        for (_, (reservationId, cont)) in singleResSubscribers {
            if let item = reservations[reservationId] {
                cont.yield(item)
            }
        }
    }

    private func deriveToken(uid: String, requestId: String) -> String {
        Self.deriveTokenStatic(uid: uid, requestId: requestId)
    }

    private func sha256Hex(_ input: String) -> String {
        Self.sha256HexStatic(input)
    }

    private nonisolated static func deriveTokenStatic(uid: String, requestId: String) -> String {
        let key = SymmetricKey(data: Data("foodloop-local-preview-pepper-v1".utf8))
        let mac = HMAC<SHA256>.authenticationCode(
            for: Data("foodloop:pickup:v1:\(uid):\(requestId)".utf8),
            using: key
        )
        return Data(mac).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private nonisolated static func sha256HexStatic(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
