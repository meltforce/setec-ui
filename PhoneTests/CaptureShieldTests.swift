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
}
