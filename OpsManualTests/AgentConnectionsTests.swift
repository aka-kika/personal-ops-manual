import XCTest
@testable import OpsManual

/// The config writers behind Settings > Agents (2.5.1 review fixes: A3, A4, A7, A10, A11, A12).
final class AgentConnectionsTests: XCTestCase {
    var home: URL!
    /// A Node that is there on every Mac the tests run on.
    var node: String { home.appendingPathComponent("bin/node").path }

    override func setUp() async throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent("opsmanual-connect-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home.appendingPathComponent("bin"), withIntermediateDirectories: true)
        try Data().write(to: URL(fileURLWithPath: node))
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: home)
    }

    private func host(_ id: String) -> AgentHost { AgentHost.all.first { $0.id == id }! }

    private func put(_ text: String, for host: AgentHost) throws {
        let url = host.fileURL(home: home)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    private func read(_ host: AgentHost) throws -> String { try String(contentsOf: host.fileURL(home: home), encoding: .utf8) }

    // A3: a linked config (dotfiles) stays a link; the file it points at gets the entry.
    func testLinkedConfigStaysALink() throws {
        let cursor = host("cursor")
        let real = home.appendingPathComponent("dotfiles/mcp.json")
        try FileManager.default.createDirectory(at: real.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "{\n  \"mcpServers\": {}\n}\n".write(to: real, atomically: true, encoding: .utf8)
        let url = cursor.fileURL(home: home)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: url, withDestinationURL: real)
        try cursor.connect(tool: node, home: home)
        XCTAssertTrue(SafeFile.isLink(url))
        XCTAssertTrue(try String(contentsOf: real, encoding: .utf8).contains(AgentHost.entry))
    }

    // A4: a config whose root or server table is not an object is left alone.
    func testConfigThatIsNotAnObjectIsLeftAlone() throws {
        let cursor = host("cursor")
        for text in ["[1, 2, 3]\n", "{\n  \"mcpServers\": [\"keep\"]\n}\n"] {
            try put(text, for: cursor)
            XCTAssertThrowsError(try cursor.connect(tool: node, home: home), text)
            XCTAssertEqual(try read(cursor), text)
        }
    }

    // A7: the copied line for Claude Code survives the space in "Personal Ops Manual.app".
    func testClaudeCodeLineIsQuoted() {
        let line = host("claude-code").setup(tool: "/opt/my node/bin/node")
        XCTAssertTrue(line.contains("-- '/opt/my node/bin/node' '\(AgentHost.argument)'"), line)
        XCTAssertEqual(AgentHost.shellQuoted("it's"), "'it'\\''s'")
    }

    // A10: an entry left by a moved or deleted copy of the app is not "Connected".
    func testEntryForAnotherAppPathIsNotConnected() throws {
        let cursor = host("cursor")
        try put("{\n  \"mcpServers\": {\n    \"personal-ops-manual\": {\n      \"command\": \"node\",\n      \"args\": [\"/Users/x/Downloads/Personal Ops Manual.app/Contents/Resources/ops-manual-mcp.mjs\"]\n    }\n  }\n}\n", for: cursor)
        XCTAssertTrue(cursor.hasEntry(home: home))
        XCTAssertEqual(cursor.status(home: home), .ready)
        try cursor.connect(tool: node, home: home)
        XCTAssertEqual(cursor.status(home: home), .connected)
    }

    /// The entry as each kind of file writes it, for a server and a Node of the test's choice.
    private func entry(_ id: String, server: String, node: String) -> String {
        switch id {
        case "grok": "[mcp_servers.personal-ops-manual]\ncommand = \"\(node)\"\nargs = [\"\(server)\"]\n"
        case "opencode": "{\"mcp\": {\"personal-ops-manual\": {\"type\": \"local\", \"command\": [\"\(node)\", \"\(server)\"]}}}"
        case "goose": "extensions:\n  personal-ops-manual:\n    cmd: \(node)\n    args:\n      - \(server)\n    timeout: 300\n"
        case "hermes": "mcp_servers:\n  personal-ops-manual:\n    command: '\(node)'\n    args: ['\(server)']\n"
        default: "{\"mcpServers\": {\"personal-ops-manual\": {\"command\": \"\(node)\", \"args\": [\"\(server)\"]}}}"
        }
    }

    // A server in another place (a clone of the repo) is Connected while its file and its Node
    // are there, and not one moment longer.
    func testAServerInAnotherPlaceIsConnectedWhileItsFilesAreThere() throws {
        let server = home.appendingPathComponent("my repo/mcp/server.mjs")
        try FileManager.default.createDirectory(at: server.deletingLastPathComponent(), withIntermediateDirectories: true)
        for h in AgentHost.all {
            try Data().write(to: server)
            try put(entry(h.id, server: server.path, node: node), for: h)
            XCTAssertFalse(h.entryPointsHere(home: home), h.id)
            XCTAssertEqual(h.status(home: home), .connected, h.id)
            try put(entry(h.id, server: server.path, node: "node"), for: h)
            XCTAssertEqual(h.status(home: home), .connected, "\(h.id): Node by name")
            try put(entry(h.id, server: server.path, node: "/nowhere/bin/node"), for: h)
            XCTAssertEqual(h.status(home: home), .ready, "\(h.id): Node is gone")
            try put(entry(h.id, server: server.path, node: node), for: h)
            try FileManager.default.removeItem(at: server)
            XCTAssertEqual(h.status(home: home), .ready, "\(h.id): the server is gone")
            XCTAssertTrue(h.hasEntry(home: home), h.id)
        }
    }

    // A deleted app still has its files in the Trash: that is not Connected.
    func testAServerInTheTrashIsNotConnected() throws {
        let server = home.appendingPathComponent(".Trash/Personal Ops Manual.app/ops-manual-mcp.mjs")
        try FileManager.default.createDirectory(at: server.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: server)
        for h in AgentHost.all {
            try put(entry(h.id, server: server.path, node: node), for: h)
            XCTAssertEqual(h.status(home: home), .ready, h.id)
        }
    }

    // A11: an entry written on one line, or with a comment, is seen and removed (Goose, Hermes).
    func testInlineYAMLEntryIsSeenAndRemoved() throws {
        let hermes = host("hermes")
        for line in ["  personal-ops-manual: {command: node, args: ['x']}", "  personal-ops-manual:  # mine\n    command: node"] {
            try put("mcp_servers:\n  other:\n    command: x\n\(line)\nmodel: y\n", for: hermes)
            XCTAssertTrue(hermes.hasEntry(home: home), line)
            try hermes.remove(home: home)
            let text = try read(hermes)
            XCTAssertFalse(text.contains("personal-ops-manual"), text)
            XCTAssertTrue(text.contains("other:") && text.contains("model: y"), text)
        }
    }

    // A8: a command that never answers is cut off, so Settings does not stay busy for good.
    func testHangingCommandIsCutOff() {
        let start = Date()
        let result = OpsServer.run("/bin/sleep", ["30"], timeout: 1)
        XCTAssertFalse(result.ok)
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    // Second review 2: a program that ignores SIGTERM, and a child of it holding the output
    // open, are both gone after the limit.
    // D8: the program and its child each write their process id first, so the test knows both
    // really ran, then checks each id is gone.
    func testAStubbornProgramAndItsChildAreStopped() throws {
        // Digits only: "sleep 51.<m>" must stay one valid number, or sleep exits at once and
        // the test proves nothing (it did, in its first version).
        let m = "\(getpid())\(Int.random(in: 1000...9999))"
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cutoff-\(m)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let program = dir.appendingPathComponent("program.pid").path, child = dir.appendingPathComponent("child.pid").path
        let start = Date()
        let script = "trap '' TERM; echo $$ > '\(program)'; (sh -c 'echo $$ > \"\(child)\"; exec /bin/sleep 41.\(m)' &); /bin/sleep 51.\(m)"
        let result = OpsServer.run("/bin/sh", ["-c", script], timeout: 1)
        XCTAssertFalse(result.ok)
        XCTAssertGreaterThanOrEqual(Date().timeIntervalSince(start), 1, "the program ended before the limit")
        XCTAssertLessThan(Date().timeIntervalSince(start), 6)
        Thread.sleep(forTimeInterval: 1)
        for (file, who) in [(program, "the program"), (child, "its child")] {
            let pid = pid_t((try? String(contentsOfFile: file, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 0
            XCTAssertGreaterThan(pid, 0, "\(who) never started")
            XCTAssertEqual(kill(pid, 0), -1, "\(who) outlived the limit")
        }
        func alive(_ marker: String) -> Bool {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
            p.arguments = ["-f", marker]
            p.standardOutput = FileHandle.nullDevice
            try? p.run(); p.waitUntilExit()
            return p.terminationStatus == 0
        }
        XCTAssertFalse(alive("sleep 51.\(m)"), "the program outlived the limit")
        XCTAssertFalse(alive("sleep 41.\(m)"), "its child outlived the limit")
    }

    // A12: a TOML file with Windows line ends gets no second table.
    // A file that starts with a byte order mark: read as text, connected once, and the mark kept.
    func testAFileWithAByteOrderMarkKeepsIt() throws {
        let bom = "\u{FEFF}"
        for (id, text) in [("cursor", bom + #"{"mcpServers": {"wake": {"command": "x"}}}"#),
                           ("grok", bom + "[mcp_servers.personal-ops-manual]\ncommand = \"node\"\n"),
                           ("hermes", bom + "mcp_servers:\n  personal-ops-manual:\n    command: y\n")] {
            let h = host(id)
            try put(text, for: h)
            XCTAssertEqual(id == "cursor", !h.hasEntry(home: home), id)
            try h.connect(tool: node, home: home)
            let data = try Data(contentsOf: h.fileURL(home: home))
            XCTAssertTrue(data.starts(with: [0xEF, 0xBB, 0xBF]), id)
            XCTAssertEqual(String(decoding: data, as: UTF8.self).components(separatedBy: AgentHost.entry).count, 2, id)
            XCTAssertTrue(h.entryPointsHere(home: home), id)
        }
        XCTAssertNoThrow(try OrderedJSON.parse(Data([0xEF, 0xBB, 0xBF]) + Data("{}".utf8)))
    }

    // D7: "mcpServers": null is an empty list; an array or a number stays refused.
    func testANullServerListTakesTheEntry() throws {
        let cursor = host("cursor")
        try put(#"{"mcpServers": null, "other": 1}"#, for: cursor)
        try cursor.connect(tool: node, home: home)
        XCTAssertTrue(cursor.hasEntry(home: home))
        XCTAssertTrue(try read(cursor).contains("\"other\": 1"))
        for odd in [#"{"mcpServers": []}"#, #"{"mcpServers": 3}"#] {
            try put(odd, for: cursor)
            XCTAssertThrowsError(try cursor.connect(tool: node, home: home), odd)
            XCTAssertEqual(try read(cursor), odd)
        }
    }

    // D5: a path in a comment does not make an entry connected; a "#" inside quotes is no comment.
    func testACommentedPathIsNotConnected() throws {
        let arg = AgentHost.argument
        let grok = host("grok"), hermes = host("hermes")
        try put("[mcp_servers.personal-ops-manual]\ncommand = \"node\"\n# args = [\"\(arg)\"]\nargs = [\"/Volumes/Old/x.mjs\"]\n", for: grok)
        try put("mcp_servers:\n  personal-ops-manual:\n    # was '\(arg)'\n    args: ['/Volumes/Old/x.mjs']\n", for: hermes)
        XCTAssertFalse(grok.entryPointsHere(home: home))
        XCTAssertFalse(hermes.entryPointsHere(home: home))
        try put("[mcp_servers.personal-ops-manual]\nargs = [\"\(arg)\"] # mine\n", for: grok)
        try put("mcp_servers:\n  personal-ops-manual:\n    args: ['\(arg)'] # mine\n", for: hermes)
        XCTAssertTrue(grok.entryPointsHere(home: home))
        XCTAssertTrue(hermes.entryPointsHere(home: home))
        XCTAssertEqual(AgentHost.withoutComment("a = \"x # y\" # z"), "a = \"x # y\" ")
        XCTAssertEqual(AgentHost.withoutComment("a: 'it''s # here' # z"), "a: 'it''s # here' ")
    }

    // D4: Connect, Copy the line and Copy for Claude share one refusal for a hidden copy.
    func testAHiddenCopyOfTheAppIsRefused() {
        XCTAssertNotNil(AgentHost.translocationRefusal(serverPath: "/private/var/folders/x/T/AppTranslocation/ABC/d/Personal Ops Manual.app/Contents/Resources/ops-manual-mcp.mjs"))
        XCTAssertNil(AgentHost.translocationRefusal(serverPath: "/Applications/Personal Ops Manual.app/Contents/Resources/ops-manual-mcp.mjs"))
    }

    // Second review 5: an entry left by a moved copy of the app shows Connect, and the pane
    // still offers Remove for it (AgentsPane shows Remove for every file with the entry).
    func testAStaleEntryIsReadyAndCanBeRemoved() throws {
        let cursor = host("cursor")
        try put(#"{"mcpServers":{"personal-ops-manual":{"command":"node","args":["/Volumes/Old/Personal Ops Manual.app/Contents/Resources/ops-manual-mcp.mjs"]}}}"#, for: cursor)
        XCTAssertEqual(cursor.status(home: home), .ready)
        XCTAssertTrue(cursor.hasEntry(home: home))
        try cursor.remove(home: home)
        XCTAssertFalse(cursor.hasEntry(home: home))
    }

    // Second review 6: TOML and YAML entries are connected only when they run this app's server.
    func testTOMLAndYAMLEntriesPointHereOnlyWithThisServer() throws {
        let grok = host("grok")
        try put("[mcp_servers.personal-ops-manual]\ncommand = \"node\"\nargs = [\"/Volumes/Old/ops-manual-mcp.mjs\"]\n\n[mcp_servers.wake]\nargs = [\"\(AgentHost.argument)\"]\n", for: grok)
        XCTAssertTrue(grok.hasEntry(home: home))
        XCTAssertFalse(grok.entryPointsHere(home: home), "another table's args do not count")
        try grok.connect(tool: node, home: home)
        XCTAssertTrue(grok.entryPointsHere(home: home))
        XCTAssertEqual(grok.status(home: home), .connected)

        for id in ["goose", "hermes"] {
            let yaml = host(id)
            let section = id == "goose" ? "extensions" : "mcp_servers"
            try put("\(section):\n  personal-ops-manual:\n    args: ['/Volumes/Old/ops-manual-mcp.mjs']\n  wake:\n    args: ['\(AgentHost.argument)']\n", for: yaml)
            XCTAssertTrue(yaml.hasEntry(home: home), id)
            XCTAssertFalse(yaml.entryPointsHere(home: home), "\(id): another entry's args do not count")
            try yaml.connect(tool: node, home: home)
            XCTAssertTrue(yaml.entryPointsHere(home: home), id)
        }
    }

    // Second review 1: a comment after the section header is a normal block header.
    func testYAMLHeaderWithACommentTakesTheEntry() throws {
        let goose = host("goose")
        try put("extensions:  # mine\n  wake:\n    enabled: true\n", for: goose)
        try goose.connect(tool: node, home: home)
        let after = try read(goose)
        XCTAssertTrue(after.hasPrefix("extensions:  # mine\n"))
        XCTAssertEqual(after.components(separatedBy: "personal-ops-manual:").count - 1, 1)
        XCTAssertTrue(goose.hasEntry(home: home))
    }

    // Second review 1: in a CRLF file a blank line does not end the section early.
    func testYAMLWithWindowsLineEndsSeesAnEntryAfterABlankLine() throws {
        let hermes = host("hermes")
        try put("mcp_servers:\r\n  wake:\r\n    command: x\r\n\r\n  personal-ops-manual:\r\n    command: y\r\n", for: hermes)
        XCTAssertTrue(hermes.hasEntry(home: home))
        try hermes.connect(tool: node, home: home)
        let after = try read(hermes)
        XCTAssertEqual(after.components(separatedBy: "personal-ops-manual:").count - 1, 1)
        XCTAssertEqual(after.replacingOccurrences(of: "\r\n", with: "").filter { $0 == "\n" || $0 == "\r" }.count, 0)
    }

    func testTOMLWithWindowsLineEndsHasOneTable() throws {
        let grok = host("grok")
        try put("[mcp_servers.personal-ops-manual]\r\ncommand = \"node\"\r\nargs = [\"x\"]\r\n", for: grok)
        XCTAssertTrue(grok.hasEntry(home: home))
        try grok.connect(tool: node, home: home)
        let after = try read(grok)
        XCTAssertEqual(after.components(separatedBy: "[mcp_servers.personal-ops-manual]").count - 1, 1)
        XCTAssertTrue(after.contains("\r\n"))
        XCTAssertEqual(after.replacingOccurrences(of: "\r\n", with: "").filter { $0 == "\n" || $0 == "\r" }.count, 0,
                       "every line still ends in CRLF")
        XCTAssertTrue(grok.hasEntry(home: home))
    }
}

// A22: node that only nvm puts on the PATH (in .zshrc) is still found.
final class FindNodeTests: XCTestCase {
    func testNodeFromNvmIsFound() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("node-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        for version in ["v18.20.0", "v22.1.0"] {
            let bin = home.appendingPathComponent(".nvm/versions/node/\(version)/bin")
            try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
            let node = bin.appendingPathComponent("node")
            try "#!/bin/sh\necho \(version)\n".write(to: node, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: node.path)
        }
        XCTAssertEqual(OpsServer.findNode(home: home, system: [], askShells: false),
                       home.appendingPathComponent(".nvm/versions/node/v22.1.0/bin/node").path)
    }

    private func fakeNode(at path: String, in home: URL, version: String = "v22.1.0") throws -> String {
        let url = home.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "#!/bin/sh\necho \(version)\n".write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url.path
    }

    // Second review 6: each version manager's own folder.
    func testNodeFromFnmAsdfAndMiseIsFound() throws {
        for path in [".local/share/fnm/node-versions/v22.1.0/installation/bin/node",
                     "Library/Application Support/fnm/node-versions/v22.1.0/installation/bin/node",
                     ".asdf/installs/nodejs/22.1.0/bin/node", ".local/share/mise/installs/node/22.1.0/bin/node"] {
            let home = FileManager.default.temporaryDirectory.appendingPathComponent("node-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: home) }
            let node = try fakeNode(at: path, in: home)
            XCTAssertEqual(OpsServer.findNode(home: home, system: [], askShells: false), node, path)
        }
    }

    // D8: Node set up only in .zshrc (read by interactive shells), behind a warning line that
    // starts with "/": the login shell finds none, the interactive one finds this one.
    func testNodeFromAnInteractiveShellBehindAWarning() throws {
        let z = FileManager.default.temporaryDirectory.appendingPathComponent("zdotdir-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: z) }
        let node = try fakeNode(at: "fakebin/node", in: z)
        try "export PATH=/usr/bin:/bin\n".write(to: z.appendingPathComponent(".zprofile"), atomically: true, encoding: .utf8)
        try "echo '/opt/plugins/thing.zsh:3: plugin not found'\nexport PATH=\(z.path)/fakebin:$PATH\n"
            .write(to: z.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)
        let before = ProcessInfo.processInfo.environment["ZDOTDIR"]
        setenv("ZDOTDIR", z.path, 1)
        defer { if let before { setenv("ZDOTDIR", before, 1) } else { unsetenv("ZDOTDIR") } }
        XCTAssertNil(OpsServer.node(inShellOutput: ProcessRunner.run("/bin/zsh", ["-lc", "command -v node"], timeout: 10)?.stdout ?? ""),
                     "the login shell should find no node here")
        XCTAssertEqual(OpsServer.findNode(home: z, system: []), node)
    }

    // D3: an asdf or mise shim picks its version by the folder it runs in, so it is never the
    // answer; the real install behind it is, whatever the shim says from here.
    func testShimsAreNeverTheAnswer() throws {
        for (shim, install) in [(".asdf/shims/node", ".asdf/installs/nodejs/22.1.0/bin/node"),
                                (".local/share/mise/shims/node", ".local/share/mise/installs/node/22.1.0/bin/node")] {
            let home = FileManager.default.temporaryDirectory.appendingPathComponent("node-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: home) }
            _ = try fakeNode(at: shim, in: home, version: "v16.20.0")
            XCTAssertNil(OpsServer.findNode(home: home, system: [], askShells: false), "a shim alone: \(shim)")
            let real = try fakeNode(at: install, in: home)
            XCTAssertEqual(OpsServer.findNode(home: home, system: [], askShells: false), real)
        }
    }

    // Second review 3: what a shell printed: an error line starting with "/" after the real
    // path, or a Node that is too old, does not hide the real one.
    func testNodeFromShellOutputSkipsLinesThatAreNotNode() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("node-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let good = try fakeNode(at: "good/node", in: home)
        let old = try fakeNode(at: "old/node", in: home, version: "v16.0.0")
        XCTAssertEqual(OpsServer.node(inShellOutput: "\(good)\n/Users/x/.zprofile:3: command not found: brew\n"), good)
        XCTAssertEqual(OpsServer.node(inShellOutput: "\(good)\n\(old)\n"), good)
        XCTAssertNil(OpsServer.node(inShellOutput: "\(old)\nnode not found\n"))
        let shim = try fakeNode(at: ".asdf/shims/node", in: home)
        XCTAssertNil(OpsServer.node(inShellOutput: "\(shim)\n"))
    }
}
