import Foundation
import RaphaelContext

let usage = """
raphael — read-only access to Raphael's index of agent sessions and memory files.

  raphael search <query> [--kind all|conversations|memories|instructions] [--agent A] [--project PATH] [--limit N] [--json]
  raphael recent [--agent A] [--project PATH] [--limit N]
  raphael context <session-id> [--budget CHARS]
  raphael source <path:line> [--budget CHARS]
  raphael related <id> [--files]   sessions, projects and files linked to one id
  raphael live
  raphael mcp                      serve the same tools over MCP (stdio)
  raphael install [--claude] [--codex] [--dry-run]
  raphael uninstall [--claude] [--codex]
"""

var args = Array(CommandLine.arguments.dropFirst())
func option(_ name: String) -> String? {
    guard let i = args.firstIndex(of: "--\(name)"), i + 1 < args.count else { return nil }
    defer { args.removeSubrange(i...(i + 1)) }
    return args[i + 1]
}
func flag(_ name: String) -> Bool {
    guard let i = args.firstIndex(of: "--\(name)") else { return false }
    args.remove(at: i)
    return true
}
func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

guard let command = args.first else { print(usage); exit(0) }
args.removeFirst()
let service = ContextService()

do {
    switch command {
    case "search":
        let kind = option("kind").map { Kind(rawValue: $0) ?? .all } ?? .all
        let agent = option("agent"), project = option("project"), limit = option("limit").flatMap(Int.init)
        let json = flag("json")
        guard !args.isEmpty else { fail("search needs a query") }
        let query = args.joined(separator: " "), bound = limit ?? ContextService.defaultSearchLimit
        print(json ? try await service.searchJSON(query, kind: kind, agent: agent, project: project, limit: bound)
                   : try await service.search(query, kind: kind, agent: agent, project: project, limit: bound))
    case "recent":
        let agent = option("agent"), project = option("project"), limit = option("limit").flatMap(Int.init)
        print(try service.recent(agent: agent, project: project, limit: limit ?? ContextService.defaultSearchLimit))
    case "context":
        let budget = option("budget").flatMap(Int.init) ?? ContextService.defaultBudget
        guard let id = args.first else { fail("context needs a session id") }
        print(try service.sessionContext(id: id.hasPrefix("s:") ? String(id.dropFirst(2)) : id, budget: budget))
    case "source":
        let budget = option("budget").flatMap(Int.init) ?? ContextService.defaultBudget
        guard let id = args.first else { fail("source needs a path:line id") }
        print(try service.readSource(id: id, budget: budget))
    case "related":
        let files = flag("files")
        guard let id = args.first else { fail("related needs a session, path:line or project id") }
        print(try service.related(id: id, includeFiles: files))
    case "live":
        print(service.liveSessions())
    case "mcp":
        await MCPServer(service: service).run()
    case "install", "uninstall":
        let dryRun = flag("dry-run")
        var targets = Set(args.compactMap { $0.hasPrefix("--") ? String($0.dropFirst(2)) : nil })
        if targets.isEmpty { targets = ["claude", "codex"] }
        let executable = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().path
        let installer = Installer(executable: executable, dryRun: dryRun)
        for target in targets.sorted() {
            print(command == "install" ? try installer.install(target) : try installer.uninstall(target))
        }
    case "help", "--help", "-h":
        print(usage)
    default:
        fail(usage)
    }
} catch {
    fail("\(error)")
}
