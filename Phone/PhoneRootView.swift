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
        @Bindable var store = model.store
        NavigationStack(path: $path) {
            PhoneStartView(isDemo: model.isDemo, connect: model.connect)
                .navigationDestination(for: PhoneRoute.self, destination: destination)
        }
        .sheet(item: $store.sheet, content: sheet)
        .environment(model.store)
        .environment(model.access)
        .environment(model.lock)
        .task {
            await model.store.refresh()
            model.store.sheet = model.sheetAtLaunch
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
        case let .secret(name): PhoneSecretView(name: name, asksAtLaunch: model.asksAtLaunch).id(name)
        case let .access(scope): PhoneAccessView(scope: scope)
        case .settings: PhoneSettingsView(model: model)
        }
    }

    @ViewBuilder
    private func sheet(_ sheet: SecretStore.Sheet) -> some View {
        switch sheet {
        case .newSecret:
            PhoneNewSecretSheet(prefix: openGroup.map { "\($0)/" } ?? "") { name in
                model.store.sheet = nil
                path.append(.secret(name))
            }
        case let .newVersion(name):
            PhoneNewVersionSheet(name: name)
        case let .editValue(name):
            PhoneNewVersionSheet(name: name, edits: true)
        case let .copySecret(name):
            PhoneTransferSheet(name: name, removesSource: false, finished: showTransferred)
        case let .moveSecret(name):
            PhoneTransferSheet(name: name, removesSource: true, finished: showTransferred)
        case let .deleteSecret(name):
            PhoneDeleteSecretSheet(name: name) {
                model.store.sheet = nil
                if !path.isEmpty {
                    path.removeLast()
                }
            }
        case .deleteVersion:
            // The iPhone asks with an alert instead.
            EmptyView()
        }
    }

    private var openGroup: String? {
        guard case let .list(.group(group)) = path.last else { return nil }
        return group
    }

    /// The new name takes the old one's place, so Back leads to the list.
    private func showTransferred(_ name: String) {
        model.store.sheet = nil
        if !path.isEmpty {
            path.removeLast()
        }
        path.append(.secret(name))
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
        .toolbar {
            settingsItem
            NewSecretItems()
        }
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

/// The bottom bar: the search, and New Secret beside it.
struct NewSecretItems: ToolbarContent {
    @Environment(SecretStore.self) private var store

    var body: some ToolbarContent {
        DefaultToolbarItem(kind: .search, placement: .bottomBar)
        ToolbarSpacer(.fixed, placement: .bottomBar)
        ToolbarItem(placement: .bottomBar) {
            Button("New Secret", systemImage: "plus") { store.sheet = .newSecret }
                .accessibilityIdentifier("phone.new")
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
