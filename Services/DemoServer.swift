#if DEBUG
import Foundation

/// A setec server that exists only in this process, for launches with
/// `--demo`. It answers at the `URLSession` boundary, so the demo runs the
/// same client, store and read-back checks as a real server does, and every
/// name and value in it is invented (`Secret.samples`).
///
/// The protocol claims every request of its session, whatever the host, so a
/// demo cannot reach a real server.
final class DemoServer: @unchecked Sendable {
    private struct Entry {
        var versions: [Int: String]
        var active: Int
        /// Numbers are never reused, also after the newest version is deleted.
        var highest: Int
    }

    private let lock = NSLock()
    private var entries: [String: Entry] = [:]

    init(_ secrets: [Secret] = Secret.samples) {
        for secret in secrets {
            entries[secret.name] = Entry(
                versions: Dictionary(uniqueKeysWithValues: secret.versions.map {
                    ($0, Self.sampleValue(name: secret.name, version: $0))
                }),
                active: secret.activeVersion,
                highest: secret.latestVersion
            )
        }
    }

    /// Says that it is invented, so a screenshot cannot be mistaken for a leak.
    static func sampleValue(name: String, version: Int) -> String {
        "demo value of \(name) v\(version)"
    }

    /// The status and JSON body setec would answer one call with.
    func answer(path: String, body: Data) -> (status: Int, json: Any) {
        let missing: (Int, Any) = (404, NSNull())
        let rejected: (Int, Any) = (400, NSNull())
        return lock.withLock {
            if path == "/api/list" {
                return (200, entries.map { describe($0.key, $0.value) })
            }
            guard let request = try? JSONDecoder().decode(DemoRequest.self, from: body), let name = request.name else {
                return rejected
            }
            if path == "/api/put" {
                guard let value = request.value.flatMap({ Data(base64Encoded: $0) }) else { return rejected }
                return (200, put(name, String(bytes: value, encoding: .utf8) ?? ""))
            }
            guard let entry = entries[name], let value = entry.versions[request.version ?? entry.active] else {
                return missing
            }
            switch path {
            case "/api/info":
                return (200, describe(name, entry))
            case "/api/get":
                let version = request.version ?? entry.active
                return (200, ["Value": Data(value.utf8).base64EncodedString(), "Version": version] as [String: Any])
            default:
                return (change(name, entry, version: request.version, path: path), NSNull())
            }
        }
    }

    /// The calls that change an existing entry and answer `null`.
    private func change(_ name: String, _ entry: Entry, version: Int?, path: String) -> Int {
        var entry = entry
        switch (path, version) {
        case ("/api/delete", _):
            entries[name] = nil
            return 200
        case let ("/api/activate", version?):
            entry.active = version
        case let ("/api/delete-version", version?) where version != entry.active:
            entry.versions[version] = nil
        case ("/api/activate", _), ("/api/delete-version", _):
            return 400
        default:
            return 404
        }
        entries[name] = entry
        return 200
    }

    private func put(_ name: String, _ value: String) -> Int {
        guard var entry = entries[name] else {
            entries[name] = Entry(versions: [1: value], active: 1, highest: 1)
            return 1
        }
        if entry.versions[entry.active] == value {
            return entry.active
        }
        entry.highest += 1
        entry.versions[entry.highest] = value
        entries[name] = entry
        return entry.highest
    }

    private func describe(_ name: String, _ entry: Entry) -> [String: Any] {
        ["Name": name, "Versions": entry.versions.keys.sorted(), "ActiveVersion": entry.active]
    }

    // MARK: - Session

    /// A session whose every request ends here. One demo per process.
    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DemoURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    fileprivate static let shared = DemoServer()
}

private struct DemoRequest: Decodable {
    var name: String?
    var value: String?
    var version: Int?

    enum CodingKeys: String, CodingKey {
        case name = "Name"
        case value = "Value"
        case version = "Version"
    }
}

private final class DemoURLProtocol: URLProtocol {
    override static func canInit(with _: URLRequest) -> Bool {
        true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url else { return }
        let (status, json) = DemoServer.shared.answer(path: url.path(), body: request.httpBody ?? streamedBody())
        guard let response = HTTPURLResponse(
            url: url,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        ), let data = try? JSONSerialization.data(withJSONObject: json, options: .fragmentsAllowed)
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    /// `URLSession` moves a body into `httpBodyStream` before a protocol sees it.
    private func streamedBody() -> Data {
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let read = stream.read(&buffer, maxLength: buffer.count)
            guard read > 0 else { return data }
            data.append(buffer, count: read)
        }
    }
}

/// What the launch arguments ask for, which is how `scripts/screenshots`
/// reaches a screen: `--demo`, and with it
/// - `--show <name>`: open that secret
/// - `--reveal`: reveal and copy its value
/// - `--open <screen>`: push `all`, `access` or `settings` on top
/// - `--sheet <sheet>`: open `new`, `version`, `copy` or `move`
/// - `--ask <question>`: ask to `activate` or `delete`
/// - `--locked`: start behind the lock
/// - `--unconfigured`: start without a server
struct DemoLaunch: Equatable {
    var show: String?
    var open: String?
    var sheet: String?
    var ask: String?
    var reveal: Bool
    var locked: Bool
    var unconfigured: Bool

    init?(arguments: [String]) {
        guard arguments.contains("--demo") else { return nil }
        func value(after flag: String) -> String? {
            guard let at = arguments.firstIndex(of: flag), arguments.indices.contains(at + 1) else { return nil }
            return arguments[at + 1]
        }
        show = value(after: "--show")
        open = value(after: "--open")
        sheet = value(after: "--sheet")
        ask = value(after: "--ask")
        reveal = arguments.contains("--reveal")
        locked = arguments.contains("--locked")
        unconfigured = arguments.contains("--unconfigured")
    }
}

extension SecretStore {
    static func demo() -> SecretStore {
        SecretStore(server: URL(string: "https://demo.invalid"), session: DemoServer.session())
    }
}
#endif
