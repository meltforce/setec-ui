import SwiftUI

/// The secrets by group, and a secret's versions one level down.
struct PhoneRootView: View {
    @Environment(SecretStore.self) private var store
    @State private var path: [String]
    private let isDemo: Bool

    init(isDemo: Bool, show: String? = nil) {
        self.isDemo = isDemo
        _path = State(initialValue: show.map { [$0] } ?? [])
    }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle("Secrets")
                .navigationDestination(for: String.self) { PhoneSecretView(name: $0) }
        }
        .task { await store.refresh() }
    }

    @ViewBuilder
    private var content: some View {
        switch store.loading {
        case .unconfigured:
            ContentUnavailableView(
                "No server yet",
                systemImage: "server.rack",
                description: Text("This version cannot connect to a setec server.")
            )
        case let .failed(message):
            ContentUnavailableView(
                "Cannot reach the server",
                systemImage: "network.slash",
                description: Text(verbatim: message)
            )
        case .idle, .loading:
            ProgressView()
        case .loaded:
            list
        }
    }

    private var list: some View {
        List {
            if isDemo {
                Label("Demo with invented data", systemImage: "theatermasks")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("phone.demo")
            }
            ForEach(store.topLevelGroups, id: \.self) { group in
                Section {
                    rows(store.secrets.filter { $0.group == group })
                } header: {
                    Text(verbatim: group)
                }
            }
            if store.ungroupedCount > 0 {
                Section("Ungrouped") {
                    rows(store.secrets.filter { $0.group == nil })
                }
            }
        }
    }

    private func rows(_ secrets: [Secret]) -> some View {
        ForEach(secrets) { secret in
            NavigationLink(value: secret.name) {
                PhoneSecretRow(secret: secret)
            }
            .accessibilityIdentifier("phone.row.\(secret.name)")
        }
    }
}

struct PhoneSecretRow: View {
    let secret: Secret

    /// The name without its group, which the section header already shows.
    private var title: String {
        secret.group.map { String(secret.name.dropFirst($0.count + 1)) } ?? secret.name
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title)
                .font(.body.monospaced())
            HStack {
                Text(verbatim: "v\(secret.activeVersion)")
                if !secret.latestIsActive {
                    Text(verbatim: "v\(secret.latestVersion) not active")
                        .foregroundStyle(.orange)
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    PhoneRootView(isDemo: true)
        .environment(SecretStore.preview())
}
