import Darwin
import Foundation

/// Fixed export boundary, independent of the user's allowlist. It is deliberately
/// conservative. Pattern checks are not a semantic guarantee about unlabelled secrets.
enum LocalAPIExportPolicy {
    static let deniedNames: Set<String> = [
        "secret", "credential", "passwords", "tokens", "api-keys", "logs", "diagnostics", "telemetry", "scratchpad",
        "reasoning", "analysis", "system", ".env", ".ssh", ".aws", ".gnupg", ".kube", ".git", "secrets", "credentials",
        ".secrets", ".private", "internal", "operations", "operational", "system-prompts", "system_prompts",
        "system-prompt", "system_prompt", "system.md", "developer.md", "auth.json", "config.json", "settings.json",
        "state.vscdb", "soul.md", "identity.md", "heartbeat.md",
    ]
    static let patterns = [
        #"(?i)-----BEGIN (?:[A-Z ]+ )?PRIVATE KEY-----"#,
        #"(?i)\b(?:api[_ -]?key|access[_ -]?token|refresh[_ -]?token|client[_ -]?secret|password|passwd|authorization)\s*[=:]\s*[\"']?[^\s\"']{6,}"#,
        #"\b(?:sk-(?:proj-)?[A-Za-z0-9_-]{16,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[A-Z0-9]{16}|xox[baprs]-[A-Za-z0-9-]{16,})"#,
        #"(?i)\bBearer\s+[A-Za-z0-9._~+/-]{12,}"#,
        #"(?i)<\s*/?\s*(?:system|system_prompt|developer|private|internal|environment_context|analysis|thinking|scratchpad|tool_result|tool_call)\b"#,
        #"(?im)^\s*(?:#{1,6}\s*)?(?:system[ _-]+prompt|developer[ _-]+(?:message|instructions)|private[ _-]+(?:notes|memory|operations)|internal[ _-]+(?:only|operations|records))\b"#,
        #"(?i)\b(?:confidential|not for sharing|private internal|internal operational|do not (?:share|disclose))\b"#,
        #"(?i)[\"']role[\"']\s*:\s*[\"'](?:system|developer)[\"']"#,
    ].map { try! NSRegularExpression(pattern: $0) }

    static func safeText(_ text: String) -> Bool {
        !patterns.contains { $0.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil }
    }
    static func safePath(_ path: String) -> Bool {
        let parts = URL(fileURLWithPath: path).standardizedFileURL.pathComponents.map { $0.lowercased() }
        return !parts.enumerated().contains { i, p in
            deniedNames.contains(p)
                || deniedNames.contains(
                    URL(fileURLWithPath: p).deletingPathExtension().lastPathComponent.replacingOccurrences(
                        of: " ", with: "-"))
                || p.hasPrefix(".env.") || (p == "private" && i > 1) || p.hasSuffix(".pem") || p.hasSuffix(".key")
        }
    }
    static func contained(_ path: String, in root: String) -> Bool {
        let p = URL(fileURLWithPath: path).standardizedFileURL.path
        let r = URL(fileURLWithPath: root).standardizedFileURL.path
        return p == r || p.hasPrefix(r + "/")
    }
    static func acceptableRoot(_ path: String) -> Bool {
        let u = URL(fileURLWithPath: path).standardizedFileURL
        return u.path != "/" && u.path != FileManager.default.homeDirectoryForCurrentUser.path && safePath(u.path)
            && safeText(u.path) && u.resolvingSymlinksInPath().path == u.path
    }
    static func revision(_ url: URL) -> String? {
        var s = stat()
        guard lstat(url.path, &s) == 0, (s.st_mode & S_IFMT) == S_IFREG else { return nil }
        return
            "\(s.st_dev):\(s.st_ino):\(s.st_size):\(s.st_mtimespec.tv_sec):\(s.st_mtimespec.tv_nsec):\(s.st_ctimespec.tv_sec):\(s.st_ctimespec.tv_nsec)"
    }
    static func readFile(_ path: String, root: String) -> (String, String)? {
        let u = URL(fileURLWithPath: path).standardizedFileURL
        guard contained(u.path, in: root), acceptableRoot(root), safePath(path),
            u.resolvingSymlinksInPath().path == u.path,
            let before = revision(u)
        else { return nil }
        let fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var s = stat()
        guard fstat(fd, &s) == 0, (s.st_mode & S_IFMT) == S_IFREG, s.st_size <= 2 * 1024 * 1024,
            let data = try? handle.read(upToCount: 2 * 1024 * 1024 + 1), data.count <= 2 * 1024 * 1024,
            let text = String(data: data, encoding: .utf8), safeText(text), before == revision(u),
            u.resolvingSymlinksInPath().path == u.path
        else { return nil }
        return (text, before)
    }
    static func dialogueAllowed(kind: String, role: String?, rawJSON: String) -> Bool {
        guard ["user", "assistant"].contains(kind), role == nil || ["user", "assistant"].contains(role!.lowercased())
        else { return false }
        let internalChannel = try! NSRegularExpression(
            pattern:
                #"(?i)"(?:channel|type|role)"\s*:\s*"(?:analysis|commentary|reasoning|thinking|summary|system|developer|tool_call|tool_result)""#
        )
        return internalChannel.firstMatch(in: rawJSON, range: NSRange(rawJSON.startIndex..., in: rawJSON)) == nil
    }
    static func safeRecord(_ r: PersonalSearchRecord) -> Bool {
        safePath(r.path) && safeText([r.title, r.source, r.path, r.text, r.excerpt].joined(separator: "\n"))
            && !r.isMetadataOnly
    }
}
