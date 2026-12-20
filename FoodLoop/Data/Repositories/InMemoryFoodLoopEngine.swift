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
            displayName: "Ploy (Diner)",
            email: "seeker@foodloop.app",
            role: .seeker,
            selectedCityId: PilotCity.bangkok.id,
            selectedZoneId: "pathumwan",
            personalAllergens: ["Peanuts"]
        )
        let merchant = UserProfile(
            id: "demo_provider_1",
            displayName: "Krua Jai Dee Kitchen (Bangkok)",
            email: "merchant@foodloop.app",
            role: .provider,
            providerId: "prov_kruajaidee",
            selectedCityId: PilotCity.bangkok.id,
            selectedZoneId: "pathumwan"
        )
        let merchant2 = UserProfile(
            id: "demo_provider_2",
            displayName: "Siam Tasty Kitchen",
            email: "siam@foodloop.app",
            role: .provider,
            providerId: "prov_aroi_siam",
            selectedCityId: PilotCity.bangkok.id,
            selectedZoneId: "pathumwan"
        )
        let admin = UserProfile(
            id: "demo_admin_1",
            displayName: "FoodLoop Admin",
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
            name: "Krua Jai Dee Kitchen (Bangkok)",
            contactName: "Jai Dee Raksalok",
            phone: "02-123-4567",
            cityId: "bangkok",
            zoneId: "pathumwan",
            pickupAddress: "123 Rama I Rd, Pathum Wan, Bangkok",
            pickupInstructions: "Show QR code at the front FoodLoop pickup counter (left door)",
            openingHours: "10:00 – 20:30",
            coordinate: GeoCoordinate(latitude: 13.7465, longitude: 100.5347),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 7),
            createdAt: now.addingTimeInterval(-86_400 * 10)
        )
        let prov2 = ProviderProfile(
            id: "prov_aroi_siam",
            ownerUid: merchant2.id,
            name: "Siam Tasty Kitchen",
            contactName: "Napa Phaim",
            phone: "02-234-5678",
            cityId: "bangkok",
            zoneId: "pathumwan",
            pickupAddress: "Siam Square Soi 5, Pathum Wan, Bangkok",
            pickupInstructions: "Check in at the FoodLoop pickup stand in front of the store",
            openingHours: "11:00 – 20:00",
            coordinate: GeoCoordinate(latitude: 13.7453, longitude: 100.5338),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 5),
            createdAt: now.addingTimeInterval(-86_400 * 8)
        )
        let prov3 = ProviderProfile(
            id: "prov_baanrao_ari",
            ownerUid: "demo_provider_3",
            name: "Baan Rao Kitchen · Ari",
            contactName: "Wichai Sukjai",
            phone: "02-345-6789",
            cityId: "bangkok",
            zoneId: "phayathai",
            pickupAddress: "Soi Ari 2, Phaya Thai, Bangkok",
            pickupInstructions: "Collect at the front takeaway pickup window",
            openingHours: "10:00 – 20:00",
            coordinate: GeoCoordinate(latitude: 13.7796, longitude: 100.5447),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 6),
            createdAt: now.addingTimeInterval(-86_400 * 9)
        )
        let prov4 = ProviderProfile(
            id: "prov_ari_bakehouse",
            ownerUid: "demo_provider_4",
            name: "Ari Bakery House",
            contactName: "Mint Ob-un",
            phone: "02-456-7890",
            cityId: "bangkok",
            zoneId: "phayathai",
            pickupAddress: "Phaholyothin Soi 7 (Ari), Phaya Thai, Bangkok",
            pickupInstructions: "Show reservation code at the front bakery counter",
            openingHours: "07:30 – 19:30",
            coordinate: GeoCoordinate(latitude: 13.7812, longitude: 100.5458),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 4),
            createdAt: now.addingTimeInterval(-86_400 * 7)
        )
        let prov5 = ProviderProfile(
            id: "prov_greenbox_silom",
            ownerUid: "demo_provider_5",
            name: "GreenBox Café · Silom",
            contactName: "Tonkla Green",
            phone: "02-567-8901",
            cityId: "bangkok",
            zoneId: "bang_rak",
            pickupAddress: "Silom Complex G Floor, Silom Rd, Bang Rak, Bangkok",
            pickupInstructions: "FoodLoop pickup shelf beside the front cashier",
            openingHours: "08:00 – 20:00",
            coordinate: GeoCoordinate(latitude: 13.7285, longitude: 100.5349),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 3),
            createdAt: now.addingTimeInterval(-86_400 * 5)
        )
        let prov6 = ProviderProfile(
            id: "prov_samyan_bake",
            ownerUid: "demo_provider_6",
            name: "Samyan ButterBake",
            contactName: "Prae Obhom",
            phone: "02-611-2240",
            cityId: "bangkok",
            zoneId: "pathumwan",
            pickupAddress: "Samyan Mitrtown B1 Floor, Rama IV Rd, Pathum Wan, Bangkok",
            pickupInstructions: "Show QR code at the bakery counter near the MRT Samyan exit",
            openingHours: "08:00 – 21:00",
            coordinate: GeoCoordinate(latitude: 13.7336, longitude: 100.5285),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 6),
            createdAt: now.addingTimeInterval(-86_400 * 9)
        )
        let prov7 = ProviderProfile(
            id: "prov_ari_roast",
            ownerUid: "demo_provider_7",
            name: "Ari Roast Coffee & Tea",
            contactName: "Kan Chongsod",
            phone: "02-279-4410",
            cityId: "bangkok",
            zoneId: "phayathai",
            pickupAddress: "Soi Ari 4 (North), Phaya Thai, Bangkok",
            pickupInstructions: "Pick up at the front espresso bar with your reservation code",
            openingHours: "07:30 – 18:30",
            coordinate: GeoCoordinate(latitude: 13.7824, longitude: 100.5432),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 5),
            createdAt: now.addingTimeInterval(-86_400 * 7)
        )
        let prov8 = ProviderProfile(
            id: "prov_convent_kitchen",
            ownerUid: "demo_provider_8",
            name: "Convent Rice & Curry",
            contactName: "Somsri Jai-im",
            phone: "02-235-7712",
            cityId: "bangkok",
            zoneId: "bang_rak",
            pickupAddress: "Soi Convent, Silom Rd, Bang Rak, Bangkok",
            pickupInstructions: "Check in at the FoodLoop counter on the left side",
            openingHours: "09:30 – 19:30",
            coordinate: GeoCoordinate(latitude: 13.7269, longitude: 100.5359),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 8),
            createdAt: now.addingTimeInterval(-86_400 * 11)
        )
        let prov9 = ProviderProfile(
            id: "prov_sathorn_matcha",
            ownerUid: "demo_provider_9",
            name: "Sathon Brew & Matcha Bar",
            contactName: "Mochi Chakhiao",
            phone: "02-676-8831",
            cityId: "bangkok",
            zoneId: "sathon",
            pickupAddress: "South Sathon Rd, Soi Saint Louis, Sathon, Bangkok",
            pickupInstructions: "Show your reservation code to the barista at the front counter",
            openingHours: "07:00 – 19:00",
            coordinate: GeoCoordinate(latitude: 13.7195, longitude: 100.5276),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 4),
            createdAt: now.addingTimeInterval(-86_400 * 6)
        )
        let prov10 = ProviderProfile(
            id: "prov_asok_bento",
            ownerUid: "demo_provider_10",
            name: "Asok Bento & Katsu House",
            contactName: "Kenji Yimyaem",
            phone: "02-661-3302",
            cityId: "bangkok",
            zoneId: "khlong_toei",
            pickupAddress: "Asok-Ratchada Intersection, Sukhumvit Rd, Khlong Toei, Bangkok",
            pickupInstructions: "Collect at the Takeaway lane beside the front cashier",
            openingHours: "10:30 – 21:00",
            coordinate: GeoCoordinate(latitude: 13.7362, longitude: 100.5612),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 6),
            createdAt: now.addingTimeInterval(-86_400 * 9)
        )
        let prov11 = ProviderProfile(
            id: "prov_phromphong_patisserie",
            ownerUid: "demo_provider_11",
            name: "Phrom Phong Patisserie",
            contactName: "Belle Pastry Chef",
            phone: "02-662-5590",
            cityId: "bangkok",
            zoneId: "watthana",
            pickupAddress: "Sukhumvit Soi 39, Watthana, Bangkok",
            pickupInstructions: "Show QR code at the front pastry display on the right",
            openingHours: "08:30 – 20:30",
            coordinate: GeoCoordinate(latitude: 13.7341, longitude: 100.5712),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 5),
            createdAt: now.addingTimeInterval(-86_400 * 8)
        )
        let prov12 = ProviderProfile(
            id: "prov_sukhumvit_fresh",
            ownerUid: "demo_provider_12",
            name: "Sukhumvit Organic Farm Market",
            contactName: "Fah Sodmai",
            phone: "02-664-1128",
            cityId: "bangkok",
            zoneId: "khlong_toei",
            pickupAddress: "Sukhumvit Soi 24, Khlong Toei, Bangkok",
            pickupInstructions: "FoodLoop produce pickup chilled shelf near the front entrance",
            openingHours: "08:00 – 20:00",
            coordinate: GeoCoordinate(latitude: 13.7279, longitude: 100.5684),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 3),
            createdAt: now.addingTimeInterval(-86_400 * 6)
        )
        let prov13 = ProviderProfile(
            id: "prov_thonglor_noodle",
            ownerUid: "demo_provider_13",
            name: "Thonglor Fresh Noodles",
            contactName: "Pom Taothan",
            phone: "02-391-7840",
            cityId: "bangkok",
            zoneId: "watthana",
            pickupAddress: "Thonglor Soi 9, Watthana, Bangkok",
            pickupInstructions: "Check in at the front takeaway counter",
            openingHours: "11:00 – 21:30",
            coordinate: GeoCoordinate(latitude: 13.7316, longitude: 100.5819),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 7),
            createdAt: now.addingTimeInterval(-86_400 * 10)
        )
        let prov14 = ProviderProfile(
            id: "prov_ekkamai_roastery",
            ownerUid: "demo_provider_14",
            name: "Ekkamai Brunch & Roastery",
            contactName: "Pete Roaster",
            phone: "02-381-9023",
            cityId: "bangkok",
            zoneId: "watthana",
            pickupAddress: "Ekkamai Soi 10, Watthana, Bangkok",
            pickupInstructions: "Share your FoodLoop code at the front coffee bar",
            openingHours: "08:00 – 19:30",
            coordinate: GeoCoordinate(latitude: 13.7289, longitude: 100.5872),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 4),
            createdAt: now.addingTimeInterval(-86_400 * 7)
        )
        let prov15 = ProviderProfile(
            id: "prov_kaset_canteen",
            ownerUid: "demo_provider_15",
            name: "Green Canteen · Chatuchak",
            contactName: "Mana Pan-im",
            phone: "02-579-2104",
            cityId: "bangkok",
            zoneId: "chatuchak",
            pickupAddress: "Phaholyothin Rd, Chatuchak, Bangkok",
            pickupInstructions: "FoodLoop community sharing counter in the main lobby",
            openingHours: "07:00 – 19:00",
            coordinate: GeoCoordinate(latitude: 13.8452, longitude: 100.5701),
            verificationStatus: .approved,
            verificationNotes: "Verified University Canteen Partner",
            approvedAt: now.addingTimeInterval(-86_400 * 9),
            createdAt: now.addingTimeInterval(-86_400 * 12)
        )
        let prov16 = ProviderProfile(
            id: "prov_ladprao_fruit",
            ownerUid: "demo_provider_16",
            name: "Pansuk Fresh Fruits · Lat Phrao",
            contactName: "Kaew Wancham",
            phone: "02-513-6642",
            cityId: "bangkok",
            zoneId: "chatuchak",
            pickupAddress: "Lat Phrao Five-Way Intersection, Chatuchak, Bangkok",
            pickupInstructions: "Collect from the chilled FoodLoop showcase at the front",
            openingHours: "09:00 – 20:30",
            coordinate: GeoCoordinate(latitude: 13.8159, longitude: 100.5608),
            verificationStatus: .approved,
            verificationNotes: "Verified Bangkok Pilot Store",
            approvedAt: now.addingTimeInterval(-86_400 * 3),
            createdAt: now.addingTimeInterval(-86_400 * 5)
        )
        let provPending = ProviderProfile(
            id: "prov_pending_silom",
            ownerUid: "demo_pending_owner",
            name: "Unjai Bakery · Silom",
            contactName: "Pimjai",
            phone: "089-555-0199",
            cityId: "bangkok",
            zoneId: "bang_rak",
            pickupAddress: "88 Silom Rd, Bang Rak, Bangkok",
            pickupInstructions: "Collect at the front counter",
            openingHours: "08:00 – 19:30",
            coordinate: GeoCoordinate(latitude: 13.7262, longitude: 100.5236),
            verificationStatus: .pending,
            verificationNotes: nil,
            approvedAt: nil,
            createdAt: now.addingTimeInterval(-3600 * 4)
        )
        let provPending2 = ProviderProfile(
            id: "prov_pending_thonglor",
            ownerUid: "demo_pending_owner_2",
            name: "Bai Tong Café · Thonglor",
            contactName: "May Baitong",
            phone: "086-441-2209",
            cityId: "bangkok",
            zoneId: "watthana",
            pickupAddress: "Thonglor Soi 13, Watthana, Bangkok",
            pickupInstructions: "Pickup point in front of the coffee bar",
            openingHours: "08:30 – 20:00",
            coordinate: GeoCoordinate(latitude: 13.7344, longitude: 100.5802),
            verificationStatus: .pending,
            verificationNotes: nil,
            approvedAt: nil,
            createdAt: now.addingTimeInterval(-3600 * 7)
        )
        let provPending3 = ProviderProfile(
            id: "prov_pending_asok",
            ownerUid: "demo_pending_owner_3",
            name: "Eco Asok Kitchen",
            contactName: "Thee Pansuk",
            phone: "082-910-5541",
            cityId: "bangkok",
            zoneId: "watthana",
            pickupAddress: "Sukhumvit Soi 23, Watthana, Bangkok",
            pickupInstructions: "Storefront next to the FoodLoop sign",
            openingHours: "10:00 – 20:00",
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
                title: "Hainanese Chicken Rice (Today's Surplus)",
                description: "Tender poached chicken over fragrant jasmine rice with signature ginger-soy sauce, freshly prepared today in a sealed box.",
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
                allergenDisclosure: ["Eggs", "Soy"],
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
                title: "Mango Sticky Rice",
                description: "Sweet Nam Dok Mai mango over warm coconut sticky rice, shared free with neighbors to prevent food waste.",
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
                allergenDisclosure: ["Coconut Milk"],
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
                title: "Basil Stir-Fry Chicken & Fried Egg",
                description: "Freshly cooked wok-fired holy basil chicken over jasmine rice with a crispy fried egg, kept hot above 63°C.",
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
                allergenDisclosure: ["Eggs", "Soy"],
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
                title: "Iced Thai Milk Tea (Bottled)",
                description: "Freshly brewed Thai milk tea sealed tightly in a tamper-evident bottle and chilled below 5°C.",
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
                allergenDisclosure: ["Dairy"],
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
                title: "Fresh Prawn Pad Thai",
                description: "Chanthaburi rice noodles wok-tossed with fresh prawns, lime wedge, and chives in a sealed container.",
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
                allergenDisclosure: ["Shellfish / Shrimp", "Peanuts", "Eggs"],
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
                title: "Fresh Butter Croissants (2 pcs)",
                description: "Flaky French-butter croissants baked fresh today, crisp outside and airy inside, sealed in food-grade paper bags.",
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
                allergenDisclosure: ["Wheat / Gluten", "Dairy", "Eggs"],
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
                title: "Green Curry Chicken & Jasmine Rice",
                description: "Aromatic coconut green curry with tender chicken and steamed jasmine rice, curry packed separately for clean reheating.",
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
                allergenDisclosure: ["Coconut Milk", "Fish"],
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
                title: "Grilled Pork Sesame Garden Salad",
                description: "Crisp hydroponic salad greens topped with sesame-glazed grilled pork and Japanese roasted sesame dressing, kept chilled.",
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
                allergenDisclosure: ["Sesame", "Soy", "Eggs"],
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
                title: "Zero-Waste Bakery Surprise Box",
                description: "Assorted end-of-day storefront pastries (3 pcs, daily variety) shared free with the community before closing.",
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
                title: "Fresh Cut Tropical Fruit Box (4 Kinds)",
                description: "Freshly cut pineapple, seedless grapes, crisp apple, and sweet orange sealed and chilled below 5°C — free community share.",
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
                title: "Medium-Roast Iced Latte (Bottled)",
                description: "Smooth medium-roast Arabica espresso blended with fresh milk, bottled chilled and ready for grab-and-go pickup.",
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
                allergenDisclosure: ["Dairy"],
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
                title: "Japanese Strawberry Shortcake",
                description: "Cloud-soft sponge cake layered with Hokkaido fresh cream and ripe strawberries, cleanly packed from today's chilled display.",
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
                allergenDisclosure: ["Dairy", "Eggs", "Wheat / Gluten"],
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
                title: "Morning Artisan Bakery Duo (Free)",
                description: "Fresh morning butter croissant and fruit Danish shared free with Samyan students and neighbors before closing.",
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
                allergenDisclosure: ["Wheat / Gluten", "Dairy", "Eggs"],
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
                title: "Uji Matcha Fresh Cream Roll Cake",
                description: "Authentic Uji green tea sponge rolled with fresh cream, baked daily (sold out for this round — tap Notify Me for waitlist alerts).",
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
                allergenDisclosure: ["Dairy", "Eggs", "Wheat / Gluten"],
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
                title: "Uji Matcha Iced Latte",
                description: "Ceremonial-grade Uji matcha whisked with chilled fresh milk from our afternoon café batch, sealed ready for pickup.",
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
                allergenDisclosure: ["Dairy"],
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
                title: "Green Curry Rice & Boiled Egg (Free)",
                description: "Hot freshly cooked lunch surplus from Soi Convent, Silom — curry packed separately and shared free with neighbors.",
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
                allergenDisclosure: ["Coconut Milk", "Eggs", "Fish"],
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
                title: "Uji Matcha Latte + Butter Croissant Set",
                description: "Afternoon café pairing of Uji matcha latte and a freshly baked butter croissant at 50% off before closing.",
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
                allergenDisclosure: ["Dairy", "Wheat / Gluten", "Eggs"],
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
                title: "Crispy Pork Katsudon Bento",
                description: "Crispy panko pork loin simmered with savory dashi egg over warm Japanese short-grain rice in a sealed bento box.",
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
                allergenDisclosure: ["Eggs", "Wheat / Gluten", "Soy"],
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
                title: "Teriyaki Chicken Rice (Community Free Box)",
                description: "Freshly grilled glazed teriyaki chicken over warm rice, shared free with Asok neighbors to ensure zero food waste.",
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
                allergenDisclosure: ["Soy", "Sesame"],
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
                title: "French Strawberry Shortcake (2 Slices)",
                description: "Patisserie chef-crafted fresh cream shortcake kept strictly below 5°C — 50% closing-hour markdown.",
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
                allergenDisclosure: ["Dairy", "Eggs", "Wheat / Gluten"],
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
                title: "Organic Salad Greens & Fruit Bag",
                description: "Peak-fresh hydroponic salad greens and seasonal local fruit curated and chilled in a sealed zero-waste produce pack.",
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
                title: "Wok-Fired Chicken Pad See Ew",
                description: "Charcoal wok-seared wide rice noodles with tender chicken, egg, and crisp Chinese broccoli packed hot.",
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
                allergenDisclosure: ["Eggs", "Soy", "Wheat / Gluten"],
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
                title: "Tamarind Prawn Pad Thai (Chef Box)",
                description: "Thonglor signature tamarind Pad Thai with fresh prawns, crisp bean sprouts, lime, and crushed peanuts packed separately.",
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
                allergenDisclosure: ["Shellfish / Shrimp", "Eggs", "Peanuts"],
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
                title: "Sourdough Avocado Toast & Organic Salad",
                description: "Artisan sourdough topped with smashed Hass avocado and organic greens from today's brunch service.",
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
                allergenDisclosure: ["Wheat / Gluten", "Eggs"],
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
                title: "Medium-Roast Cold Brew Latte (Free)",
                description: "18-hour slow-steeped Arabica cold brew with fresh milk, bottled chilled and shared free before closing.",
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
                allergenDisclosure: ["Dairy"],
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
                title: "Chicken Basil Rice & Egg (Student Free Meal)",
                description: "Freshly cooked surplus meal boxes from the campus central canteen, shared free with students and Chatuchak neighbors.",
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
                allergenDisclosure: ["Eggs", "Soy"],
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
                title: "Assorted Fresh Fruit Cup (Free)",
                description: "Freshly peeled ripe mango, cantaloupe, watermelon, and guava chilled in a clean sealed box — shared free in Lat Phrao.",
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
            listingTitle: "Mango Sticky Rice",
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
            ("res_demo_kds_002", "#FL20261123-0041", "list_krapow", "Basil Stir-Fry Chicken & Fried Egg", "demo_seeker_kds_2", 2, .discounted, 7800, 18, 12),
            ("res_demo_kds_003", "#FL20261123-0045", "list_thaitea", "Iced Thai Milk Tea (Bottled)", "demo_seeker_kds_3", 1, .free, 0, 35, 6),
            ("res_demo_kds_004", "#FL20261123-0048", "list_krapow", "Basil Stir-Fry Chicken & Fried Egg", "demo_seeker_kds_4", 1, .discounted, 3900, 24, 9)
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
            listingTitle: "Hainanese Chicken Rice (Today's Surplus)",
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
            throw FoodLoopError.invalidInput("Invalid email or password.")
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
            throw FoodLoopError.invalidInput("Display name must be at least 2 characters.")
        }
        guard PasswordHasher.isValidEmail(normalized) else {
            throw FoodLoopError.invalidInput("Please enter a valid email address.")
        }
        guard password.count >= 6 else {
            throw FoodLoopError.invalidInput("Password must be at least 6 characters.")
        }
        if users.values.contains(where: { PasswordHasher.normalizeEmail($0.email) == normalized }) {
            throw FoodLoopError.invalidInput("This email is already registered. Please sign in with your password.")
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
            throw FoodLoopError.invalidInput("Display name must be at least 2 characters.")
        }
        guard PasswordHasher.isValidEmail(normalized) else {
            throw FoodLoopError.invalidInput("No valid email found from your \(provider.displayName) account.")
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
            throw FoodLoopError.invalidInput("Current password is incorrect.")
        }
        guard newPassword.count >= 6 else {
            throw FoodLoopError.invalidInput("New password must be at least 6 characters.")
        }
        guard currentPassword != newPassword else {
            throw FoodLoopError.invalidInput("New password must differ from your current password.")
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
            throw FoodLoopError.invalidInput("Display name must be between 2 and 100 characters.")
        }

        let cleanedPhone = input.phoneNumber?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let cleanedPhone, !cleanedPhone.isEmpty {
            let digits = cleanedPhone.filter(\.isNumber)
            guard digits.count >= 9 && digits.count <= 12 else {
                throw FoodLoopError.invalidInput("Please enter a valid phone number (9–10 digits).")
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
            throw FoodLoopError.invalidInput("Please enter your full name matching your ID document.")
        }
        let phoneDigits = input.phoneNumber.filter(\.isNumber)
        guard phoneDigits.count >= 9 && phoneDigits.count <= 12 else {
            throw FoodLoopError.invalidInput("Please enter a valid phone number.")
        }
        guard input.phoneOTPVerified else {
            throw FoodLoopError.invalidInput("Please verify your phone OTP code before continuing.")
        }
        let lastFour = String(input.documentLastFourDigits.filter(\.isNumber).suffix(4))
        guard lastFour.count == 4 else {
            throw FoodLoopError.invalidInput("Please enter the last 4 digits of your ID document.")
        }
        guard input.acceptedPDPAConsent else {
            throw FoodLoopError.invalidInput("Please accept the PDPA privacy consent.")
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
            throw FoodLoopError.permissionDenied("Admin privileges required.")
        }
        return providers.values.sorted { $0.createdAt > $1.createdAt }
    }

    public func submitApplication(_ input: ProviderApplicationInput) async throws -> ProviderProfile {
        guard let uid = activeUserId else { throw FoodLoopError.unauthenticated }
        if let existing = providers.values.first(where: { $0.ownerUid == uid && $0.verificationStatus != .rejected }) {
            throw FoodLoopError.preconditionFailed("You have already submitted a store application (status: \(existing.verificationStatus.rawValue)).")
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
            throw FoodLoopError.permissionDenied("You do not have permission to edit this store profile.")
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
            throw FoodLoopError.permissionDenied("Only administrators can approve partner stores.")
        }
        guard var prov = providers[providerId] else {
            throw FoodLoopError.notFound("Store profile not found.")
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
            throw FoodLoopError.notFound("Food listing not found.")
        }
        return listing
    }

    public func uploadListingPhoto(ownerUid: String, jpegData: Data) async throws -> String {
        guard !jpegData.isEmpty else { throw FoodLoopError.invalidInput("Invalid image file.") }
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
            throw FoodLoopError.notFound("Store profile not found.")
        }
        guard provider.ownerUid == uid else {
            throw FoodLoopError.permissionDenied("Only the store owner can publish listings.")
        }
        guard provider.isApproved else {
            throw FoodLoopError.permissionDenied("Store is not approved yet and cannot publish listings.")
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
        guard var listing = listings[id] else { throw FoodLoopError.notFound("Food listing not found.") }
        let isAdmin = users[uid]?.role == .admin
        guard listing.providerOwnerUid == uid || isAdmin else {
            throw FoodLoopError.permissionDenied("You do not have permission to edit this listing.")
        }
        let now = currentTime()

        if let newOffer = offerPriceSatang {
            if listing.priceMode == .free {
                guard newOffer == 0 else {
                    throw FoodLoopError.invalidInput("Free community meals must stay ฿0.")
                }
            } else {
                guard newOffer > 0 else {
                    throw FoodLoopError.invalidInput("Special offer price must be greater than ฿0.")
                }
                if let orig = listing.originalPriceSatang, newOffer >= orig {
                    throw FoodLoopError.invalidInput("Offer price must be lower than regular price.")
                }
            }
            listing.offerPriceSatang = newOffer
        }

        if let newPickupEnd = pickupEndAt {
            guard newPickupEnd > now else {
                throw FoodLoopError.invalidInput("Pickup cutoff time must be in the future.")
            }
            guard newPickupEnd > listing.pickupStartAt else {
                throw FoodLoopError.invalidInput("Pickup cutoff must be after pickup start time.")
            }
            let maxSafeEnd = listing.preparedAt.addingTimeInterval(Double(PilotPolicy.maxPickupHorizonHours) * 3600.0)
            guard newPickupEnd <= maxSafeEnd else {
                throw FoodLoopError.invalidInput("Pickup cutoff cannot exceed \(PilotPolicy.maxPickupHorizonHours)h after preparation for food safety.")
            }
            listing.pickupEndAt = newPickupEnd
        }

        if let newTotal = totalQuantity {
            let reserved = listing.totalQuantity - listing.availableQuantity
            guard newTotal >= reserved, newTotal <= PilotPolicy.maxUnitsPerListing else {
                throw FoodLoopError.preconditionFailed("Cannot reduce quantity below reserved portions (\(reserved) sets).")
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
            throw FoodLoopError.invalidInput("You can reserve 1 – \(PilotPolicy.maxUnitsPerReservation) portions per order.")
        }
        guard requestId.count >= 8 else {
            throw FoodLoopError.invalidInput("Invalid request ID.")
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
            throw FoodLoopError.notFound("Food listing not found.")
        }
        guard listing.status == .published else {
            throw FoodLoopError.preconditionFailed("This listing is closed for reservations.")
        }
        guard now < listing.pickupEndAt else {
            throw FoodLoopError.preconditionFailed("The pickup window for this listing has ended.")
        }
        guard listing.availableQuantity >= quantity else {
            throw FoodLoopError.preconditionFailed(
                listing.availableQuantity == 0 ? "This dish is sold out." : "Only \(listing.availableQuantity) portions remaining."
            )
        }
        guard let provider = providers[listing.providerId], provider.isApproved else {
            throw FoodLoopError.preconditionFailed("This store is temporarily unavailable for reservations.")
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
            throw FoodLoopError.notFound("Reservation not found.")
        }

        let isSeeker = reservation.seekerUid == uid
        let isProvider = reservation.providerOwnerUid == uid
        let isAdmin = users[uid]?.role == .admin
        guard isSeeker || isProvider || isAdmin else {
            throw FoodLoopError.permissionDenied("You do not have permission to cancel this reservation.")
        }
        guard reservation.status == .confirmed else {
            throw FoodLoopError.preconditionFailed("This reservation cannot be cancelled in its current status.")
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
        reservation.cancellationReason = reason.isEmpty ? "Cancelled by diner" : reason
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
            throw FoodLoopError.notFound("Reservation not found.")
        }
        guard let stage = FoodPreparationStage(backendStageKey: stageKey) else {
            throw FoodLoopError.invalidInput("Invalid food preparation stage.")
        }
        reservation.preparationStage = stage
        reservations[reservationId] = reservation
        broadcastReservations()
        persistAccountStateIfNeeded()
    }

    public func sendDinerArrivalPing(reservationId: String, status: DinerArrivalStatus) async throws -> Reservation {
        guard let uid = activeUserId else { throw FoodLoopError.unauthenticated }
        guard var reservation = reservations[reservationId] else {
            throw FoodLoopError.notFound("Reservation not found.")
        }
        let isAdmin = users[uid]?.role == .admin
        guard reservation.seekerUid == uid || isAdmin else {
            throw FoodLoopError.permissionDenied("You do not have permission to update arrival status for this order.")
        }
        guard reservation.status == .confirmed else {
            throw FoodLoopError.preconditionFailed("Arrival updates are only available for confirmed reservations.")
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
                message: "No reservation found for this QR code or reference.",
                receipt: nil
            )
        }

        // T-08: Owning provider check
        guard reservation.providerOwnerUid == uid else {
            return PickupVerificationResult(
                outcome: .invalid,
                message: "This QR code does not belong to your store.",
                receipt: nil
            )
        }

        // T-09: Replay protection
        if reservation.status == .pickedUp || tokenConsumed.contains(resId) {
            return PickupVerificationResult(
                outcome: .alreadyUsed,
                message: "This QR code has already been redeemed.",
                receipt: nil
            )
        }

        if reservation.status == .cancelledBySeeker || reservation.status == .cancelledByProvider {
            return PickupVerificationResult(
                outcome: .invalid,
                message: "This reservation has been cancelled.",
                receipt: nil
            )
        }

        let now = currentTime()
        let graceDeadline = reservation.pickupEndAt.addingTimeInterval(Double(PilotPolicy.pickupGraceMinutes * 60))
        if reservation.status == .expired || reservation.status == .noShow || now > graceDeadline {
            return PickupVerificationResult(
                outcome: .expired,
                message: "The pickup window for this reservation has expired.",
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
            message: "Pickup verified successfully!",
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
                WeeklyImpactPoint(id: "w1", label: "Week 1", units: w1),
                WeeklyImpactPoint(id: "w2", label: "Week 2", units: w2),
                WeeklyImpactPoint(id: "w3", label: "Week 3", units: w3),
                WeeklyImpactPoint(id: "w4", label: "Week 4", units: w4)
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
            throw FoodLoopError.permissionDenied("Admin privileges required.")
        }
        return reports.values.filter { $0.status == "open" }.sorted { $0.createdAt > $1.createdAt }
    }

    public func pauseTarget(targetType: String, targetId: String, reason: String) async throws {
        guard let uid = activeUserId, users[uid]?.role == .admin else {
            throw FoodLoopError.permissionDenied("Admin privileges required.")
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
            // Central Bangkok (remaining 8)
            DistrictPartnerSeed(zoneId: "phra_nakhon", storeName: "Banglamphu Canal Kitchen", contactName: "Auntie Somjit", address: "Phra Sumen Rd, Talat Yot, Phra Nakhon", menuTitle: "Charcoal-Wok Prawn Pad Thai", menuDescription: "Chanthaburi rice noodles tossed in rich tamarind glaze, cooked fresh for afternoon pickup.", category: .cookedMeal, imagePath: "demo/padthai.jpg", isFree: false, originalSatang: 7500, offerSatang: 4500, storageMethod: .hotAbove63C, allergens: ["Shellfish / Shrimp", "Eggs", "Peanuts"], quantity: 5, pickupWindowMinutes: 150),
            DistrictPartnerSeed(zoneId: "dusit", storeName: "Sriyan Warm Bakery", contactName: "Arun Baker", address: "Samsen Rd, Thanon Nakhon Chai Si, Dusit", menuTitle: "French Butter Croissants (2 pcs)", menuDescription: "Morning-baked flaky butter croissants with crisp golden layers ready for afternoon rescue.", category: .bakery, imagePath: "demo/croissant.jpg", isFree: false, originalSatang: 9000, offerSatang: 4900, storageMethod: .ambientSealed, allergens: ["Wheat / Gluten", "Dairy", "Eggs"], quantity: 4, pickupWindowMinutes: 140),
            DistrictPartnerSeed(zoneId: "pom_prap_sattru_phai", storeName: "Nang Loeng Share Kitchen", contactName: "Supot Jaidee", address: "Nang Loeng Market, Nakhon Sawan Rd, Pom Prap Sattru Phai", menuTitle: "Nam Dok Mai Mango Sticky Rice (Free)", menuDescription: "Fresh coconut sticky rice paired with sweet ripe mango, shared free with Nang Loeng neighbors.", category: .bakery, imagePath: "demo/mango.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .chilledBelow5C, allergens: ["Coconut Milk"], quantity: 4, pickupWindowMinutes: 120),
            DistrictPartnerSeed(zoneId: "samphanthawong", storeName: "Yaowarat Tea House & Dim Sum", contactName: "Mei Ling", address: "Yaowarat Rd, Samphanthawong", menuTitle: "Heritage Yaowarat Iced Thai Tea (Bottled)", menuDescription: "Bold traditional Thai tea brewed fresh, sealed and chilled ready for pickup.", category: .beverage, imagePath: "demo/thaitea.jpg", isFree: false, originalSatang: 5500, offerSatang: 2900, storageMethod: .chilledBelow5C, allergens: ["Dairy"], quantity: 6, pickupWindowMinutes: 165),
            DistrictPartnerSeed(zoneId: "din_daeng", storeName: "UTCC Campus Value Kitchen", contactName: "Wipa Pansuk", address: "Vibhavadi Rangsit Soi 2, Din Daeng", menuTitle: "Basil Stir-Fry Chicken & Egg (Free)", menuDescription: "Hot freshly packed meal boxes shared free for students and neighbors in Din Daeng.", category: .cookedMeal, imagePath: "demo/krapow.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .hotAbove63C, allergens: ["Eggs", "Soy"], quantity: 5, pickupWindowMinutes: 130),
            DistrictPartnerSeed(zoneId: "huai_khwang", storeName: "Rama IX Bento Café", contactName: "Nat Kitchen", address: "Rama IX Soi 7, Huai Khwang", menuTitle: "Crispy Pork Tonkatsu Bento", menuDescription: "Steaming Japanese rice served with golden panko pork cutlet and shredded cabbage.", category: .cookedMeal, imagePath: "demo/bento.jpg", isFree: false, originalSatang: 12900, offerSatang: 6900, storageMethod: .hotAbove63C, allergens: ["Wheat / Gluten", "Eggs", "Soy"], quantity: 4, pickupWindowMinutes: 160),
            DistrictPartnerSeed(zoneId: "ratchathewi", storeName: "GreenGarden Salad · Ratchathewi", contactName: "Karn Sodsai", address: "Phaya Thai Rd near BTS Ratchathewi, Ratchathewi", menuTitle: "Grilled Chicken Hydroponic Salad", menuDescription: "Crisp locally grown greens with herb-grilled chicken and roasted sesame dressing on the side.", category: .freshProduce, imagePath: "demo/salad.jpg", isFree: false, originalSatang: 9500, offerSatang: 5500, storageMethod: .chilledBelow5C, allergens: ["Sesame", "Soy"], quantity: 5, pickupWindowMinutes: 135),
            DistrictPartnerSeed(zoneId: "wang_thonglang", storeName: "Town in Town Brunch & Bake", contactName: "Mild Bakery", address: "Srivara Rd, Phlapphla, Wang Thonglang", menuTitle: "Whole-Wheat Avocado & Egg Sandwich", menuDescription: "Soft whole-wheat loaf stacked with ripe avocado and boiled egg, chilled fresh.", category: .bakery, imagePath: "demo/sandwich.jpg", isFree: false, originalSatang: 8900, offerSatang: 4900, storageMethod: .chilledBelow5C, allergens: ["Wheat / Gluten", "Eggs"], quantity: 4, pickupWindowMinutes: 145),

            // South Bangkok (remaining 5)
            DistrictPartnerSeed(zoneId: "bang_kho_laem", storeName: "Charoen Krung Homemade Cake", contactName: "Praewa", address: "Charoen Krung Rd, Wat Phraya Krai, Bang Kho Laem", menuTitle: "Fresh Cream Strawberry Shortcake", menuDescription: "Light chilled sponge cake layered with fresh cream and sweet strawberries.", category: .bakery, imagePath: "demo/cake.jpg", isFree: false, originalSatang: 11000, offerSatang: 5900, storageMethod: .chilledBelow5C, allergens: ["Wheat / Gluten", "Dairy", "Eggs"], quantity: 3, pickupWindowMinutes: 150),
            DistrictPartnerSeed(zoneId: "yan_nawa", storeName: "Rama III Riverside Kitchen", contactName: "Somchai", address: "Rama III Rd, Chong Nonsi, Yan Nawa", menuTitle: "Green Curry Chicken & Coconut Shoots", menuDescription: "Fragrant house-pounded green curry with tender chicken and steamed rice in a sealed box.", category: .cookedMeal, imagePath: "demo/greencurry.jpg", isFree: false, originalSatang: 8000, offerSatang: 4500, storageMethod: .hotAbove63C, allergens: ["Coconut Milk"], quantity: 5, pickupWindowMinutes: 155),
            DistrictPartnerSeed(zoneId: "phra_khanong", storeName: "Punnawithi Coffee Roast", contactName: "Toon Barista", address: "Sukhumvit Soi 101, Bang Chak, Phra Khanong", menuTitle: "Medium-Roast Arabica Iced Latte (Free)", menuDescription: "Freshly pulled iced latte from our daily roastery batch, shared free with neighbors.", category: .beverage, imagePath: "demo/coffee.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .chilledBelow5C, allergens: ["Dairy"], quantity: 4, pickupWindowMinutes: 115),
            DistrictPartnerSeed(zoneId: "suan_luang", storeName: "Phatthanakan Share Box", contactName: "Rungnapa", address: "Phatthanakan Soi 30, Suan Luang", menuTitle: "Assorted Homemade Bakery Box (3 pcs)", menuDescription: "Daily assortment of fresh homemade buns and pastries sealed in a clean box.", category: .mixedBox, imagePath: "demo/bakerybox.jpg", isFree: false, originalSatang: 9900, offerSatang: 4900, storageMethod: .ambientSealed, allergens: ["Wheat / Gluten", "Dairy", "Eggs"], quantity: 5, pickupWindowMinutes: 170),
            DistrictPartnerSeed(zoneId: "bang_na", storeName: "Bang Na Udomsuk Kitchen", contactName: "Aek Udomsuk", address: "Udomsuk Rd (Sukhumvit 103), Bang Na", menuTitle: "Signature Poached Chicken Rice", menuDescription: "Fragrant garlic-ginger rice with tender poached chicken and fermented soybean dipping sauce.", category: .cookedMeal, imagePath: "demo/khaomangai.jpg", isFree: false, originalSatang: 6500, offerSatang: 3500, storageMethod: .hotAbove63C, allergens: ["Soy"], quantity: 6, pickupWindowMinutes: 140),

            // North Bangkok (remaining 6)
            DistrictPartnerSeed(zoneId: "bang_sue", storeName: "Tao Poon Station Bakery", contactName: "Ple Tao Poon", address: "Pracha Rat Sai 2 Rd near MRT Tao Poon, Bang Sue", menuTitle: "Fresh Cut Seasonal Fruit Box (Free)", menuDescription: "Crisp seasonal fruits cleaned, sliced, and packed chilled for community pickup.", category: .freshProduce, imagePath: "demo/fruitbox.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .chilledBelow5C, allergens: [], quantity: 4, pickupWindowMinutes: 125),
            DistrictPartnerSeed(zoneId: "lat_phrao", storeName: "Chok Chai 4 Wok Noodles", contactName: "Chef Tee", address: "Chok Chai 4 Rd, Lat Phrao", menuTitle: "Wok-Fired Pork Pad See Ew", menuDescription: "Smoky wide rice noodles stir-fried hot with tender pork and crisp Chinese broccoli.", category: .cookedMeal, imagePath: "demo/noodle.jpg", isFree: false, originalSatang: 6500, offerSatang: 3900, storageMethod: .hotAbove63C, allergens: ["Eggs", "Soy", "Wheat / Gluten"], quantity: 5, pickupWindowMinutes: 150),
            DistrictPartnerSeed(zoneId: "lak_si", storeName: "Chaeng Watthana Matcha & Tea Bar", contactName: "Ing Matcha", address: "Chaeng Watthana Soi 10, Lak Si", menuTitle: "Ceremonial Iced Matcha Latte", menuDescription: "Rich Uji ceremonial matcha whisked with milk and bottled chilled ready to enjoy.", category: .beverage, imagePath: "demo/matcha.jpg", isFree: false, originalSatang: 8500, offerSatang: 4500, storageMethod: .chilledBelow5C, allergens: ["Dairy"], quantity: 4, pickupWindowMinutes: 140),
            DistrictPartnerSeed(zoneId: "don_mueang", storeName: "Songprapa Family Kitchen", contactName: "Mae Nuan", address: "Songprapa Rd, Si Kan, Don Mueang", menuTitle: "Basil Stir-Fry Pork & Fried Egg (Free)", menuDescription: "Freshly cooked hot evening surplus meal boxes shared free to cut local food waste.", category: .cookedMeal, imagePath: "demo/krapow.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .hotAbove63C, allergens: ["Eggs", "Soy"], quantity: 5, pickupWindowMinutes: 135),
            DistrictPartnerSeed(zoneId: "sai_mai", storeName: "Sai Mai Garden Café", contactName: "James Sai Mai", address: "Sai Mai Soi 34, Sai Mai", menuTitle: "Sourdough Scrambled Egg & Greens Sandwich", menuDescription: "Soft artisan sourdough filled with fluffy scrambled eggs and farm-fresh greens.", category: .bakery, imagePath: "demo/sandwich.jpg", isFree: false, originalSatang: 7900, offerSatang: 4200, storageMethod: .chilledBelow5C, allergens: ["Wheat / Gluten", "Eggs", "Dairy"], quantity: 4, pickupWindowMinutes: 145),
            DistrictPartnerSeed(zoneId: "bang_khen", storeName: "Bang Khen Warm Café & Bake", contactName: "Pui Phaholyothin", address: "Phaholyothin Rd near Wat Phra Si, Bang Khen", menuTitle: "Daily Assorted Pastries Box (Free)", menuDescription: "Morning-baked butter rolls and savory pies shared free before evening close.", category: .mixedBox, imagePath: "demo/bakerybox.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .ambientSealed, allergens: ["Wheat / Gluten", "Dairy", "Eggs"], quantity: 4, pickupWindowMinutes: 120),

            // East Bangkok (9)
            DistrictPartnerSeed(zoneId: "bang_kapi", storeName: "Hua Mak Ramkhamhaeng Kitchen", contactName: "Dara", address: "Ramkhamhaeng Rd, Hua Mak, Bang Kapi", menuTitle: "Teriyaki Chicken Bento", menuDescription: "Warm steamed rice paired with grilled teriyaki chicken and blanched seasonal vegetables.", category: .cookedMeal, imagePath: "demo/bento.jpg", isFree: false, originalSatang: 8900, offerSatang: 4900, storageMethod: .hotAbove63C, allergens: ["Soy", "Sesame"], quantity: 6, pickupWindowMinutes: 160),
            DistrictPartnerSeed(zoneId: "saphan_sung", storeName: "Sammakorn Lakeside Bakery", contactName: "Kwang", address: "Sammakorn Village, Ramkhamhaeng 112, Saphan Sung", menuTitle: "Homemade Strawberry Cream Cake", menuDescription: "Lightly sweetened chilled strawberry cream cake straight from our storefront display.", category: .bakery, imagePath: "demo/cake.jpg", isFree: false, originalSatang: 10500, offerSatang: 5500, storageMethod: .chilledBelow5C, allergens: ["Wheat / Gluten", "Dairy", "Eggs"], quantity: 3, pickupWindowMinutes: 150),
            DistrictPartnerSeed(zoneId: "bueng_kum", storeName: "Nawamin Salad & Health Bar", contactName: "Oat Wellness", address: "Nawamin Soi 70, Bueng Kum", menuTitle: "Fresh Salad Rolls & Greens Bowl (Free)", menuDescription: "Freshly harvested organic salad rolls and greens shared free with Bueng Kum neighbors.", category: .freshProduce, imagePath: "demo/salad.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .chilledBelow5C, allergens: ["Sesame"], quantity: 4, pickupWindowMinutes: 130),
            DistrictPartnerSeed(zoneId: "khan_na_yao", storeName: "Khan Na Yao Tropical Fruit & Tea", contactName: "Fah Ramintra", address: "Ramintra Rd Km.9, Khan Na Yao", menuTitle: "Smooth Iced Thai Milk Tea (2 Bottles)", menuDescription: "Aromatic Thai milk tea bottled cleanly and chilled ready for pickup.", category: .beverage, imagePath: "demo/thaitea.jpg", isFree: false, originalSatang: 9000, offerSatang: 4900, storageMethod: .chilledBelow5C, allergens: ["Dairy"], quantity: 5, pickupWindowMinutes: 165),
            DistrictPartnerSeed(zoneId: "min_buri", storeName: "Min Buri Market Happy Kitchen", contactName: "Uncle Sommai", address: "Sihaburanukit Rd, Min Buri Market, Min Buri", menuTitle: "Egg-Wrapped Chanthaburi Pad Thai (Free)", menuDescription: "Hot savory egg-wrapped Pad Thai shared free to reduce daily kitchen surplus.", category: .cookedMeal, imagePath: "demo/padthai.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .hotAbove63C, allergens: ["Eggs", "Peanuts", "Soy"], quantity: 5, pickupWindowMinutes: 135),
            DistrictPartnerSeed(zoneId: "khlong_sam_wa", storeName: "Hathai Rat Roastery & Bake", contactName: "Boy Hathai Rat", address: "Hathai Rat Rd, Bang Chan, Khlong Sam Wa", menuTitle: "Almond Croissant & Iced Coffee Set", menuDescription: "Freshly baked almond croissant paired with bottled chilled iced coffee.", category: .mixedBox, imagePath: "demo/croissant.jpg", isFree: false, originalSatang: 11500, offerSatang: 5900, storageMethod: .chilledBelow5C, allergens: ["Wheat / Gluten", "Dairy", "Tree Nuts"], quantity: 4, pickupWindowMinutes: 155),
            DistrictPartnerSeed(zoneId: "nong_chok", storeName: "Nong Chok Garden Share Kitchen", contactName: "Hasan Nong Chok", address: "Chueam Samphan Rd, Krathum Rai, Nong Chok", menuTitle: "Heritage Halal Chicken Rice", menuDescription: "Tender Halal poached chicken rice cooked fresh with clear ginger broth packed separately.", category: .cookedMeal, imagePath: "demo/khaomangai.jpg", isFree: false, originalSatang: 6000, offerSatang: 3500, storageMethod: .hotAbove63C, allergens: ["Soy"], quantity: 6, pickupWindowMinutes: 150),
            DistrictPartnerSeed(zoneId: "lat_krabang", storeName: "Hua Takhe Café & Kitchen", contactName: "Nick KMITL", address: "Chalong Krung Rd near KMITL, Lat Krabang", menuTitle: "Green Curry Chicken & Coconut Shoots (Free)", menuDescription: "Hot meal boxes shared free with university students and workers in Lat Krabang.", category: .cookedMeal, imagePath: "demo/greencurry.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .hotAbove63C, allergens: ["Coconut Milk"], quantity: 5, pickupWindowMinutes: 140),
            DistrictPartnerSeed(zoneId: "prawet", storeName: "Suan Luang Rama IX Fresh Market", contactName: "Joy Prawet", address: "Chaloem Phrakiat Ratchakan Thi 9 Rd, Prawet", menuTitle: "4-Kind Fresh Tropical Fruit Box", menuDescription: "Crisp sweet seasonal fruits freshly cut and chilled with eco cutlery included.", category: .freshProduce, imagePath: "demo/fruitbox.jpg", isFree: false, originalSatang: 6500, offerSatang: 3500, storageMethod: .chilledBelow5C, allergens: [], quantity: 5, pickupWindowMinutes: 150),

            // North Thonburi (8)
            DistrictPartnerSeed(zoneId: "thon_buri", storeName: "Talat Phlu Charcoal Wok & Noodles", contactName: "Chef Nid", address: "Thoet Thai Rd, Talat Phlu, Thon Buri", menuTitle: "Talat Phlu Tender Pork Pad See Ew", menuDescription: "Chewy wide noodles seared over charcoal wok fire with savory sweet soy glaze.", category: .cookedMeal, imagePath: "demo/noodle.jpg", isFree: false, originalSatang: 6000, offerSatang: 3500, storageMethod: .hotAbove63C, allergens: ["Eggs", "Soy", "Wheat / Gluten"], quantity: 5, pickupWindowMinutes: 145),
            DistrictPartnerSeed(zoneId: "khlong_san", storeName: "Charoen Nakhon Riverside Bake", contactName: "Mesa Riverside", address: "Charoen Nakhon Rd, Khlong Ton Sai, Khlong San", menuTitle: "Butter Croissant & Iced Matcha Combo", menuDescription: "Freshly baked French butter croissant paired with a chilled bottle of Uji matcha.", category: .mixedBox, imagePath: "demo/matcha.jpg", isFree: false, originalSatang: 12000, offerSatang: 6500, storageMethod: .chilledBelow5C, allergens: ["Wheat / Gluten", "Dairy"], quantity: 4, pickupWindowMinutes: 160),
            DistrictPartnerSeed(zoneId: "chom_thong", storeName: "Wutthakat Share Kitchen", contactName: "Auntie Kaew", address: "Wutthakat Rd, Bang Kho, Chom Thong", menuTitle: "Fresh Coconut Mango Sticky Rice (Free)", menuDescription: "Fresh daily Thai mango sticky rice shared free with the Chom Thong community.", category: .bakery, imagePath: "demo/mango.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .chilledBelow5C, allergens: ["Coconut Milk"], quantity: 4, pickupWindowMinutes: 125),
            DistrictPartnerSeed(zoneId: "bangkok_yai", storeName: "Tha Phra Bakery House", contactName: "Nueng Tha Phra", address: "Phet Kasem Rd near MRT Tha Phra, Bangkok Yai", menuTitle: "Freshly Baked Assorted Bakery Box (3 pcs)", menuDescription: "Warm butter buns, raisin rolls, and flaky Danish pastries baked fresh today.", category: .bakery, imagePath: "demo/bakerybox.jpg", isFree: false, originalSatang: 8500, offerSatang: 4500, storageMethod: .ambientSealed, allergens: ["Wheat / Gluten", "Dairy", "Eggs"], quantity: 5, pickupWindowMinutes: 155),
            DistrictPartnerSeed(zoneId: "bangkok_noi", storeName: "Wang Lang GoodFood Kitchen", contactName: "Muay Wang Lang", address: "Wang Lang Alley, Siriraj, Bangkok Noi", menuTitle: "Basil Stir-Fry Chicken & Fried Egg (Free)", menuDescription: "Hot meal boxes shared free with hospital staff and commuters around Siriraj and Wang Lang.", category: .cookedMeal, imagePath: "demo/krapow.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .hotAbove63C, allergens: ["Eggs", "Soy"], quantity: 6, pickupWindowMinutes: 130),
            DistrictPartnerSeed(zoneId: "bang_phlat", storeName: "Pinklao Coffee & Sandwich", contactName: "Arm Pinklao", address: "Charan Sanitwong Rd, Bang Yi Khan, Bang Phlat", menuTitle: "Avocado Sandwich & Iced Americano", menuDescription: "Light wholesome afternoon meal paired with a chilled bottle of freshly pulled Americano.", category: .mixedBox, imagePath: "demo/sandwich.jpg", isFree: false, originalSatang: 11000, offerSatang: 5900, storageMethod: .chilledBelow5C, allergens: ["Wheat / Gluten", "Eggs"], quantity: 4, pickupWindowMinutes: 150),
            DistrictPartnerSeed(zoneId: "taling_chan", storeName: "Ratchaphruek Organic Garden", contactName: "Tan Taling Chan", address: "Ratchaphruek Rd, Taling Chan", menuTitle: "Garden Greens & Grilled Chicken Bowl", menuDescription: "Pesticide-free farm greens harvested this morning with homemade roasted sesame dressing.", category: .freshProduce, imagePath: "demo/salad.jpg", isFree: false, originalSatang: 9500, offerSatang: 4900, storageMethod: .chilledBelow5C, allergens: ["Sesame"], quantity: 4, pickupWindowMinutes: 145),
            DistrictPartnerSeed(zoneId: "thawi_watthana", storeName: "Sai 2 HomeBake & Cake", contactName: "Gift Thawi Watthana", address: "Phutthamonthon Sai 2 Rd, Thawi Watthana", menuTitle: "Fresh Fruit Cream Shortcake (Free)", menuDescription: "Homemade afternoon sponge cake slices shared free with our Thawi Watthana neighbors.", category: .bakery, imagePath: "demo/cake.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .chilledBelow5C, allergens: ["Wheat / Gluten", "Dairy", "Eggs"], quantity: 3, pickupWindowMinutes: 120),

            // South Thonburi (7)
            DistrictPartnerSeed(zoneId: "phasi_charoen", storeName: "Bang Wa Tea & Bakery", contactName: "Ploy Bang Wa", address: "Phet Kasem Rd near BTS Bang Wa, Phasi Charoen", menuTitle: "Classic Iced Thai Tea & Butter Bun", menuDescription: "Creamy traditional Thai tea paired with a fresh soft butter roll in a clean box.", category: .beverage, imagePath: "demo/thaitea.jpg", isFree: false, originalSatang: 7500, offerSatang: 3900, storageMethod: .chilledBelow5C, allergens: ["Dairy", "Wheat / Gluten"], quantity: 5, pickupWindowMinutes: 150),
            DistrictPartnerSeed(zoneId: "nong_khaem", storeName: "Phet Kasem 81 Share Kitchen", contactName: "Sompong", address: "Phet Kasem Soi 81, Nong Khang Phlu, Nong Khaem", menuTitle: "Green Curry Chicken Rice Box (Free)", menuDescription: "Warm home-cooked Thai curry meal boxes shared free with Nong Khaem families.", category: .cookedMeal, imagePath: "demo/greencurry.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .hotAbove63C, allergens: ["Coconut Milk"], quantity: 5, pickupWindowMinutes: 135),
            DistrictPartnerSeed(zoneId: "bang_khae", storeName: "Bang Khae Bento Station", contactName: "Ken Bang Khae", address: "Phet Kasem Rd near MRT Lak Song, Bang Khae", menuTitle: "Japanese Pork Tonkatsu Bento", menuDescription: "Warm Japanese bento box with crisp tonkatsu cutlet and tangy katsu sauce on the side.", category: .cookedMeal, imagePath: "demo/bento.jpg", isFree: false, originalSatang: 11900, offerSatang: 6500, storageMethod: .hotAbove63C, allergens: ["Wheat / Gluten", "Eggs", "Soy"], quantity: 4, pickupWindowMinutes: 160),
            DistrictPartnerSeed(zoneId: "bang_bon", storeName: "Kanlapaphruek Coffee Roast", contactName: "Bas Bang Bon", address: "Kanlapaphruek Rd, Bang Bon Nuea, Bang Bon", menuTitle: "Aromatic Iced Latte (2 Bottles)", menuDescription: "Freshly brewed smooth iced latte sealed tightly in two ready-to-drink chilled bottles.", category: .beverage, imagePath: "demo/coffee.jpg", isFree: false, originalSatang: 9500, offerSatang: 4900, storageMethod: .chilledBelow5C, allergens: ["Dairy"], quantity: 4, pickupWindowMinutes: 145),
            DistrictPartnerSeed(zoneId: "bang_khun_thian", storeName: "Rama II Seafood & Pad Thai", contactName: "Jum Tha Kham", address: "Tha Kham Rd, Samae Dam, Bang Khun Thian", menuTitle: "Samut Sakhon Fresh Prawn Pad Thai", menuDescription: "Plump coastal prawns wok-tossed with chewy rice noodles and crisp fresh garnishes.", category: .cookedMeal, imagePath: "demo/padthai.jpg", isFree: false, originalSatang: 8500, offerSatang: 4500, storageMethod: .hotAbove63C, allergens: ["Shellfish / Shrimp", "Eggs", "Peanuts"], quantity: 5, pickupWindowMinutes: 155),
            DistrictPartnerSeed(zoneId: "rat_burana", storeName: "Suksawat Fruit & Fresh Café", contactName: "Nida Rat Burana", address: "Suksawat Rd, Bang Pakok, Rat Burana", menuTitle: "Seasonal Fresh Cut Fruit Box (Free)", menuDescription: "Juicy watermelon, ripe mango, and sweet pineapple packed chilled in a clean box.", category: .freshProduce, imagePath: "demo/fruitbox.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .chilledBelow5C, allergens: [], quantity: 4, pickupWindowMinutes: 125),
            DistrictPartnerSeed(zoneId: "thung_khru", storeName: "Bang Mod Green Canteen (KMUTT)", contactName: "Oi Bang Mod", address: "Pracha Uthit Rd, Bang Mod, Thung Khru", menuTitle: "Tender Poached Chicken Rice (Free)", menuDescription: "Freshly prepared poached chicken rice shared free for KMUTT students and Bang Mod neighbors.", category: .cookedMeal, imagePath: "demo/khaomangai.jpg", isFree: true, originalSatang: nil, offerSatang: 0, storageMethod: .hotAbove63C, allergens: ["Soy"], quantity: 6, pickupWindowMinutes: 140)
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
                pickupAddress: "\(seed.address), Bangkok",
                pickupInstructions: "Show QR code at the front FoodLoop pickup counter",
                openingHours: "08:30 – 20:00",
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
                        title: "Fresh Brewed Iced Thai Tea (Community Free)",
                        description: "Rich freshly brewed Thai milk tea sealed and chilled below 5°C, shared free with today's pickup round.",
                        category: .beverage,
                        imagePath: "demo/thaitea.jpg",
                        originalSatang: nil,
                        offerSatang: 0,
                        storage: .chilledBelow5C,
                        allergens: ["Dairy"],
                        allergenUnknown: false
                    )
                } else {
                    companion = (
                        title: "Fresh Coconut Mango Sticky Rice Box",
                        description: "Classic Thai mango sticky rice prepared fresh today, sealed cleanly and chilled ready for pickup.",
                        category: .bakery,
                        imagePath: "demo/mango.jpg",
                        originalSatang: 8500,
                        offerSatang: 4500,
                        storage: .chilledBelow5C,
                        allergens: ["Coconut Milk"],
                        allergenUnknown: false
                    )
                }
            case .bakery, .mixedBox:
                if makeCompanionFree {
                    companion = (
                        title: "Medium-Roast Iced Latte (Community Free)",
                        description: "Freshly pulled Arabica iced latte bottled and chilled below 5°C, shared free before closing.",
                        category: .beverage,
                        imagePath: "demo/coffee.jpg",
                        originalSatang: nil,
                        offerSatang: 0,
                        storage: .chilledBelow5C,
                        allergens: ["Dairy"],
                        allergenUnknown: false
                    )
                } else {
                    companion = (
                        title: "Whole-Wheat Creamy Egg & Greens Sandwich",
                        description: "Soft whole-wheat sandwich layered with creamy scrambled eggs and crisp greens, packed chilled.",
                        category: .bakery,
                        imagePath: "demo/sandwich.jpg",
                        originalSatang: 9500,
                        offerSatang: 4900,
                        storage: .chilledBelow5C,
                        allergens: ["Wheat / Gluten", "Eggs", "Dairy"],
                        allergenUnknown: false
                    )
                }
            case .beverage:
                if makeCompanionFree {
                    companion = (
                        title: "Morning Butter Croissant (Community Free)",
                        description: "Flaky morning butter croissant sealed in a food-grade bakery bag, shared free to prevent waste.",
                        category: .bakery,
                        imagePath: "demo/croissant.jpg",
                        originalSatang: nil,
                        offerSatang: 0,
                        storage: .ambientSealed,
                        allergens: ["Wheat / Gluten", "Dairy", "Eggs"],
                        allergenUnknown: false
                    )
                } else {
                    companion = (
                        title: "Artisan Bakery Pairing Duo (2 pcs)",
                        description: "Two freshly baked storefront pastries sealed neatly in a box at evening markdown pricing.",
                        category: .bakery,
                        imagePath: "demo/bakerybox.jpg",
                        originalSatang: 11000,
                        offerSatang: 5500,
                        storage: .ambientSealed,
                        allergens: ["Wheat / Gluten", "Dairy", "Eggs"],
                        allergenUnknown: false
                    )
                }
            case .freshProduce:
                if makeCompanionFree {
                    companion = (
                        title: "Lightly Sweetened Iced Matcha (Free)",
                        description: "Freshly whisked lightly sweetened Uji matcha chilled below 5°C, shared free with neighbors.",
                        category: .beverage,
                        imagePath: "demo/matcha.jpg",
                        originalSatang: nil,
                        offerSatang: 0,
                        storage: .chilledBelow5C,
                        allergens: ["Dairy"],
                        allergenUnknown: false
                    )
                } else {
                    companion = (
                        title: "Roasted Sesame Hydroponic Garden Salad",
                        description: "Crisp triple-washed hydroponic greens served with roasted sesame dressing on the side, kept chilled.",
                        category: .freshProduce,
                        imagePath: "demo/salad.jpg",
                        originalSatang: 9500,
                        offerSatang: 4900,
                        storage: .chilledBelow5C,
                        allergens: ["Sesame", "Soy"],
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
