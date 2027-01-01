import SwiftUI

/// The start screen: the groups, or what the search finds in every secret.
struct PhoneRootView: View {
    let model: PhoneModel
    @State private var path: [PhoneRoute]

    init(model: PhoneModel) {
        self.model = model
        _path = State(initialValue: model.path)
    }

    var body: some View {
        NavigationStack(path: $path) {
            PhoneStartView(isDemo: model.isDemo, connect: model.connect)
                .navigationDestination(for: PhoneRoute.self, destination: destination)
        }
        .environment(model.store)
        .environment(model.access)
        .environment(model.lock)
        .task {
            await model.store.refresh()
            if model.revealsAtLaunch {
                await model.store.reveal()
                await model.store.copyActiveValue()
            }
        }
        .onChange(of: model.lock.coversContent) { _, covers in
            if !covers {
                refreshIfStale()
            }
        }
        .onChange(of: model.store.server) {
            // A screen of another server's secret has nothing to show.
            path.removeAll { $0 != .settings }
        }
    }

    /// On the way back into the app, from Tailscale for example. Not at launch,
    /// where the list is already on its way.
    private func refreshIfStale() {
        let store = model.store
        let isOld = store.lastSynced.map { $0.timeIntervalSinceNow < -30 } ?? false
        var hasFailed = false
        if case .failed = store.loading {
            hasFailed = true
        }
        if isOld || hasFailed {
            Task { await store.refresh() }
        }
    }

    @ViewBuilder
    private func destination(_ route: PhoneRoute) -> some View {
        switch route {
        case let .list(scope): PhoneListView(scope: scope)
        case let .secret(name): PhoneSecretView(name: name)
        case let .access(scope): PhoneAccessView(scope: scope)
        case .settings: PhoneSettingsView(model: model)
        }
    }
}

struct PhoneStartView: View {
    @Environment(SecretStore.self) private var store
    let isDemo: Bool
    let connect: (URL) -> Void
    @State private var query = ""

    var body: some View {
        switch store.loading {
        case .unconfigured:
            PhoneSetupView(connect: connect)
        case let .failed(message):
            PhoneUnreachableView(message: message)
                .navigationTitle("Secrets")
                .toolbar { settingsItem }
        case .idle, .loading, .loaded:
            if store.secrets.isEmpty, store.loading != .loaded {
                ProgressView()
                    .toolbar { settingsItem }
            } else {
                list
            }
        }
    }

    private var list: some View {
        List {
            if let found = store.matching(query) {
                PhoneSecretRows(secrets: found)
            } else {
                overview
            }
        }
        .overlay { emptyState }
        .navigationTitle("Secrets")
        .navigationSubtitle(Text(verbatim: isDemo ? "Demo with invented data" : store.server?.host() ?? ""))
        .toolbar { settingsItem }
        .secretSearch($query, count: store.secrets.count)
        .refreshesSecrets(store)
    }

    @ViewBuilder
    private var emptyState: some View {
        if store.secrets.isEmpty {
            ContentUnavailableView(
                "No secrets",
                systemImage: "key",
                description: Text("The server lists no secret this iPhone may see.")
            )
        } else if store.matching(query)?.isEmpty == true {
            ContentUnavailableView.search(text: query)
        }
    }

    @ViewBuilder
    private var overview: some View {
        if !store.secrets.isEmpty {
            Section {
                row(.all, count: store.secrets.count) { Text("All Secrets") }
                let waiting = store.count(for: .latestNotActive)
                if waiting > 0 {
                    row(.filter(.latestNotActive), count: waiting) {
                        Label {
                            Text("Latest Is Not Active")
                        } icon: {
                            Image(systemName: "circle.fill")
                                .imageScale(.small)
                                .foregroundStyle(.orange)
                        }
                    }
                }
            }
            Section("Groups") {
                ForEach(store.groupCounts, id: \.group) { entry in
                    row(.group(entry.group), count: entry.count) {
                        Text(verbatim: "\(entry.group)/").font(.body.monospaced())
                    }
                }
                if store.ungroupedCount > 0 {
                    row(.ungrouped, count: store.ungroupedCount) { Text("Ungrouped") }
                }
            }
        }
    }

    private func row(_ scope: Scope, count: Int, @ViewBuilder label: () -> some View) -> some View {
        NavigationLink(value: PhoneRoute.list(scope)) {
            LabeledContent {
                Text(count, format: .number).monospacedDigit()
            } label: {
                label()
            }
        }
        .accessibilityIdentifier("phone.scope.\(scope.title)")
    }

    private var settingsItem: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            NavigationLink(value: PhoneRoute.settings) {
                Label("Settings", systemImage: "gearshape")
            }
            .accessibilityIdentifier("phone.settings")
        }
    }
}

extension View {
    /// The search at the bottom edge. It looks through every secret, wherever
    /// it is opened.
    func secretSearch(_ query: Binding<String>, count: Int) -> some View {
        searchable(text: query, prompt: Text("Search \(count) secrets"))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }

    /// Pull to refresh. The request runs in a task of its own: the list
    /// redraws while it loads, which cancels the task SwiftUI hands out.
    func refreshesSecrets(_ store: SecretStore) -> some View {
        refreshable { await Task { await store.refresh() }.value }
    }
}

#Preview {
    NavigationStack {
        PhoneStartView(isDemo: true) { _ in }
    }
    .environment(SecretStore.preview())
}
