import UIKit
import XCTest
@testable import SetecPhone

@MainActor
final class SecretTextViewTests: XCTestCase {
    func testTheFieldChangesNothingThatIsTyped() {
        let view = UncopiedTextView.forSecrets()
        XCTAssertEqual(view.smartQuotesType, .no)
        XCTAssertEqual(view.smartDashesType, .no)
        XCTAssertEqual(view.smartInsertDeleteType, .no)
        XCTAssertEqual(view.autocorrectionType, .no)
        XCTAssertEqual(view.autocapitalizationType, .none)
        view.insertText("\"a\" -- 'b'")
        XCTAssertEqual(view.text, "\"a\" -- 'b'")
    }

    func testTheFieldOffersNoCopy() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.isHidden = false
        let view = UncopiedTextView.forSecrets()
        window.addSubview(view)
        view.text = "value"
        view.becomeFirstResponder()
        view.selectAll(nil)
        XCTAssertFalse(view.canPerformAction(#selector(UIResponderStandardEditActions.copy(_:)), withSender: nil))
        XCTAssertFalse(view.canPerformAction(#selector(UIResponderStandardEditActions.cut(_:)), withSender: nil))
        XCTAssertFalse(view.canPerformAction(NSSelectorFromString("_share:"), withSender: nil))
        // The same selection in a plain field: the refusal is this view's own.
        let plain = UITextView()
        window.addSubview(plain)
        plain.text = "value"
        plain.becomeFirstResponder()
        plain.selectAll(nil)
        XCTAssertTrue(plain.canPerformAction(#selector(UIResponderStandardEditActions.copy(_:)), withSender: nil))
    }
}
