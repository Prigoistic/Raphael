import Foundation

/// Classifies `ps` command lines: which executable a command resolves to,
/// through env assignments, `env`, `sh -c` and interpreter wrappers.
enum AgentCommandLine {
    static func containsNeedle(_ command: String, needles: [String]) -> Bool {
        let normalizedNeedles = Set(
            needles
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
        )
        guard !normalizedNeedles.isEmpty else { return false }
        let folded = unquotedLowercase(command)
        guard normalizedNeedles.contains(where: folded.contains) else { return false }

        let tokens = splitTokens(command)
        guard !tokens.isEmpty else { return false }
        return executableTokenPaths(from: tokens, depth: 0).contains { normalizedNeedles.contains(basename($0)) }
    }

    /// True when the command's resolved executable lives inside a macOS `.app` bundle.
    ///
    /// Agent CLIs are matched by scanning `ps` command lines for a needle, but a GUI
    /// app can basename to the same needle: `/Applications/Claude.app/Contents/MacOS/Claude`
    /// and each `Claude Helper` renderer both reduce to "claude". Bundle location
    /// separates them without depending on a tty.
    static func isAppBundleExecutable(_ command: String) -> Bool {
        executableTokenPaths(from: splitTokens(command), depth: 0).contains { token in
            token.trimmingCharacters(in: quoteCharacters).lowercased().contains(".app/contents/")
        }
    }

    /// Claude Code's background daemon and its pre-warmed spare sessions run
    /// without a terminal but hold no conversation.
    static func isClaudeInfrastructure(_ command: String) -> Bool {
        let tokens = splitTokens(command)
        guard tokens.count > 1, basename(tokens[0]) == "claude" else { return false }
        return tokens[1] == "daemon" || tokens.contains("--bg-spare")
    }

    static func splitTokens(_ command: String) -> [String] {
        var out: [String] = []
        out.reserveCapacity(8)
        var current = ""
        var quote: Character?
        var escaping = false

        for ch in command {
            if escaping {
                current.append(ch)
                escaping = false
                continue
            }
            if ch == "\\" && quote != "'" {
                escaping = true
                continue
            }
            if let currentQuote = quote {
                if ch == currentQuote {
                    quote = nil
                } else {
                    current.append(ch)
                }
                continue
            }
            if ch == "\"" || ch == "'" {
                quote = ch
                continue
            }
            if ch == " " || ch == "\t" {
                appendToken(current, into: &out)
                current.removeAll(keepingCapacity: true)
                continue
            }
            current.append(ch)
        }

        if escaping { current.append("\\") }
        appendToken(current, into: &out)
        return out
    }

    /// Lowercased last path component of a token, matching `URL(fileURLWithPath:)`
    /// without touching the file system: absolute paths are taken as written,
    /// relative paths have `.` and `..` resolved. A relative token that resolves
    /// to its working directory has no name.
    static func basename(_ token: String) -> String {
        let stripped = token.trimmingCharacters(in: quoteCharacters)
        let components = stripped.split(separator: "/")
        if stripped.hasPrefix("/") {
            return components.last?.lowercased() ?? "/"
        }
        var resolved: [Substring] = []
        for component in components where component != "." {
            if component == ".." {
                _ = resolved.popLast()
            } else {
                resolved.append(component)
            }
        }
        return resolved.last?.lowercased() ?? ""
    }

    private static let quoteCharacters = CharacterSet(charactersIn: "\"'")

    /// The command lowercased with quoting and escape characters removed, so any
    /// executable basename `splitTokens` can produce is a substring of it.
    private static func unquotedLowercase(_ command: String) -> String {
        var folded = command.lowercased()
        folded.removeAll { $0 == "\\" || $0 == "\"" || $0 == "'" }
        return folded
    }

    /// The unshortened executable tokens a command resolves to: the direct
    /// executable, then a shell `-c` payload's or a wrapper's target.
    private static func executableTokenPaths(from tokens: [String], depth: Int) -> [String] {
        guard !tokens.isEmpty, depth < 2 else { return [] }
        var index = 0

        while index < tokens.count, isEnvironmentAssignmentToken(tokens[index]) {
            index += 1
        }

        if index < tokens.count, basename(tokens[index]) == "env" {
            index += 1
            while index < tokens.count {
                let token = tokens[index]
                if token.hasPrefix("-") || isEnvironmentAssignmentToken(token) {
                    index += 1
                    continue
                }
                break
            }
        }

        guard index < tokens.count else { return [] }
        let executableToken = tokens[index]
        let executable = basename(executableToken)
        guard !executable.isEmpty else { return [] }

        var out: [String] = [executableToken]
        if shellExecutables.contains(executable),
           let commandString = shellCommandString(from: tokens, startAt: index + 1) {
            out.append(contentsOf: executableTokenPaths(from: splitTokens(commandString), depth: depth + 1))
            return out
        }
        if wrapperExecutables.contains(executable),
           let wrapped = firstWrappedExecutableToken(from: tokens, startAt: index + 1, wrapperExecutable: executable) {
            out.append(wrapped)
        }
        return out
    }

    private static func appendToken(_ token: String, into out: inout [String]) {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        out.append(trimmed)
    }

    private static func isEnvironmentAssignmentToken(_ token: String) -> Bool {
        guard let eq = token.firstIndex(of: "="), eq != token.startIndex else { return false }
        let key = token[..<eq]
        guard key.first == "_" || (key.first?.isLetter ?? false) else { return false }
        return key.dropFirst().allSatisfy { $0 == "_" || $0.isLetter || $0.isNumber }
    }

    private static func firstWrappedExecutableToken(from tokens: [String],
                                                    startAt start: Int,
                                                    wrapperExecutable: String) -> String? {
        var idx = start
        var canSkipWrapperSubcommand = true
        let skipSubcommands = wrapperSubcommandSkips[wrapperExecutable] ?? []
        while idx < tokens.count {
            let token = tokens[idx]
            if token.hasPrefix("-") || isEnvironmentAssignmentToken(token) {
                idx += 1
                continue
            }
            if canSkipWrapperSubcommand, skipSubcommands.contains(basename(token)) {
                canSkipWrapperSubcommand = false
                idx += 1
                continue
            }
            return token
        }
        return nil
    }

    private static func shellCommandString(from tokens: [String], startAt start: Int) -> String? {
        var idx = start
        while idx < tokens.count {
            if shellCommandFlags.contains(tokens[idx]) {
                let next = idx + 1
                return next < tokens.count ? tokens[next] : nil
            }
            idx += 1
        }
        return nil
    }

    private static let shellCommandFlags: Set<String> = ["-c", "-lc", "-ic", "-lxc", "-xc"]

    private static let shellExecutables: Set<String> = [
        "bash", "sh", "zsh", "fish", "ksh", "dash", "tcsh"
    ]

    private static let wrapperExecutables: Set<String> = [
        "node", "bun", "deno", "python", "python3", "ruby", "perl", "npx", "pnpm", "npm", "yarn", "yarnpkg", "uv", "uvx", "tsx"
    ]

    private static let wrapperSubcommandSkips: [String: Set<String>] = [
        "pnpm": ["dlx", "exec"],
        "npm": ["exec", "x"],
        "yarn": ["dlx", "exec"],
        "yarnpkg": ["dlx", "exec"]
    ]
}
