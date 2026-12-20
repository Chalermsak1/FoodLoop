import Foundation
import Observation

/// Active workspace mode for users whose server-verified role grants Provider or Admin access.
public enum ActiveWorkspaceMode: String, Hashable {
    case seeker
    case provider
    case admin
}

/// Root @MainActor session state owning auth session, server-verified provider profile,
/// LocationService, and NetworkMonitor. Never permits client-side role elevation.
@MainActor
@Observable
public final class AppSessionViewModel {
    public let dependencies: FoodLoopDependencies
    public let locationService: LocationService
    public let networkMonitor: NetworkMonitor
    public let favoritesStore: FavoritesStore

    public private(set) var currentUser: UserProfile?
    public private(set) var myProvider: ProviderProfile?
    public private(set) var isBootstrapping: Bool = true
    public var hasPassedWelcome: Bool = false
    public var showRecipientRiderTransition: Bool = false
    public var activeWorkspace: ActiveWorkspaceMode = .seeker
    public var selectedCityId: String = PilotCity.bangkok.id
    public var selectedZoneId: String? = nil
    public var authErrorMessage: String?
    public var isAuthBusy: Bool = false
    /// Set when the user taps a Dynamic Island / Lock Screen Live Activity (`foodloop://pickup-pass?reservationId=...`).
    public var pendingDeepLinkReservationId: String?
    /// Remembers the signed-in Seeker's UID so toggling Merchant ↔ Diner in Pilot mode returns to the same user.
    private var lastSeekerUserId: String?

    public init(
        dependencies: FoodLoopDependencies,
        locationService: LocationService? = nil,
        networkMonitor: NetworkMonitor? = nil,
        favoritesStore: FavoritesStore? = nil
    ) {
        self.dependencies = dependencies
        self.locationService = locationService ?? LocationService()
        self.networkMonitor = networkMonitor ?? NetworkMonitor()
        self.favoritesStore = favoritesStore ?? FavoritesStore()
    }

    public var effectiveRole: UserRole {
        currentUser?.role ?? .guest
    }

    public var isSignedIn: Bool {
        currentUser != nil
    }

    public var canAccessProviderWorkspace: Bool {
        myProvider?.isApproved == true || currentUser?.role == .provider
    }

    public var canAccessAdminConsole: Bool {
        currentUser?.role == .admin
    }

    /// Allows 1-tap Seeker ↔ Merchant workspace switching strictly in DEBUG builds running the
    /// local pilot showcase engine OR whenever a server-verified provider wants to toggle
    /// between browsing and store mode. Release builds NEVER permit demo role elevation.
    public var canUseInstantRoleQuickSwitch: Bool {
        FoodLoopReleaseGuard.canQuickSwitchWorkspace(
            isUsingLocalPilotEngine: dependencies.isUsingLocalPilotEngine,
            hasServerVerifiedProviderAccess: canAccessProviderWorkspace
        )
    }

    /// True only in DEBUG builds running the local pilot engine (disabled in App Store Release builds).
    public var canLaunchInstantDemo: Bool {
        FoodLoopReleaseGuard.canLaunchInstantDemo(
            isUsingLocalPilotEngine: dependencies.isUsingLocalPilotEngine
        )
    }

    /// True only when the app is using live remote Firebase backends and has no network connectivity.
    /// Local Pilot Engine mode runs natively on-device so reservations & QR verification stay available.
    public var isOfflineRestricted: Bool {
        !dependencies.isUsingLocalPilotEngine && !networkMonitor.isConnected
    }

    public func bootstrap() async {
        isBootstrapping = true
        defer { isBootstrapping = false }

        #if DEBUG
        let debugArgs = ProcessInfo.processInfo.arguments
        let forceSignedOutPreview = debugArgs.contains("--preview-welcome")
            || debugArgs.contains("--preview-welcome-merchant")
            || debugArgs.contains("--preview-social-google")
            || debugArgs.contains("--preview-signup-auth")
            || debugArgs.contains("--preview-thai-keyboard")
            || debugArgs.contains("--preview-auth-idle")
            || debugArgs.contains("--preview-auth-revving")
        if forceSignedOutPreview {
            await signOut()
            return
        }
        #endif

        if let user = await dependencies.authRepository.currentUser() {
            await applyAuthenticatedUser(user)
            hasPassedWelcome = true
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--preview-rider-login"),
           dependencies.isUsingLocalPilotEngine
        {
            _ = await signIn(email: "seeker@foodloop.app", password: "foodloop123", playRecipientTransition: true)
            activeWorkspace = .seeker
            hasPassedWelcome = true
        } else if ProcessInfo.processInfo.arguments.contains("--start-merchant"),
           dependencies.isUsingLocalPilotEngine
        {
            _ = await signIn(email: "merchant@foodloop.app", password: "foodloop123", playRecipientTransition: false)
            activeWorkspace = .provider
            hasPassedWelcome = true
        } else if ProcessInfo.processInfo.arguments.contains("--start-verified-profile"),
                  dependencies.isUsingLocalPilotEngine
        {
            _ = await signIn(email: "seeker@foodloop.app", password: "foodloop123", playRecipientTransition: false)
            _ = await updateSeekerProfile(
                UpdateSeekerProfileInput(
                    displayName: "Chalermsak",
                    phoneNumber: "099-123-9832",
                    avatarPresetId: SeekerAvatarPreset.sun.rawValue,
                    pickupBio: "Always brings a reusable container ♻️",
                    personalAllergens: ["Peanuts"],
                    selectedCityId: PilotCity.bangkok.id,
                    selectedZoneId: "pathumwan"
                )
            )
            _ = await submitIdentityVerification(
                SubmitIdentityVerificationInput(
                    legalFullName: "Chalermsak",
                    phoneNumber: "099-123-9832",
                    phoneOTPVerified: true,
                    documentType: .thaiNationalId,
                    documentLastFourDigits: "7523",
                    selfieAttached: true,
                    acceptedPDPAConsent: true
                )
            )
            activeWorkspace = .seeker
            hasPassedWelcome = true
        } else if ProcessInfo.processInfo.arguments.contains("--start-seeker-profile"),
                  dependencies.isUsingLocalPilotEngine
        {
            _ = await signIn(email: "seeker@foodloop.app", password: "foodloop123", playRecipientTransition: false)
            activeWorkspace = .seeker
            hasPassedWelcome = true
        } else if ProcessInfo.processInfo.arguments.contains("--start-seeker-favorites"),
                  dependencies.isUsingLocalPilotEngine
        {
            _ = await signIn(email: "seeker@foodloop.app", password: "foodloop123", playRecipientTransition: false)
            for sampleId in ["list_samyan_shortcake", "list_mangostickyrice", "list_krapow"] where !favoritesStore.isFavorite(sampleId) {
                favoritesStore.toggle(sampleId)
            }
            activeWorkspace = .seeker
            hasPassedWelcome = true
        } else if ProcessInfo.processInfo.arguments.contains("--start-seeker-reservations"),
                  dependencies.isUsingLocalPilotEngine
        {
            _ = await signIn(email: "seeker@foodloop.app", password: "foodloop123", playRecipientTransition: false)
            activeWorkspace = .seeker
            hasPassedWelcome = true
        } else if ProcessInfo.processInfo.arguments.contains("--start-seeker-discover"),
                  dependencies.isUsingLocalPilotEngine
        {
            _ = await signIn(email: "seeker@foodloop.app", password: "foodloop123", playRecipientTransition: false)
            activeWorkspace = .seeker
            hasPassedWelcome = true
        } else if (ProcessInfo.processInfo.arguments.contains("--preview-pickup-pass-live")
                   || ProcessInfo.processInfo.arguments.contains("--preview-dynamic-island-studio")
                   || ProcessInfo.processInfo.arguments.contains("--launch-real-live-activity")),
                  dependencies.isUsingLocalPilotEngine
        {
            _ = await signIn(email: "seeker@foodloop.app", password: "foodloop123", playRecipientTransition: false)
            activeWorkspace = .seeker
            hasPassedWelcome = true
            pendingDeepLinkReservationId = "res_demo_001"
        } else if ProcessInfo.processInfo.arguments.contains("--start-discover") {
            hasPassedWelcome = true
            activeWorkspace = .seeker
        }
        #endif
    }

    /// Handles `foodloop://pickup-pass?reservationId=...` deep links from Dynamic Island, Lock Screen Live Activities, or Siri.
    public func handleIncomingURL(_ url: URL) {
        guard let reservationId = PickupLiveActivityManager.parseDeepLinkReservationId(from: url) else {
            return
        }
        hasPassedWelcome = true
        activeWorkspace = .seeker
        pendingDeepLinkReservationId = reservationId
    }

    /// Routes taps on APNs / FCM push notifications directly into the corresponding reservation or discovery feed.
    public func handlePushDeepLink(_ target: PushDeepLinkTarget) {
        switch target {
        case .reservation(let reservationId):
            hasPassedWelcome = true
            activeWorkspace = .seeker
            pendingDeepLinkReservationId = reservationId
        case .listing:
            hasPassedWelcome = true
            activeWorkspace = .seeker
        }
    }

    public func continueAsGuest(animateRiderOnIPhone: Bool = false) {
        hasPassedWelcome = true
        activeWorkspace = .seeker
        if animateRiderOnIPhone {
            showRecipientRiderTransition = true
        }
    }

    /// 1-Tap Instant Demo launch from WelcomeView (strictly gated by `#if DEBUG`).
    /// In Release builds or on live Firebase, falls back safely to guest browsing for seekers.
    public func launchInstantDemo(for portal: AuthPortalPreference) async {
        #if DEBUG
        guard FoodLoopReleaseGuard.canLaunchInstantDemo(isUsingLocalPilotEngine: dependencies.isUsingLocalPilotEngine) else {
            if portal == .seeker {
                continueAsGuest(animateRiderOnIPhone: true)
            }
            return
        }
        switch portal {
        case .seeker:
            _ = await signIn(email: "seeker@foodloop.app", password: "foodloop123", playRecipientTransition: false)
            activeWorkspace = .seeker
            hasPassedWelcome = true
        case .merchant:
            _ = await signIn(email: "merchant@foodloop.app", password: "foodloop123", playRecipientTransition: false)
            activeWorkspace = .provider
            hasPassedWelcome = true
        }
        #else
        if portal == .seeker {
            continueAsGuest(animateRiderOnIPhone: true)
        }
        #endif
    }

    /// Instant Seeker ↔ Merchant workspace toggle.
    /// - DEBUG + Local Pilot Engine: switches cleanly between seeded Seeker & Merchant pilot accounts.
    /// - Release / Live Firebase: strictly honors server-verified `canAccessProviderWorkspace` / `canAccessAdminConsole`.
    public func quickSwitchWorkspace(to target: ActiveWorkspaceMode) async {
        if target == activeWorkspace && isSignedIn {
            return
        }

        #if DEBUG
        if FoodLoopReleaseGuard.canSwitchToSeededPilotAccount(isUsingLocalPilotEngine: dependencies.isUsingLocalPilotEngine) {
            switch target {
            case .seeker:
                if let rememberedUid = lastSeekerUserId,
                   let engine = dependencies.authRepository as? InMemoryFoodLoopEngine,
                   let restored = await engine.switchActivePilotUser(uid: rememberedUid)
                {
                    await applyAuthenticatedUser(restored)
                } else {
                    _ = await signIn(email: "seeker@foodloop.app", password: "foodloop123", playRecipientTransition: false)
                }
                activeWorkspace = .seeker
                hasPassedWelcome = true
            case .provider:
                if currentUser?.role == .seeker, let uid = currentUser?.id {
                    lastSeekerUserId = uid
                }
                _ = await signIn(email: "merchant@foodloop.app", password: "foodloop123", playRecipientTransition: false)
                activeWorkspace = .provider
                hasPassedWelcome = true
            case .admin:
                _ = await signIn(email: "admin@foodloop.app", password: "foodloop123", playRecipientTransition: false)
                activeWorkspace = .admin
                hasPassedWelcome = true
            }
            return
        }
        #endif

        switch target {
        case .seeker:
            activeWorkspace = .seeker
        case .provider where canAccessProviderWorkspace:
            activeWorkspace = .provider
        case .admin where canAccessAdminConsole:
            activeWorkspace = .admin
        default:
            break
        }
    }

    public func signIn(email: String, password: String, playRecipientTransition: Bool = false) async -> Bool {
        isAuthBusy = true
        authErrorMessage = nil
        defer { isAuthBusy = false }

        do {
            let user = try await dependencies.authRepository.signIn(email: email, password: password)
            await applyAuthenticatedUser(user)
            hasPassedWelcome = true
            if playRecipientTransition && activeWorkspace == .seeker {
                showRecipientRiderTransition = true
            }
            return true
        } catch {
            authErrorMessage = FirebaseBootstrap.mapError(error).localizedDescription
            return false
        }
    }

    public func signUp(displayName: String, email: String, password: String, acceptedTerms: Bool, playRecipientTransition: Bool = false) async -> Bool {
        guard acceptedTerms else {
            authErrorMessage = "Please accept the Terms of Use and Food Safety Agreement before signing up."
            return false
        }
        isAuthBusy = true
        authErrorMessage = nil
        defer { isAuthBusy = false }

        do {
            let user = try await dependencies.authRepository.signUp(
                displayName: displayName,
                email: email,
                password: password,
                consentVersion: PilotPolicy.consentVersion
            )
            await applyAuthenticatedUser(user)
            hasPassedWelcome = true
            if playRecipientTransition && activeWorkspace == .seeker {
                showRecipientRiderTransition = true
            }
            return true
        } catch {
            authErrorMessage = FirebaseBootstrap.mapError(error).localizedDescription
            return false
        }
    }

    public func signInWithSocialProvider(
        _ provider: SocialAuthProvider,
        displayName: String,
        email: String,
        portal: AuthPortalPreference,
        playRecipientTransition: Bool = false
    ) async -> Bool {
        isAuthBusy = true
        authErrorMessage = nil
        defer { isAuthBusy = false }

        do {
            let user = try await dependencies.authRepository.signInWithSocialProvider(
                provider: provider,
                displayName: displayName,
                email: email,
                preferMerchantWorkspace: portal == .merchant,
                consentVersion: PilotPolicy.consentVersion
            )
            await applyAuthenticatedUser(user)
            hasPassedWelcome = true
            if playRecipientTransition && activeWorkspace == .seeker {
                showRecipientRiderTransition = true
            }
            return true
        } catch {
            authErrorMessage = FirebaseBootstrap.mapError(error).localizedDescription
            return false
        }
    }

    public func changePassword(currentPassword: String, newPassword: String) async -> Result<Void, Error> {
        do {
            try await dependencies.authRepository.changePassword(
                currentPassword: currentPassword,
                newPassword: newPassword
            )
            return .success(())
        } catch {
            return .failure(FirebaseBootstrap.mapError(error))
        }
    }

    public func signOut() async {
        let uidToUnregister = currentUser?.id
        await FoodLoopPushNotificationService.shared.unregisterDevice(forUid: uidToUnregister)
        do {
            try await dependencies.authRepository.signOut()
        } catch {
            authErrorMessage = error.localizedDescription
        }
        clearLocalSessionState()
    }

    /// Permanently deletes the signed-in account (App Store Guideline 5.1.1(v) & Thai PDPA erasure).
    /// Cancels active bookings, returns surplus stock, unregisters APNs/FCM tokens, scrubs local caches,
    /// and invokes the server-side `deleteMyAccount` Cloud Function on live Firebase.
    public func deleteAccount(reason: String? = nil) async -> Result<Void, Error> {
        guard let uid = currentUser?.id else {
            return .failure(FoodLoopError.unauthenticated)
        }
        isAuthBusy = true
        authErrorMessage = nil
        defer { isAuthBusy = false }

        await FoodLoopPushNotificationService.shared.unregisterDevice(forUid: uid)

        do {
            try await dependencies.authRepository.deleteAccount(reason: reason)
            SeekerAvatarStore.shared.removeImage(for: uid)
            for resId in PickupNotificationManager.shared.activeReminderReservationIds {
                PickupNotificationManager.shared.cancelReminders(forReservationId: resId)
            }
            clearLocalSessionState()
            return .success(())
        } catch {
            let mapped = FirebaseBootstrap.mapError(error)
            authErrorMessage = mapped.localizedDescription
            return .failure(mapped)
        }
    }

    private func clearLocalSessionState() {
        currentUser = nil
        myProvider = nil
        lastSeekerUserId = nil
        favoritesStore.switchUser(uid: nil)
        DinerEngagementStore.shared.switchUser(uid: nil)
        FoodLoopCouponStore.shared.switchUser(uid: nil)
        FoodLoopRewardsStore.shared.switchUser(uid: nil)
        OfflinePickupPassCache.shared.switchUser(uid: nil)
        Task {
            await PickupLiveActivityManager.shared.endAllActivities(immediate: true)
        }
        activeWorkspace = .seeker
        hasPassedWelcome = false
    }

    public func refreshProviderProfile() async {
        guard let uid = currentUser?.id else {
            myProvider = nil
            return
        }
        myProvider = try? await dependencies.providerRepository.fetchMyProvider(ownerUid: uid)
        if myProvider?.isApproved == true, currentUser?.role == .provider {
            // Keep existing workspace if user switched manually, otherwise allow Merchant mode
        }
    }

    public func selectCity(_ cityId: String, zoneId: String?) async {
        selectedCityId = cityId
        selectedZoneId = zoneId
        if isSignedIn {
            if let updated = try? await dependencies.authRepository.updatePreferences(cityId: cityId, zoneId: zoneId) {
                currentUser = updated
            }
        }
    }

    public func updateSeekerProfile(_ input: UpdateSeekerProfileInput) async -> Result<UserProfile, Error> {
        do {
            let updated = try await dependencies.authRepository.updateSeekerProfile(input)
            currentUser = updated
            selectedCityId = updated.selectedCityId
            selectedZoneId = updated.selectedZoneId
            return .success(updated)
        } catch {
            return .failure(FirebaseBootstrap.mapError(error))
        }
    }

    public func submitIdentityVerification(_ input: SubmitIdentityVerificationInput) async -> Result<UserProfile, Error> {
        do {
            let updated = try await dependencies.authRepository.submitIdentityVerification(input)
            currentUser = updated
            return .success(updated)
        } catch {
            return .failure(FirebaseBootstrap.mapError(error))
        }
    }

    private func applyAuthenticatedUser(_ user: UserProfile) async {
        currentUser = user
        selectedCityId = user.selectedCityId
        selectedZoneId = user.selectedZoneId
        if user.role == .seeker {
            lastSeekerUserId = user.id
        }
        favoritesStore.switchUser(uid: user.id)
        DinerEngagementStore.shared.switchUser(uid: user.id)
        FoodLoopCouponStore.shared.switchUser(uid: user.id)
        FoodLoopRewardsStore.shared.switchUser(uid: user.id)
        OfflinePickupPassCache.shared.switchUser(uid: user.id)
        Task {
            await FoodLoopPushNotificationService.shared.syncDeviceRegistration(forUid: user.id)
            await UserCloudStateSyncService.shared.syncOnSignIn(
                uid: user.id,
                favoritesStore: favoritesStore
            )
        }
        myProvider = try? await dependencies.providerRepository.fetchMyProvider(ownerUid: user.id)

        if user.role == .admin {
            activeWorkspace = .admin
        } else if myProvider?.isApproved == true || user.role == .provider {
            activeWorkspace = .provider
        } else {
            activeWorkspace = .seeker
        }
    }
}
