import SwiftUI
import AppKit

struct DocumentListView: View {
    @Bindable var store: DocumentStore
    @Bindable var state: AppState

    var body: some View {
        let docs = state.visibleDocuments(in: store)
        let anyIcon = docs.contains { !$0.icon.isEmpty }
        VStack(spacing: 0) {
            ColumnHeader {
                EmptyView()
            } title: {
                ColumnTitle(title: state.listTitle, subtitle: docs.count == 1 ? "1 document" : "\(docs.count) documents")
            }
            if state.selection == .all, !store.skippedFiles.isEmpty {
                let n = store.skippedFiles.count
                ColumnNotice(text: n == 1 ? "1 page could not be read" : "\(n) pages could not be read",
                             detail: "Not shown (no id, not UTF-8 text, or no access): " + store.skippedFiles.joined(separator: ", "))
            }
            if docs.isEmpty {
                EmptyState(text: store.loadError ?? "No documents")
            } else {
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(docs, id: \.filePath) { doc in
                            DocumentRow(doc: doc, excerpt: store.excerpt(for: doc), selected: state.selectedDocID == doc.id, reservesIcon: anyIcon,
                                        pinned: state.isCategoryList && state.pins.isPinned(doc))
                                .onTapGesture { state.selectedDocID = doc.id }
                                .contextMenu { PageContextMenu(doc: doc, store: store, pins: state.isCategoryList ? state.pins : nil) }
                        }
                    }
                    .padding(.horizontal, 6)
                    // Rows start at the content line (84), right under the header.
                    .padding(.bottom, 12)
                    .noScrollBars()
                }
                .quietScrollBars()
                .hidesTopScrollEdgeEffect()
            }
        }
        .background(OpsTheme.canvas)
    }
}

/// Right-click on a page, in a list or on the open page (Kika, 2026-11-06:
/// "open in default app, copy path, refresh"; per category one link on top:
/// "repos: open repo, even if not mine; account: open the site in safari").
/// The app only reads.
struct PageContextMenu: View {
    let doc: OpsDocument
    let store: DocumentStore
    /// In a category's list: Pin to Top or Unpin first, a state the row holds (Design Ops,
    /// Menus: like Collapse, it comes first in its own group).
    var pins: PinStore? = nil
    var body: some View {
        if let pins {
            Button(pins.isPinned(doc) ? "Unpin" : "Pin to Top") { pins.toggle(doc) }
            Divider()
        }
        switch PageLinks.link(for: doc) {
        case .repo(let url)?:
            Button("Open Repo") { NSWorkspace.shared.open(url) }
            Divider()
        case .site(let url)?:
            Button("Open Site") { PageLinks.openInSafari(url) }
            Divider()
        case nil:
            EmptyView()
        }
        Button("Open in Default App") { NSWorkspace.shared.open(store.fileURL(for: doc)) }
        Button("Copy Path") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(store.fileURL(for: doc).path, forType: .string)
        }
        Button("Refresh") { store.load() }
    }
}
