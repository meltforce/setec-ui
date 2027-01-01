import LocalAuthentication
import XCTest
@testable import SetecPhone

/// The demo server is one per process, so every test writes names of its own.
@MainActor
final class PhoneWriterTests: XCTestCase {
    private var store: SecretStore!

    override func setUp() async throws {
        store = .demo()
        await store.refresh()
    }

    private func writer(refuses: Bool = false, store other: SecretStore? = nil) -> PhoneWriter {
        let lock = AppLock(isEnabled: false, authenticate: { _ in
            if refuses {
                throw LAError(.userCancel)
            }
        })
        return PhoneWriter(store: other ?? store, lock: lock)
    }

    func testOnlyAFreeWellFormedNameWithAValueCanBeCreated() {
        let writer = writer()
        XCTAssertTrue(writer.canCreate(name: "tests/free", value: "x"))
        XCTAssertFalse(writer.canCreate(name: "tests/free", value: ""))
        XCTAssertFalse(writer.canCreate(name: "apps/photos/api-key", value: "x"), "taken")
        XCTAssertFalse(writer.canCreate(name: "Not Valid", value: "x"))
        XCTAssertFalse(writer.canCreate(name: "", value: "x"))
    }

    func testDeletingASecretTakesItsTypedName() {
        XCTAssertTrue(PhoneWriter.confirmsDeletion("api-key ", of: "apps/photos/api-key"))
        XCTAssertTrue(PhoneWriter.confirmsDeletion("plain", of: "plain"))
        XCTAssertFalse(PhoneWriter.confirmsDeletion("", of: "apps/photos/api-key"))
        XCTAssertFalse(PhoneWriter.confirmsDeletion("api", of: "apps/photos/api-key"))
        XCTAssertFalse(PhoneWriter.confirmsDeletion("API-KEY", of: "apps/photos/api-key"))
    }

    func testTheActiveVersionOffersNoChange() {
        let secret = Secret(name: "a/b", versions: [1, 2, 3], activeVersion: 2)
        XCTAssertEqual(secret.versions.filter { PhoneWriter.offersChange(of: $0, in: secret) }, [1, 3])
    }

    func testCreatingAnswersWithTheNormalizedName() async {
        let created = await writer().create(name: " /tests/created ", value: "\"--\"", activates: true)
        XCTAssertEqual(created, "tests/created")
        let value = await store.currentValue()
        XCTAssertEqual(value, "\"--\"")
    }

    func testASavedEditBecomesTheActiveVersion() async {
        _ = await writer().create(name: "tests/edited", value: "old", activates: true)
        let loaded = await store.currentValue()
        XCTAssertEqual(loaded, "old")
        let saved = await store.createVersion(name: "tests/edited", value: "older", activate: true)
        XCTAssertTrue(saved)
        let secret = store.secrets.first { $0.name == "tests/edited" }
        XCTAssertEqual(secret?.versions, [1, 2])
        XCTAssertEqual(secret?.activeVersion, 2)
        let active = await store.currentValue()
        XCTAssertEqual(active, "older")
    }

    /// Nil and false are what keep a sheet open.
    func testAFailedWriteIsNotDoneAndSaysWhy() async {
        let offline = SecretStore(server: nil)
        let writer = writer(store: offline)
        let created = await writer.create(name: "tests/failed", value: "x", activates: true)
        XCTAssertNil(created)
        XCTAssertNotNil(offline.problem)
        let copied = await writer.transfer("a/b", to: "a/c", removesSource: false)
        XCTAssertNil(copied)
    }

    func testARefusedFaceIDMovesAndDeletesNothing() async {
        let name = "infra/host-api-token"
        let writer = writer(refuses: true)
        let moved = await writer.transfer(name, to: "tests/moved", removesSource: true)
        XCTAssertNil(moved)
        let deleted = await writer.delete(name)
        XCTAssertFalse(deleted)
        await store.refresh()
        XCTAssertTrue(store.existingNames.contains(name))
        XCTAssertFalse(store.existingNames.contains("tests/moved"))
    }

    func testAHalfDoneMoveStaysOnTheSource() async throws {
        let exchange = StubURLProtocol.exchange
        exchange.reset()
        exchange.answer("/api/list", json: #"""
        [{"Name":"a/old","Versions":[1],"ActiveVersion":1},{"Name":"a/new","Versions":[1],"ActiveVersion":1}]
        """#)
        exchange.answer("/api/get", json: #"{"Value":"b2xk","Version":1}"#)
        exchange.answer("/api/put", json: "1")
        exchange.answer("/api/activate", json: "null")
        exchange.answer("/api/delete", status: 500, json: "null")
        let stubbed = try SecretStore(
            server: XCTUnwrap(URL(string: "https://setec.example")),
            session: StubURLProtocol.session()
        )
        let moved = await writer(store: stubbed).transfer("a/old", to: "a/new", removesSource: true)
        XCTAssertNil(moved)
        XCTAssertNotNil(stubbed.problem)
        XCTAssertEqual(stubbed.selectedName, "a/old")
    }

    func testAMoveAndADeletionAfterFaceID() async {
        let writer = writer()
        _ = await writer.create(name: "tests/source", value: "x", activates: true)
        let moved = await writer.transfer("tests/source", to: "tests/target", removesSource: true)
        XCTAssertEqual(moved, "tests/target")
        XCTAssertFalse(store.existingNames.contains("tests/source"))
        let deleted = await writer.delete("tests/target")
        XCTAssertTrue(deleted)
        XCTAssertFalse(store.existingNames.contains("tests/target"))
    }
}
