import Foundation
import Observation

/// The value being entered for a new version. An edit starts from the active
/// one, which is fetched while the editor is already open.
@MainActor
@Observable
final class PhoneValueDraft {
    let isEdit: Bool
    var value = ""
    /// The active value, once it was fetched.
    private(set) var current: String?
    private(set) var isLoading = false

    init(isEdit: Bool) {
        self.isEdit = isEdit
    }

    /// Saving the value an edit started from would add a duplicate.
    var canSave: Bool {
        !isLoading && !value.isEmpty && !(isEdit && value == current)
    }

    var hasInput: Bool {
        isEdit ? value != (current ?? "") : !value.isEmpty
    }

    func fetchCurrent(_ fetch: @MainActor () async -> String?) async -> String? {
        let active = await fetch()
        // A failed fetch does not take back what an earlier one brought.
        current = active ?? current
        return active
    }

    func startEdit(_ fetch: @MainActor () async -> String?) async {
        guard isEdit, current == nil, value.isEmpty else { return }
        isLoading = true
        let active = await fetchCurrent(fetch)
        // What was typed meanwhile is newer.
        if value.isEmpty, let active {
            value = active
        }
        isLoading = false
    }
}
