import SwiftUI

enum PanelLayout {
    static let width: CGFloat = 304
    static let rowHeight: CGFloat = 46
    static let maxVisibleRows = 8
    static let searchHeight: CGFloat = 38
    static let footerHeight: CGFloat = 34
    static let listPadding: CGFloat = 6
    static let emptyHeight: CGFloat = 128
    static let noMatchHeight: CGFloat = 46

    static func height(storeEmpty: Bool, resultCount: Int) -> CGFloat {
        if storeEmpty { return emptyHeight + 1 + footerHeight }
        let content: CGFloat
        if resultCount == 0 {
            content = noMatchHeight
        } else {
            content = CGFloat(min(resultCount, maxVisibleRows)) * rowHeight + listPadding * 2
        }
        return searchHeight + 1 + content + 1 + footerHeight
    }
}

struct PanelView: View {
    @ObservedObject var store: SnippetStore
    @ObservedObject var state: PanelState
    var onCopy: (Snippet) -> Void
    var onEdit: () -> Void

    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if store.snippets.isEmpty {
                emptyState
            } else {
                searchBar
                Divider()
                resultsList
            }
            Divider()
            footer
        }
        .frame(width: PanelLayout.width)
        .onAppear { focusSearch() }
        .onChange(of: state.generation) { focusSearch() }
    }

    private func focusSearch() {
        DispatchQueue.main.async { searchFocused = true }
    }

    private var searchBar: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.tertiary)
            TextField("Search snippets…", text: $state.query)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($searchFocused)
            if !state.query.isEmpty {
                Button {
                    state.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help("Clear search (Esc)")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: PanelLayout.searchHeight)
    }

    @ViewBuilder
    private var resultsList: some View {
        let results = state.results
        if results.isEmpty {
            Text("No matches")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .frame(height: PanelLayout.noMatchHeight)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(results.enumerated()), id: \.element.id) { index, snippet in
                            SnippetRow(
                                index: index,
                                snippet: snippet,
                                copied: state.copiedID == snippet.id,
                                selected: state.selectedIndex == index
                            ) {
                                onCopy(snippet)
                            }
                            .id(snippet.id)
                            .onHover { if $0 { state.selectedIndex = index } }
                        }
                    }
                    .padding(.horizontal, PanelLayout.listPadding)
                    .padding(.vertical, PanelLayout.listPadding)
                }
                .frame(
                    height: CGFloat(min(results.count, PanelLayout.maxVisibleRows)) * PanelLayout.rowHeight
                        + PanelLayout.listPadding * 2
                )
                .onChange(of: state.selectedIndex) {
                    if results.indices.contains(state.selectedIndex) {
                        proxy.scrollTo(results[state.selectedIndex].id)
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 22))
                .foregroundStyle(.tertiary)
            Text("No snippets yet")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            Button("Add a snippet…", action: onEdit)
                .buttonStyle(.link)
                .font(.system(size: 12))
        }
        .frame(maxWidth: .infinity)
        .frame(height: PanelLayout.emptyHeight)
    }

    private var footer: some View {
        HStack {
            Text("Copu")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.tertiary)
            Spacer()
            Button(action: onEdit) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Edit snippets")
        }
        .padding(.horizontal, 12)
        .frame(height: PanelLayout.footerHeight)
    }
}

private struct SnippetRow: View {
    let index: Int
    let snippet: Snippet
    let copied: Bool
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(snippet.displayTitle)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    Text(snippet.preview)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                trailing
            }
            .padding(.horizontal, 10)
            .frame(height: PanelLayout.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(background)
        )
        .animation(.easeOut(duration: 0.10), value: selected)
        .animation(.easeOut(duration: 0.15), value: copied)
    }

    @ViewBuilder
    private var trailing: some View {
        if copied {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.green)
                .transition(.scale.combined(with: .opacity))
        } else if index < 9 {
            Text("⌘\(index + 1)")
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.horizontal, 5)
                .frame(height: 16)
                .background(Capsule().fill(.quaternary.opacity(0.6)))
                .opacity(selected ? 1 : 0.55)
        }
    }

    private var background: AnyShapeStyle {
        if copied { return AnyShapeStyle(Color.green.opacity(0.16)) }
        if selected { return AnyShapeStyle(.quaternary.opacity(0.7)) }
        return AnyShapeStyle(Color.clear)
    }
}
