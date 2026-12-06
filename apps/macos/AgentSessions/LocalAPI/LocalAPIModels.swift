import CommonCrypto
import CryptoKit
import Darwin
import Foundation
import Security

enum LocalAPIKind: String, Codable, CaseIterable, Sendable {
    case memory, instructions, notes, conversations
    func accepts(_ kind: PersonalSourceKind) -> Bool {
        switch self {
        case .memory, .notes: return kind == .memory
        case .instructions: return kind == .instruction
        case .conversations: return kind == .conversation
        }
    }
    var label: String {
        switch self {
        case .memory: return "Memory"
        case .instructions: return "Instructions"
        case .notes: return "Notes"
        case .conversations: return "Conversations"
        }
    }
}

struct LocalAPIGrant: Codable, Hashable, Identifiable, Sendable {
    var id: String = UUID().uuidString
    let kind: LocalAPIKind
    let path: String
    let name: String
    var provider: String? = nil
    var providerWide: Bool? = nil
    func matchesConversation(provider source: String, project: String?, transcript: String) -> Bool {
        guard kind == .conversations, provider == source else { return false }
        if providerWide == true {
            guard ["cursor", "grok"].contains(source), LocalAPIExportPolicy.acceptableRoot(path),
                  LocalAPIExportPolicy.contained(transcript, in: path),
                  URL(fileURLWithPath: transcript).standardizedFileURL.path == URL(fileURLWithPath: transcript).resolvingSymlinksInPath().path
            else { return false }
            return true
        }
        return project == path
    }
    var label: String { "\(name) · \(kind.label)" }
    var root: PersonalSearchRoot { .init(path: path, name: name, mode: kind == .notes ? .notes : .agentFiles) }
}

struct LocalAPIConfiguration: Codable, Sendable {
    var port: UInt16 = 4777
    var publicOrigin: String = ""
    var grants: [LocalAPIGrant] = []
    var origins: Set<String> {
        Set(["http://127.0.0.1:\(port)", "http://localhost:\(port)"] + (publicOrigin.isEmpty ? [] : [publicOrigin]))
    }
    var hosts: Set<String> {
        Set(
            origins.compactMap { origin in
                guard let u = URLComponents(string: origin), let host = u.host else { return nil }
                return host + (u.port.map { ":\($0)" } ?? "")
            })
    }
    func validate() throws {
        guard port >= 1024 else { throw LocalAPIError.message("Choose a port from 1024 to 65535.") }
        if !publicOrigin.isEmpty {
            guard let u = URLComponents(string: publicOrigin), u.scheme == "https", let host = u.host, !host.isEmpty,
                u.user == nil, u.password == nil, u.query == nil, u.fragment == nil,
                u.path.isEmpty, u.port == nil || u.port == 443 || u.port == 8443 || u.port == 10000
            else {
                throw LocalAPIError.message("Enter an HTTPS origin without a path, query, or trailing slash.")
            }
        }
        guard grants.count <= 32 else { throw LocalAPIError.message("Share at most 32 source scopes.") }
    }
}

enum LocalAPIError: Error, LocalizedError {
    case message(String)
    var errorDescription: String? {
        if case .message(let s) = self { return s }
        return "Local API unavailable."
    }
}

struct LocalAPIPassage: Sendable {
    let record: PersonalSearchRecord
    let grantID: String
    let kind: LocalAPIKind
    let revision: String
}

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

struct LocalAPIQuery: Sendable {
    let text: String
    let terms: [String]
    init(_ raw: String) throws {
        guard raw.utf8.count <= 1024 else { throw LocalAPIError.message("Use a shorter query (at most 1024 bytes).") }
        let regex = try! NSRegularExpression(pattern: #""([^"]+)"|([\p{L}\p{N}_]+)"#)
        let matches = regex.matches(in: raw, range: NSRange(raw.startIndex..., in: raw)).prefix(32)
        var tokens: [String] = []
        var searchable: [String] = []
        for m in matches {
            if let r = Range(m.range(at: 1), in: raw) {
                let term = String(raw[r])
                tokens.append("\"\(term)\"")
                searchable.append(term.lowercased())
            } else if let r = Range(m.range(at: 2), in: raw) {
                let term = String(raw[r])
                tokens.append(term)
                searchable.append(term.lowercased())
            }
        }
        text = tokens.joined(separator: " ")
        terms = searchable
    }
    func matches(_ text: String) -> Bool {
        let lower = text.folding(
            options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        return !terms.isEmpty
            && terms.allSatisfy {
                lower.contains(
                    $0.folding(
                        options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")))
            }
    }
}

struct LocalAPICredential: Codable, Sendable {
    let salt: Data
    let verifier: Data
    static func create(_ password: String) throws -> Self {
        guard password.utf8.count >= 16, password.utf8.count <= 1024 else {
            throw LocalAPIError.message("Use an access password of 16 to 1024 UTF-8 bytes.")
        }
        let salt = try random(32)
        return Self(salt: salt, verifier: try derive(password, salt: salt))
    }
    func verify(_ password: String) -> Bool {
        guard password.utf8.count <= 1024, let derived = try? Self.derive(password, salt: salt) else { return false }
        return Self.equal(derived, verifier)
    }
    /// Internal credential-version check; never returned by the HTTP interface.
    func matches(_ other: Self) -> Bool {
        Self.equal(salt, other.salt) && Self.equal(verifier, other.verifier)
    }
    private static func derive(_ password: String, salt: Data) throws -> Data {
        let bytes = Array(password.utf8)
        var output = [UInt8](repeating: 0, count: 32)
        let status = bytes.withUnsafeBytes { p in
            salt.withUnsafeBytes { s in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2), p.bindMemory(to: Int8.self).baseAddress, bytes.count,
                    s.bindMemory(to: UInt8.self).baseAddress, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    210_000, &output, output.count)
            }
        }
        guard status == kCCSuccess else { throw LocalAPIError.message("Password derivation failed.") }
        return Data(output)
    }
    static func random(_ count: Int) throws -> Data {
        var b = [UInt8](repeating: 0, count: count)
        guard SecRandomCopyBytes(kSecRandomDefault, count, &b) == errSecSuccess else {
            throw LocalAPIError.message("Secure randomness unavailable.")
        }
        return Data(b)
    }
    static func equal(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        return zip(a, b).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }
}

enum LocalAPIKeychain {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "io.github.Prigoistic.Raphael.local-api",
        kSecAttrAccount as String: "password-verifier",
    ]
    static func load() throws -> LocalAPICredential? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var value: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = value as? Data,
            let value = try? JSONDecoder().decode(LocalAPICredential.self, from: data)
        else { throw LocalAPIError.message("Could not read the Local API password from Keychain.") }
        return value
    }
    static func save(_ credential: LocalAPICredential) throws {
        let data = try JSONEncoder().encode(credential)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var q = query
            q[kSecValueData as String] = data
            q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else {
                throw LocalAPIError.message("Could not save the Local API password to Keychain.")
            }
            return
        }
        guard status == errSecSuccess else {
            throw LocalAPIError.message("Could not update the Local API password in Keychain.")
        }
    }
}
