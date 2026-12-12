import SwiftUI
import AppKit

struct ReaderView: View {
    let doc: OpsDocument
    @Bindable var store: DocumentStore
    @Bindable var state: AppState
    /// GitHub pages show the repo card on top of their text.
    var github: GitHubMonitor? = nil
    @AppStorage(AppSettings.showYAMLKey) private var showYAML = false

    /// doc-viewer.tsx: category, "Updated <date>", then the tags when there are any.
    private var subtitle: String {
        var parts = [doc.category, "Updated \(ReaderDate.format(doc.updatedDate))"]
        if !doc.tags.isEmpty { parts.append(doc.tags.joined(separator: ", ")) }
        return parts.joined(separator: " · ")
    }

    private var resolvedBody: String {
        let stripped = MarkdownText.stripLeadingTitle(doc.body, title: doc.title)
        return WikiLinks.resolve(stripped) { store.idForTitle($0) }
    }

    var body: some View {
        let backlinks = store.backlinks(for: doc.id)
        VStack(spacing: 0) {
            // No corner button: Open in Default App, Copy Path and Refresh are in the right-click menu.
            ColumnHeader {
                EmptyView()
            } title: {
                ColumnTitle(title: doc.title, subtitle: subtitle, icon: doc.icon)
            }
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let github, doc.category == GitHubMatcher.category, RepoCard.applies(doc, github: github) {
                        RepoCard(doc: doc, github: github)
                    }
                    if !doc.summary.isEmpty {
                        Text(doc.summary).font(.system(size: 13)).foregroundStyle(.secondary).padding(.bottom, 16)
                    }
                    MarkdownView(markdown: resolvedBody, baseURL: store.folder)
                    if !backlinks.isEmpty {
                        Rectangle().fill(OpsTheme.separator).frame(height: 1).padding(.vertical, 16)
                        Text("Linked from").font(OpsTheme.sectionLabelFont).foregroundStyle(.secondary).padding(.bottom, 6)
                        ForEach(backlinks) { ref in
                            Button {
                                state.open(docID: ref.id, in: store)
                            } label: {
                                HStack(spacing: 6) {
                                    Text(ref.title).font(.system(size: 13)).underline(true, color: Color.secondary.opacity(0.6))
                                    Text(ref.category).font(OpsTheme.metaFont).foregroundStyle(.tertiary)
                                }
                            }
                            .buttonStyle(.plain)
                            .padding(.bottom, 3)
                        }
                    }
                    FrontmatterDisclosure(doc: doc, showRaw: showYAML)
                    Color.clear.frame(height: 1).id(ShotMode.pageEndAnchor)
                }
                .frame(maxWidth: OpsTheme.readerMaxWidth, alignment: .leading)
                .padding(.horizontal, OpsChrome.columnHeaderHorizontalPadding)
                .padding(.top, 14)   // breathing room between the header block and the page
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity, alignment: .leading)
                .noScrollBars()
            }
            .quietScrollBars()
            .hidesTopScrollEdgeEffect()
            .id(doc.id)   // reset scroll position per document
            .task(id: doc.id) {
                // Picture switch: -shotScrollTo <heading> or -shotFrontmatter YES (ShotMode).
                let shot = ShotMode.current
                guard shot.isActive, shot.scrollTo != nil || shot.frontmatter else { return }
                try? await Task.sleep(for: .milliseconds(400))
                if let heading = shot.scrollTo {
                    proxy.scrollTo(ShotMode.headingAnchor(heading), anchor: .top)
                } else {
                    proxy.scrollTo(ShotMode.pageEndAnchor, anchor: .bottom)
                }
            }
            }
        }
        .background(OpsTheme.canvas)
        .contextMenu { PageContextMenu(doc: doc, store: store) }
        .environment(\.openURL, OpenURLAction { url in
            if let id = WikiLinks.docID(from: url) {
                state.open(docID: id, in: store)
                return .handled
            }
            if url.scheme == "http" || url.scheme == "https" {
                NSWorkspace.shared.open(url)
                return .handled
            }
            return .discarded
        })
    }
}
