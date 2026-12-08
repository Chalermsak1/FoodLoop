import Foundation
import Observation

/// Lightweight per-user local persistence for Seeker saved/favorite listings (`รายการโปรด`),
/// strictly isolated by authenticated user `uid` so different accounts on the same device
/// never share or leak each other's saved dishes.
@MainActor
@Observable
public final class FavoritesStore {
    private let defaults: UserDefaults
    private let keyPrefix = "com.foodloop.seeker.favorites.v2."

    public private(set) var activeUserId: String?
    public private(set) var favoriteListingIds: Set<String> = []

    private var activeStorageKey: String {
        "\(keyPrefix)\(activeUserId ?? "guest")"
    }

    public init(defaults: UserDefaults = .standard, activeUserId: String? = nil) {
        self.defaults = defaults
        self.activeUserId = activeUserId
        loadForCurrentUser()
    }

    /// Switches storage namespace whenever the active user signs in, registers, or signs out.
    public func switchUser(uid: String?) {
        guard activeUserId != uid else { return }
        activeUserId = uid
        loadForCurrentUser()
    }

    public func isFavorite(_ listingId: String) -> Bool {
        favoriteListingIds.contains(listingId)
    }

    public func toggle(_ listingId: String) {
        if favoriteListingIds.contains(listingId) {
            favoriteListingIds.remove(listingId)
        } else {
            favoriteListingIds.insert(listingId)
        }
        defaults.set(Array(favoriteListingIds).sorted(), forKey: activeStorageKey)
        UserCloudStateSyncService.shared.scheduleCloudPush(uid: activeUserId, favoritesStore: self)
    }

    public func mergeFromCloud(listingIds: [String]) {
        guard !listingIds.isEmpty else { return }
        favoriteListingIds.formUnion(listingIds)
        defaults.set(Array(favoriteListingIds).sorted(), forKey: activeStorageKey)
    }

    public func clearForCurrentUser() {
        favoriteListingIds.removeAll()
        defaults.removeObject(forKey: activeStorageKey)
    }

    private func loadForCurrentUser() {
        let saved = defaults.stringArray(forKey: activeStorageKey) ?? []
        self.favoriteListingIds = Set(saved)
    }
}
