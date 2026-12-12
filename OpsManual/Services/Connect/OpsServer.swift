import Foundation

/// The read-only MCP server that ships inside the app (mcp/dist/ops-manual-mcp.mjs, one bundled
/// file made from mcp/server.mjs by scripts/bundle-mcp.sh), and the Node that runs it.
enum OpsServer {
    /// `<app>/Contents/Resources/ops-manual-mcp.mjs`
    static var script: URL {
        (Bundle.main.resourceURL ?? Bundle.main.bundleURL).appendingPathComponent("ops-manual-mcp.mjs")
    }

    static var isBundled: Bool { FileManager.default.fileExists(atPath: script.path) }

    static let systemNodes = ["/opt/homebrew/bin/node", "/usr/local/bin/node"]

    /// Node 18 or newer, by its full path: agents start servers without the login shell's PATH.
    /// The usual places first, then version managers' folders (nvm, fnm, asdf, mise put node on
    /// the PATH in .zshrc, which a login shell does not read), then the login shell's answer,
    /// and last an interactive shell's (it reads .zshrc; time-limited, its last path line).
    nonisolated static func findNode(home: URL = FileManager.default.homeDirectoryForCurrentUser,
                                     system: [String] = systemNodes, askShells: Bool = true) -> String? {
        let fm = FileManager.default
        let known = system + [
            home.appendingPathComponent(".local/bin/node").path,
            home.appendingPathComponent(".volta/bin/node").path,
        ] + managerNodes(home: home)
        if let found = known.first(where: { fm.isExecutableFile(atPath: $0) && majorVersion($0) >= 18 }) { return found }
        guard askShells else { return nil }
        for flags in ["-lc", "-lic"] {
            // stdout only: a profile's error lines go to stderr and may start with "/" too.
            guard let out = ProcessRunner.run("/bin/zsh", [flags, "command -v node"], timeout: 10) else { continue }
            if let path = node(inShellOutput: out.stdout) { return path }
        }
        return nil
    }

    /// The path a shell printed for node: the lines that start with "/", last first (an
    /// interactive shell may print its own lines before), the first one that is Node 18+.
    /// A version manager's shim is skipped (see managerNodes).
    nonisolated static func node(inShellOutput text: String) -> String? {
        let fm = FileManager.default
        return text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.hasPrefix("/") && !$0.contains("/shims/") }.reversed()
            .first { fm.isExecutableFile(atPath: $0) && majorVersion($0) >= 18 }
    }

    /// Node in the version managers' own install folders, newest version first. Never their
    /// shims: a shim picks the version by the folder it runs in, and an agent starts the server
    /// from its own project folder, so a shim path promises no version at all.
    nonisolated static func managerNodes(home: URL) -> [String] {
        let fm = FileManager.default
        func versions(_ dir: String, bin: String) -> [String] {
            let root = home.appendingPathComponent(dir)
            let names = (try? fm.contentsOfDirectory(atPath: root.path)) ?? []
            return names.sorted { $0.compare($1, options: .numeric) == .orderedDescending }
                .map { root.appendingPathComponent($0).appendingPathComponent(bin).path }
        }
        return versions(".nvm/versions/node", bin: "bin/node")
            + versions(".local/share/fnm/node-versions", bin: "installation/bin/node")
            + versions("Library/Application Support/fnm/node-versions", bin: "installation/bin/node")
            + versions(".asdf/installs/nodejs", bin: "bin/node")
            + versions(".local/share/mise/installs/node", bin: "bin/node")
    }

    /// `v22.1.0` gives 22; 0 when it does not answer.
    nonisolated static func majorVersion(_ node: String) -> Int {
        // Short: one candidate that hangs must not hold up the search.
        let (ok, text) = run(node, ["--version"], timeout: 5)
        guard ok else { return 0 }
        let digits = text.trimmingCharacters(in: .whitespacesAndNewlines).dropFirst().prefix { $0.isNumber }
        return Int(digits) ?? 0
    }

    /// Runs a program with a time limit (a login shell or `claude` that waits for something
    /// would otherwise keep Settings busy for good). Output and errors come back together.
    nonisolated static func run(_ executable: String, _ arguments: [String], timeout: TimeInterval = 30) -> (ok: Bool, text: String) {
        guard FileManager.default.isExecutableFile(atPath: executable) else { return (false, "No such file: \(executable)") }
        guard let out = ProcessRunner.run(executable, arguments, timeout: timeout) else {
            return (false, "It did not answer within \(Int(timeout)) seconds.")
        }
        return (out.status == 0, out.stdout + out.stderr)
    }
}
