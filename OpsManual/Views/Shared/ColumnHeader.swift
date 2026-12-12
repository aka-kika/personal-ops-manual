import SwiftUI
import AppKit

/// Every column starts the same way, so the window reads as one (Design Ops Manual, Titles):
/// the title on the traffic lights' row (its middle at 26), the subtitle standing on the
/// window's first line (baseline 72, the sidebar's first label stands there too), and the
/// column's content from 84. Buttons sit on the title's row, at the trailing edge.
struct ColumnHeader<Chrome: View, Title: View>: View {
    var leadingInset: CGFloat = 0
    @ViewBuilder var chrome: () -> Chrome
    @ViewBuilder var title: () -> Title

    var body: some View {
        title()
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.leading, OpsChrome.columnHeaderHorizontalPadding + leadingInset)
            .padding(.trailing, OpsChrome.columnHeaderHorizontalPadding)
            .frame(height: OpsChrome.contentTop, alignment: .top)
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 4) { chrome() }
                    .frame(height: OpsChrome.titleRowHeight)
                    .padding(.trailing, OpsChrome.columnHeaderHorizontalPadding - 6)
            }
    }
}

/// A column's title and subtitle, placed on the window's lines.
struct ColumnTitle: View {
    let title: String
    var subtitle: String = ""
    /// A page's own logo (`icon:` in its frontmatter), before the title.
    var icon: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                if !icon.isEmpty { AgentGlyph(name: icon, size: 20) }
                Text(title)
                    .font(OpsTheme.titleFont)
                    .foregroundStyle(OpsTheme.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(height: OpsChrome.titleRowHeight)
            Text(subtitle.isEmpty ? " " : subtitle)
                .font(OpsTheme.subtitleFont)
                .foregroundStyle(OpsTheme.muted)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.top, OpsChrome.subtitleTop)
        }
    }
}
