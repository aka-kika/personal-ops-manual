import Darwin
import os

/// A Mac app starts with a soft limit of 256 open files. When they run out, SwiftUI cannot
/// even read its symbol bundle and the system stops the app ("SFSymbols.framework has no
/// CoreGlyphs bundle"): what happened to 2.4.3 at 251 pages, when the folder watcher still
/// held one file per page. The watcher no longer does; this is the belt to those braces.
enum OpenFileLimit {
    static let target: rlim_t = 8192

    /// Raises the soft limit toward the hard one, capped at `target`. Never lowers it, never fails loudly.
    @discardableResult
    static func raise() -> rlim_t {
        var limit = rlimit()
        guard getrlimit(RLIMIT_NOFILE, &limit) == 0 else { return 0 }
        let wanted = min(target, limit.rlim_max)
        guard limit.rlim_cur < wanted else { return limit.rlim_cur }
        limit.rlim_cur = wanted
        if setrlimit(RLIMIT_NOFILE, &limit) != 0 {
            Logger(subsystem: "com.kikalab.opsmanual", category: "OpenFileLimit")
                .warning("Could not raise the open-file limit to \(wanted): errno \(errno)")
        }
        var now = rlimit()
        getrlimit(RLIMIT_NOFILE, &now)
        return now.rlim_cur
    }
}
