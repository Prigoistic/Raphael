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
