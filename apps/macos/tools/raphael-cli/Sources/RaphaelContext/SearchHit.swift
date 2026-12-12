import Foundation

/// One `raphael search --json` result. `open` is the URL that shows the hit in Raphael.
struct SearchHit: Encodable {
    enum Kind: String, Encodable { case conversation, memory, instruction }

    let kind: Kind
    let id: String
    let title: String
    let snippet: String
    let agent: String?
    let project: String?
    let date: Date?
    let open: URL

    init(session: SessionSummary) {
        kind = .conversation
        id = session.id
        title = ContextService.clean(session.title, 160)
        snippet = session.snippet.map {
            LocalAPIExportPolicy.safeText($0) ? ContextService.clean($0, ContextService.snippetLength) : SessionDialogueRecord.withheld
        } ?? ""
        agent = session.agent
        project = session.cwd
        date = session.end ?? session.start
        open = RaphaelLink.session(id: session.id).url
    }

    init(record: PersonalSearchRecord) {
        let line = record.line ?? 1
        kind = record.kind == .instruction ? .instruction : .memory
        id = "\(record.path):\(line)"
        title = ContextService.clean(record.title, 160)
        snippet = ContextService.clean(record.excerpt, ContextService.snippetLength)
        agent = nil
        project = nil
        date = record.modified
        open = RaphaelLink.source(path: record.path, line: line).url
    }
}
