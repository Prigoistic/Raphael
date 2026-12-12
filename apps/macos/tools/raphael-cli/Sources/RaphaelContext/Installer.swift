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
            guard !dryRun else { return "would write: \(file.url.path)" }
            try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try file.text.write(to: file.url, atomically: true, encoding: .utf8)
            return "wrote: \(file.url.path)"
        }.joined(separator: "\n")
    }

    func removeSlashCommand(_ target: String) throws -> String {
        try SlashCommand.files(for: target, home: home).map { file in
            guard !dryRun else { return "would remove: \(file.url.path)" }
            guard FileManager.default.fileExists(atPath: file.url.path) else { return "absent: \(file.url.path)" }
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
        process.waitUntilExit()
        let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard process.terminationStatus == 0 else { throw ContextError("\(line) failed: \(text)") }
        return "ran: \(line)\(text.isEmpty ? "" : "\n\(text)")"
    }
}
