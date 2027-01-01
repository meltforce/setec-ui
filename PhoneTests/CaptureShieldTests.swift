import SwiftUI
import UIKit
import XCTest
@testable import SetecPhone

@MainActor
final class CaptureShieldTests: XCTestCase {
    /// The view and the mark on its layer are private to iOS. A failure here
    /// after an update of Xcode means that values show in screenshots again.
    func testTheContentSitsInAViewThatCapturesLeaveOut() throws {
        let label = UILabel()
        let shield = CaptureShield(content: label)
        XCTAssertTrue(shield.isProtected)
        let holder = try XCTUnwrap(label.superview)
        XCTAssertFalse(holder === shield)
        let key = "disableUpdateMask"
        // Asking a layer that does not know the key would end the test run.
        guard holder.layer.responds(to: NSSelectorFromString(key)) else {
            return XCTFail("the mark has another name")
        }
        let mark = try XCTUnwrap(holder.layer.value(forKey: key) as? Int)
        XCTAssertNotEqual(mark, 0)
        let plain = try XCTUnwrap(shield.layer.value(forKey: key) as? Int)
        XCTAssertEqual(plain, 0)
    }

    func testTheEditorInsideStillTakesTaps() {
        let editor = UncopiedTextView.forSecrets()
        editor.text = "value"
        let shield = CaptureShield(content: editor)
        shield.frame = CGRect(x: 0, y: 0, width: 300, height: 60)
        shield.layoutIfNeeded()
        XCTAssertEqual(editor.bounds.size, shield.bounds.size)
        let hit = shield.hitTest(CGPoint(x: 20, y: 10), with: nil)
        XCTAssertTrue(hit?.isDescendant(of: editor) ?? false)
    }

    /// Through SwiftUI, which measures the shield and not the editor itself.
    func testTheShieldedEditorTypesSelectsPastesAndGrows() async throws {
        let draft = PhoneValueDraft(isEdit: false)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: HostedEditor(draft: draft))
        window.isHidden = false
        window.layoutIfNeeded()
        let shield = try XCTUnwrap(shield(in: window))
        let editor = try XCTUnwrap(shield.content as? UITextView)
        XCTAssertTrue(editor.becomeFirstResponder())

        editor.insertText("one")
        XCTAssertEqual(draft.value, "one")
        try await until("the line is laid out") { shield.bounds.height > 0 }
        let oneLine = shield.bounds.height

        editor.insertText("\ntwo\nthree")
        XCTAssertEqual(draft.value, "one\ntwo\nthree")
        try await until("the field grows") { shield.bounds.height > oneLine * 2 }
        XCTAssertEqual(editor.bounds.height, shield.bounds.height, accuracy: 1)

        editor.selectAll(nil)
        XCTAssertEqual(editor.selectedRange, NSRange(location: 0, length: 13))
        UIPasteboard.general.string = "pasted"
        defer { UIPasteboard.general.items = [] }
        editor.paste(nil)
        try await until("the paste replaces the selection") { draft.value == "pasted" }
        try await until("the field shrinks") { shield.bounds.height < oneLine * 2 }
    }

    private func shield(in view: UIView) -> CaptureShield? {
        if let shield = view as? CaptureShield {
            return shield
        }
        return view.subviews.lazy.compactMap { self.shield(in: $0) }.first
    }

    private func until(_ what: String, _ isDone: () -> Bool) async throws {
        for _ in 0 ..< 50 where !isDone() {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertTrue(isDone(), what)
    }
}

private struct HostedEditor: View {
    @Bindable var draft: PhoneValueDraft

    var body: some View {
        Form {
            SecretTextView(text: $draft.value, identifier: "test")
        }
    }
}
