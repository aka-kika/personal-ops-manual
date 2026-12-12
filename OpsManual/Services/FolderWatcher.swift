import CoreServices
import Foundation
import os

/// Watches one folder's own files with a single FSEventStream and calls back on the main actor
/// after a quiet period.
///
/// One stream for the whole folder, whatever its size: it holds no file descriptor per page.
/// (Up to 2.4.3 the watcher opened one descriptor per page; at 251 pages the app hit the
/// 256 open-file limit of a Mac app and crashed at start, before SwiftUI could load its
/// symbols.) File-level events cover a page edited in place, added, renamed or deleted, and a
/// locked (read-only) folder, since watching never writes.
final class FolderWatcher: @unchecked Sendable {
    private static let log = Logger(subsystem: "com.kikalab.opsmanual", category: "FolderWatcher")

    private struct State {
        var stopped = false
        var pending: Task<Void, Never>?
    }

    /// Handed to FSEvents as the stream's context; holds the watcher weakly so an event that
    /// arrives while the watcher goes away finds nil instead of freed memory.
    private final class Box: @unchecked Sendable {
        weak var owner: FolderWatcher?
    }

    private let url: URL
    /// The folder's real path (FSEvents reports /private/var for /var, and so on).
    private let rootPath: String
    private let queue = DispatchQueue(label: "com.kikalab.opsmanual.folderwatcher", qos: .utility)
    private var stream: FSEventStreamRef?
    /// False when the folder is missing or the stream could not start: the app does not see
    /// external edits by itself and reloads when it comes to the front instead
    /// (DocumentStore.reloadIfNotWatching).
    let isActive: Bool
    private let state = OSAllocatedUnfairLock(initialState: State())
    private let debounce: Duration
    private let onChange: @MainActor () -> Void

    init(url: URL, debounce: Duration = .milliseconds(300), onChange: @escaping @MainActor () -> Void) {
        self.url = url
        self.debounce = debounce
        self.onChange = onChange
        // realpath, as FSEvents reports it (Foundation's resolvingSymlinksInPath turns
        // /private/tmp back into /tmp, and then no event would match).
        if let real = realpath(url.path, nil) {
            rootPath = String(cString: real)
            free(real)
        } else {
            rootPath = url.standardizedFileURL.path
        }

        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            isActive = false
            Self.log.warning("Cannot watch \(url.path, privacy: .public): no such folder. External changes reload when the app comes to the front.")
            return
        }

        let box = Box()
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passRetained(box).toOpaque(),
            retain: nil,
            release: { info in
                guard let info else { return }
                Unmanaged<Box>.fromOpaque(info).release()
            },
            copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
            guard let info else { return }
            let box = Unmanaged<Box>.fromOpaque(info).takeUnretainedValue()
            guard let watcher = box.owner else { return }
            let list = unsafeBitCast(paths, to: NSArray.self) as? [String] ?? []
            let events = (0..<count).map { (path: $0 < list.count ? list[$0] : "", flags: flags[$0]) }
            watcher.handle(events)
        }
        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes
                | kFSEventStreamCreateFlagWatchRoot | kFSEventStreamCreateFlagNoDefer)
        guard let created = FSEventStreamCreate(
            kCFAllocatorDefault, callback, &context, [rootPath] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.05, flags)
        else {
            Unmanaged.passUnretained(box).release()
            isActive = false
            Self.log.warning("Cannot watch \(url.path, privacy: .public): FSEventStreamCreate failed. External changes reload when the app comes to the front.")
            return
        }
        FSEventStreamSetDispatchQueue(created, queue)
        guard FSEventStreamStart(created) else {
            FSEventStreamInvalidate(created)
            FSEventStreamRelease(created)
            isActive = false
            Self.log.warning("Cannot watch \(url.path, privacy: .public): FSEventStreamStart failed. External changes reload when the app comes to the front.")
            return
        }
        stream = created
        isActive = true
        box.owner = self
    }

    /// Reacts to the folder itself and the files directly in it, as the old per-file watcher
    /// did; changes deeper down (the _inbox folder has its own watcher) are left alone.
    private func handle(_ events: [(path: String, flags: FSEventStreamEventFlags)]) {
        let rootChanged = FSEventStreamEventFlags(kFSEventStreamEventFlagRootChanged | kFSEventStreamEventFlagMustScanSubDirs)
        let relevant = events.contains { event in
            if event.flags & rootChanged != 0 { return true }
            let path = event.path.hasSuffix("/") ? String(event.path.dropLast()) : event.path
            return path == rootPath || (path as NSString).deletingLastPathComponent == rootPath
        }
        if relevant { schedule() }
    }

    private func schedule() {
        let delay = debounce
        let callback = onChange
        let newTask = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await callback()
        }
        state.withLock { s in
            s.pending?.cancel()
            if s.stopped {
                newTask.cancel()
            } else {
                s.pending = newTask
            }
        }
    }

    /// Idempotent: safe to call more than once (stop() then deinit's own stop() call).
    func stop() {
        let alreadyStopped = state.withLock { s -> Bool in
            let was = s.stopped
            s.stopped = true
            s.pending?.cancel()
            s.pending = nil
            return was
        }
        guard !alreadyStopped, let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }

    deinit { stop() }
}
