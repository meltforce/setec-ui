import SwiftUI

/// One secret: its full name and its versions, newest first. No value is
/// fetched here.
struct PhoneSecretView: View {
    @Environment(SecretStore.self) private var store
    let name: String

    var body: some View {
        if let secret = store.secrets.first(where: { $0.name == name }) {
            List {
                Section("Name") {
                    Text(verbatim: secret.name)
                        .font(.body.monospaced())
                        .accessibilityIdentifier("phone.detail.name")
                }
                Section("Versions") {
                    ForEach(secret.versions.reversed(), id: \.self) { version in
                        HStack {
                            Text(verbatim: "v\(version)")
                                .monospacedDigit()
                            Spacer()
                            if version == secret.activeVersion {
                                Text("Active")
                                    .foregroundStyle(.tint)
                            } else if version == secret.latestVersion {
                                Text("Latest")
                                    .foregroundStyle(.orange)
                            }
                        }
                        .accessibilityIdentifier("phone.detail.version.\(version)")
                    }
                }
            }
            .navigationTitle(Text(verbatim: secret.leaf))
            .navigationBarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView("No such secret", systemImage: "key.slash")
        }
    }
}

#Preview {
    NavigationStack {
        PhoneSecretView(name: "infra/git-api-token")
    }
    .environment(SecretStore.preview())
}
