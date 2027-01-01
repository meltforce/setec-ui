import SwiftUI

/// One stored version: Activate at its button, deletion by a swipe. Both ask
/// first.
struct PhoneVersionRow: View {
    @Environment(SecretStore.self) private var store
    let version: Int
    let secret: Secret
    /// The question a demo launch opens with.
    var asksAtLaunch: String?
    @State private var asksToActivate = false
    @State private var asksToDelete = false

    private var isActive: Bool {
        !PhoneWriter.offersChange(of: version, in: secret)
    }

    var body: some View {
        HStack {
            Text(verbatim: "v\(version)")
                .font(.body.monospaced().weight(.semibold))
            if version == secret.latestVersion, !isActive {
                Text("Latest").foregroundStyle(.orange)
            }
            Spacer()
            if isActive {
                // Not in the accent colour, which marks Activate as a button.
                HStack(spacing: 4) {
                    Image(systemName: "checkmark").accessibilityHidden(true)
                    Text("Active")
                }
                .foregroundStyle(.secondary)
            } else {
                activateButton
            }
        }
        .accessibilityIdentifier("phone.detail.version.\(version)")
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !isActive {
                // Without the destructive role, which takes the row out of the
                // list before the question is answered.
                Button("Delete", systemImage: "trash") { asksToDelete = true }
                    .tint(.red)
                    .accessibilityIdentifier("phone.detail.delete.\(version)")
            }
        }
        // An alert, which covers the screen and has a Cancel of its own. The
        // bubble Activate asks with is too easy to confirm in passing.
        .alert(Text(verbatim: "Delete v\(version) of \(secret.leaf)?"), isPresented: $asksToDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete Version", role: .destructive) {
                Task { _ = await store.deleteVersion(name: secret.name, version: version) }
            }
        } message: {
            Text(verbatim: "Only v\(version) is removed. setec keeps no backup of it.")
        }
        .task {
            asksToActivate = asksAtLaunch == "activate" && version == secret.latestVersion
            asksToDelete = asksAtLaunch == "delete-version" && version == secret.versions.first
        }
    }

    private var activateButton: some View {
        Button("Activate") { asksToActivate = true }
            .buttonStyle(.borderless)
            .disabled(store.busy != nil)
            .accessibilityIdentifier("phone.detail.activate.\(version)")
            .confirmationDialog(
                Text(verbatim: "Activate v\(version)?"),
                isPresented: $asksToActivate,
                titleVisibility: .visible
            ) {
                Button("Activate") {
                    Task { _ = await store.activate(name: secret.name, version: version) }
                }
            } message: {
                Text(
                    verbatim: "Clients get v\(version) on their next fetch. v\(secret.activeVersion) stays stored."
                )
            }
    }
}

#Preview {
    List {
        PhoneVersionRow(version: 1, secret: Secret(name: "apps/demo", versions: [1, 2], activeVersion: 2))
        PhoneVersionRow(version: 2, secret: Secret(name: "apps/demo", versions: [1, 2], activeVersion: 2))
    }
    .environment(SecretStore.preview())
}
