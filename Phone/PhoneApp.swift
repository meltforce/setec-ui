import SwiftUI

/// The iPhone app. So far it shows the list and the versions of a secret, and
/// only from the demo: the connection to a server comes with its interface.
@main
struct PhoneApp: App {
    @State private var store: SecretStore
    private let isDemo: Bool
    private let show: String?

    init() {
        #if DEBUG
        if let demo = DemoLaunch(arguments: ProcessInfo.processInfo.arguments) {
            _store = State(initialValue: .demo())
            isDemo = true
            show = demo.show
            return
        }
        #endif
        _store = State(initialValue: SecretStore(server: nil))
        isDemo = false
        show = nil
    }

    var body: some Scene {
        WindowGroup {
            PhoneRootView(isDemo: isDemo, show: show)
                .environment(store)
        }
    }
}
