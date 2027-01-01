import Foundation
import LocalAuthentication
import Observation

/// When the app is locked and when its content is covered. It holds the rules
/// alone; the window over the app is `PhoneSceneDelegate`'s.
///
/// The app starts locked and locks again once it was in the background for
/// `grace`. Apart from that, it is covered whenever it is not in front, which
/// keeps its content out of the app switcher.
@MainActor
@Observable
final class AppLock {
    /// Shows the reason and throws when the person is not authenticated.
    typealias Authenticate = @MainActor (_ reason: String) async throws -> Void

    /// How long the app may be away before it locks. Long enough by default
    /// to paste a copied value elsewhere and come back.
    enum Grace: Int, CaseIterable, Identifiable {
        case none = 0
        case oneMinute = 60
        case fiveMinutes = 300

        static let defaultsKey = "lockAgainAfter"

        var id: Int {
            rawValue
        }

        var title: String {
            switch self {
            case .none: "Immediately"
            case .oneMinute: "1 minute"
            case .fiveMinutes: "5 minutes"
            }
        }

        static func stored(in defaults: UserDefaults) -> Grace {
            (defaults.object(forKey: defaultsKey) as? Int).flatMap(Grace.init) ?? .oneMinute
        }
    }

    private(set) var isLocked: Bool
    private(set) var isInFront = true
    private(set) var isAuthenticating = false
    /// Why the last attempt failed, unless the person cancelled it.
    private(set) var problem: String?

    var grace: Grace {
        didSet { defaults.set(grace.rawValue, forKey: Grace.defaultsKey) }
    }

    var coversContent: Bool {
        isLocked || !isInFront
    }

    private let isEnabled: Bool
    private let defaults: UserDefaults
    private let now: () -> ContinuousClock.Instant
    private let authenticate: Authenticate
    private var leftAt: ContinuousClock.Instant?
    /// The system asks once per lock by itself. Its own sheet takes the app
    /// out of front and back, so asking on every return would never end.
    private var shouldAsk: Bool

    /// The clock counts on while the iPhone sleeps and ignores a changed date.
    init(
        isEnabled: Bool = true,
        defaults: UserDefaults = .standard,
        now: @escaping () -> ContinuousClock.Instant = { .now },
        authenticate: @escaping Authenticate = AppLock.askDeviceOwner
    ) {
        self.isEnabled = isEnabled
        self.defaults = defaults
        self.now = now
        self.authenticate = authenticate
        isLocked = isEnabled
        shouldAsk = isEnabled
        grace = Grace.stored(in: defaults)
    }

    // MARK: - Scene events

    func willResignActive() {
        isInFront = false
    }

    func didEnterBackground() {
        isInFront = false
        leftAt = now()
    }

    func willEnterForeground() {
        guard let left = leftAt else { return }
        leftAt = nil
        guard isEnabled, left.duration(to: now()) >= .seconds(grace.rawValue) else { return }
        isLocked = true
        shouldAsk = true
        problem = nil
    }

    func didBecomeActive() async {
        isInFront = true
        guard isLocked, shouldAsk else { return }
        await unlock()
    }

    // MARK: - Unlocking

    func unlock() async {
        guard isLocked, !isAuthenticating else { return }
        isAuthenticating = true
        shouldAsk = false
        defer { isAuthenticating = false }
        do {
            try await authenticate("Unlock your secrets")
            isLocked = false
            problem = nil
        } catch {
            problem = Self.message(for: error)
        }
    }

    /// Asks again before something that cannot be undone. A refusal needs no
    /// message: the system's own sheet has shown it.
    func confirm(_ reason: String) async -> Bool {
        guard !isLocked, !isAuthenticating else { return false }
        isAuthenticating = true
        defer { isAuthenticating = false }
        do {
            try await authenticate(reason)
            return true
        } catch {
            return false
        }
    }

    static func message(for error: Error) -> String? {
        switch (error as? LAError)?.code {
        case .userCancel, .appCancel, .systemCancel: nil
        case .passcodeNotSet: "This iPhone has no passcode. Set one in the Settings app to unlock Setec."
        default: error.localizedDescription
        }
    }

    /// Face ID, and the device passcode where Face ID fails or is not set up.
    nonisolated static func askDeviceOwner(_ reason: String) async throws {
        let context = LAContext()
        guard try await context.evaluatePolicy(
            .deviceOwnerAuthentication,
            localizedReason: reason
        ) else {
            throw LAError(.authenticationFailed)
        }
    }
}
