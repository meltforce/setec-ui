import SwiftUI

/// One secret: its value on request, its versions, and who may use it.
struct PhoneSecretView: View {
    @Environment(SecretStore.self) private var store
    @Environment(AccessStore.self) private var access
    @Environment(AppLock.self) private var lock
    @Environment(\.dismiss) private var dismiss
    let name: String
    /// The question a demo launch opens with.
    var asksAtLaunch: String?
    @State private var asksToDelete = false

    private var secret: Secret? {
        store.secrets.first { $0.name == name }
    }

    var body: some View {
        Group {
            if let secret {
                content(secret)
            } else if store.loading == .loading || store.loading == .idle {
                ProgressView()
            } else {
                ContentUnavailableView("No such secret", systemImage: "key.slash")
            }
        }
        // The title stays set for the Back button's menu; the header below
        // shows the name in full, which the bar would cut off.
        .navigationTitle(Text(verbatim: secret?.leaf ?? name))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbar {
            editItem
            moreMenu
            newVersionItem
        }
        .onAppear {
            store.dismissProblem()
            store.selectedName = name
        }
        .onDisappear {
            // Leaving hides the value.
            if store.selectedName == name {
                store.selectedName = nil
            }
        }
        .task { await access.loadIfNeeded() }
        // A demo launch asks once the secret is there, as the menu does.
        .onChange(of: secret != nil, initial: true) { _, isThere in
            if isThere, asksAtLaunch == "delete" {
                asksToDelete = true
            }
        }
    }

    private func content(_ secret: Secret) -> some View {
        List {
            Section {
                PhoneValueView(secret: secret)
            } header: {
                header(secret)
            }
            Section("Versions") {
                ForEach(secret.versions.reversed(), id: \.self) { version in
                    PhoneVersionRow(
                        version: version,
                        secret: secret,
                        asksAtLaunch: asksAtLaunch == "activate" && version == secret.latestVersion
                    )
                }
            }
            if access.isConfigured {
                Section {
                    accessRow(secret)
                }
            }
        }
        .refreshesSecrets(store)
    }

    private func header(_ secret: Secret) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if !secret.prefix.isEmpty {
                Text(verbatim: secret.prefix)
                    .font(.subheadline.monospaced())
                    .foregroundStyle(Color.secondary)
            }
            Text(verbatim: secret.leaf)
                .font(.title.monospaced().bold())
                .foregroundStyle(Color.primary) // `.primary` is the header's grey
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("phone.detail.name")
        }
        .textCase(nil)
        .padding(.bottom, 8)
        .listRowInsets(.horizontal, 0)
    }

    private var editItem: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button("Edit") { store.sheet = .editValue(name) }
                .disabled(secret == nil || store.busy != nil)
                .accessibilityIdentifier("phone.detail.edit")
        }
    }

    private var moreMenu: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu("More", systemImage: "ellipsis") {
                Button("Copy To…", systemImage: "doc.on.doc") { store.sheet = .copySecret(name) }
                    .accessibilityIdentifier("phone.detail.copyTo")
                Button("Move To…", systemImage: "arrow.right") { store.sheet = .moveSecret(name) }
                    .accessibilityIdentifier("phone.detail.moveTo")
                Divider()
                Button("Delete Secret…", systemImage: "trash", role: .destructive) { asksToDelete = true }
                    .accessibilityIdentifier("phone.detail.deleteSecret")
            }
            .disabled(secret == nil || store.busy != nil)
            .accessibilityIdentifier("phone.detail.more")
            .confirmationDialog(
                Text(verbatim: "Delete \(secret?.leaf ?? name)?"),
                isPresented: $asksToDelete,
                titleVisibility: .visible
            ) {
                Button("Delete Secret", role: .destructive) {
                    Task { await deleteSecret() }
                }
            } message: {
                Text(verbatim: deletionWarning)
            }
        }
    }

    @ToolbarContentBuilder
    private var newVersionItem: some ToolbarContent {
        ToolbarSpacer(.flexible, placement: .bottomBar)
        ToolbarItem(placement: .bottomBar) {
            // Without an icon: the bar would show that alone, and the plus of
            // the list creates a secret.
            Button("New Version") { store.sheet = .newVersion(name) }
                .disabled(secret == nil || store.busy != nil)
                .accessibilityIdentifier("phone.detail.newVersion")
        }
    }

    private var deletionWarning: String {
        let count = secret?.versions.count ?? 0
        return (count == 1 ? "Its only version is removed. " : "All \(count) versions are removed. ")
            + "Clients that fetch this name fail immediately. setec keeps no backup."
    }

    private func deleteSecret() async {
        if await PhoneWriter(store: store, lock: lock).delete(name) {
            dismiss()
        }
    }

    private func accessRow(_ secret: Secret) -> some View {
        let scope = secret.group.map(AccessScope.group) ?? .name(secret.name)
        return NavigationLink(value: PhoneRoute.access(scope)) {
            LabeledContent("Who Has Access") {
                if access.state == .loaded {
                    Text(access.rows(in: scope).count, format: .number)
                }
            }
        }
        .accessibilityIdentifier("phone.detail.access")
    }
}

/// The value of the active version. Until Reveal or Copy asks for it, nothing
/// is fetched and the dots stand for no particular length.
struct PhoneValueView: View {
    @Environment(SecretStore.self) private var store
    let secret: Secret

    private var revealed: SecretStore.Revealed? {
        store.revealed.flatMap { $0.name == secret.name ? $0 : nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            value
            HStack(spacing: 10) {
                revealButton
                copyButton
            }
            .controlSize(.large)
            .buttonBorderShape(.capsule)
            if let end = store.pasteboardClearsAt {
                countdown(to: end) { Text("Clipboard clears in \($0) s") }
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("phone.value.clipboard")
            }
            if let problem = store.problem {
                Text(verbatim: problem)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("phone.value.problem")
            }
        }
        .padding(.vertical, 6)
        .sensoryFeedback(trigger: store.copyConfirmed) { _, copied in
            copied ? .success : nil
        }
    }

    private var value: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let revealed {
                // Not selectable: the system's own Copy would put the value on
                // the pasteboard without an expiry and share it over Handoff.
                Text(verbatim: revealed.value)
                    .font(.callout.monospaced())
                    .accessibilityIdentifier("phone.value.revealed")
            } else {
                Text(verbatim: String(repeating: "•", count: 20))
                    .font(.callout.monospaced())
                    .foregroundStyle(.tertiary)
                    .accessibilityLabel("Hidden value")
                    .accessibilityIdentifier("phone.value.hidden")
            }
            if revealed != nil, let end = store.hidesAt {
                countdown(to: end) { Text("Hides in \($0) s") }
            } else {
                Text("Loaded only when you reveal or copy")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var revealButton: some View {
        Button {
            if revealed == nil {
                Task { await store.reveal() }
            } else {
                store.hide()
            }
        } label: {
            buttonLabel(revealed == nil ? "Reveal" : "Hide", systemImage: revealed == nil ? "eye" : "eye.slash")
        }
        .buttonStyle(.bordered)
        .tint(.primary)
        .disabled(store.isFetchingValue)
        .accessibilityIdentifier("phone.value.reveal")
    }

    private var copyButton: some View {
        Button {
            Task { await store.copyActiveValue() }
        } label: {
            buttonLabel(
                store.copyConfirmed ? "Copied" : "Copy",
                systemImage: store.copyConfirmed ? "checkmark" : "doc.on.doc"
            )
        }
        .buttonStyle(.borderedProminent)
        .disabled(store.isFetchingValue)
        .accessibilityIdentifier("phone.value.copy")
    }

    /// Not a `Label`: a list paints a label's icon in the accent colour, which
    /// is the Copy button's own background.
    private func buttonLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .accessibilityHidden(true)
            Text(title)
        }
        .frame(maxWidth: .infinity)
    }

    private func countdown(to end: Date, text: @escaping (Int) -> Text) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            text(max(0, Int(end.timeIntervalSince(context.date).rounded(.up))))
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    NavigationStack {
        PhoneSecretView(name: "infra/git-api-token")
    }
    .environment(SecretStore.preview())
    .environment(AccessStore.preview())
    .environment(AppLock())
}
