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
  raphael setup [--claude] [--codex] [--dry-run]  enable MCP and skills in detected agents
  raphael install                                alias for setup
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
    case "setup", "install", "uninstall":
        let dryRun = flag("dry-run")
        let targets = try Installer.targets(for: args)
        // Register Homebrew's stable bin link, not a versioned Caskroom path.
        let executable = try Installer.executablePath(CommandLine.arguments[0])
        let installer = Installer(executable: executable, dryRun: dryRun)
        var failed = false
        for target in targets {
            do {
                print(try command == "uninstall" ? installer.uninstall(target) : installer.install(target))
            } catch {
                FileHandle.standardError.write(Data("\(target): \(error)\n".utf8))
                failed = true
            }
        }
        if failed { exit(1) }
        if !dryRun && command != "uninstall" {
            print("Open Raphael to index your sessions, then restart your agents.")
            if targets.contains("claude") { print("Claude Code: /raphael continue my last Codex conversation") }
            if targets.contains("codex") { print("Codex: $raphael continue my last Claude conversation") }
        }
    case "help", "--help", "-h":
        print(usage)
    default:
        fail(usage)
    }
} catch {
    fail("\(error)")
}
