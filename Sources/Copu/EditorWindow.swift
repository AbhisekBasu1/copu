import AppKit
import SwiftUI

final class EditorWindowController: NSObject {
    private let store: SnippetStore
    private var window: NSWindow?

    init(store: SnippetStore) {
        self.store = store
    }

    func show() {
        if window == nil {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 620, height: 420),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            w.title = "Copu Snippets"
            w.isReleasedWhenClosed = false
            w.contentMinSize = NSSize(width: 520, height: 320)
            w.contentViewController = NSHostingController(rootView: EditorView(store: store))
            w.setFrameAutosaveName("CopuEditor")
            w.center()
            window = w
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

struct EditorView: View {
    @ObservedObject var store: SnippetStore
    @State private var selection: Snippet.ID?

    var body: some View {
        HSplitView {
            sidebar
                .frame(minWidth: 170, idealWidth: 195, maxWidth: 280)
            detail
                .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            if selection == nil { selection = store.snippets.first?.id }
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                ForEach(store.snippets) { snippet in
                    Text(snippet.displayTitle)
                        .lineLimit(1)
                        .tag(snippet.id)
                }
                .onMove { store.snippets.move(fromOffsets: $0, toOffset: $1) }
            }
            .onDeleteCommand(perform: removeSelected)
            Divider()
            HStack(spacing: 2) {
                Button(action: addSnippet) {
                    Image(systemName: "plus")
                        .frame(width: 22, height: 20)
                }
                .help("Add snippet")
                Button(action: removeSelected) {
                    Image(systemName: "minus")
                        .frame(width: 22, height: 20)
                }
                .disabled(selection == nil)
                .help("Remove snippet")
                Spacer()
            }
            .buttonStyle(.borderless)
            .padding(4)
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let sel = selection, let idx = store.snippets.firstIndex(where: { $0.id == sel }) {
            VStack(spacing: 10) {
                TextField("Title", text: $store.snippets[idx].title)
                    .textFieldStyle(.roundedBorder)
                TextEditor(text: $store.snippets[idx].text)
                    .font(.system(size: 13, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(.quaternary, lineWidth: 1)
                    )
            }
            .padding(12)
        } else {
            ContentUnavailableView(
                "No Snippet Selected",
                systemImage: "square.on.square",
                description: Text("Select a snippet on the left, or add one with the + button.")
            )
        }
    }

    private func addSnippet() {
        let snippet = Snippet(title: "", text: "")
        store.snippets.append(snippet)
        selection = snippet.id
    }

    private func removeSelected() {
        guard let sel = selection, let idx = store.snippets.firstIndex(where: { $0.id == sel }) else { return }
        store.snippets.remove(at: idx)
        if store.snippets.indices.contains(idx) {
            selection = store.snippets[idx].id
        } else {
            selection = store.snippets.last?.id
        }
    }
}
