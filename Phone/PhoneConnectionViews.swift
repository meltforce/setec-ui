import SwiftUI

/// The first launch: the app carries no built-in server, so it asks for one.
struct PhoneSetupView: View {
    let connect: (URL) -> Void
    @State private var address = ""

    private var server: URL? {
        ServerSetting.parse(address)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                KeyMark(size: 76)
                Text("Connect to setec")
                    .font(.title.bold())
                Text("Enter the address of your server. This iPhone needs to be in the same tailnet.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                ServerField(address: $address, submit: submit)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 54)
                    .background(Color(.secondarySystemGroupedBackground), in: .capsule)
                    .padding(.top, 14)
            }
            .padding(.horizontal, 20)
            .padding(.top, 60)
        }
        .background(Color(.systemGroupedBackground))
        .safeAreaInset(edge: .bottom) {
            Button(action: submit) {
                Text("Connect").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.extraLarge)
            .disabled(server == nil)
            .padding(20)
            .accessibilityIdentifier("phone.setup.connect")
        }
    }

    private func submit() {
        if let server {
            connect(server)
        }
    }
}

struct ServerField: View {
    @Binding var address: String
    let submit: () -> Void

    var body: some View {
        TextField("Server address", text: $address, prompt: Text(verbatim: "setec.example.ts.net"))
            .font(.callout.monospaced())
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.go)
            .onSubmit(submit)
            .accessibilityIdentifier("phone.server")
    }
}

/// The list did not load. The usual cause on an iPhone is a disconnected VPN,
/// so Tailscale is the first way out; the message says what really happened.
struct PhoneUnreachableView: View {
    @Environment(SecretStore.self) private var store
    @Environment(\.openURL) private var openURL
    let message: String

    private static let tailscale = URL(string: "tailscale://")!
    /// Tailscale documents no URL scheme. Its App Store page opens it as well.
    private static let tailscaleInStore = URL(string: "https://apps.apple.com/app/id1470499037")!

    var body: some View {
        ContentUnavailableView {
            Label("Cannot load the secrets", systemImage: "wifi.slash")
        } description: {
            Text(verbatim: message)
            Text("setec answers only inside your tailnet. Check that Tailscale is connected.")
        } actions: {
            Button("Open Tailscale") {
                openURL(Self.tailscale) { opened in
                    if !opened {
                        openURL(Self.tailscaleInStore)
                    }
                }
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .accessibilityIdentifier("phone.unreachable.tailscale")
            Button("Try Again") { Task { await store.refresh() } }
                .accessibilityIdentifier("phone.unreachable.retry")
        }
    }
}

#Preview("First launch") {
    PhoneSetupView { _ in }
}

#Preview("Unreachable") {
    PhoneUnreachableView(message: "Cannot reach the server: The request timed out.")
        .environment(SecretStore.preview())
}
