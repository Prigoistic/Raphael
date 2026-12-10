import CoreServices
import Foundation

/// Reports changes under agent session roots (FSEvents) and exits of known
/// agent processes (kqueue `NOTE_EXIT` via `DispatchSourceProcess`).
final class PresenceChangeWatcher: @unchecked Sendable {
    enum Change: Sendable {
        case files
        case transcriptCreated
        case processExit
    }

    private let queue = DispatchQueue(label: "raphael.presence-watcher", qos: .utility)
    private let onChange: @Sendable (Change) -> Void
    private var stream: FSEventStreamRef?
    private var watchedPaths: [String] = []
    private var processSources: [Int32: DispatchSourceProcess] = [:]

    init(onChange: @escaping @Sendable (Change) -> Void) {
        self.onChange = onChange
    }

    deinit {
        stopStream()
        processSources.values.forEach { $0.cancel() }
    }

    func watch(directories: [String]) {
        let existing = Array(Set(directories.filter { path in
            var isDirectory: ObjCBool = false
            return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
        })).sorted()
        queue.async { [self] in
            guard existing != watchedPaths else { return }
            stopStream()
            watchedPaths = existing
            startStream()
        }
    }

    func watch(pids: Set<Int32>) {
        queue.async { [self] in
            for (pid, source) in processSources where !pids.contains(pid) {
                source.cancel()
                processSources[pid] = nil
            }
            for pid in pids where processSources[pid] == nil {
                let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: queue)
                source.setEventHandler { [weak self] in
                    guard let self else { return }
                    processSources[pid]?.cancel()
                    processSources[pid] = nil
                    onChange(.processExit)
                }
                processSources[pid] = source
                source.resume()
            }
        }
    }

    func stop() {
        queue.async { [self] in
            stopStream()
            watchedPaths = []
            processSources.values.forEach { $0.cancel() }
            processSources = [:]
        }
    }

    private func startStream() {
        guard !watchedPaths.isEmpty else { return }
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
            guard let info else { return }
            let watcher = Unmanaged<PresenceChangeWatcher>.fromOpaque(info).takeUnretainedValue()
            let cPaths = paths.assumingMemoryBound(to: UnsafePointer<CChar>.self)
            let created = (0..<count).contains { index in
                PresenceChangeWatcher.isTranscriptCreation(path: String(cString: cPaths[index]), flags: flags[index])
            }
            watcher.onChange(created ? .transcriptCreated : .files)
        }
        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            callback,
            &context,
            watchedPaths as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.5,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagNoDefer | kFSEventStreamCreateFlagFileEvents)
        ) else { return }
        FSEventStreamSetDispatchQueue(stream, queue)
        FSEventStreamStart(stream)
        self.stream = stream
    }

    /// Subagent transcripts belong to a session whose process is already known.
    static func isTranscriptCreation(path: String, flags: FSEventStreamEventFlags) -> Bool {
        let created = FSEventStreamEventFlags(kFSEventStreamEventFlagItemCreated)
        let isFile = FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsFile)
        guard flags & created != 0, flags & isFile != 0 else { return false }
        return path.hasSuffix(".jsonl") && !path.contains("/subagents/")
    }

    private func stopStream() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }
}
