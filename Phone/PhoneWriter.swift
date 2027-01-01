import Foundation

/// What the writing screens allow and do, apart from how they look. Every
/// write answers whether it is done; a sheet closes on that answer alone.
@MainActor
struct PhoneWriter {
    let store: SecretStore
    let lock: AppLock

    /// The active version is what clients read: it can be neither deleted nor
    /// activated again.
    static func offersChange(of version: Int, in secret: Secret) -> Bool {
        version != secret.activeVersion
    }

    func accepts(newName name: String) -> Bool {
        SecretName.verdict(for: name, existing: store.existingNames).isAcceptable
    }

    func canCreate(name: String, value: String) -> Bool {
        accepts(newName: name) && !value.isEmpty
    }

    /// Saving the value an edit started from would add a duplicate.
    static func canSave(edited value: String, from current: String?) -> Bool {
        !value.isEmpty && value != current
    }

    /// The name the secret got, or nil when it was not created.
    func create(name: String, value: String, activates: Bool) async -> String? {
        let target = SecretName.normalize(name)
        return await store.createSecret(name: target, value: value, activate: activates) ? target : nil
    }

    /// The new name, or nil when nothing was transferred. A move deletes the
    /// old name, so it asks for Face ID first.
    func transfer(_ name: String, to newName: String, removesSource: Bool) async -> String? {
        let target = SecretName.normalize(newName)
        if removesSource {
            guard await lock.confirm("Move \(name) to \(target)") else { return nil }
        }
        if await store.copySecret(name: name, to: target, removingSource: removesSource) {
            return target
        }
        // A move whose deletion failed leaves the store on the copy, while the
        // screen behind the sheet still shows the source.
        if store.existingNames.contains(name) {
            store.selectedName = name
        }
        return nil
    }

    func delete(_ name: String) async -> Bool {
        guard await lock.confirm("Delete \(name)") else { return false }
        if await store.deleteSecret(name: name) {
            return true
        }
        // The store let go of the secret, and its screen still shows it.
        store.selectedName = name
        return false
    }
}
