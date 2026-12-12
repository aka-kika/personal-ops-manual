import Foundation

/// Connecting `personal-ops-manual` to agents: each agent keeps its MCP servers in its own
/// settings file (JSON, TOML or YAML). Connect adds a "personal-ops-manual" entry, Remove takes it
/// out; every other byte of the file stays, and the file as it was is kept beside it first
/// ("<file>.before-personal-ops-manual"). Claude Code goes through its own `claude mcp` command.
/// The command an agent runs is `node <app>/Contents/Resources/ops-manual-mcp.mjs`: the read-only
/// server that ships inside the app (`tool` is Node, `argument` the server).
/// Ported from Kika's agent-connect template, as the Design Ops Manual app has it.
public struct AgentHost: Identifiable, Sendable {
    public enum Format: Sendable {
        /// `claude mcp add`, run by the app.
        case claudeCode
        /// `{"<top>": {"personal-ops-manual": {...}}}`
        case json(top: String, style: JSONStyle)
        /// `[mcp_servers.personal-ops-manual]`
        case toml(enabled: Bool)
        /// A YAML section (`extensions:` for Goose, `mcp_servers:` for Hermes).
        case yaml(section: String, style: YAMLStyle)

        public var isClaudeCode: Bool { if case .claudeCode = self { return true } else { return false } }
    }
    public enum JSONStyle: Sendable { case standard, opencode }
    public enum YAMLStyle: Sendable { case goose, hermes }

    public var id: String
    public var name: String
    /// The logo's id in the app's BrandIcons folder.
    public var brand: String
    /// The settings file, from the home folder.
    public var file: String
    public var format: Format
    /// Where the agent lives when it is on this Mac (any one is enough), from the home folder or absolute.
    public var detect: [String]
    /// What to do after connecting.
    public var after: String

    public static let entry = "personal-ops-manual"
    public static let displayName = "Personal Ops Manual"
    public static let blurb = "The Personal Ops Manual, read-only: search and read the pages, file reports."
    /// The one argument Node gets: the server inside this app.
    public static var argument: String { OpsServer.script.path }
    public static let backupSuffix = "before-personal-ops-manual"

    public static let all: [AgentHost] = [
        AgentHost(id: "claude-code", name: "Claude Code", brand: "claude-code", file: ".claude.json", format: .claudeCode,
                  detect: [".claude", ".local/bin/claude", "/opt/homebrew/bin/claude"], after: "Start a new Claude Code session."),
        AgentHost(id: "claude-desktop", name: "Claude Desktop", brand: "claude", file: "Library/Application Support/Claude/claude_desktop_config.json",
                  format: .json(top: "mcpServers", style: .standard), detect: ["/Applications/Claude.app", "Library/Application Support/Claude"],
                  after: "Quit and open Claude Desktop again."),
        AgentHost(id: "cursor", name: "Cursor", brand: "cursor", file: ".cursor/mcp.json", format: .json(top: "mcpServers", style: .standard),
                  detect: ["/Applications/Cursor.app", ".cursor"], after: "Cursor picks it up in its MCP settings."),
        AgentHost(id: "grok", name: "Grok", brand: "grok", file: ".grok/config.toml", format: .toml(enabled: true),
                  detect: [".grok"], after: "Start a new Grok session."),
        AgentHost(id: "opencode", name: "OpenCode", brand: "opencode", file: ".config/opencode/opencode.json", format: .json(top: "mcp", style: .opencode),
                  detect: [".config/opencode", "/opt/homebrew/bin/opencode"], after: "Start a new OpenCode session."),
        AgentHost(id: "goose", name: "Goose", brand: "goose", file: ".config/goose/config.yaml", format: .yaml(section: "extensions", style: .goose),
                  detect: [".config/goose", "/Applications/Goose.app"], after: "Start a new Goose session."),
        AgentHost(id: "hermes", name: "Hermes", brand: "hermes", file: ".hermes/config.yaml", format: .yaml(section: "mcp_servers", style: .hermes),
                  detect: [".hermes"], after: "Restart Hermes."),
        AgentHost(id: "muse", name: "Muse", brand: "muse", file: ".config/muse/settings.json", format: .json(top: "mcpServers", style: .standard),
                  detect: [".config/muse", ".local/bin/muse"], after: "Start a new Muse session."),
    ]

    public enum Status: Equatable, Sendable { case connected, ready, notInstalled }

    public enum ConnectError: Error, LocalizedError {
        case unreadable(String)
        public var errorDescription: String? {
            switch self {
            case .unreadable(let why): why
            }
        }
    }

    public func fileURL(home: URL) -> URL { home.appendingPathComponent(file) }

    public func status(home: URL) -> Status {
        if hasEntry(home: home) { return .connected }
        let fm = FileManager.default
        let here = fm.fileExists(atPath: fileURL(home: home).path)
            || detect.contains { fm.fileExists(atPath: $0.hasPrefix("/") ? $0 : home.appendingPathComponent($0).path) }
        return here ? .ready : .notInstalled
    }

    public func hasEntry(home: URL) -> Bool {
        guard let text = try? String(contentsOf: fileURL(home: home), encoding: .utf8) else { return false }
        switch format {
        case .claudeCode, .json:
            let top: String
            if case .json(let t, _) = format { top = t } else { top = "mcpServers" }
            guard let root = try? OrderedJSON.parse(Data(text.utf8)) else { return false }
            return root[top]?[Self.entry] != nil
        case .toml:
            return text.split(separator: "\n").contains { line in
                Self.tomlTable(String(line)) == ["mcp_servers", Self.entry]
            }
        case .yaml(let section, _):
            let lines = text.components(separatedBy: "\n")
            return Self.yamlRange(of: Self.entry, in: section, lines: lines) != nil
        }
    }

    // MARK: What goes in

    /// Claude Code's own words, run by the app.
    public static func claudeAddArguments(tool: String) -> [String] {
        ["mcp", "add", "--scope", "user", entry, "--", tool, argument]
    }

    public static var claudeRemoveArguments: [String] { ["mcp", "remove", "--scope", "user", entry] }

    /// The entry for this agent, as its file writes it. `tool`: the full path of Node.
    public func setup(tool: String) -> String {
        switch format {
        case .claudeCode:
            return "claude mcp add --scope user \(Self.entry) -- \(tool) \(Self.argument)"
        case .json(let top, let style):
            let e = Self.jsonEntry(tool: tool, style: style)
            return String(decoding: OrderedJSON.object([(top, .object([(Self.entry, e)]))]).serialized(), as: UTF8.self)
        case .toml(let enabled):
            return Self.tomlBlock(tool: tool, enabled: enabled)
        case .yaml(let section, let style):
            return "\(section):\n" + Self.yamlBlock(tool: tool, style: style, indent: "  ").joined(separator: "\n")
        }
    }

    static func jsonEntry(tool: String, style: JSONStyle) -> OrderedJSON {
        switch style {
        case .standard:
            return .object([("command", .string(tool)), ("args", .strings([argument]))])
        case .opencode:
            return .object([("type", .string("local")), ("command", .strings([tool, argument])), ("enabled", .bool(true))])
        }
    }

    static func tomlBlock(tool: String, enabled: Bool) -> String {
        var lines = ["[mcp_servers.\(entry)]", "command = \(tomlString(tool))", "args = [\"\(argument)\"]"]
        if enabled { lines.append("enabled = true") }
        return lines.joined(separator: "\n")
    }

    private static func tomlString(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    static func yamlBlock(tool: String, style: YAMLStyle, indent: String) -> [String] {
        let i2 = indent + indent
        let path = "'" + tool.replacingOccurrences(of: "'", with: "''") + "'"
        let argument = argument.replacingOccurrences(of: "'", with: "''")
        switch style {
        case .goose:
            return ["\(indent)\(entry):", "\(i2)enabled: true", "\(i2)type: stdio", "\(i2)name: '\(displayName.replacingOccurrences(of: "'", with: "''"))'",
                    // Quoted: a plain YAML value may not hold ": " (the blurb has one).
                    "\(i2)description: '\(blurb.replacingOccurrences(of: "'", with: "''"))'",
                    "\(i2)cmd: \(path)", "\(i2)args: ['\(argument)']", "\(i2)envs: {}", "\(i2)env_keys: []",
                    "\(i2)timeout: 300", "\(i2)cwd: null", "\(i2)bundled: null"]
        case .hermes:
            return ["\(indent)\(entry):", "\(i2)command: \(path)", "\(i2)args: ['\(argument)']", "\(i2)enabled: true"]
        }
    }

    // MARK: Connect and remove (not Claude Code: the app runs its command)

    public func connect(tool: String, home: URL) throws {
        try change(home: home) { text in
            switch format {
            case .claudeCode: return text
            case .json(let top, let style):
                var root = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? OrderedJSON.object([]) : try Self.parse(text)
                let servers = root[top] ?? .object([])
                root = Self.setting(root, key: top, to: Self.setting(servers, key: Self.entry, to: Self.jsonEntry(tool: tool, style: style)))
                return String(decoding: root.serialized(), as: UTF8.self) + "\n"
            case .toml(let enabled):
                var lines = Self.removingToml(text.components(separatedBy: "\n"))
                while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
                if !lines.isEmpty { lines.append("") }
                return (lines + Self.tomlBlock(tool: tool, enabled: enabled).components(separatedBy: "\n")).joined(separator: "\n") + "\n"
            case .yaml(let section, let style):
                // "extensions: {a: 1}" on one line takes no entry: nothing would be written, yet
                // Settings would say connected.
                if Self.yamlSectionIsInline(text, section: section) {
                    throw ConnectError.unreadable("\(fileURL(home: home).lastPathComponent) has its \(section) on one line, so it was left alone. Use Copy the line and paste it in by hand.")
                }
                return Self.settingYAML(text, section: section, style: style, tool: tool)
            }
        }
    }

    public func remove(home: URL) throws {
        guard hasEntry(home: home) else { return }
        try change(home: home) { text in
            switch format {
            case .claudeCode: return text
            case .json(let top, _):
                var root = try Self.parse(text)
                guard case .object(let pairs) = root[top] ?? .object([]) else { return text }
                root = Self.setting(root, key: top, to: .object(pairs.filter { $0.key != Self.entry }))
                return String(decoding: root.serialized(), as: UTF8.self) + "\n"
            case .toml:
                return Self.removingToml(text.components(separatedBy: "\n")).joined(separator: "\n")
            case .yaml(let section, _):
                var lines = text.components(separatedBy: "\n")
                if let r = Self.yamlRange(of: Self.entry, in: section, lines: lines) { lines.removeSubrange(r) }
                return lines.joined(separator: "\n")
            }
        }
    }

    /// Reads the file (or nothing), changes it, keeps the first one beside it, writes the new one in one step.
    private func change(home: URL, _ edit: (String) throws -> String) throws {
        let url = fileURL(home: home)
        let fm = FileManager.default
        // A file that is there but cannot be read (not UTF-8, no access) is left alone: reading
        // it as empty would write back only our entry.
        let old: String
        if fm.fileExists(atPath: url.path) {
            do { old = try String(contentsOf: url, encoding: .utf8) } catch {
                throw ConnectError.unreadable("Could not read \(url.lastPathComponent), so it was left alone. Use Copy the line and paste it in by hand.")
            }
        } else {
            old = ""
        }
        let new = try edit(old)
        guard new != old else { return }
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // The copy is the file as it was, made once and never overwritten. A later connect, even
        // over a hand-edited entry, still keeps that first copy.
        let backup = url.appendingPathExtension(Self.backupSuffix)
        if fm.fileExists(atPath: url.path), !fm.fileExists(atPath: backup.path) {
            try fm.copyItem(at: url, to: backup)
        }
        try Data(new.utf8).write(to: url, options: .atomic)
    }

    private static func parse(_ text: String) throws -> OrderedJSON {
        do { return try OrderedJSON.parse(Data(text.utf8)) } catch {
            throw ConnectError.unreadable("This settings file is not plain JSON (comments?), so it was left alone. Use Copy the line and paste it in by hand.")
        }
    }

    /// The object with `key` set (replaced where it was, else added at the end).
    static func setting(_ object: OrderedJSON, key: String, to value: OrderedJSON) -> OrderedJSON {
        guard case .object(var pairs) = object else { return .object([(key, value)]) }
        if let i = pairs.firstIndex(where: { $0.key == key }) { pairs[i].value = value } else { pairs.append((key, value)) }
        return .object(pairs)
    }

    /// A TOML table header's name, part by part: `[mcp_servers.personal-ops-manual]`, also written by hand as
    /// `[ mcp_servers."personal-ops-manual" ]  # mine`. nil for any other line, and for `[[arrays]]`.
    static func tomlTable(_ line: String) -> [String]? {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.hasPrefix("["), !t.hasPrefix("[[") else { return nil }
        // The first "]" outside quotes closes the header; after it only a comment may follow.
        var quote: Character?
        var close: String.Index?
        for i in t.indices.dropFirst() {
            let c = t[i]
            if let q = quote { if c == q { quote = nil } } else if c == "\"" || c == "'" { quote = c } else if c == "]" { close = i; break }
        }
        guard let close else { return nil }
        let rest = t[t.index(after: close)...].trimmingCharacters(in: .whitespaces)
        guard rest.isEmpty || rest.hasPrefix("#") else { return nil }
        let inner = t[t.index(after: t.startIndex)..<close]
        return inner.split(separator: ".", omittingEmptySubsequences: false).map { part in
            var p = part.trimmingCharacters(in: .whitespaces)
            if p.count >= 2, (p.hasPrefix("\"") && p.hasSuffix("\"")) || (p.hasPrefix("'") && p.hasSuffix("'")) {
                p = String(p.dropFirst().dropLast())
            }
            return p
        }
    }

    /// The lines without the `[mcp_servers.personal-ops-manual]` table (up to the next table that is not one
    /// of its own, like `[mcp_servers.personal-ops-manual.env]`, or the end).
    static func removingToml(_ lines: [String], name: String = entry) -> [String] {
        guard let start = lines.firstIndex(where: { tomlTable($0) == ["mcp_servers", name] }) else { return lines }
        var end = start + 1
        while end < lines.count {
            if let table = tomlTable(lines[end]) ?? (lines[end].trimmingCharacters(in: .whitespaces).hasPrefix("[") ? [] : nil),
               !(table.count > 2 && Array(table.prefix(2)) == ["mcp_servers", name]) { break }
            end += 1
        }
        // Keep the blank line that separated the next table.
        while end > start + 1, lines[end - 1].trimmingCharacters(in: .whitespaces).isEmpty { end -= 1 }
        var out = lines
        out.removeSubrange(start..<end)
        if start > 0, start < out.count, out[start - 1].trimmingCharacters(in: .whitespaces).isEmpty,
           out[start].trimmingCharacters(in: .whitespaces).isEmpty { out.remove(at: start) }
        return out
    }

    // MARK: YAML, only as much as these two files need

    private static func indentOf(_ line: String) -> Int { line.prefix { $0 == " " }.count }
    private static func isContent(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        return !t.isEmpty && !t.hasPrefix("#")
    }

    /// The top-level `section:` line, and where its block ends.
    static func yamlSection(_ section: String, lines: [String]) -> (header: Int, end: Int)? {
        guard let h = lines.firstIndex(where: { $0.hasPrefix(section + ":") && indentOf($0) == 0 }) else { return nil }
        var end = h + 1
        while end < lines.count, !(isContent(lines[end]) && indentOf(lines[end]) == 0) { end += 1 }
        return (h, end)
    }

    /// The lines of one entry inside a section.
    static func yamlRange(of key: String, in section: String, lines: [String]) -> Range<Int>? {
        guard let s = yamlSection(section, lines: lines) else { return nil }
        guard let start = (s.header + 1..<s.end).first(where: {
            isContent(lines[$0]) && lines[$0].trimmingCharacters(in: .whitespaces) == key + ":"
        }) else { return nil }
        let level = indentOf(lines[start])
        var end = start + 1
        while end < s.end, !(isContent(lines[end]) && indentOf(lines[end]) <= level) { end += 1 }
        return start..<end
    }

    /// A section header Connect may turn into a block: bare `section:` or `section: {}`.
    /// Anything else (`mcp_servers: {wake: {...}}`) is left alone.
    static func yamlHeaderIsEmpty(_ line: String, section: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.hasPrefix(section + ":") else { return false }
        let rest = t.dropFirst(section.count + 1).trimmingCharacters(in: .whitespaces)
        return rest.isEmpty || rest == "{}"
    }

    /// The section has its content on its own header line.
    static func yamlSectionIsInline(_ text: String, section: String) -> Bool {
        let lines = text.components(separatedBy: "\n")
        guard let s = yamlSection(section, lines: lines) else { return false }
        return !yamlHeaderIsEmpty(lines[s.header], section: section)
    }

    static func settingYAML(_ text: String, section: String, style: YAMLStyle, tool: String) -> String {
        var lines = text.isEmpty ? [] : text.components(separatedBy: "\n")
        if yamlSectionIsInline(text, section: section) { return text }
        if let r = yamlRange(of: entry, in: section, lines: lines) { lines.removeSubrange(r) }
        if let s = yamlSection(section, lines: lines) {
            // "extensions: {}" becomes a block.
            if lines[s.header].trimmingCharacters(in: .whitespaces) != section + ":" { lines[s.header] = section + ":" }
            let child = (s.header + 1..<s.end).first { isContent(lines[$0]) }.map { String(repeating: " ", count: indentOf(lines[$0])) } ?? "  "
            lines.insert(contentsOf: yamlBlock(tool: tool, style: style, indent: child.isEmpty ? "  " : child), at: s.header + 1)
        } else {
            while lines.last?.isEmpty == true { lines.removeLast() }
            lines += [section + ":"] + yamlBlock(tool: tool, style: style, indent: "  ")
        }
        var out = lines.joined(separator: "\n")
        if !out.hasSuffix("\n") { out += "\n" }
        return out
    }
}
