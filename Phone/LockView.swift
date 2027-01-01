import SwiftUI

/// What lies over the app while it is locked or not in front.
struct LockView: View {
    @Environment(AppLock.self) private var lock

    var body: some View {
        ZStack {
            Color(.systemGroupedBackground).ignoresSafeArea()
            VStack(spacing: 18) {
                KeyMark(size: 88)
                if lock.isLocked {
                    Text("Setec is locked")
                        .font(.title2.bold())
                        .accessibilityIdentifier("lock.title")
                    if let problem = lock.problem {
                        Text(verbatim: problem)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .accessibilityIdentifier("lock.problem")
                    }
                }
            }
            .padding(.horizontal, 32)
        }
        .safeAreaInset(edge: .bottom) {
            if lock.isLocked {
                Button {
                    Task { await lock.unlock() }
                } label: {
                    Label("Unlock", systemImage: "faceid")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.extraLarge)
                .disabled(lock.isAuthenticating)
                .padding(20)
                .accessibilityIdentifier("lock.unlock")
            }
        }
    }
}

/// The key on the accent colour, for the lock and the first launch.
struct KeyMark: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "key.fill")
            .font(.system(size: size * 0.45, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Color.accentColor, in: .rect(cornerRadius: size * 0.23, style: .continuous))
            .accessibilityHidden(true)
    }
}

#Preview {
    LockView()
        .environment(AppLock())
}
