import Foundation

/// The `raphael://` URLs that open a hit in Raphael. The CLI builds them and the app parses them.
enum RaphaelLink: Equatable, Sendable {
    case session(id: String)
    case source(path: String, line: Int)
    case search(query: String)

    static let scheme = "raphael"

    private static let unreserved = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    private static let pathAllowed = unreserved.union(CharacterSet(charactersIn: "/"))

    init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let items = components.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        switch components.host?.lowercased() {
        case "session":
            let id = String(components.path.drop { $0 == "/" })
            guard !id.isEmpty, items.isEmpty else { return nil }
            self = .session(id: id)
        case "source":
            guard components.path.isEmpty || components.path == "/",
                  let path = value("path"), path.hasPrefix("/"),
                  let line = value("line").flatMap(Int.init), line > 0 else { return nil }
            self = .source(path: path, line: line)
        case "search":
            guard components.path.isEmpty || components.path == "/", let query = value("q") else { return nil }
            self = .search(query: query)
        default:
            return nil
        }
    }

    var url: URL {
        let text = switch self {
        case .session(let id):
            "\(Self.scheme)://session/\(Self.encode(id, allowed: Self.unreserved))"
        case .source(let path, let line):
            "\(Self.scheme)://source?path=\(Self.encode(path, allowed: Self.pathAllowed))&line=\(line)"
        case .search(let query):
            "\(Self.scheme)://search?q=\(Self.encode(query, allowed: Self.unreserved))"
        }
        return URL(string: text)!
    }

    private static func encode(_ text: String, allowed: CharacterSet) -> String {
        text.addingPercentEncoding(withAllowedCharacters: allowed)!
    }
}
