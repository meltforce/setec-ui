import SwiftUI

/// Who holds which right in a group. Display only. The Mac's matrix does not
/// fit the width, so every principal spells its rights out.
struct PhoneAccessView: View {
    @Environment(AccessStore.self) private var access
    let scope: AccessScope

    var body: some View {
        content
            .navigationTitle("Access")
            .navigationSubtitle(Text(verbatim: scope.title))
            .task {
                if access.state == .idle {
                    await access.load()
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch access.state {
        case .idle, .loading:
            ProgressView()
        case .disabled:
            ContentUnavailableView(
                "Access list is off",
                systemImage: "person.2.slash",
                description: Text("Settings names the two setec entries it needs.")
            )
        case let .failed(message):
            ContentUnavailableView {
                Label("No grants to show", systemImage: "person.2.slash")
            } description: {
                Text(verbatim: message)
            } actions: {
                Button("Try Again") { Task { await access.load() } }
                    .accessibilityIdentifier("phone.access.retry")
            }
        case .loaded:
            list
        }
    }

    private var list: some View {
        let rows = access.rows(in: scope)
        return List {
            Section {
                ForEach(rows) { row($0) }
            } footer: {
                Text("From the tailnet policy. To change it, edit the policy in Tailscale.")
            }
            Section("What These Mean") {
                ForEach(SecretCapability.allCases) { capability in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: capability.columnTitle)
                            .font(.subheadline.monospaced().weight(.semibold))
                        Text(verbatim: capability.explanation)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .overlay {
            if rows.isEmpty {
                ContentUnavailableView("No rule names this group", systemImage: "person.2.slash")
                    .background(Color(.systemGroupedBackground))
            }
        }
    }

    private func row(_ row: PrincipalAccess) -> some View {
        let granted = SecretCapability.allCases.filter(row.capabilities.contains).map(\.columnTitle)
            + row.otherActions.sorted()
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: row.principal)
                    .font(.callout.monospaced().weight(.semibold))
                Spacer()
                Text(verbatim: row.note)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text(verbatim: granted.joined(separator: "  "))
                .font(.footnote.monospaced())
                .foregroundStyle(.tint)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("phone.access.\(row.principal)")
    }
}

#Preview {
    NavigationStack {
        PhoneAccessView(scope: .group("apps"))
    }
    .environment(AccessStore.preview())
}
