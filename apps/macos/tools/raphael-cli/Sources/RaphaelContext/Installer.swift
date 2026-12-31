import Foundation

public struct Installer {
    public static let serverName = "raphael"

    let executable: String
    let dryRun: Bool
    let home: URL

    public init(executable: String, dryRun: Bool, home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.executable = executable
        self.dryRun = dryRun
        self.home = home
    }

    private static func find(_ name: String, path: String) -> String? {
        for folder in path.split(separator: ":") {
            let file = URL(fileURLWithPath: String(folder)).appendingPathComponent(name).path
            var directory: ObjCBool = false
            if FileManager.default.fileExists(atPath: file, isDirectory: &directory),
               !directory.boolValue, FileManager.default.isExecutableFile(atPath: file) {
                return file
            }
        }
        return nil
    }

    public static func executablePath(_ name: String, path: String = ProcessInfo.processInfo.environment["PATH"] ?? "") throws -> String {
        if name.contains("/") { return URL(fileURLWithPath: name).standardizedFileURL.path }
        guard let file = find(name, path: path) else { throw ContextError("Cannot find \(name) on PATH.") }
        return file
    }

    public static func targets(for options: [String], path: String = ProcessInfo.processInfo.environment["PATH"] ?? "") throws -> [String] {
        let supported = ["claude", "codex"]
        let requested = Set(options)
        if let unknown = requested.first(where: { !["--claude", "--codex"].contains($0) }) {
            throw ContextError("Unknown option \(unknown). Use --claude, --codex or --dry-run.")
        }
        let agents = supported.filter { find($0, path: path) != nil }
        if let missing = supported.first(where: { requested.contains("--" + $0) && !agents.contains($0) }) {
            throw ContextError("Cannot find \(missing) on PATH. Install its CLI and try again.")
        }
        guard !agents.isEmpty else {
            throw ContextError("No supported agents found on PATH. Install Claude Code or the Codex CLI, then run raphael setup.")
        }
        return agents.filter { requested.isEmpty || requested.contains("--" + $0) }
    }

    func addCommand(_ target: String) throws -> [String] {
        switch target {
        case "claude": ["claude", "mcp", "add", "--scope", "user", Self.serverName, "--", executable, "mcp"]
        case "codex": ["codex", "mcp", "add", Self.serverName, "--", executable, "mcp"]
        default: throw ContextError("Unknown agent \(target); use --claude or --codex.")
        }
    }

    func lookupCommand(_ target: String) throws -> [String] {
        switch target {
        case "claude": ["claude", "mcp", "get", Self.serverName]
        case "codex": ["codex", "mcp", "get", Self.serverName]
        default: throw ContextError("Unknown agent \(target); use --claude or --codex.")
        }
    }

    func removeCommand(_ target: String) throws -> [String] {
        switch target {
        case "claude": ["claude", "mcp", "remove", "--scope", "user", Self.serverName]
        case "codex": ["codex", "mcp", "remove", Self.serverName]
        default: throw ContextError("Unknown agent \(target); use --claude or --codex.")
        }
    }

    public func install(_ target: String) throws -> String {
        let register = try isRegistered(target) ? "already registered with \(target)" : try run(addCommand(target))
        return [register, try writeSlashCommand(target)].joined(separator: "\n")
    }

    public func uninstall(_ target: String) throws -> String {
        [try run(removeCommand(target)), try removeSlashCommand(target)].joined(separator: "\n")
    }

    func writeSlashCommand(_ target: String) throws -> String {
        try SlashCommand.files(for: target, home: home).map { file in
            if FileManager.default.fileExists(atPath: file.url.path) {
                let existing = try String(contentsOf: file.url, encoding: .utf8)
                return existing == file.text ? "already installed: \(file.url.path)" : "kept custom file: \(file.url.path)"
            }
            guard !dryRun else { return "would write: \(file.url.path)" }
            try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(file.text.utf8).write(to: file.url, options: .withoutOverwriting)
            return "wrote: \(file.url.path)"
        }.joined(separator: "\n")
    }

    func removeSlashCommand(_ target: String) throws -> String {
        try SlashCommand.files(for: target, home: home).map { file in
            guard !dryRun else { return "would remove: \(file.url.path)" }
            guard FileManager.default.fileExists(atPath: file.url.path) else { return "absent: \(file.url.path)" }
            guard try String(contentsOf: file.url, encoding: .utf8) == file.text else {
                return "kept custom file: \(file.url.path)"
            }
            try FileManager.default.removeItem(at: file.url)
            let folder = file.url.deletingLastPathComponent()
            if folder.lastPathComponent == "raphael", (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.isEmpty == true {
                try FileManager.default.removeItem(at: folder)
            }
            return "removed: \(file.url.path)"
        }.joined(separator: "\n")
    }

    private func isRegistered(_ target: String) throws -> Bool {
        guard !dryRun else { return false }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = try lookupCommand(target)
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    private func run(_ command: [String]) throws -> String {
        let line = command.joined(separator: " ")
        guard !dryRun else { return "would run: \(line)" }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = command
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw ContextError("\(line) failed: \(text)") }
        return "ran: \(line)\(text.isEmpty ? "" : "\n\(text)")"
    }
}
