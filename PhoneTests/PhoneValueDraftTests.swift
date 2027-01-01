import XCTest
@testable import SetecPhone

@MainActor
final class PhoneValueDraftTests: XCTestCase {
    func testAnEditStartsFromTheActiveValueAndSavesOnlyAChange() async {
        let draft = PhoneValueDraft(isEdit: true)
        await draft.startEdit {
            XCTAssertTrue(draft.isLoading)
            return "old"
        }
        XCTAssertFalse(draft.isLoading)
        XCTAssertEqual(draft.value, "old")
        XCTAssertFalse(draft.canSave, "unchanged")
        XCTAssertFalse(draft.hasInput)
        draft.value = ""
        XCTAssertFalse(draft.canSave, "empty")
        draft.value = "new"
        XCTAssertTrue(draft.canSave)
        XCTAssertTrue(draft.hasInput)
    }

    func testWhatIsTypedWhileTheValueLoadsIsKept() async {
        let draft = PhoneValueDraft(isEdit: true)
        await draft.startEdit {
            draft.value = "typed"
            XCTAssertFalse(draft.canSave, "still loading")
            return "old"
        }
        XCTAssertEqual(draft.value, "typed")
        XCTAssertTrue(draft.canSave)
    }

    func testAValueThatDidNotLoadLeavesTheEditorEmpty() async {
        let draft = PhoneValueDraft(isEdit: true)
        await draft.startEdit { nil }
        XCTAssertEqual(draft.value, "")
        XCTAssertFalse(draft.canSave)
    }

    func testAFailedSecondFetchKeepsAnUnchangedValueFromBeingSaved() async {
        let draft = PhoneValueDraft(isEdit: true)
        await draft.startEdit { "old" }
        let second = await draft.fetchCurrent { nil }
        XCTAssertNil(second)
        XCTAssertFalse(draft.canSave)
    }

    func testANewVersionFetchesNothingByItself() async {
        let draft = PhoneValueDraft(isEdit: false)
        await draft.startEdit {
            XCTFail("fetched")
            return "old"
        }
        XCTAssertEqual(draft.value, "")
    }
}
