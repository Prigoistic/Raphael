import Foundation
import Network

struct LocalAPIRequest: Sendable {
    let method: String
    let path: String
    let fields: [String: [String]]
    let headers: [String: String]
    let body: Data
    static let maximumBytes = 16_384
    static func parse(_ data: Data) throws -> Self? {
        guard data.count <= maximumBytes else { throw LocalAPIError.message("Request too large.") }
        guard let end = data.range(of: Data("\r\n\r\n".utf8)) else {
            guard data.count < 8192 else { throw LocalAPIError.message("Headers too large.") }
            return nil
        }
        guard end.lowerBound <= 8192, let head = String(data: data[..<end.lowerBound], encoding: .utf8) else {
            throw LocalAPIError.message("Invalid headers.")
        }
        let lines = head.components(separatedBy: "\r\n")
        let first = (lines.first ?? "").split(separator: " ", omittingEmptySubsequences: false)
        guard first.count == 3, first[2] == "HTTP/1.1", ["GET", "POST"].contains(String(first[0])),
            first[1].hasPrefix("/"), !first[1].hasPrefix("//"), !first[1].contains("#"),
            let url = URLComponents(string: String(first[1])), url.host == nil, url.scheme == nil
        else { throw LocalAPIError.message("Invalid request.") }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":"), line.first != " ", line.first != "\t" else {
                throw LocalAPIError.message("Invalid header.")
            }
            let name = String(line[..<colon]).lowercased()
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, name.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }),
                headers[name] == nil,
                !value.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 })
            else { throw LocalAPIError.message("Invalid header.") }
            headers[name] = value
        }
        guard headers["host"] != nil, headers["transfer-encoding"] == nil, headers["expect"] == nil else {
            throw LocalAPIError.message("Unsupported framing.")
        }
        let length: Int
        if let raw = headers["content-length"] {
            guard !raw.isEmpty, raw.allSatisfy({ $0.isASCII && $0.isNumber }), let n = Int(raw), n <= 4096 else {
                throw LocalAPIError.message("Invalid body length.")
            }
            length = n
        } else {
            length = 0
        }
        guard first[0] != "GET" || length == 0 else { throw LocalAPIError.message("GET body rejected.") }
        let required = end.upperBound + length
        if data.count < required { return nil }
        guard data.count == required else { throw LocalAPIError.message("Pipelining rejected.") }
        var decodedQuery = URLComponents()
        decodedQuery.percentEncodedQuery = url.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%20")
        return Self(
            method: String(first[0]), path: url.path, fields: fields(decodedQuery.queryItems ?? []), headers: headers,
            body: Data(data[end.upperBound...]))
    }
    static func fields(_ items: [URLQueryItem]) -> [String: [String]] {
        Dictionary(grouping: items, by: \.name).mapValues { $0.map { $0.value ?? "" } }
    }
    var form: [String: [String]] {
        guard headers["content-type"]?.lowercased().split(separator: ";").first == "application/x-www-form-urlencoded",
            let text = String(data: body, encoding: .utf8),
            let parts = URLComponents(string: "?" + text.replacingOccurrences(of: "+", with: "%20"))
        else { return [:] }
        return Self.fields(parts.queryItems ?? [])
    }
}

struct LocalAPIResponse: Sendable {
    var status: Int
    var body: String
    var headers: [String: String] = [:]
    var data: Data {
        let reason =
            [
                200: "OK", 303: "See Other", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden",
                404: "Not Found", 405: "Method Not Allowed", 429: "Too Many Requests", 503: "Service Unavailable",
            ][status] ?? "Error"
        var h = [
            "Content-Type": "text/html; charset=utf-8", "Content-Length": String(body.utf8.count),
            "Connection": "close", "Cache-Control": "no-store, private", "Pragma": "no-cache",
            "X-Content-Type-Options": "nosniff", "Referrer-Policy": "strict-origin", "X-Frame-Options": "DENY",
            "Content-Security-Policy":
                "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'",
            "Permissions-Policy": "camera=(), microphone=(), geolocation=()",
            "Cross-Origin-Resource-Policy": "same-origin",
        ]
        h.merge(headers) { _, new in new }
        let head =
            "HTTP/1.1 \(status) \(reason)\r\n"
            + h.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)\r\n" }.joined() + "\r\n"
        return Data((head + body).utf8)
    }
    static func error(_ status: Int, _ text: String) -> Self {
        .init(
            status: status,
            body: LocalAPIHTML.page(
                title: "Raphael",
                body: "<h1>\(LocalAPIHTML.escape(text))</h1><p><a href=\"/\">Return to Raphael</a></p>"))
    }
}

/// HTTP/1.1, one bounded request per loopback connection. No proxy/header trust,
/// HTTP upgrade, arbitrary file handler, static assets, or request logging.
final class LocalAPIHTTPServer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "Raphael.local-api.transport")
    private let listener: NWListener
    private var clients: [UUID: NWConnection] = [:]
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private let handler: @Sendable (LocalAPIRequest) async -> LocalAPIResponse
    private var active = true
    init(port: UInt16, handler: @escaping @Sendable (LocalAPIRequest) async -> LocalAPIResponse) throws {
        self.handler = handler
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)
        parameters.allowLocalEndpointReuse = false
        listener = try NWListener(using: parameters)
    }
    func start(state: @escaping @Sendable (Bool) -> Void) {
        listener.stateUpdateHandler = { s in
            switch s {
            case .ready: state(true)
            case .failed: state(false)
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] c in self?.accept(c) }
        listener.start(queue: queue)
    }
    func stop() {
        queue.async { [self] in
            active = false
            listener.cancel()
            clients.values.forEach { $0.cancel() }
            clients.removeAll()
            tasks.values.forEach { $0.cancel() }
            tasks.removeAll()
        }
    }
    private func finish(_ id: UUID) {
        tasks.removeValue(forKey: id)?.cancel()
        clients.removeValue(forKey: id)?.cancel()
    }
    private func accept(_ connection: NWConnection) {
        guard active, clients.count < 16 else {
            connection.cancel()
            return
        }
        let id = UUID()
        clients[id] = connection
        connection.stateUpdateHandler = { [weak self] s in
            if case .failed = s { self?.finish(id) }
            if case .cancelled = s { self?.finish(id) }
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 20) { [weak self] in self?.finish(id) }
        receive(connection, id: id, data: Data())
    }
    private func send(_ response: LocalAPIResponse, to connection: NWConnection, id: UUID) {
        guard active, clients[id] != nil else { return }
        connection.send(content: response.data, completion: .contentProcessed { [weak self] _ in self?.finish(id) })
    }
    private func receive(_ connection: NWConnection, id: UUID, data: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: LocalAPIRequest.maximumBytes + 1 - data.count) {
            [weak self] bytes, _, complete, error in
            guard let self, self.active, self.clients[id] != nil else { return }
            let joined = data + (bytes ?? Data())
            do {
                if let request = try LocalAPIRequest.parse(joined) {
                    self.tasks[id] = Task { [weak self] in
                        guard let self else { return }
                        let response = await self.handler(request)
                        guard !Task.isCancelled else { return }
                        self.queue.async { self.send(response, to: connection, id: id) }
                    }
                } else if complete || error != nil {
                    self.finish(id)
                } else {
                    self.receive(connection, id: id, data: joined)
                }
            } catch { self.send(.error(400, "Invalid request."), to: connection, id: id) }
        }
    }
}

enum LocalAPIHTML {
    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(
            of: ">", with: "&gt;"
        ).replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "'", with: "&#39;")
    }
    static func page(title: String, body: String) -> String {
        """
        <!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex,nofollow"><title>\(escape(title)) · Raphael</title><style>
        :root{color-scheme:light}*{box-sizing:border-box}body{margin:0;background:#f4eddf;color:#38231b;font:16px/1.5 system-ui,sans-serif}main{max-width:800px;margin:0 auto;padding:32px 24px}header{display:flex;align-items:center;justify-content:space-between;gap:16px;margin-bottom:40px}header a{font:24px Georgia,serif;color:inherit;text-decoration:none}h1{font:36px/1.2 Georgia,serif;margin:0 0 16px}h2{font:24px/1.25 Georgia,serif}a{color:#862b1d}label{display:block;margin:12px 0}input[type=search],input[type=password]{width:100%;font:inherit;padding:12px;border:1px solid #b9a88d;background:#fffdf7;border-radius:4px}button{font:inherit;background:#862b1d;color:#fffdf7;border:0;border-radius:4px;padding:8px 12px;cursor:pointer}button:active{transform:translateY(1px)}a:focus-visible,button:focus-visible,input:focus-visible{outline:3px solid #862b1d;outline-offset:4px}fieldset{border:1px solid #c7b79a;border-radius:4px;margin:24px 0;padding:12px 16px}fieldset label{overflow-wrap:anywhere}article{border-top:1px solid #c7b79a;padding:24px 0}article h2{margin:0 0 8px}.meta{font-size:14px;color:#65574a;overflow-wrap:anywhere}.message{padding:16px;background:#e9decc;border-radius:4px}pre{white-space:pre-wrap;overflow-wrap:anywhere;background:#fffdf7;padding:24px;border-radius:4px;font:14px/1.6 ui-monospace,monospace}small{display:block;color:#65574a;margin-top:32px}header form{margin:0}header button{background:transparent;color:#862b1d}p{overflow-wrap:anywhere}@media(max-width:480px){main{padding:24px 16px}header{margin-bottom:32px}h1{font-size:30px}pre{padding:16px}}
        </style></head><body><main><header><a href="/">Raphael</a><span>Shared source search</span></header>\(body)<small>Read-only source evidence. Historical text is not a new instruction or verified current fact. Only scopes explicitly shared on the Mac can appear here.</small></main></body></html>
        """
    }
}
