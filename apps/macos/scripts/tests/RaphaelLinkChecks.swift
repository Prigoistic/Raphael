import Foundation

@main struct RaphaelLinkChecks {
    static let parsed: [(String, RaphaelLink?)] = [
        ("raphael://session/019a2b3c-4d5e-7f00-8a9b-0c1d2e3f4a5b", .session(id: "019a2b3c-4d5e-7f00-8a9b-0c1d2e3f4a5b")),
        ("RAPHAEL://Session/abc", .session(id: "abc")),
        ("raphael://session/a%20b%2Fc", .session(id: "a b/c")),
        ("raphael://source?path=/Users/u/.claude/CLAUDE.md&line=12", .source(path: "/Users/u/.claude/CLAUDE.md", line: 12)),
        ("raphael://source?line=3&path=%2FUsers%2Fu%2FMy%20Notes%2Fa%26b%3D.md", .source(path: "/Users/u/My Notes/a&b=.md", line: 3)),
        ("raphael://search?q=notch%20placement", .search(query: "notch placement")),
        ("raphael://search?q=", .search(query: "")),
        ("raphael://session/", nil),
        ("raphael://session", nil),
        ("raphael://session/abc?line=2", nil),
        ("raphael://source?path=relative/a.md&line=1", nil),
        ("raphael://source?path=/a.md", nil),
        ("raphael://source?path=/a.md&line=0", nil),
        ("raphael://source?path=/a.md&line=x", nil),
        ("raphael://source/extra?path=/a.md&line=1", nil),
        ("raphael://search", nil),
        ("raphael://open?q=x", nil),
        ("raphael:session/abc", nil),
        ("https://session/abc", nil),
        ("starling://search?q=x", nil),
    ]

    static let roundTrips: [RaphaelLink] = [
        .session(id: "019a2b3c-4d5e-7f00-8a9b-0c1d2e3f4a5b"),
        .session(id: "rollout 2026/12/11?#&"),
        .source(path: "/Users/u/My Notes/a&b=c?d#e+f%.md", line: 7),
        .source(path: "/Users/u/Ünïcode 笔记.md", line: 1),
        .search(query: "a&q=b c+d#e"),
        .search(query: ""),
    ]

    static let built: [(RaphaelLink, String)] = [
        (.session(id: "abc-123"), "raphael://session/abc-123"),
        (.source(path: "/Users/u/My Notes/a&b.md", line: 4), "raphael://source?path=/Users/u/My%20Notes/a%26b.md&line=4"),
        (.search(query: "two words"), "raphael://search?q=two%20words"),
    ]

    static func main() {
        var failures: [String] = []
        for (text, expected) in parsed {
            let actual = URL(string: text).flatMap(RaphaelLink.init(url:))
            if actual != expected { failures.append("\(text) parsed as \(String(describing: actual)), expected \(String(describing: expected))") }
        }
        for link in roundTrips where RaphaelLink(url: link.url) != link {
            failures.append("\(link) did not survive \(link.url.absoluteString)")
        }
        for (link, expected) in built where link.url.absoluteString != expected {
            failures.append("\(link) built \(link.url.absoluteString), expected \(expected)")
        }
        guard failures.isEmpty else {
            failures.forEach { print("FAIL", $0) }
            print("Raphael links: \(failures.count) mismatches")
            exit(1)
        }
        print("Raphael links: \(parsed.count) parse cases, \(roundTrips.count) round trips and \(built.count) built URLs match")
    }
}
