import Foundation

/// The read-only MCP server that ships inside the app (mcp/dist/ops-manual-mcp.mjs, one bundled
/// file made from mcp/server.mjs by scripts/bundle-mcp.sh), and the Node that runs it.
enum OpsServer {
    /// `<app>/Contents/Resources/ops-manual-mcp.mjs`
    static var script: URL {
        (Bundle.main.resourceURL ?? Bundle.main.bundleURL).appendingPathComponent("ops-manual-mcp.mjs")
    }

    static var isBundled: Bool { FileManager.default.fileExists(atPath: script.path) }

    /// Node 18 or newer, by its full path: agents start servers without the login shell's PATH.
    /// The usual places first, then the login shell's own answer.
    nonisolated static func findNode(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> String? {
        let fm = FileManager.default
        let known = [
            "/opt/homebrew/bin/node", "/usr/local/bin/node",
            home.appendingPathComponent(".local/bin/node").path,
            home.appendingPathComponent(".volta/bin/node").path,
        ]
        if let found = known.first(where: { fm.isExecutableFile(atPath: $0) && majorVersion($0) >= 18 }) { return found }
        let (ok, text) = run("/bin/zsh", ["-lc", "command -v node"])
        let path = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ok, path.hasPrefix("/"), fm.isExecutableFile(atPath: path), majorVersion(path) >= 18 else { return nil }
        return path
    }

    /// `v22.1.0` gives 22; 0 when it does not answer.
    nonisolated static func majorVersion(_ node: String) -> Int {
        let (ok, text) = run(node, ["--version"])
        guard ok else { return 0 }
        let digits = text.trimmingCharacters(in: .whitespacesAndNewlines).dropFirst().prefix { $0.isNumber }
        return Int(digits) ?? 0
    }

    nonisolated static func run(_ executable: String, _ arguments: [String]) -> (ok: Bool, text: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: executable)
        p.arguments = arguments
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return (false, error.localizedDescription) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus == 0, String(decoding: data, as: UTF8.self))
    }
}
