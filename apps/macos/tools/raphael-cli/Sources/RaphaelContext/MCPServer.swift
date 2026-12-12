import Foundation

public final class MCPServer {
    static let protocolVersion = "2025-06-18"

    struct Tool {
        let name: String
        let description: String
        let properties: [String: [String: Any]]
        let required: [String]
        let run: (ContextService, Arguments) async throws -> String
    }

    struct Arguments {
        let values: [String: Any]
        func string(_ key: String) -> String? { (values[key] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        func int(_ key: String) -> Int? { (values[key] as? Int) ?? (values[key] as? Double).map(Int.init) }
        func require(_ key: String) throws -> String {
            guard let value = string(key) else { throw ContextError("Missing \(key).") }
            return value
        }
    }

    private static let agent: [String: Any] = ["type": "string", "description": "Only this agent: claude, codex, cursor, opencode, grok…"]
    private static let project: [String: Any] = ["type": "string", "description": "Only this project folder (absolute path)."]
    private static let limit: [String: Any] = ["type": "integer", "description": "Results, default 8, max 30."]
    private static let budget: [String: Any] = ["type": "integer", "description": "Character budget, default 6000 (~1500 tokens), max 40000."]

    static let tools: [Tool] = [
        Tool(name: "search",
             description: "Search the user's past agent conversations (Claude, Codex, Cursor…), memory files and instruction files. Returns one line per hit with an id; fetch detail with session_context or read_source.",
             properties: ["query": ["type": "string", "description": "Words, or a quoted phrase."],
                          "kind": ["type": "string", "enum": Kind.allCases.map(\.rawValue)],
                          "agent": agent, "project": project, "limit": limit],
             required: ["query"]) { service, args in
            try await service.search(try args.require("query"), kind: args.string("kind").flatMap(Kind.init) ?? .all,
                                     agent: args.string("agent"), project: args.string("project"),
                                     limit: args.int("limit") ?? ContextService.defaultSearchLimit)
        },
        Tool(name: "recent_sessions",
             description: "The user's most recent agent sessions, newest first, optionally for one agent or project.",
             properties: ["agent": agent, "project": project, "limit": limit], required: []) { service, args in
            try service.recent(agent: args.string("agent"), project: args.string("project"),
                               limit: args.int("limit") ?? ContextService.defaultSearchLimit)
        },
        Tool(name: "session_context",
             description: "Catch-up pack for one session: agent, folder, files and tools used, the opening request and the latest turns, within a budget. Use to continue, review or orchestrate work another agent did.",
             properties: ["id": ["type": "string", "description": "Session id or its prefix, e.g. s:3f2a9c… from search."],
                          "budget": budget], required: ["id"]) { service, args in
            let id = try args.require("id")
            return try service.sessionContext(id: id.hasPrefix("s:") ? String(id.dropFirst(2)) : id,
                                              budget: args.int("budget") ?? ContextService.defaultBudget)
        },
        Tool(name: "read_source",
             description: "Full text of one memory or instruction passage, by the path:line id from search.",
             properties: ["id": ["type": "string"], "budget": budget], required: ["id"]) { service, args in
            try service.readSource(id: try args.require("id"), budget: args.int("budget") ?? ContextService.defaultBudget)
        },
        Tool(name: "related",
             description: "Recorded relationships of one session, project folder, memory or instruction file: its project, parent and subagent sessions, files in the project, and Markdown links. One line per neighbour.",
             properties: ["id": ["type": "string", "description": "s:<session id prefix>, a path:line id from search, or a project folder."],
                          "files": ["type": "boolean", "description": "Also list files the session touched."]],
             required: ["id"]) { service, args in
            try service.related(id: try args.require("id"), includeFiles: args.values["files"] as? Bool ?? false)
        },
        Tool(name: "live_sessions",
             description: "Agent sessions running right now and whether each is working or waiting.",
             properties: [:], required: []) { service, _ in service.liveSessions() },
    ]

    private let service: ContextService

    public init(service: ContextService) { self.service = service }

    public func run() async {
        while let line = readLine(strippingNewline: true) {
            guard !line.isEmpty else { continue }
            if let reply = await handle(line) {
                FileHandle.standardOutput.write(Data((reply + "\n").utf8))
            }
        }
    }

    func handle(_ line: String) async -> String? {
        guard let message = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else {
            return Self.encode(["jsonrpc": "2.0", "id": NSNull(), "error": ["code": -32700, "message": "Parse error"]])
        }
        let id = message["id"]
        guard let method = message["method"] as? String else { return nil }
        guard let id else { return nil }
        let params = message["params"] as? [String: Any] ?? [:]
        let result: [String: Any]
        switch method {
        case "initialize":
            result = ["protocolVersion": (params["protocolVersion"] as? String) ?? Self.protocolVersion,
                      "capabilities": ["tools": [:]],
                      "serverInfo": ["name": "raphael", "version": "0.1.0"],
                      "instructions": "Raphael is the user's local, read-only index of past agent sessions and memory files. Search first, then fetch only the session or passage you need."]
        case "ping":
            result = [:]
        case "tools/list":
            result = ["tools": Self.tools.map { tool in
                ["name": tool.name, "description": tool.description,
                 "inputSchema": ["type": "object", "properties": tool.properties, "required": tool.required],
                 "annotations": ["readOnlyHint": true, "destructiveHint": false, "idempotentHint": true, "openWorldHint": false]]
            }]
        case "tools/call":
            guard let name = params["name"] as? String, let tool = Self.tools.first(where: { $0.name == name }) else {
                return Self.encode(["jsonrpc": "2.0", "id": id, "error": ["code": -32602, "message": "Unknown tool"]])
            }
            do {
                let text = try await tool.run(service, Arguments(values: params["arguments"] as? [String: Any] ?? [:]))
                result = ["content": [["type": "text", "text": text]], "isError": false]
            } catch {
                result = ["content": [["type": "text", "text": "\(error)"]], "isError": true]
            }
        default:
            return Self.encode(["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "Method not found"]])
        }
        return Self.encode(["jsonrpc": "2.0", "id": id, "result": result])
    }

    static func encode(_ object: [String: Any]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.withoutEscapingSlashes])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}
