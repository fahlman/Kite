import Foundation
import ServiceManagement
import KiteCore

/// The background helper's registration with macOS. Only this type reads or changes it.
@MainActor
final class HelperRegistration {
    private static let buildKey = "registeredHelperBuild"
    private let service = SMAppService.agent(plistName: AppIdentity.agentPlist)
    /// The app and its helper take their build number from one setting, so this is the helper's too.
    private let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""

    var status: SMAppService.Status { service.status }

    /// What `settle(requested:)` would change now.
    func change(requested: Bool) -> HelperRegistrationChange {
        HelperRegistrationChange(requested: requested, status: status,
                                 registeredBuild: UserDefaults.standard.string(forKey: Self.buildKey), build: build)
    }

    /// Makes the registration match the settings and this version of Kite. The caller holds the
    /// run lock, so the helper isn't in the middle of a check when macOS stops it.
    func settle(requested: Bool) async throws {
        switch change(requested: requested) {
        case .none: break
        case .register: try await register()
        case .unregister: try await unregister()
        case .renew:
            // Apple recommends this order when the program changed. Unregistering returns once the
            // old helper has ended.
            try await unregister()
            try await register()
        }
    }

    private func unregister() async throws {
        do { try await Self.unregister() } catch {
            // macOS also answers with an error when there's nothing left to unregister.
            guard status == .notRegistered || status == .notFound else { throw error }
        }
    }

    private func register() async throws {
        do { try await Self.register() } catch {
            // macOS also answers with an error when Kite is turned off in Login Items. The helper
            // is registered then, and Settings says what to do.
            guard status == .enabled || status == .requiresApproval else { throw error }
        }
        UserDefaults.standard.set(build, forKey: Self.buildKey)
    }

    // Registering and unregistering wait for macOS, so they run off the main actor.
    @concurrent private nonisolated static func register() async throws {
        try SMAppService.agent(plistName: AppIdentity.agentPlist).register()
    }

    @concurrent private nonisolated static func unregister() async throws {
        try await SMAppService.agent(plistName: AppIdentity.agentPlist).unregister()
    }
}
