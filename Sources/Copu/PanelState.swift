import Foundation
import Combine

/// UI state shared between the panel's SwiftUI view and its AppKit controller,
/// so keyboard handling (controller) and rendering (view) agree on the query,
/// the filtered results, and the selection.
final class PanelState: ObservableObject {
    @Published var query = "" {
        didSet { if query != oldValue { selectedIndex = 0 } }
    }
    @Published var selectedIndex = 0
    @Published var copiedID: Snippet.ID?
    @Published var generation = 0  // bumped on each show; the view refocuses search on change

    private let store: SnippetStore

    init(store: SnippetStore) {
        self.store = store
    }

    var results: [Snippet] { results(for: query) }

    /// Rank: title prefix match, then title contains, then content contains —
    /// stable within each tier so manual snippet order still matters.
    func results(for rawQuery: String) -> [Snippet] {
        let q = rawQuery.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return store.snippets }
        return store.snippets.enumerated()
            .compactMap { index, snippet -> (Int, Int, Snippet)? in
                let title = snippet.displayTitle.lowercased()
                if title.hasPrefix(q) { return (0, index, snippet) }
                if title.contains(q) { return (1, index, snippet) }
                if snippet.text.lowercased().contains(q) { return (2, index, snippet) }
                return nil
            }
            .sorted { ($0.0, $0.1) < ($1.0, $1.1) }
            .map { $0.2 }
    }

    func prepareForShow() {
        query = ""
        selectedIndex = 0
        copiedID = nil
        generation += 1
    }

    func moveSelection(_ delta: Int) {
        let count = results.count
        guard count > 0 else { return }
        selectedIndex = min(max(selectedIndex + delta, 0), count - 1)
    }
}
