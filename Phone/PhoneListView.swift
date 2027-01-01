import SwiftUI

/// The secrets of one group, or all of them.
struct PhoneListView: View {
    @Environment(SecretStore.self) private var store
    let scope: Scope
    @State private var query = ""

    private var secrets: [Secret] {
        store.matching(query) ?? store.secrets(in: scope)
    }

    /// Inside a group its own name is left out; the title has it.
    private var hiddenPrefix: String {
        guard case let .group(group) = scope, store.matching(query) == nil else { return "" }
        return "\(group)/"
    }

    var body: some View {
        List {
            PhoneSecretRows(secrets: secrets, hiddenPrefix: hiddenPrefix)
        }
        .overlay {
            if secrets.isEmpty {
                if store.matching(query) != nil {
                    ContentUnavailableView.search(text: query)
                } else {
                    ContentUnavailableView("No secrets here", systemImage: "key")
                }
            }
        }
        .navigationTitle(title)
        .navigationSubtitle(Text("\(store.secrets(in: scope).count) secrets"))
        .toolbar {
            sortMenu
            NewSecretItems()
        }
        .secretSearch($query, count: store.secrets.count)
        .refreshesSecrets(store)
    }

    private var title: Text {
        switch scope {
        case .all: Text("All Secrets")
        case .ungrouped: Text("Ungrouped")
        case .filter(.latestNotActive): Text("Latest Is Not Active")
        case .group, .filter: Text(verbatim: scope.title)
        }
    }

    private var sortMenu: some ToolbarContent {
        @Bindable var store = store
        return ToolbarItem(placement: .topBarTrailing) {
            Menu("Sort", systemImage: "arrow.up.arrow.down") {
                Picker("Sort", selection: $store.sort) {
                    ForEach(SecretSort.allCases) { Text($0.title).tag($0) }
                }
            }
            .accessibilityIdentifier("phone.sort")
        }
    }
}

/// One row per secret, from the metadata `list` returned. No value is fetched.
struct PhoneSecretRows: View {
    let secrets: [Secret]
    var hiddenPrefix = ""

    var body: some View {
        ForEach(secrets) { secret in
            NavigationLink(value: PhoneRoute.secret(secret.name)) {
                row(secret)
            }
            .accessibilityIdentifier("phone.row.\(secret.name)")
        }
    }

    private func row(_ secret: Secret) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                name(secret)
                    .lineLimit(2)
                if !secret.latestIsActive {
                    Text(verbatim: "v\(secret.latestVersion) not active")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            Text(verbatim: "v\(secret.activeVersion)")
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }

    private func name(_ secret: Secret) -> Text {
        let prefix = Text(verbatim: String(secret.prefix.dropFirst(hiddenPrefix.count)))
            .foregroundStyle(.secondary)
        let leaf = Text(verbatim: secret.leaf).fontWeight(.semibold)
        return Text("\(prefix)\(leaf)").font(.callout.monospaced())
    }
}

#Preview {
    NavigationStack {
        PhoneListView(scope: .group("apps"))
    }
    .environment(SecretStore.preview())
}
