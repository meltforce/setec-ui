import SwiftUI

/// The frame every writing sheet shares: close on the left, the action on the
/// right, what went wrong at the end. It stays open until the store has
/// confirmed the write.
private struct PhoneSheet<Content: View>: View {
    @Environment(SecretStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    let action: LocalizedStringKey
    let canSubmit: Bool
    /// Whether closing by a swipe would lose something.
    let hasInput: Bool
    let submit: @MainActor () async -> Void
    @ViewBuilder let content: Content
    @State private var isSubmitting = false

    var body: some View {
        NavigationStack {
            Form {
                content
                if let problem = store.problem {
                    Section {
                        Text(verbatim: problem)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("phone.sheet.problem")
                    }
                }
            }
            .disabled(isSubmitting)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                        .disabled(isSubmitting)
                        .accessibilityIdentifier("phone.sheet.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action) {
                        isSubmitting = true
                        Task {
                            await submit()
                            isSubmitting = false
                        }
                    }
                    .disabled(!canSubmit || isSubmitting)
                    .accessibilityIdentifier("phone.sheet.submit")
                }
            }
        }
        .interactiveDismissDisabled(hasInput || isSubmitting)
        .onAppear { store.dismissProblem() }
    }
}

struct PhoneNewSecretSheet: View {
    @Environment(SecretStore.self) private var store
    @Environment(AppLock.self) private var lock
    let created: (String) -> Void
    @State private var name: String
    @State private var value = ""
    @State private var activates = true

    init(prefix: String, created: @escaping (String) -> Void) {
        self.created = created
        _name = State(initialValue: prefix)
    }

    var body: some View {
        PhoneSheet(
            title: "New Secret",
            action: "Create",
            canSubmit: writer.canCreate(name: name, value: value),
            hasInput: !value.isEmpty,
            submit: submit
        ) {
            PhoneNameEntry(title: "Name", name: $name)
            PhoneValueEntry(value: $value)
            Section {
                Toggle("Activate immediately", isOn: $activates)
                    .accessibilityIdentifier("phone.sheet.activate")
            } footer: {
                Text(activates ? "Clients can fetch it right away." : "Stored, but not active until you activate it.")
            }
        }
    }

    private func submit() async {
        if let new = await writer.create(name: name, value: value, activates: activates) {
            created(new)
        }
    }

    private var writer: PhoneWriter {
        PhoneWriter(store: store, lock: lock)
    }
}

/// Stores another value under a name. An edit opens with the active value in
/// the editor, readable, because that is what was asked for.
struct PhoneNewVersionSheet: View {
    @Environment(SecretStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let name: String
    var edits = false
    @State private var value = ""
    @State private var current: String?
    @State private var isLoading = false
    @State private var activates = true

    private var secret: Secret? {
        store.secrets.first { $0.name == name }
    }

    var body: some View {
        PhoneSheet(
            title: edits ? "Edit Value" : "New Version",
            action: edits ? "Save" : "Create",
            canSubmit: canSubmit,
            hasInput: edits ? value != (current ?? "") : !value.isEmpty,
            submit: submit
        ) {
            Section {
                HStack {
                    Text(verbatim: name)
                        .font(.callout.monospaced())
                    if isLoading {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            PhoneValueEntry(value: $value, generatedLength: max(32, current?.count ?? 0)) {
                current = await store.currentValue()
                return current
            }
            if let secret {
                Section {
                    Toggle("Activate immediately", isOn: $activates)
                        .accessibilityIdentifier("phone.sheet.activate")
                } footer: {
                    explanation(secret)
                }
            }
        }
        // A demo launch opens the sheet before the list is there.
        .task(id: secret != nil) { await loadForEdit() }
    }

    private var canSubmit: Bool {
        guard secret != nil, !isLoading else { return false }
        return edits ? PhoneWriter.canSave(edited: value, from: current) : !value.isEmpty
    }

    private func loadForEdit() async {
        guard edits, secret != nil, current == nil, value.isEmpty else { return }
        isLoading = true
        current = await store.currentValue()
        // What was typed meanwhile is newer.
        if value.isEmpty, let current {
            value = current
        }
        isLoading = false
    }

    private func explanation(_ secret: Secret) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !edits, !value.isEmpty, value == current {
                Text(verbatim: "Same value as v\(secret.activeVersion). This adds a duplicate.")
                    .foregroundStyle(.orange)
                    .accessibilityIdentifier("phone.sheet.duplicate")
            }
            Text(
                verbatim: activates
                    ? "v\(secret.nextVersion) becomes active. Clients get it on their next fetch. "
                    + "v\(secret.activeVersion) stays stored, so you can switch back."
                    : "v\(secret.activeVersion) stays active until you switch."
            )
        }
    }

    private func submit() async {
        if await store.createVersion(name: name, value: value, activate: activates) {
            dismiss()
        }
    }
}

/// Copies a secret to another name or moves it there, which is also how it is
/// renamed. A move deletes the old name, so it asks for Face ID.
struct PhoneTransferSheet: View {
    @Environment(SecretStore.self) private var store
    @Environment(AppLock.self) private var lock
    let name: String
    let removesSource: Bool
    let finished: (String) -> Void
    @State private var target: String

    init(name: String, removesSource: Bool, finished: @escaping (String) -> Void) {
        self.name = name
        self.removesSource = removesSource
        self.finished = finished
        _target = State(initialValue: name)
    }

    private var secret: Secret? {
        store.secrets.first { $0.name == name }
    }

    var body: some View {
        PhoneSheet(
            title: removesSource ? "Move Secret" : "Copy Secret",
            action: removesSource ? "Move" : "Copy",
            canSubmit: writer.accepts(newName: target),
            hasInput: false,
            submit: submit
        ) {
            Section("From") {
                Text(verbatim: name)
                    .font(.callout.monospaced())
            }
            PhoneNameEntry(title: "New Name", name: $target, leaf: secret?.leaf ?? name, source: name)
            if let secret {
                Section("What Happens") {
                    ForEach(consequences(secret), id: \.self) { Text(verbatim: $0) }
                }
            }
        }
    }

    private func consequences(_ secret: Secret) -> [String] {
        let copied = "Only v\(secret.activeVersion) is copied. It becomes v1 under the new name."
        guard removesSource else { return [copied, "The original stays as it is."] }
        let versions = secret.versions.count == 1 ? "its version" : "all \(secret.versions.count) versions"
        return [
            copied,
            "Once the copy is verified, the old name is deleted with \(versions).",
            "Clients that still fetch the old name fail.",
        ]
    }

    private func submit() async {
        if let new = await writer.transfer(name, to: target, removesSource: removesSource) {
            finished(new)
        }
    }

    private var writer: PhoneWriter {
        PhoneWriter(store: store, lock: lock)
    }
}

#Preview("New secret") {
    PhoneNewSecretSheet(prefix: "apps/") { _ in }
        .environment(SecretStore.preview())
        .environment(AppLock())
}

#Preview("New version") {
    PhoneNewVersionSheet(name: "apps/photos/api-key")
        .environment(SecretStore.preview())
        .environment(AppLock())
}

#Preview("Edit") {
    PhoneNewVersionSheet(name: "apps/photos/api-key", edits: true)
        .environment(SecretStore.preview())
        .environment(AppLock())
}

#Preview("Move") {
    PhoneTransferSheet(name: "apps/photos/api-key", removesSource: true) { _ in }
        .environment(SecretStore.preview())
        .environment(AppLock())
}
