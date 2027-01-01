import SwiftUI
import UIKit

/// Where a new value is typed, pasted or generated. What is typed stays
/// readable; what arrives in one piece is masked until it is asked for.
struct PhoneValueEntry: View {
    @Environment(AppLock.self) private var lock
    @Binding var value: String
    var generatedLength = 32
    /// Fetches the active value, for a version that starts from it.
    var loadCurrent: (@MainActor () async -> String?)?
    @State private var isMasked = false
    @State private var isLoading = false

    var body: some View {
        Section {
            HStack(alignment: .top) {
                if isMasked, !value.isEmpty {
                    Text(verbatim: String(repeating: "•", count: 20))
                        .font(.callout.monospaced())
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel("Hidden value")
                        .accessibilityIdentifier("phone.entry.hidden")
                } else {
                    SecretTextView(text: $value, identifier: "phone.entry.value")
                }
                if !value.isEmpty {
                    Button(isMasked ? "Reveal" : "Hide", systemImage: isMasked ? "eye" : "eye.slash") {
                        isMasked.toggle()
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("phone.entry.reveal")
                }
            }
            HStack {
                // The system's own button reads the pasteboard without asking.
                PasteButton(payloadType: String.self) { strings in
                    take(strings.first)
                }
                .labelStyle(.titleOnly)
                Button("Generate") { take(SecretValueGenerator.generate(length: generatedLength)) }
                    .accessibilityIdentifier("phone.entry.generate")
                if let loadCurrent {
                    Button("Use Current") {
                        isLoading = true
                        let before = value
                        Task {
                            let current = await loadCurrent()
                            // What was entered meanwhile is newer.
                            if value == before {
                                take(current)
                            }
                            isLoading = false
                        }
                    }
                    .disabled(isLoading)
                    .accessibilityIdentifier("phone.entry.current")
                }
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
        } header: {
            HStack {
                Text("Value")
                Spacer()
                Text("\(value.count) characters")
                    .monospacedDigit()
            }
        }
        // Never an empty field: the first character typed would be masked and
        // take the editor away.
        .onChange(of: lock.coversContent) {
            isMasked = !value.isEmpty
        }
        .onChange(of: value.isEmpty) { _, isEmpty in
            if isEmpty {
                isMasked = false
            }
        }
    }

    private func take(_ new: String?) {
        guard let new else { return }
        value = new
        isMasked = true
    }
}

/// A text view that leaves a secret alone. SwiftUI's field turns straight
/// quotes and double hyphens into typographic ones, which would store another
/// value than the one typed, and its Copy has no expiry.
private struct SecretTextView: UIViewRepresentable {
    @Binding var text: String
    let identifier: String

    func makeUIView(context: Context) -> UITextView {
        let view = UncopiedTextView.forSecrets()
        view.delegate = context.coordinator
        view.accessibilityLabel = String(localized: "Value")
        view.accessibilityIdentifier = identifier
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.text = $text
        if view.text != text {
            view.text = text
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context _: Context) -> CGSize? {
        guard let width = proposal.width, width > 0, width.isFinite else { return nil }
        let fitting = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: fitting.height)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        func textViewDidChange(_ view: UITextView) {
            text.wrappedValue = view.text
        }
    }
}

/// Apart from the view above, so that a test can build it.
final class UncopiedTextView: UITextView {
    static func forSecrets() -> UncopiedTextView {
        let view = UncopiedTextView()
        view.font = UIFontMetrics(forTextStyle: .callout)
            .scaledFont(for: .monospacedSystemFont(ofSize: 16, weight: .regular))
        view.adjustsFontForContentSizeCategory = true
        view.backgroundColor = .clear
        view.isScrollEnabled = false
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.autocapitalizationType = .none
        view.autocorrectionType = .no
        view.spellCheckingType = .no
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.smartInsertDeleteType = .no
        view.inlinePredictionType = .no
        view.writingToolsBehavior = .none
        view.textDragInteraction?.isEnabled = false
        return view
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        let harmless = [
            #selector(paste(_:)), #selector(select(_:)), #selector(selectAll(_:)), #selector(delete(_:)),
        ]
        return harmless.contains(action) && super.canPerformAction(action, withSender: sender)
    }
}

#Preview {
    @Previewable @State var value = ""
    Form {
        PhoneValueEntry(value: $value) { "demo" }
    }
    .environment(AppLock())
}
