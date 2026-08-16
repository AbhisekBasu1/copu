import Foundation
import Combine

struct Snippet: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var text: String
}

extension Snippet {
    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        let firstLine = text.split(separator: "\n", omittingEmptySubsequences: true)
            .first.map(String.init) ?? ""
        return firstLine.isEmpty ? "Untitled" : firstLine
    }

    var preview: String {
        text.replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespaces)
    }
}

final class SnippetStore: ObservableObject {
    @Published var snippets: [Snippet] = []
    private(set) var wasFirstRun = false
    private(set) var recoveryBackupURL: URL?

    private var saveCancellable: AnyCancellable?
    private let url: URL
    private let fileManager: FileManager

    init(storageURL: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        self.url = storageURL ?? fileManager
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Copu", isDirectory: true)
            .appendingPathComponent("snippets.json")

        prepareStorageDirectory()
        load()
        saveCancellable = $snippets
            .dropFirst()
            .debounce(for: .milliseconds(400), scheduler: RunLoop.main)
            .sink { [weak self] in self?.save($0) }
    }

    func saveNow() { save(snippets) }

    private func prepareStorageDirectory() {
        let directory = url.deletingLastPathComponent()
        do {
            try fileManager.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        } catch {
            NSLog("Copu: could not secure the snippets directory: \(error)")
        }
    }

    private func load() {
        guard fileManager.fileExists(atPath: url.path) else {
            wasFirstRun = true
            snippets = Self.starterSnippets
            save(snippets)
            return
        }

        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode([Snippet].self, from: data)
            snippets = decoded
        } catch {
            recoverCorruptStore(after: error)
        }
    }

    private func recoverCorruptStore(after error: Error) {
        let stamp = Int(Date().timeIntervalSince1970)
        let suffix = UUID().uuidString.prefix(8)
        let backup = url.deletingLastPathComponent()
            .appendingPathComponent("snippets.corrupt-\(stamp)-\(suffix).json")

        do {
            try fileManager.copyItem(at: url, to: backup)
            try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backup.path)
            recoveryBackupURL = backup
            snippets = Self.starterSnippets
            save(snippets)
            NSLog("Copu: unreadable snippets were preserved at \(backup.path): \(error)")
        } catch let backupError {
            // Do not overwrite the only copy when a backup cannot be made.
            snippets = []
            NSLog("Copu: snippets could not be loaded or backed up; original left untouched: \(backupError)")
        }
    }

    @discardableResult
    private func save(_ value: [Snippet]) -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(value)
            try data.write(to: url, options: .atomic)
            try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            return true
        } catch {
            NSLog("Copu: could not save snippets: \(error)")
            return false
        }
    }

    private static let starterSnippets: [Snippet] = [
        Snippet(title: "Email sign-off", text: "Best,\nYour Name"),
        Snippet(title: "Shrug", text: #"¯\_(ツ)_/¯"#),
        Snippet(
            title: "Welcome to Copu",
            text: "Tap the trackpad with three fingers to open this panel. Click a snippet (or press 1–9) to copy it. Use the slider icon below to edit your snippets."
        ),
    ]
}
