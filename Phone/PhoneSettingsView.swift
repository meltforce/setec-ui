import SwiftUI

struct PhoneSettingsView: View {
    let model: PhoneModel
    @Environment(SecretStore.self) private var store
    @Environment(AccessStore.self) private var access
    @Environment(AppLock.self) private var lock
    @AppStorage(AccessSetting.clientIDKey) private var clientID = AccessSetting.defaultClientIDSecret
    @AppStorage(AccessSetting.clientSecretKey) private var clientSecret = AccessSetting.defaultClientSecretSecret
    @State private var address = ""
    /// The entry names the access list was last read with.
    @State private var usedNames = AccessSetting.resolve()

    private var newServer: URL? {
        guard let server = ServerSetting.parse(address), server != store.server else { return nil }
        return server
    }

    var body: some View {
        @Bindable var lock = lock
        Form {
            Section("Server") {
                ServerField(address: $address, submit: connect)
                if newServer != nil {
                    Button("Connect", action: connect)
                        .accessibilityIdentifier("phone.settings.connect")
                }
                LabeledContent("Status", value: status)
                if store.server != nil {
                    Button("Forget Server", role: .destructive) {
                        address = ""
                        model.forgetServer()
                    }
                    .accessibilityIdentifier("phone.settings.forget")
                }
            }
            Section {
                Picker("Lock again after", selection: $lock.grace) {
                    ForEach(AppLock.Grace.allCases) { Text($0.title).tag($0) }
                }
                .accessibilityIdentifier("phone.settings.grace")
            } header: {
                Text("Protection")
            } footer: {
                Text("Setec opens with Face ID or your passcode. This is how long it may be in the background.")
            }
            Section {
                entry("Client ID", text: $clientID, identifier: "phone.settings.clientID")
                entry("Secret", text: $clientSecret, identifier: "phone.settings.clientSecret")
                LabeledContent("Status", value: accessStatus)
            } header: {
                Text("Access List")
            } footer: {
                Text(
                    "The names of the setec entries that hold the read-only Tailscale client. Empty turns the list off."
                )
            }
            Section {
                LabeledContent("Version") {
                    Text(verbatim: version)
                }
            }
        }
        .navigationTitle("Settings")
        .onAppear { address = store.server?.absoluteString ?? "" }
        .onDisappear(perform: applyNames)
    }

    private func entry(_ title: LocalizedStringKey, text: Binding<String>, identifier: String) -> some View {
        LabeledContent(title) {
            TextField(title, text: text, prompt: Text("Off"))
                .font(.footnote.monospaced())
                .multilineTextAlignment(.trailing)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onSubmit(applyNames)
                .accessibilityIdentifier(identifier)
        }
    }

    private var status: String {
        switch store.loading {
        case .loaded: "Reachable"
        case .loading: "Checking…"
        case .idle: "Not contacted yet"
        case .unconfigured: "No server"
        case .failed: "Not reachable"
        }
    }

    private var accessStatus: String {
        switch access.state {
        case .loaded: "Loaded"
        case .loading: "Reading…"
        case .idle: "Not read yet"
        case .disabled: "Off"
        case .failed: "Could not be read"
        }
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "–"
        return "\(short) (\(info?["CFBundleVersion"] as? String ?? "–"))"
    }

    private func applyNames() {
        let names = AccessSetting.resolve()
        guard names != usedNames else { return }
        usedNames = names
        model.reloadAccess()
    }

    private func connect() {
        if let newServer {
            model.connect(to: newServer)
        }
    }
}

#Preview {
    let model = PhoneModel(arguments: [])
    NavigationStack {
        PhoneSettingsView(model: model)
    }
    .environment(model.store)
    .environment(model.access)
    .environment(model.lock)
}
