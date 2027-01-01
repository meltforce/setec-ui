import AppKit
import XCTest
@testable import SetecUI

@MainActor
final class DemoServerTests: XCTestCase {
    private func call(_ server: DemoServer, _ path: String, _ body: [String: Any] = [:]) throws -> (Int, Any) {
        let answer = try server.answer(path: path, body: JSONSerialization.data(withJSONObject: body))
        return (answer.status, answer.json)
    }

    /// The whole way the app goes: store, client, session, demo.
    func testTheDemoStoreListsTheSamples() async {
        let store = SecretStore.demo()
        await store.refresh()
        XCTAssertEqual(store.loading, .loaded)
        XCTAssertEqual(store.secrets, Secret.samples.sorted { $0.name < $1.name })
    }

    func testRevealShowsAnInventedValue() async {
        let store = SecretStore.demo()
        await store.refresh()
        store.selectedName = "infra/git-api-token"
        await store.reveal()
        XCTAssertEqual(store.revealed?.value, "demo value of infra/git-api-token v1")
        XCTAssertNil(store.problem)
    }

    /// A name of its own, because the demo behind the session is shared.
    func testAWriteIsConfirmedByReadingItBack() async {
        let store = SecretStore.demo()
        await store.refresh()
        let created = await store.createSecret(name: "test/demo-write", value: "one", activate: true)
        XCTAssertTrue(created)
        XCTAssertEqual(store.selected?.versions, [1])
        let deleted = await store.deleteSecret(name: "test/demo-write")
        XCTAssertTrue(deleted)
        XCTAssertFalse(store.existingNames.contains("test/demo-write"))
    }

    /// Any host and any scheme ends in the demo, so it cannot reach a server.
    func testEveryRequestOfTheSessionStaysInTheProcess() async throws {
        for address in ["https://setec.example.ts.net/api/list", "http://127.0.0.1:1/api/list"] {
            var request = try URLRequest(url: XCTUnwrap(URL(string: address)))
            request.httpMethod = "POST"
            let (data, response) = try await DemoServer.session().data(for: request)
            XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
            XCTAssertTrue(String(bytes: data, encoding: .utf8)?.contains("standalone-token") ?? false)
        }
    }

    func testPutAppendsAndActivateSwitches() throws {
        let server = DemoServer()
        let name = "ops/grafana-admin"
        let value = Data("new".utf8).base64EncodedString()
        XCTAssertEqual(try call(server, "/api/put", ["Name": name, "Value": value]).1 as? Int, 2)
        XCTAssertEqual(try (call(server, "/api/get", ["Name": name]).1 as? [String: Any])?["Version"] as? Int, 1)
        XCTAssertEqual(try call(server, "/api/activate", ["Name": name, "Version": 2]).0, 200)
        XCTAssertEqual(try (call(server, "/api/get", ["Name": name]).1 as? [String: Any])?["Value"] as? String, value)
    }

    func testTheActiveVersionCannotBeDeleted() throws {
        let server = DemoServer()
        let name = "infra/git-api-token"
        XCTAssertEqual(try call(server, "/api/delete-version", ["Name": name, "Version": 1]).0, 400)
        XCTAssertEqual(try call(server, "/api/delete-version", ["Name": name, "Version": 2]).0, 200)
        XCTAssertEqual(try call(server, "/api/get", ["Name": name, "Version": 2]).0, 404)
    }

    func testOnlyTheFlagStartsTheDemo() {
        XCTAssertNil(DemoLaunch(arguments: ["app"]))
        XCTAssertNil(DemoLaunch(arguments: ["app", "--show", "standalone-token"]))
        XCTAssertNil(DemoLaunch(arguments: ["app", "--demo"])?.show)
        XCTAssertEqual(DemoLaunch(arguments: ["app", "--demo", "--show", "a/b"])?.show, "a/b")
        XCTAssertNotNil(DemoLaunch(arguments: ["app", "--demo", "--show"]))
    }

    func testTheDemoFlagsNameAScreen() throws {
        let plain = try XCTUnwrap(DemoLaunch(arguments: ["app", "--demo"]))
        XCTAssertFalse(plain.reveal || plain.locked || plain.unconfigured)
        XCTAssertNil(plain.open)
        let demo = try XCTUnwrap(DemoLaunch(arguments: ["app", "--demo", "--open", "settings", "--reveal", "--locked"]))
        XCTAssertEqual(demo.open, "settings")
        XCTAssertTrue(demo.reveal && demo.locked)
    }

    /// A value that arrives after its screen was left is not kept.
    func testAValueOfADeselectedSecretIsDropped() async {
        let store = SecretStore.demo()
        await store.refresh()
        store.selectedName = "infra/git-api-token"
        let reveal = Task { await store.reveal() }
        while !store.isFetchingValue {
            await Task.yield()
        }
        store.selectedName = nil
        await reveal.value
        XCTAssertNil(store.revealed)
        XCTAssertNil(store.hidesAt)
    }

    func testTheCountdownsFollowTheLifetimes() async throws {
        let store = SecretStore.demo()
        await store.refresh()
        store.selectedName = "infra/git-api-token"
        await store.reveal()
        XCTAssertEqual(try XCTUnwrap(store.hidesAt).timeIntervalSinceNow, 20, accuracy: 2)
        store.hide()
        XCTAssertNil(store.hidesAt)
        await store.copyActiveValue()
        XCTAssertEqual(try XCTUnwrap(store.pasteboardClearsAt).timeIntervalSinceNow, 45, accuracy: 2)
    }

    func testActivatingAnotherVersionHidesTheRevealedValue() async {
        let store = SecretStore.demo()
        await store.refresh()
        store.selectedName = "ops/grafana-admin"
        await store.reveal()
        await store.refresh()
        XCTAssertNotNil(store.revealed, "a reload alone keeps it")
        let created = await store.createVersion(name: "ops/grafana-admin", value: "next", activate: true)
        XCTAssertTrue(created)
        XCTAssertNil(store.revealed)
    }

    func testARevealedValueHidesByItself() async {
        let store = SecretStore.demo()
        await store.refresh()
        store.selectedName = "infra/git-api-token"
        store.revealLifetime = .milliseconds(200)
        await store.reveal()
        XCTAssertNotNil(store.revealed)
        await wait { store.revealed == nil }
        XCTAssertNil(store.revealed)
        XCTAssertNil(store.hidesAt)
    }

    func testACopiedValueLeavesThePasteboardByItself() async {
        let store = SecretStore.demo()
        await store.refresh()
        store.selectedName = "infra/git-api-token"
        store.pasteboardLifetime = .milliseconds(200)
        await store.copyActiveValue()
        XCTAssertEqual(
            NSPasteboard.general.string(forType: .string),
            DemoServer.sampleValue(name: "infra/git-api-token", version: 1)
        )
        await wait { store.pasteboardClearsAt == nil }
        XCTAssertNil(NSPasteboard.general.string(forType: .string))
    }

    /// Up to five seconds, for a runner under load.
    private func wait(until isDone: () -> Bool) async {
        for _ in 0 ..< 100 where !isDone() {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    func testAnAnswerOfAForgottenServerIsDropped() async {
        let store = SecretStore.demo()
        let refresh = Task { await store.refresh() }
        while store.loading != .loading {
            await Task.yield()
        }
        store.forgetServer()
        await refresh.value
        XCTAssertEqual(store.loading, .unconfigured)
        XCTAssertTrue(store.secrets.isEmpty)
    }
}
