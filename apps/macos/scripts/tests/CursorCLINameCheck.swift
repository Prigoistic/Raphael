import Foundation

@main
struct CursorCLINameCheck {
    final class Executor: CommandExecuting {
        let alias: String
        let unrelated: String
        init(alias: String, unrelated: String) { self.alias = alias; self.unrelated = unrelated }
        func run(_ command: [String], cwd: URL?) throws -> CommandResult {
            if command.last == "command -v cursor-agent || true" { return CommandResult(stdout: alias + "\n", stderr: "", exitCode: 0) }
            if command.last == "command -v agent || true" { return CommandResult(stdout: unrelated + "\n", stderr: "", exitCode: 0) }
            if command == [alias, "--help"] { return CommandResult(stdout: "Cursor Agent --resume [chatId] --continue", stderr: "", exitCode: 0) }
            return CommandResult(stdout: "", stderr: "", exitCode: 0)
        }
    }

    static func main() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cursor-cli-name-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let alias = root.appendingPathComponent("cursor-agent")
        let unrelated = root.appendingPathComponent("agent")
        for file in [alias, unrelated] {
            try Data("#!/bin/sh\nexit 0\n".utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        }
        let subject = CursorCLIEnvironment(executor: Executor(alias: alias.path, unrelated: unrelated.path))
        guard subject.resolveBinary(customPath: nil)?.path == alias.path else {
            fatalError("A verified cursor-agent executable must beat an unrelated agent command")
        }
        guard case .success(let probe) = subject.probe(customPath: nil), probe.supportsResume, probe.supportsContinue else {
            fatalError("Cursor CLI alias must retain resume and continue capabilities")
        }
        print("Cursor CLI: 2 executable-discovery behavior checks passed")
    }
}
