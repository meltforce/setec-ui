import LocalAuthentication
import SwiftUI

@main
struct PhoneApp: App {
    @UIApplicationDelegateAdaptor(PhoneAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            PhoneRootView(model: .shared)
        }
    }
}

/// The app's objects. One instance, because the scene delegate, which SwiftUI
/// does not hand anything, needs the same lock and store as the views.
@MainActor
final class PhoneModel {
    static let shared = PhoneModel(arguments: ProcessInfo.processInfo.arguments)

    let store: SecretStore
    let access: AccessStore
    let lock: AppLock
    private(set) var isDemo = false
    /// The screens a demo launch starts on.
    private(set) var path: [PhoneRoute] = []
    private(set) var revealsAtLaunch = false
    private(set) var asksAtLaunch: String?
    private(set) var sheetAtLaunch: SecretStore.Sheet?

    init(arguments: [String]) {
        #if DEBUG
        if let demo = DemoLaunch(arguments: arguments) {
            store = demo.unconfigured ? SecretStore(server: nil) : .demo()
            access = .preview()
            lock = AppLock(isEnabled: demo.locked, authenticate: { _ in
                if demo.locked {
                    throw LAError(.userCancel)
                }
            })
            isDemo = true
            path = PhoneRoute.path(for: demo)
            revealsAtLaunch = demo.reveal
            asksAtLaunch = demo.ask
            sheetAtLaunch = PhoneRoute.sheet(for: demo)
            return
        }
        #endif
        store = SecretStore()
        access = AccessStore(client: Self.policyClient(for: store.server))
        lock = AppLock()
    }

    static func policyClient(for server: URL?) -> TailnetPolicyClient? {
        guard let server, let names = AccessSetting.resolve() else { return nil }
        return TailnetPolicyClient(setec: SetecClient(server: server), names: names)
    }

    /// Stores the address and loads from it.
    func connect(to server: URL) {
        UserDefaults.standard.set(server.absoluteString, forKey: ServerSetting.defaultsKey)
        store.use(server: server)
        reloadAccess()
    }

    func forgetServer() {
        UserDefaults.standard.removeObject(forKey: ServerSetting.defaultsKey)
        store.forgetServer()
        reloadAccess()
    }

    func reloadAccess() {
        guard !isDemo else { return }
        Task { await access.use(client: Self.policyClient(for: store.server)) }
    }
}

enum PhoneRoute: Hashable {
    case list(Scope)
    case secret(String)
    case access(AccessScope)
    case settings

    #if DEBUG
    static func path(for demo: DemoLaunch) -> [PhoneRoute] {
        var path = demo.show.map { [PhoneRoute.secret($0)] } ?? []
        switch demo.open {
        case "all": path.append(.list(.all))
        case "access": path.append(.access(.group("apps")))
        case "settings": path.append(.settings)
        default: break
        }
        return path
    }

    static func sheet(for demo: DemoLaunch) -> SecretStore.Sheet? {
        switch (demo.sheet, demo.show) {
        case ("new", _): .newSecret
        case let ("version", name?): .newVersion(name)
        case let ("edit", name?): .editValue(name)
        case let ("copy", name?): .copySecret(name)
        case let ("delete", name?): .deleteSecret(name)
        case let ("move", name?): .moveSecret(name)
        default: nil
        }
    }
    #endif
}
