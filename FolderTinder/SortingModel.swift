import Foundation
import Observation

/// The stack of items in one folder and the user's choices on it (S-2).
@MainActor @Observable
final class SortingModel {
    let folder: URL
    private(set) var items: [URL] = []
    private(set) var index = 0
    private(set) var kept = 0
    private(set) var deleted = 0
    /// An inline error for the last choice (req 7); cleared by the next choice.
    var error: String?

    /// Where each trashed item went, so undo can bring it back (req 10).
    private var trashed: [URL: URL] = [:]

    /// True when the folder was opened past items decided in an earlier session (req 16).
    private(set) var resumed = false

    init(folder: URL) {
        self.folder = folder
        items = Self.load(folder)
        // Resume after the last item decided, by name (D-9).
        if let last = History.lastDecided(in: folder) {
            index = items.firstIndex {
                $0.lastPathComponent.localizedCaseInsensitiveCompare(last) == .orderedDescending
            } ?? items.count
            resumed = index > 0
        }
    }

    /// Records the last item decided, or clears the line when back at the first item.
    private func saveHistory() {
        History.set(index > 0 ? items[index - 1].lastPathComponent : nil, for: folder)
    }

    var current: URL? { index < items.count ? items[index] : nil }
    var isDone: Bool { index >= items.count }

    /// Every item directly in the folder, files and subfolders alike, hidden ones skipped (req 5, D-2).
    static func load(_ folder: URL) -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        return urls.sorted {
            $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending
        }
    }

    // MARK: Choices. Each returns the undo for itself, or nil when nothing happened.

    func keep() -> (() -> Void)? {
        guard current != nil else { return nil }
        error = nil
        kept += 1
        index += 1
        saveHistory()
        return { [weak self] in self?.unkeep() }
    }

    /// Moves the current item to the Trash. On failure shows the error and skips the item.
    func delete() -> (() -> Void)? {
        guard let url = current else { return nil }
        error = nil
        do {
            var result: NSURL?
            try FileManager.default.trashItem(at: url, resultingItemURL: &result)
            if let result { trashed[url] = result as URL }
            deleted += 1
            index += 1
            saveHistory()
            return { [weak self] in self?.undelete(url) }
        } catch {
            self.error = error.localizedDescription
            index += 1
            saveHistory()
            return nil
        }
    }

    private func unkeep() {
        guard index > 0 else { return }
        error = nil
        index -= 1
        kept -= 1
        saveHistory()
    }

    /// Puts a trashed item back where it was and shows it again.
    private func undelete(_ original: URL) {
        guard index > 0 else { return }
        error = nil
        if let inTrash = trashed[original] {
            do {
                try FileManager.default.moveItem(at: inTrash, to: original)
                trashed[original] = nil
            } catch {
                self.error = "Couldn't put \u{201C}\(original.lastPathComponent)\u{201D} back: \(error.localizedDescription)"
                return
            }
        }
        index -= 1
        deleted -= 1
        saveHistory()
    }
}
