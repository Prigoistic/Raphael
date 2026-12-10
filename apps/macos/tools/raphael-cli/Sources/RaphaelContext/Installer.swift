import Foundation

public struct Installer {
    public static let serverName = "raphael"

    let executable: String
    let dryRun: Bool

    public init(executable: String, dryRun: Bool) {
        self.executable = executable
        self.dryRun = dryRun
    }

    func addCommand(_ target: String) throws -> [String] {
        switch target {
        case "claude": ["claude", "mcp", "add", "--scope", "user", Self.serverName, "--", executable, "mcp"]
        case "codex": ["codex", "mcp", "add", Self.serverName, "--", executable, "mcp"]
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

    public func install(_ target: String) throws -> String { try run(addCommand(target)) }
    public func uninstall(_ target: String) throws -> String { try run(removeCommand(target)) }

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
