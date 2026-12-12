import AppKit
import SwiftUI

/// Settings > Agents: one click connects an agent to the manual's MCP server (Kika's
/// agent-connect rule, 2026-10-17, and 2026-12-12: "polish this part in settings, with a
/// click to install"). First a note for Claude Code that does it all, then one row per agent:
/// logo, name, Connect (or Connected, or Not on this Mac), and a menu with Copy the line and
/// Remove. Only this app's own entry is ever touched, and each file is copied first.
@MainActor
@Observable
final class AgentsModel {
    var statuses: [String: AgentHost.Status] = [:]
    /// Agents whose file holds the manual's entry, also one that points at a moved or deleted
    /// copy of the app (shown as Connect): Remove is offered for every one of them.
    var withEntry: Set<String> = []
    var message = ""
    var working = false
    /// Node's full path, or nil when this Mac has no Node 18 or newer. `checked` once looked.
    var node: String?
    var checked = false

    nonisolated static var home: URL { FileManager.default.homeDirectoryForCurrentUser }

    func refresh() {
        let home = Self.home
        Task.detached {
            let found = Dictionary(uniqueKeysWithValues: AgentHost.all.map { ($0.id, $0.status(home: home)) })
            let entries = Set(AgentHost.all.filter { $0.hasEntry(home: home) }.map(\.id))
            let node = OpsServer.findNode(home: home)
            await MainActor.run {
                self.statuses = found
                self.withEntry = entries
                self.node = node
                self.checked = true
            }
        }
    }

    /// What every agent runs: Node, then the server inside this app.
    private var tool: String { node ?? "node" }

    /// Claude Code through its own command; every other agent by adding the entry to its file.
    func connect(_ host: AgentHost) {
        guard OpsServer.isBundled else {
            message = "The server is missing from this app, so nothing was changed."
            return
        }
        guard let node else {
            message = "Connect needs Node 18 or newer on this Mac (nodejs.org). Nothing was changed."
            return
        }
        if let refusal = AgentHost.translocationRefusal(serverPath: AgentHost.argument) {
            message = refusal
            return
        }
        working = true
        message = "Connecting \(host.name)\u{2026}"
        Task.detached {
            let result: String
            if host.format.isClaudeCode {
                result = Self.claudeCodeConnect(tool: node, after: host.after)
            } else {
                do {
                    try host.connect(tool: node, home: Self.home)
                    result = "\(host.name) is connected. \(host.after)"
                } catch {
                    result = "Could not connect \(host.name): \(error.localizedDescription)"
                }
            }
            await MainActor.run {
                self.message = result
                self.working = false
                self.refresh()
            }
        }
    }

    func remove(_ host: AgentHost) {
        working = true
        Task.detached {
            let result: String
            if host.format.isClaudeCode {
                let (ok, text) = Self.claudeCommand(AgentHost.claudeRemoveArguments)
                result = ok ? "Removed from Claude Code." : "Could not remove: " + text.trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                do {
                    try host.remove(home: Self.home)
                    result = "Removed from \(host.name). The copy from before this app's first change is beside it (.\(AgentHost.backupSuffix))."
                } catch {
                    result = "Could not remove: \(error.localizedDescription)"
                }
            }
            await MainActor.run {
                self.message = result
                self.working = false
                self.refresh()
            }
        }
    }

    /// The setup as that agent's file writes it, for pasting by hand.
    func copyLine(_ host: AgentHost) {
        if let refusal = AgentHost.translocationRefusal(serverPath: AgentHost.argument) {
            message = refusal
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(host.setup(tool: tool), forType: .string)
        message = "Copied the line for \(host.name). It goes in \(host.format.isClaudeCode ? "the Terminal" : "~/" + host.file)."
    }

    /// Copies the whole job for Claude Code; false (and the reason in the message) when this
    /// copy of the app runs from a hidden place whose path no agent may get.
    func copyForClaude() -> Bool {
        if let refusal = AgentHost.translocationRefusal(serverPath: AgentHost.argument) {
            message = refusal
            return false
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(claudePrompt, forType: .string)
        return true
    }

    /// What "Copy for Claude" copies: the whole job in plain steps, for Claude Code to do.
    var claudePrompt: String {
        let script = OpsServer.script.path
        let skill = (Bundle.main.resourceURL ?? Bundle.main.bundleURL).appendingPathComponent("skill/SKILL.md").path
        let files = AgentHost.all.filter { !$0.format.isClaudeCode }.map { "- \($0.name): ~/\($0.file)" }.joined(separator: "\n")
        return """
        Please connect the Personal Ops Manual to my agents on this Mac. It is my written record of how my setup works. Its small MCP server, "\(AgentHost.entry)", is read-only on pages: list_categories, list_documents, search_documents, get_document, get_stale, and report_change and list_reports for the operator's inbox. Go step by step and do not skip the copies.

        The server to add
        - name: \(AgentHost.entry)
        - type: stdio
        - command: \(tool)
        - arguments: \(script)
        - no environment variables (it finds the pages folder from the app's setting)

        Step 1. Claude Code
        Run: claude mcp add --scope user \(AgentHost.entry) -- "\(tool)" "\(script)"

        Step 2. The other agents
        For each file below that exists: make a copy beside it named <file>.\(AgentHost.backupSuffix) (keep a copy that is already there), add the server only where it is missing, in that file's own format, and check the file still reads. Skip a file that does not exist. Touch no other entry.
        \(files)

        Step 3. The reader skill
        Copy \(skill) into your skills folder as \(AgentHost.entry)/SKILL.md, so agents search the manual before they ask me.

        Step 4. Check
        Ask the server for its tools and expect the seven above. Do not call report_change as a test: it would put a fake report in the inbox.

        Then tell me which agents you connected, which you skipped and why.
        """
    }

    /// Claude Code's own command, where it installs itself, else through the login shell.
    nonisolated private static var claude: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let known = ["\(home)/.local/bin/claude", "\(home)/.claude/local/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
        return known.first { FileManager.default.isExecutableFile(atPath: $0) } ?? "claude"
    }

    /// `claude mcp add --scope user personal-ops-manual -- <node> <server>`; an entry that is
    /// there already is replaced only when adding says so.
    nonisolated private static func claudeCodeConnect(tool: String, after: String) -> String {
        let add = AgentHost.claudeAddArguments(tool: tool)
        var (ok, text) = claudeCommand(add)
        if !ok && text.lowercased().contains("already exists") {
            // Replacing an old entry: remove, then add again. When the add fails after the
            // remove, Claude Code has no entry at all: say so and give the line to run.
            let removed = claudeCommand(AgentHost.claudeRemoveArguments).ok
            (ok, text) = claudeCommand(add)
            if removed && !ok {
                return "Claude Code lost its old entry and the new one could not be added (" + text.trimmingCharacters(in: .whitespacesAndNewlines)
                    + "). Run this in the Terminal: claude mcp add --scope user \(AgentHost.entry) -- \(AgentHost.shellQuoted(tool)) \(AgentHost.shellQuoted(AgentHost.argument))"
            }
        }
        return ok ? "Claude Code is connected. \(after)"
            : text.contains("command not found") || text.contains("No such file") ? "Claude Code is not on this Mac (no claude command found)."
            : "Could not connect: " + text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Runs Claude Code's command through the login shell (its PATH counts). The words go in as
    /// the shell's own arguments, never pasted into a line of shell text; not interactive.
    nonisolated private static func claudeCommand(_ words: [String]) -> (ok: Bool, text: String) {
        OpsServer.run("/bin/zsh", ["-lc", "\"$0\" \"$@\"", claude] + words)
    }
}

struct AgentsPane: View {
    @State private var model = AgentsModel()
    @State private var copiedForClaude = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                claudeCard
                    .padding(.bottom, 16)
                Text("CONNECT")
                    .font(OpsTheme.sectionLabelFont)
                    .tracking(0.5)
                    .foregroundStyle(OpsTheme.faint)
                    .padding(.bottom, 2)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(AgentHost.all.enumerated()), id: \.element.id) { index, host in
                    if index > 0 { Hairline() }
                    AgentRow(
                        host: host,
                        status: model.statuses[host.id],
                        hasEntry: model.withEntry.contains(host.id),
                        canConnect: model.node != nil && !model.working,
                        connect: { model.connect(host) },
                        remove: { model.remove(host) },
                        copy: { model.copyLine(host) }
                    )
                }
                Group {
                    if !model.message.isEmpty {
                        Text(model.message)
                    } else if model.checked && model.node == nil {
                        Text("Connect needs Node 18 or newer on this Mac (nodejs.org).")
                    } else {
                        Text("Before this app first changes a file, it keeps a copy beside it (Claude Code changes its own file). Only this app's entry is added or removed.")
                    }
                }
                .font(OpsTheme.metaFont)
                .foregroundStyle(OpsTheme.faint)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            }
            .padding(.horizontal, SettingsMetrics.sideInset)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .noScrollBars()
        }
        .scrollBounceBehavior(.basedOnSize)
        .quietScrollBars()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(OpsTheme.paper)
        .onAppear { model.refresh() }
    }

    /// First in the pane: one press copies a note for Claude Code that sets everything up,
    /// file by file, with a copy of each file kept first.
    private var claudeCard: some View {
        HStack(alignment: .top, spacing: 12) {
            BrandMark(id: "claude-code", name: "Claude Code")
                .foregroundStyle(OpsTheme.muted)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Let Claude set it up")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(OpsTheme.ink)
                    Text("Paste it into Claude Code. It adds the manual to your agents one file at a time, with a copy of each file kept beside it first, and installs the reader skill.")
                        .font(OpsTheme.metaFont)
                        .foregroundStyle(OpsTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                PaneButton(title: copiedForClaude ? "Copied" : "Copy for Claude") {
                    guard model.copyForClaude() else { return }
                    copiedForClaude = true
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        copiedForClaude = false
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(OpsTheme.soft))
    }
}

/// One agent: its logo, its name, and Connect (or Connected, or Not on this Mac), then "...".
private struct AgentRow: View {
    let host: AgentHost
    let status: AgentHost.Status?
    let hasEntry: Bool
    let canConnect: Bool
    let connect: () -> Void
    let remove: () -> Void
    let copy: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            BrandMark(id: host.brand, name: host.name)
                .foregroundStyle(status == .notInstalled ? OpsTheme.faint : OpsTheme.muted)
            Text(host.name)
                .font(.system(size: 12.5))
                .foregroundStyle(status == .notInstalled ? OpsTheme.faint : OpsTheme.text)
            Spacer(minLength: 12)
            switch status {
            case .connected:
                // The state is in the mark's shape, not in a color (one accent per screen).
                HStack(spacing: 4) {
                    Image(systemName: "inset.filled.circle").font(.system(size: 10, weight: .regular))
                    Text("Connected").font(.system(size: 12))
                }
                .foregroundStyle(OpsTheme.muted)
            case .ready:
                PaneButton(title: "Connect", enabled: canConnect, action: connect)
            case .notInstalled:
                Text("Not on this Mac").font(.system(size: 12)).foregroundStyle(OpsTheme.faint)
            case nil:
                ProgressView().controlSize(.mini)
            }
            Menu {
                Button("Copy the line", action: copy)
                if status == .connected || hasEntry {
                    Button("Remove", action: remove)
                }
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(OpsTheme.muted)
            }
            // A plain button, so the dots keep their quiet color and do not take the accent.
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Copy the line to paste by hand, or remove the manual from \(host.name)")
        }
        .frame(height: SettingsMetrics.rowHeight)
        .accessibilityElement(children: .contain)
    }
}

/// An agent's mark as the Design Ops Manual draws it (Brand icons): 15, one color, as dim as
/// a row icon, no plate. The marks (Assets: marks/) come from the Design Ops Manual app's
/// BrandIcons folder. A mark the app does not have: two letters in an outlined box.
private struct BrandMark: View {
    let id: String
    let name: String
    static let size: CGFloat = 15

    var body: some View {
        if NSImage(named: "mark-\(id)") != nil {
            // The one-color mark, no plate, in the row's grey (Brand icons rule).
            Image("mark-\(id)")
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: Self.size, height: Self.size)
                .accessibilityHidden(true)
        } else {
            Text(String(name.prefix(2)).uppercased())
                .font(.system(size: 7, weight: .semibold))
                .frame(width: Self.size, height: Self.size)
                .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).stroke(lineWidth: 1))
        }
    }
}
