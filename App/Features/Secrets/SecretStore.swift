import Foundation
import Observation

/// The one observable object the window reads. It holds the secret list, the
/// selection and everything derived from them; it fetches a value only when
/// Reveal, Copy or "Start from current" asks for one, and it keeps no value
/// beyond the moment it is shown.
@MainActor
@Observable
final class SecretStore {
    // MARK: - State

    enum Loading: Equatable {
        case idle
        /// No server is configured, so nothing has been asked of one.
        case unconfigured
        case loading
        case loaded
        case failed(String)
    }

    /// A value held in memory for as long as it is on screen. Never encoded,
    /// never logged, never written to disk.
    struct Revealed: Equatable {
        var name: String
        var version: Int
        var value: String
    }

    enum Sheet: Identifiable, Equatable {
        case newSecret
        case newVersion(String)
        /// A new version that starts from the active value; the iPhone's.
        case editValue(String)
        case deleteSecret(String)
        case deleteVersion(String, Int)
        case copySecret(String)
        case moveSecret(String)

        var id: String {
            switch self {
            case .newSecret: "new"
            case let .newVersion(name): "version:\(name)"
            case let .editValue(name): "edit:\(name)"
            case let .copySecret(name): "copy:\(name)"
            case let .moveSecret(name): "move:\(name)"
            case let .deleteSecret(name): "delete:\(name)"
            case let .deleteVersion(name, version): "delete-version:\(name):v\(version)"
            }
        }
    }

    private(set) var secrets: [Secret] = []
    private(set) var loading: Loading = .idle
    private(set) var lastSynced: Date?
    private(set) var identity: TailnetIdentity?

    var scope: Scope = .all {
        didSet {
            if scope != oldValue {
                scopeChanged()
            }
        }
    }

    var query = ""
    var sort: SecretSort = .nameAscending
    var selectedName: String? {
        didSet {
            if selectedName != oldValue {
                selectionChanged()
            }
        }
    }

    private(set) var revealed: Revealed?
    private(set) var isFetchingValue = false
    private(set) var copyConfirmed = false
    /// When the revealed value hides and when the copied one leaves the
    /// pasteboard. The iPhone counts both down.
    private(set) var hidesAt: Date?
    private(set) var pasteboardClearsAt: Date?
    private(set) var busy: String?

    /// The left half of the detail status bar: the last call this window made.
    private(set) var lastCall = "No request yet"
    /// The error strip above the columns. The design carries no error state;
    /// this is the placeholder flagged for design review (`ROADMAP.md`).
    private(set) var problem: String?

    var sheet: Sheet?

    private(set) var server: URL?
    private var client: SetecClient?
    private var hideTask: Task<Void, Never>?
    private var copyTask: Task<Void, Never>?
    private var pasteboardTask: Task<Void, Never>?

    /// How long a revealed value stays on screen and a copied one on the
    /// pasteboard. Variables only so that a test need not wait that long.
    var revealLifetime: Duration = .seconds(20)
    var pasteboardLifetime = SecretPasteboard.lifetime
    /// How long the Copy button reads "Copied".
    static let copyConfirmation: Duration = .milliseconds(1800)

    // MARK: - Lifecycle

    init(server: URL? = ServerSetting.resolve(), session: URLSession = .shared) {
        self.server = server
        client = server.map { SetecClient(server: $0, session: session) }
        loading = server == nil ? .unconfigured : .idle
    }

    /// Raised when a call is made while no server is configured. The UI keeps
    /// that state out of reach, so this is the guard behind it rather than a
    /// message anyone is expected to read.
    struct NoServer: LocalizedError {
        var errorDescription: String? {
            "No setec server is configured."
        }
    }

    /// Every request goes through here, so an app without a server reports one
    /// state instead of ten different failures.
    private func connected() throws -> SetecClient {
        guard let client else { throw NoServer() }
        return client
    }

    /// A store with a fixed list and no network, for previews and tests.
    static func preview(_ secrets: [Secret] = Secret.samples) -> SecretStore {
        let store = SecretStore(server: URL(string: ServerSetting.example)!)
        store.adopt(secrets)
        store.loading = .loaded
        store.lastSynced = .now
        store.identity = TailnetIdentity(loginName: "you@example.com", nodeName: "mac.example.ts.net")
        return store
    }

    /// Points the client at a different server and reloads. The Settings field
    /// writes through here, so a server change does not need a relaunch.
    func use(server url: URL) {
        guard url != server else { return }
        server = url
        client = SetecClient(server: url, session: client?.session ?? .shared)
        secrets = []
        selectedName = nil
        loading = .idle
        Task { await refresh() }
    }

    /// Drops the configured server. The Settings window calls this when the
    /// field is cleared, and there is nothing to fall back to.
    func forgetServer() {
        server = nil
        client = nil
        secrets = []
        selectedName = nil
        loading = .unconfigured
    }

    func loadIdentity() async {
        identity = await TailnetIdentity.current()
    }

    // MARK: - Reading

    func refresh() async {
        if case .loading = loading {
            return
        }
        guard client != nil else {
            loading = .unconfigured
            return
        }
        loading = .loading
        lastCall = "POST /api/list"
        let asked = server
        do {
            let infos = try await connected().list()
            // An answer of a server that was replaced meanwhile is not this one's list.
            guard server == asked else { return }
            adopt(infos.map(Secret.init))
            loading = .loaded
            lastSynced = .now
            problem = nil
            Log.app.notice("list returned \(infos.count) secrets")
        } catch {
            guard server == asked else { return }
            loading = .failed(message(for: error))
            Log.app.error("list failed: \(String(describing: error), privacy: .public)")
        }
    }

    private func adopt(_ list: [Secret]) {
        secrets = list.sorted { $0.name < $1.name }
        if let selectedName, !secrets.contains(where: { $0.name == selectedName }) {
            self.selectedName = nil
        }
        // Copy fetches the active version, so the value on screen is that one.
        if let revealed, secrets.first(where: { $0.name == revealed.name })?.activeVersion != revealed.version {
            hide()
        }
    }

    // MARK: - Reveal and copy

    /// Fetches the active value and shows it. The value is not fetched to
    /// render a row, only here and in `copyActiveValue`.
    func reveal() async {
        guard let secret = selected, revealed == nil, !isFetchingValue else { return }
        isFetchingValue = true
        defer { isFetchingValue = false }
        lastCall = "POST /api/get {\"Name\":\"\(secret.name)\"}"
        do {
            let value = try await connected().get(name: secret.name)
            // The selection moved on while the value was on its way.
            guard selectedName == secret.name else { return }
            revealed = Revealed(name: secret.name, version: value.version, value: value.value)
            problem = nil
            scheduleHide()
        } catch {
            problem = message(for: error)
        }
    }

    func hide() {
        hideTask?.cancel()
        hideTask = nil
        hidesAt = nil
        revealed = nil
    }

    private func scheduleHide() {
        hideTask?.cancel()
        hidesAt = Date.now + revealLifetime / .seconds(1)
        hideTask = Task { [weak self, revealLifetime] in
            try? await Task.sleep(for: revealLifetime)
            guard !Task.isCancelled else { return }
            self?.hidesAt = nil
            self?.revealed = nil
        }
    }

    func copyActiveValue() async {
        guard let secret = selected, !isFetchingValue else { return }
        isFetchingValue = true
        defer { isFetchingValue = false }
        lastCall = "POST /api/get {\"Name\":\"\(secret.name)\"}"
        do {
            let value = try await connected().get(name: secret.name)
            let change = SecretPasteboard.copy(value.value)
            problem = nil
            confirmCopy()
            schedulePasteboardClear(change)
            Log.app.notice("copied a value to the pasteboard")
        } catch {
            problem = message(for: error)
        }
    }

    /// Loads the active value so the New version sheet can start from it.
    func currentValue() async -> String? {
        guard let secret = selected else { return nil }
        lastCall = "POST /api/get {\"Name\":\"\(secret.name)\"}"
        do {
            return try await connected().get(name: secret.name).value
        } catch {
            problem = message(for: error)
            return nil
        }
    }

    private func confirmCopy() {
        copyConfirmed = true
        copyTask?.cancel()
        copyTask = Task { [weak self] in
            try? await Task.sleep(for: SecretStore.copyConfirmation)
            guard !Task.isCancelled else { return }
            self?.copyConfirmed = false
        }
    }

    private func schedulePasteboardClear(_ change: Int) {
        pasteboardTask?.cancel()
        pasteboardClearsAt = Date.now + pasteboardLifetime / .seconds(1)
        pasteboardTask = Task { [weak self, pasteboardLifetime] in
            try? await Task.sleep(for: pasteboardLifetime)
            guard !Task.isCancelled else { return }
            self?.pasteboardClearsAt = nil
            SecretPasteboard.clear(ifChangeCountIs: change)
        }
    }

    // MARK: - Writing

    /// `put` appends a version; `activate` makes it the one consumers fetch.
    /// The two are separate calls, which is what the sheet's API preview says.
    func createSecret(name: String, value: String, activate: Bool) async -> Bool {
        await write(describing: activate ? "POST /api/put → POST /api/activate" : "POST /api/put") {
            let version = try await self.connected().put(name: name, value: value)
            if activate {
                try await self.connected().activate(name: name, version: version)
            }
            await self.refresh()
            self.selectedName = name
        }
    }

    func createVersion(name: String, value: String, activate: Bool) async -> Bool {
        await createSecret(name: name, value: value, activate: activate)
    }

    func activate(name: String, version: Int) async -> Bool {
        await write(describing: "POST /api/activate {\"Name\":\"\(name)\",\"Version\":\(version)}") {
            try await self.connected().activate(name: name, version: version)
            await self.refresh()
        }
    }

    /// A deletion is confirmed by re-reading the list, never by the status
    /// code alone. A store that answers 200 and keeps the secret would
    /// otherwise close the sheet and report success while the name is still
    /// there. The same shape bit the fleet's backup tooling on 2026-09-18:
    /// `pvesm free` exits 0 when PBS refuses the deletion, and the loop
    /// reported "forgotten: 21, failed: 0" with two still present.
    func deleteSecret(name: String) async -> Bool {
        await write(describing: "POST /api/delete {\"Name\":\"\(name)\"}") {
            try await self.connected().delete(name: name)
            if self.selectedName == name {
                self.selectedName = nil
            }
            await self.refresh()
            guard !self.secrets.contains(where: { $0.name == name }) else {
                throw Unconfirmed.secret(name)
            }
        }
    }

    func deleteVersion(name: String, version: Int) async -> Bool {
        await write(describing: "POST /api/delete-version {\"Name\":\"\(name)\",\"Version\":\(version)}") {
            try await self.connected().deleteVersion(name: name, version: version)
            await self.refresh()
            let stillThere = self.secrets.first { $0.name == name }?.versions.contains(version) ?? false
            guard !stillThere else {
                throw Unconfirmed.version(name, version)
            }
        }
    }

    /// Copies the active value of `name` to a new name, and with
    /// `removingSource` deletes `name` afterwards. The API has no copy or
    /// rename call, so this is `get`, `put`, `activate`, a second `get` that
    /// reads the copy back, and for a move `delete`. Only the active value is
    /// carried over: the target starts with one version.
    ///
    /// The source is deleted only after the copy has read back with the same
    /// value as the active version, because a move whose copy did not land
    /// would otherwise destroy the only remaining value. The value lives in
    /// this function's locals and nowhere else.
    func copySecret(name: String, to target: String, removingSource: Bool) async -> Bool {
        var call = "POST /api/get → /api/put → /api/activate → /api/get {\"Name\":\"\(target)\"}"
        if removingSource {
            call += " → /api/delete {\"Name\":\"\(name)\"}"
        }
        return await write(describing: call) {
            // `put` on an existing name appends a version and the `activate`
            // after it would replace what that secret's consumers read. The
            // sheet refuses such a name; this is the guard behind it.
            guard target != name, !self.existingNames.contains(target) else {
                throw TransferRefused.targetExists(target)
            }
            let client = try self.connected()
            let source = try await client.get(name: name)
            let version = try await client.put(name: target, value: source.value)
            try await client.activate(name: target, version: version)
            let copy = try await client.get(name: target)
            guard copy.value == source.value, copy.version == version else {
                await self.refresh()
                throw Unconfirmed.copy(name, target)
            }
            if removingSource {
                do {
                    try await client.delete(name: name)
                } catch {
                    await self.refresh()
                    self.selectedName = target
                    throw Unconfirmed.sourceKept(name, target, self.message(for: error))
                }
            }
            await self.refresh()
            self.selectedName = target
            if removingSource, self.secrets.contains(where: { $0.name == name }) {
                throw Unconfirmed.sourceKept(name, target, nil)
            }
        }
    }

    enum TransferRefused: LocalizedError {
        case targetExists(String)

        var errorDescription: String? {
            switch self {
            case let .targetExists(name):
                "\(name) already exists. Nothing was copied."
            }
        }
    }

    /// The server accepted the call and the list still shows what it was asked
    /// to remove, or a copy does not read back as what was written.
    enum Unconfirmed: LocalizedError {
        case secret(String)
        case version(String, Int)
        case copy(String, String)
        /// The copy landed; the source is still there. The reason is the
        /// failed call's message, or nil when the delete was accepted and the
        /// list still shows the name.
        case sourceKept(String, String, String?)

        var errorDescription: String? {
            switch self {
            case let .secret(name):
                "The server accepted the delete, but \(name) is still in the list. Nothing was removed."
            case let .version(name, version):
                "The server accepted the delete, but v\(version) of \(name) is still in the list."
            case let .copy(source, target):
                "\(target) does not read back as the active value of \(source). \(source) was not deleted."
            case let .sourceKept(source, target, reason):
                "\(target) holds the copy, but \(source) is still there"
                    + (reason.map { ": \($0)" } ?? ". The server accepted the delete and the list still shows it.")
            }
        }
    }

    private func write(describing call: String, _ body: () async throws -> Void) async -> Bool {
        busy = call
        lastCall = call
        defer { busy = nil }
        do {
            try await body()
            // The body reloads the list, which sets `lastCall` to that reload.
            // The status bar names what the user asked for, so the write is
            // restored as the last call.
            lastCall = call
            problem = nil
            return true
        } catch {
            problem = message(for: error)
            Log.app.error("\(call, privacy: .public) failed")
            return false
        }
    }

    // MARK: - Transitions

    func dismissProblem() {
        problem = nil
    }

    private func selectionChanged() {
        hide()
        copyTask?.cancel()
        copyConfirmed = false
        lastCall = selectedName.map { "Selected \($0)" } ?? "No request yet"
    }

    private func scopeChanged() {
        query = ""
    }

    private func message(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }

    // MARK: - Debug endpoint

    /// What `make eval CMD=state` returns. Names and version numbers only —
    /// no value ever reaches this dictionary.
    func snapshot() -> [String: Any] {
        [
            "server": server?.absoluteString ?? NSNull(),
            "count": secrets.count,
            "visible": visible.count,
            "scope": scope.title,
            "query": query,
            "selected": selectedName ?? NSNull(),
            "revealed": revealed != nil,
            "loading": String(describing: loading),
            "identity": identity?.loginName ?? NSNull(),
            "lastCall": lastCall,
            "problem": problem ?? NSNull(),
            "sort": sort.rawValue,
            "sheet": sheet?.id ?? NSNull(),
        ]
    }
}

extension Secret {
    /// Shapes the previews and the UI tests render: a group with several
    /// versions, one with a newer inactive version, one without a rollback,
    /// and an ungrouped name.
    static let samples: [Secret] = [
        Secret(name: "apps/photos/api-key", versions: [1, 2, 3], activeVersion: 3),
        Secret(name: "apps/photos/db-password", versions: [1], activeVersion: 1),
        Secret(name: "infra/git-api-token", versions: [1, 2], activeVersion: 1),
        Secret(name: "infra/host-api-token", versions: [1, 2, 3], activeVersion: 3),
        Secret(name: "ops/grafana-admin", versions: [1], activeVersion: 1),
        Secret(name: "standalone-token", versions: [1, 2], activeVersion: 2),
    ]
}
