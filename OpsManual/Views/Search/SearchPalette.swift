import SwiftUI
import AppKit

/// Cmd-K. Design Ops Manual, Command palette (Normal): 520 x 420, it keeps its height while
/// you type, rows 12.5 on 46 (a title and a line), the field 16 with 14 around it, corners
/// 12, in the middle of the window both ways. The text cursor is in the field the moment it
/// opens, and Esc closes it (Kika, 2026-12-12: "need to have the text | in the text search
/// field for typing right away ... also esc need to close the search").
struct SearchPalette: View {
    @Bindable var store: DocumentStore
    @Bindable var state: AppState
    @State private var query = ShotMode.current.search ?? ""
    @State private var highlighted: String?
    @FocusState private var focused: Bool

    static let width: CGFloat = 520
    static let height: CGFloat = 420
    static let placeholder = "Search documents"

    private var hits: [SearchHit] { store.search(query) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: OpsTheme.iconSize, weight: .light))
                    .foregroundStyle(OpsTheme.muted)
                    .frame(width: 18)
                TextField(Self.placeholder, text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 16))
                    .foregroundStyle(OpsTheme.ink)
                    .focused($focused)
                    .onSubmit(openHighlighted)
                    .onKeyPress(.downArrow) { move(1); return .handled }
                    .onKeyPress(.upArrow) { move(-1); return .handled }
                    .onKeyPress(.escape) { close(); return .handled }
            }
            .padding(14)
            // Open on the edges: the line stops where the content does.
            Rectangle().fill(OpsTheme.separator).frame(height: 1).padding(.horizontal, 14)
            Group {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    EmptyState(text: "Type to search titles, tags, summaries and text")
                } else if hits.isEmpty {
                    EmptyState(text: "No matches")
                } else {
                    results
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(width: Self.width, height: Self.height)
        .background(OpsTheme.canvas)
        .defaultFocus($focused, true)
        .onAppear {
            focusField()
            if !query.isEmpty { highlighted = hits.first?.id }
        }
        .onExitCommand(perform: close)
        .background(FieldFocuser(placeholder: Self.placeholder))
        .onChange(of: query) { highlighted = hits.first?.id }
    }

    private var results: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(hits) { hit in
                        Button { state.open(docID: hit.id, in: store); close() } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(hit.title).font(OpsTheme.rowTitleFont).foregroundStyle(OpsTheme.text).lineLimit(1)
                                    Spacer()
                                    Text(hit.category).font(OpsTheme.metaFont).foregroundStyle(OpsTheme.faint)
                                }
                                Text(hit.snippet).font(OpsTheme.excerptFont).foregroundStyle(OpsTheme.muted).lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .frame(minHeight: 46)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(highlighted == hit.id ? OpsTheme.selection : .clear))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(hit.id)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .noScrollBars()
            }
            .quietScrollBars()
            .onChange(of: highlighted) { _, id in if let id { proxy.scrollTo(id) } }
        }
    }

    /// SwiftUI can hand out focus before the palette is in the window; ask again on the
    /// next turns of the run loop (the AppKit helper below backs it up).
    private func focusField() {
        focused = true
        DispatchQueue.main.async { focused = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { focused = true }
    }

    private func close() {
        state.isSearchPresented = false
    }

    private func move(_ delta: Int) {
        let ids = hits.map(\.id)
        guard !ids.isEmpty else { return }
        let current = highlighted.flatMap { ids.firstIndex(of: $0) } ?? -1
        highlighted = ids[max(0, min(ids.count - 1, current + delta))]
    }

    private func openHighlighted() {
        guard let id = highlighted ?? hits.first?.id else { return }
        state.open(docID: id, in: store)
        close()
    }
}

/// Makes the palette's text field the window's first responder once it is on screen, so the
/// cursor blinks in it without a click. The title-bar click router and the split view can
/// otherwise keep the focus.
private struct FieldFocuser: NSViewRepresentable {
    let placeholder: String

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        for delay in [0.0, 0.05, 0.15] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak view] in focus(from: view) }
        }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}

    @MainActor
    private func focus(from view: NSView?) {
        guard let window = view?.window, let root = window.contentView else { return }
        if let editor = window.firstResponder as? NSTextView, editor.isFieldEditor,
           (editor.delegate as? NSTextField)?.placeholderString == placeholder { return }
        guard let field = Self.field(in: root, placeholder: placeholder) else { return }
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(field)
    }

    @MainActor
    private static func field(in view: NSView, placeholder: String) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable, field.placeholderString == placeholder { return field }
        for sub in view.subviews {
            if let found = field(in: sub, placeholder: placeholder) { return found }
        }
        return nil
    }
}
