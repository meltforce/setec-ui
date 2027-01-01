import SwiftUI
import UIKit

/// Keeps what it holds out of screenshots, screen recordings and mirroring.
///
/// iOS has no API for this. A password field draws its text in a view that
/// the system leaves out of every capture, and that view does the same for
/// anything placed in it. It is undocumented: without it the content shows as
/// usual, because an editor that stays blank would be worse, and
/// `CaptureShieldTests` fails.
final class CaptureShield: UIView {
    let content: UIView
    let isProtected: Bool
    /// Kept, because the borrowed view belongs to it.
    private let field = UITextField()

    init(content: UIView) {
        self.content = content
        field.isSecureTextEntry = true
        let canvas = field.subviews.first
        isProtected = canvas != nil
        super.init(frame: .zero)
        let holder = canvas ?? UIView()
        holder.subviews.forEach { $0.removeFromSuperview() }
        // Off in the field, where it would keep taps from the editor.
        holder.isUserInteractionEnabled = true
        fill(self, with: holder)
        fill(holder, with: content)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("not used")
    }

    private func fill(_ outer: UIView, with inner: UIView) {
        inner.translatesAutoresizingMaskIntoConstraints = false
        outer.addSubview(inner)
        NSLayoutConstraint.activate([
            inner.leadingAnchor.constraint(equalTo: outer.leadingAnchor),
            inner.trailingAnchor.constraint(equalTo: outer.trailingAnchor),
            inner.topAnchor.constraint(equalTo: outer.topAnchor),
            inner.bottomAnchor.constraint(equalTo: outer.bottomAnchor),
        ])
    }

    /// The height the content needs at the proposed width.
    func size(for proposal: ProposedViewSize) -> CGSize? {
        guard let width = proposal.width, width > 0, width.isFinite else { return nil }
        let fitting = content.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: fitting.height)
    }
}

extension UIFont {
    /// A secret's value, in the size of the text style callout.
    static var secretValue: UIFont {
        UIFontMetrics(forTextStyle: .callout)
            .scaledFont(for: .monospacedSystemFont(ofSize: 16, weight: .regular))
    }
}

/// A revealed value. Not selectable: the system's own Copy would put it on the
/// pasteboard without an expiry and share it over Handoff.
struct ShieldedValue: UIViewRepresentable {
    let value: String
    let identifier: String

    func makeUIView(context _: Context) -> CaptureShield {
        let label = UILabel()
        label.font = .secretValue
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.lineBreakMode = .byCharWrapping
        label.accessibilityIdentifier = identifier
        return CaptureShield(content: label)
    }

    func updateUIView(_ shield: CaptureShield, context _: Context) {
        (shield.content as? UILabel)?.text = value
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: CaptureShield, context _: Context) -> CGSize? {
        uiView.size(for: proposal)
    }
}

#Preview {
    ShieldedValue(value: "demo value", identifier: "preview")
        .padding()
}
