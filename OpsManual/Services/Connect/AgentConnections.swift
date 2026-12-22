import Foundation

/// Connecting `personal-ops-manual` to agents: each agent keeps its MCP servers in its own
/// settings file (JSON, TOML or YAML). Connect adds a "personal-ops-manual" entry, Remove takes it
/// out. A JSON file is written back whole in two-space layout (the other entries and their
/// order stay); TOML and YAML keep every other line as it was. Before the first change ever,
/// the file is copied beside itself ("<file>.before-personal-ops-manual"), and that copy is
/// never overwritten. Claude Code goes through its own `claude mcp` command (no copy).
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
        // Connected when the entry can start a server, in this copy of the app or in another
        // place. An entry left by a copy that was moved or deleted starts nothing, so Connect
        // shows again.
        if entryRuns(home: home) { return .connected }
        let fm = FileManager.default
        let here = fm.fileExists(atPath: fileURL(home: home).path)
            || detect.contains { fm.fileExists(atPath: $0.hasPrefix("/") ? $0 : home.appendingPathComponent($0).path) }
        return here ? .ready : .notInstalled
    }

    public func hasEntry(home: URL) -> Bool {
        guard let text = try? SafeFile.readText(fileURL(home: home)) else { return false }
        switch format {
        case .claudeCode, .json:
            let top: String
            if case .json(let t, _) = format { top = t } else { top = "mcpServers" }
            guard let root = try? OrderedJSON.parse(Data(text.utf8)) else { return false }
            return root[top]?[Self.entry] != nil
        case .toml:
            // components, not split: Swift reads "\r\n" as one character, so a file with
            // Windows line ends would be one long line.
            return text.components(separatedBy: "\n").contains { line in
                Self.tomlTable(line) == ["mcp_servers", Self.entry]
            }
        case .yaml(let section, _):
            let lines = text.components(separatedBy: "\n")
            return Self.yamlRange(of: Self.entry, in: section, lines: lines) != nil
        }
    }

    /// The entry names the server inside this app (`argument`).
    public func entryPointsHere(home: URL) -> Bool {
        entryStrings(home: home).contains(Self.argument)
    }

    /// The entry can start a server: the server file it names is there, and so is Node when
    /// the entry gives its full path. The server may be another copy (a clone of the repo).
    public func entryRuns(home: URL) -> Bool {
        let strings = entryStrings(home: home)
        let servers = strings.filter { s in [".mjs", ".cjs", ".js"].contains { s.hasSuffix($0) } }
        let nodes = strings.filter { $0.hasPrefix("/") && ($0 as NSString).lastPathComponent == "node" }
        return !servers.isEmpty && servers.allSatisfy { $0 == Self.argument || Self.isUsable($0) } && nodes.allSatisfy(Self.isUsable)
    }

    /// A file that is there to stay: not in the Trash, not in the hidden place macOS runs an
    /// unmoved download from.
    static func isUsable(_ path: String) -> Bool {
        var isFolder: ObjCBool = false
        return path.hasPrefix("/") && !path.contains("/.Trash/") && !path.contains("/.Trashes/") && !path.contains("/AppTranslocation/")
            && FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && !isFolder.boolValue
    }

    /// Every text value of this agent's entry (the command, its arguments, ...), without comments.
    func entryStrings(home: URL) -> [String] {
        guard let text = try? SafeFile.readText(fileURL(home: home)) else { return [] }
        switch format {
        case .claudeCode, .json:
            let top: String
            if case .json(let t, _) = format { top = t } else { top = "mcpServers" }
            guard let root = try? OrderedJSON.parse(Data(text.utf8)), let e = root[top]?[Self.entry] else { return [] }
            return Self.strings(in: e)
        case .toml:
            let lines = text.components(separatedBy: "\n")
            guard let start = lines.firstIndex(where: { Self.tomlTable($0) == ["mcp_servers", Self.entry] }) else { return [] }
            return lines[(start + 1)...].prefix { Self.tomlTable($0) == nil }.flatMap(Self.values)
        case .yaml(let section, _):
            let lines = text.components(separatedBy: "\n")
            guard let r = Self.yamlRange(of: Self.entry, in: section, lines: lines) else { return [] }
            return lines[r].flatMap(Self.values)
        }
    }

    /// The text values on one TOML or YAML line: quoted ones without their quotes, plain ones
    /// cut at the list and map signs.
    static func values(_ line: String) -> [String] {
        var out: [String] = [], plain = "", quoted = ""
        var quote: Character?
        let line = Array(withoutComment(line))
        var i = 0
        func endPlain() {
            var s = plain.trimmingCharacters(in: .whitespacesAndNewlines)
            if s.hasPrefix("- ") { s = String(s.dropFirst(2)).trimmingCharacters(in: .whitespaces) }
            if !s.isEmpty { out.append(s) }
            plain = ""
        }
        while i < line.count {
            let c = line[i]
            let next: Character? = i + 1 < line.count ? line[i + 1] : nil
            if let q = quote {
                if q == "\"", c == "\\", let next { quoted.append(next); i += 1 }
                else if c == q, q == "'", next == "'" { quoted.append(c); i += 1 }
                else if c == q { out.append(quoted); quoted = ""; quote = nil }
                else { quoted.append(c) }
            } else if (c == "\"" || c == "'") && ["", "-"].contains(plain.trimmingCharacters(in: .whitespaces)) {
                plain = ""; quote = c
            } else if "[]{},=".contains(c) || (c == ":" && (next == nil || next == " ")) {
                endPlain()
            } else {
                plain.append(c)
            }
            i += 1
        }
        endPlain()
        return out
    }

    /// The line without its `#` comment; a `#` inside a quoted string stays. TOML and YAML
    /// both start a comment this way.
    static func withoutComment(_ line: String) -> String {
        var quote: Character?
        var escaped = false
        for (i, c) in zip(line.indices, line) {
            if let q = quote {
                if escaped { escaped = false } else if c == "\\" && q == "\"" { escaped = true } else if c == q { quote = nil }
            } else if c == "\"" || c == "'" {
                quote = c
            } else if c == "#" {
                return String(line[..<i])
            }
        }
        return line
    }

    /// Every string value inside a JSON value.
    static func strings(in json: OrderedJSON) -> [String] {
        switch json {
        case .object(let pairs): return pairs.flatMap { strings(in: $0.value) }
        case .array(let items): return items.flatMap { strings(in: $0) }
        case .literal(let raw):
            guard raw.hasPrefix("\""), let s = try? JSONDecoder().decode(String.self, from: Data(raw.utf8)) else { return [] }
            return [s]
        }
    }

    /// A copy of the app that macOS runs from a hidden, random place (opened from Downloads
    /// without moving it first). Its path is gone after the next start, so no agent may get it.
    public static var appIsTranslocated: Bool { translocationRefusal(serverPath: argument) != nil }

    /// Why nothing that names the server may be handed out from this copy (Connect, Copy the
    /// line, Copy for Claude), or nil when it may.
    public static func translocationRefusal(serverPath: String) -> String? {
        guard serverPath.contains("/AppTranslocation/") else { return nil }
        return "Move Personal Ops Manual to Applications and open it from there first: this copy runs from a hidden place that is gone after the next start. Nothing was changed or copied."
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
            return "claude mcp add --scope user \(Self.entry) -- \(Self.shellQuoted(tool)) \(Self.shellQuoted(Self.argument))"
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
        var lines = ["[mcp_servers.\(entry)]", "command = \(tomlString(tool))", "args = [\(tomlString(argument))]"]
        if enabled { lines.append("enabled = true") }
        return lines.joined(separator: "\n")
    }

    /// One word for the shell, whatever it holds (spaces, quotes): `'...'`.
    static func shellQuoted(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func tomlString(_ s: String) -> String {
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
                // Only a plain object with a plain object of servers is changed; anything else
                // would be replaced by a new one-key object.
                guard case .object = root else { throw Self.notAnObject(fileURL(home: home)) }
                // null is a valid empty list (2.5.0 took it); an array or a number is not.
                var servers = root[top] ?? .object([])
                if servers == .literal("null") { servers = .object([]) }
                guard case .object = servers else { throw Self.notAnObject(fileURL(home: home)) }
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
                guard case .object = root, case .object(let pairs) = root[top] ?? .object([]) else { throw Self.notAnObject(fileURL(home: home)) }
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
        do { old = try SafeFile.readText(url) ?? "" } catch {
            throw ConnectError.unreadable("Could not read \(url.lastPathComponent), so it was left alone. Use Copy the line and paste it in by hand.")
        }
        // Windows line ends: edit with plain ones, write back with the file's own.
        let crlf = old.contains("\r\n")
        var new = try edit(crlf ? old.replacingOccurrences(of: "\r\n", with: "\n") : old)
        if crlf { new = new.replacingOccurrences(of: "\n", with: "\r\n") }
        guard new != old else { return }
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // The copy is the file as it was, made once and never overwritten. A later connect, even
        // over a hand-edited entry, still keeps that first copy.
        let backup = url.appendingPathExtension(Self.backupSuffix)
        // A linked file (dotfiles): the copy is of the file it points at, and the change goes
        // there too, so the link stays a link.
        if fm.fileExists(atPath: url.path), !fm.fileExists(atPath: backup.path) {
            try fm.copyItem(at: SafeFile.realURL(url), to: backup)
        }
        // A file that started with a byte order mark keeps it.
        try SafeFile.write((SafeFile.hasBOM(url) ? SafeFile.bom : Data()) + Data(new.utf8), to: url)
    }

    private static func notAnObject(_ url: URL) -> ConnectError {
        .unreadable("\(url.lastPathComponent) is not laid out as this app expects (its servers are not a plain list of names), so it was left alone. Use Copy the line and paste it in by hand.")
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
        // Newlines too: a file with Windows line ends leaves "\r" on every line.
        let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.hasPrefix("["), !t.hasPrefix("[[") else { return nil }
        // The first "]" outside quotes closes the header; after it only a comment may follow.
        var quote: Character?
        var close: String.Index?
        for i in t.indices.dropFirst() {
            let c = t[i]
            if let q = quote { if c == q { quote = nil } } else if c == "\"" || c == "'" { quote = c } else if c == "]" { close = i; break }
        }
        guard let close else { return nil }
        let rest = t[t.index(after: close)...].trimmingCharacters(in: .whitespacesAndNewlines)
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
        while end > start + 1, lines[end - 1].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { end -= 1 }
        var out = lines
        out.removeSubrange(start..<end)
        if start > 0, start < out.count, out[start - 1].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           out[start].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { out.remove(at: start) }
        return out
    }

    // MARK: YAML, only as much as these two files need

    private static func indentOf(_ line: String) -> Int { line.prefix { $0 == " " }.count }
    private static func isContent(_ line: String) -> Bool {
        // Newlines too: a file with Windows line ends leaves "\r" on every line.
        let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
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
            isContent(lines[$0]) && isKeyLine(lines[$0], key: key)
        }) else { return nil }
        let level = indentOf(lines[start])
        var end = start + 1
        while end < s.end, !(isContent(lines[end]) && indentOf(lines[end]) <= level) { end += 1 }
        return start..<end
    }

    /// `key:` alone, or followed by a value or a comment (`key: {cmd: ...}`, `key:  # mine`),
    /// the key also in quotes.
    static func isKeyLine(_ line: String, key: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
        for k in [key, "'\(key)'", "\"\(key)\""] where t.hasPrefix(k + ":") {
            let rest = t.dropFirst(k.count + 1)
            if rest.isEmpty || rest.first == " " || rest.first == "\t" { return true }
        }
        return false
    }

    /// A section header Connect may turn into a block: bare `section:` or `section: {}`, either
    /// with a comment after it (`mcp_servers:  # mine`). Anything else
    /// (`mcp_servers: {wake: {...}}`) is left alone.
    static func yamlHeaderIsEmpty(_ line: String, section: String) -> Bool {
        guard let rest = yamlHeaderValue(line, section: section) else { return false }
        return rest.isEmpty || rest == "{}"
    }

    /// What follows `section:` on its header line, without a trailing comment; nil when the
    /// line is not that header.
    static func yamlHeaderValue(_ line: String, section: String) -> String? {
        let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.hasPrefix(section + ":") else { return nil }
        var rest = String(t.dropFirst(section.count + 1))
        if rest.hasPrefix("#") { rest = "" }
        // A YAML comment starts at a "#" after a space or tab.
        if let r = rest.range(of: #"[ \t]#"#, options: .regularExpression) { rest = String(rest[..<r.lowerBound]) }
        return rest.trimmingCharacters(in: .whitespaces)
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
            // "extensions: {}" becomes a block; a comment after the header stays.
            if yamlHeaderValue(lines[s.header], section: section) == "{}" { lines[s.header] = section + ":" }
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
