import SwiftUI

/// A full secret name, with the existing groups one tap away.
struct PhoneNameEntry: View {
    @Environment(SecretStore.self) private var store
    let title: LocalizedStringKey
    @Binding var name: String
    /// What a tapped group puts behind its slash.
    var leaf = ""
    /// The name a copy or move starts from. It is taken, and not an error.
    var source: String?

    private var verdict: SecretName.Verdict {
        SecretName.verdict(for: name, existing: store.existingNames)
    }

    var body: some View {
        Section {
            TextField(title, text: $name, prompt: Text(verbatim: "group/name"), axis: .vertical)
                .font(.callout.monospaced())
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .onChange(of: name) {
                    // A vertical field takes Return as text.
                    name.removeAll(where: \.isNewline)
                }
                .accessibilityIdentifier("phone.name")
        } header: {
            Text(title)
        } footer: {
            VStack(alignment: .leading, spacing: 12) {
                hint
                    .accessibilityIdentifier("phone.name.hint")
                groups
            }
        }
    }

    private var groups: some View {
        ScrollView(.horizontal) {
            HStack {
                ForEach(store.topLevelGroups, id: \.self) { group in
                    Button {
                        name = "\(group)/\(leaf)"
                    } label: {
                        Text(verbatim: "\(group)/").font(.subheadline.monospaced())
                    }
                    .tint(name.hasPrefix("\(group)/") ? .accentColor : .secondary)
                    .accessibilityIdentifier("phone.name.group.\(group)")
                }
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
        }
        .scrollIndicators(.never)
        .scrollClipDisabled()
    }

    private var hint: Text {
        switch verdict {
        case .empty: Text("Slashes group secrets.")
        case .invalid: Text("Lowercase letters, digits, . _ - and / only").foregroundStyle(.red)
        case .collision where SecretName.normalize(name) == source: Text("Change the group or the name.")
        case .collision: Text("Already exists").foregroundStyle(.red)
        case let .newGroup(group): Text("Creates the new group \(group)/")
        case .available: Text("Name is available").foregroundStyle(.green)
        }
    }
}

#Preview {
    @Previewable @State var name = "apps/"
    Form {
        PhoneNameEntry(title: "Name", name: $name)
    }
    .environment(SecretStore.preview())
}
