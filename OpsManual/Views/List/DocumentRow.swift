import SwiftUI

/// One page in a list column: title, date, two-line summary. Every list uses it
/// (Kika, 2026-11-06: "github tab repo list should look like all lists").
struct DocumentRow: View {
    let doc: OpsDocument
    let excerpt: String
    let selected: Bool
    /// A small mark before the name: GitHub's lock or globe, MCP's person for her own servers.
    var symbol: String? = nil
    /// Keep the mark's space when there is no mark, so names line up (third-party MCP).
    var reservesSymbol = false
    /// The quiet dot after the name: work not saved yet.
    var dot = false
    /// Keep a logo's space on a row without one, when other rows in the list have one,
    /// so every name starts on the same line.
    var reservesIcon = false
    /// Pin to Top: a small quiet pin before the date.
    var pinned = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if !doc.icon.isEmpty {
                AgentGlyph(name: doc.icon, size: 16).padding(.top, 1)
            } else if reservesIcon {
                Color.clear.frame(width: 16, height: 16)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .center, spacing: 6) {
                    if let symbol {
                        Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(.tertiary).frame(width: 14)
                    } else if reservesSymbol {
                        Color.clear.frame(width: 14, height: 1)
                    }
                    Text(doc.title).font(OpsTheme.rowTitleFont).foregroundStyle(selected ? OpsTheme.link : OpsTheme.text).lineLimit(1)
                    // Pin to Top: a small quiet pin right after the name, so an older date on top
                    // reads as pinned, not out of order (look review).
                    if pinned {
                        Image(systemName: "pin")
                            .font(.system(size: 9.5, weight: .regular))
                            .foregroundStyle(OpsTheme.faint)
                            .padding(.leading, -2)
                            .help("Pinned to the top")
                            .accessibilityLabel("Pinned")
                    }
                    if dot {
                        Circle().fill(OpsTheme.peachMark).frame(width: 6, height: 6)
                            .help("Work not saved yet")
                            .accessibilityLabel("Work not saved yet")
                    }
                    Spacer(minLength: 8)
                    Text(ListDate.format(doc.updatedDate)).font(OpsTheme.metaFont).monospacedDigit().foregroundStyle(OpsTheme.faint)
                }
                if !excerpt.isEmpty {
                    Text(excerpt).font(OpsTheme.excerptFont).foregroundStyle(OpsTheme.muted).lineLimit(2)
                        .padding(.leading, symbol != nil || reservesSymbol ? 20 : 0)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(selected ? OpsTheme.selection : .clear))
        .contentShape(Rectangle())
    }
}
