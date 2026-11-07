import CryptoKit
import Foundation

struct LocalAPIDataSource: Sendable {
    var search: @Sendable (String, [LocalAPIGrant]) async throws -> [LocalAPIPassage]
    var validate: @Sendable (LocalAPIPassage, LocalAPIGrant) async -> Bool
}

actor LocalAPIService {
    private struct Session {
        let expiry: Date
        var passages: [String: LocalAPIPassage] = [:]
        var searches: [Date] = []
    }
    private let configuration: LocalAPIConfiguration
    private let credential: LocalAPICredential
    private let source: LocalAPIDataSource
    private let signingKey: SymmetricKey
    private let clock: @Sendable () -> Date
    private var active = true
    private var sessions: [String: Session] = [:]
    private var failures: [Date] = []
    private var loginInFlight = false
    private var searchInFlight = false

    init(
        configuration: LocalAPIConfiguration, credential: LocalAPICredential, source: LocalAPIDataSource,
        clock: @escaping @Sendable () -> Date = { Date() }
    ) throws {
        try configuration.validate()
        self.configuration = configuration
        self.credential = credential
        self.source = source
        self.clock = clock
        signingKey = SymmetricKey(data: try LocalAPICredential.random(32))
    }
    /// Used only by the native settings check. This is not an HTTP route.
    func usesCredential(_ candidate: LocalAPICredential) -> Bool {
        active && credential.matches(candidate)
    }
    func invalidate() {
        active = false
        sessions.removeAll()
    }
    private func sign(_ payload: String) -> String {
        let d = Data(HMAC<SHA256>.authenticationCode(for: Data(payload.utf8), using: signingKey))
        return d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
    private func token(_ value: String, host: String, seconds: Int) -> String {
        let payload = "\(value).\(Int(clock().timeIntervalSince1970)+seconds)"
        return payload + "." + sign(payload + "." + host)
    }
    private func valid(_ token: String, host: String, prefix: String? = nil) -> String? {
        let p = token.split(separator: ".", omittingEmptySubsequences: false)
        guard p.count == 3, let expiry = Int(p[1]), expiry > Int(clock().timeIntervalSince1970),
            prefix == nil || p[0].hasPrefix(prefix!),
            LocalAPICredential.equal(Data(String(p[2]).utf8), Data(sign("\(p[0]).\(p[1]).\(host)").utf8))
        else { return nil }
        return String(p[0])
    }
    private func sessionID(_ request: LocalAPIRequest, host: String) -> String? {
        let cookies = (request.headers["cookie"] ?? "").split(separator: ";").map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        let matches = cookies.filter { $0.hasPrefix("raphael_session=") }
        guard matches.count == 1, let id = valid(String(matches[0].dropFirst("raphael_session=".count)), host: host),
            sessions[id]?.expiry ?? .distantPast > clock()
        else { return nil }
        return id
    }
    private func sameOrigin(_ request: LocalAPIRequest, host: String) -> Bool {
        guard let origin = request.headers["origin"], configuration.origins.contains(origin),
            let u = URLComponents(string: origin), let h = u.host
        else { return false }
        return h + (u.port.map { ":\($0)" } ?? "") == host
    }
    private func loginPage(host: String, message: String? = nil, status: Int = 200) -> LocalAPIResponse {
        let nonce = token("login-" + UUID().uuidString, host: host, seconds: 600)
        let error = message.map { "<p class=\"message\" role=\"alert\">\(LocalAPIHTML.escape($0))</p>" } ?? ""
        return .init(
            status: status,
            body: LocalAPIHTML.page(
                title: "Sign in",
                body: """
                    <h1>Find your way back.</h1><p>Sign in to the sources shared from Raphael on your Mac.</p>\(error)
                    <form action="/login" method="post"><input type="hidden" name="csrf" value="\(nonce)"><label for="password">Access password</label><input id="password" name="password" type="password" autocomplete="current-password" required maxlength="1024"><p><button type="submit">Sign in</button></p></form>
                    """))
    }
    private func logout(_ id: String, host: String) -> String {
        "<form action=\"/logout\" method=\"post\"><input type=\"hidden\" name=\"csrf\" value=\"\(token("logout-"+id,host:host,seconds:1800))\"><button type=\"submit\">Sign out</button></form>"
    }
    private func searchPage(
        _ id: String, host: String, query: String = "", selected: Set<String> = [],
        results: [(String, LocalAPIPassage)] = [], message: String? = nil
    ) -> LocalAPIResponse {
        let e = LocalAPIHTML.escape
        let grants = configuration.grants.filter {
            LocalAPIExportPolicy.acceptableRoot($0.path) && LocalAPIExportPolicy.safeText($0.label)
        }
        let boxes = grants.map { g in
            "<label><input type=\"checkbox\" name=\"scope\" value=\"\(e(g.id))\"\(selected.contains(g.id) ? " checked" : "")> \(e(g.label))</label>"
        }.joined()
        let rows = results.map { id, passage in
            let r = passage.record
            return
                "<article><h2><a href=\"/passage?id=\(id)\">\(e(r.title))</a></h2><p class=\"meta\">\(e(passage.kind.label)) · \(e(r.source))<br>\(e(r.citation))</p><p>\(e(r.excerpt))</p></article>"
        }.joined()
        let info = message.map { "<p class=\"message\" role=\"status\">\(e($0))</p>" } ?? ""
        return .init(
            status: 200,
            body: LocalAPIHTML.page(
                title: "Search",
                body: """
                    \(logout(id,host:host))<h1>Search shared sources.</h1><p>Select scopes for this search. Unselected sources cannot appear.</p>
                    <form action="/search" method="get"><label for="query">Words or a quoted phrase</label><input type="search" name="q" id="query" value="\(e(query))" maxlength="1024" required><fieldset><legend>Search within</legend>\(boxes.isEmpty ? "<p>No sources are shared. Choose specific scopes in Raphael’s Local API settings.</p>" : boxes)</fieldset><button type="submit">Search sources</button></form>\(info)<section aria-label="Search results">\(rows)</section>
                    """))
    }
    func handle(_ request: LocalAPIRequest) async -> LocalAPIResponse {
        guard active, !Task.isCancelled else { return .error(503, "Sharing is stopped.") }
        let host = (request.headers["host"] ?? "").lowercased()
        guard configuration.hosts.contains(host), request.headers["sec-fetch-site"] != "cross-site" else {
            return .error(403, "Request origin is not allowed.")
        }
        sessions = sessions.filter { $0.value.expiry > clock() }
        if request.path == "/", request.method == "GET", sessionID(request, host: host) == nil {
            return loginPage(host: host)
        }
        if request.path == "/login", request.method == "POST" {
            let form = request.form
            guard sameOrigin(request, host: host), form["csrf"]?.count == 1, let csrf = form["csrf"]?.first,
                valid(csrf, host: host, prefix: "login-") != nil, form["password"]?.count == 1,
                let password = form["password"]?.first
            else { return .error(403, "Sign-in form expired or came from another origin.") }
            failures = failures.filter { clock().timeIntervalSince($0) < 600 }
            guard failures.count < 8, !loginInFlight else {
                var r = LocalAPIResponse.error(429, "Too many sign-in attempts. Wait ten minutes.")
                r.headers["Retry-After"] = "600"
                return r
            }
            loginInFlight = true
            let credential = self.credential
            let verified = await Task.detached(priority: .utility) { credential.verify(password) }.value
            loginInFlight = false
            guard active, !Task.isCancelled else { return .error(503, "Sharing is stopped.") }
            guard verified else {
                failures.append(clock())
                return loginPage(host: host, message: "Password not accepted.", status: 401)
            }
            if sessions.count >= 16, let oldest = sessions.min(by: { $0.value.expiry < $1.value.expiry })?.key {
                sessions.removeValue(forKey: oldest)
            }
            let id = UUID().uuidString
            sessions[id] = Session(expiry: clock().addingTimeInterval(1800))
            return .init(
                status: 303, body: "",
                headers: [
                    "Location": "/search",
                    "Set-Cookie":
                        "raphael_session=\(token(id,host:host,seconds:1800)); HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=1800",
                ])
        }
        guard let id = sessionID(request, host: host) else {
            return .init(status: 303, body: "", headers: ["Location": "/"])
        }
        if request.path == "/logout", request.method == "POST" {
            guard sameOrigin(request, host: host), let csrf = request.form["csrf"]?.first,
                valid(csrf, host: host) == "logout-" + id
            else { return .error(403, "Request origin is not allowed.") }
            sessions.removeValue(forKey: id)
            return .init(
                status: 303, body: "",
                headers: [
                    "Location": "/",
                    "Set-Cookie": "raphael_session=; HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=0",
                ])
        }
        guard request.method == "GET" else { return .error(405, "This route is read-only.") }
        if request.path == "/" { return searchPage(id, host: host) }
        if request.path == "/search" {
            guard request.fields["q", default: []].count <= 1 else { return .error(400, "Use one query.") }
            let raw = request.fields["q"]?.first ?? ""
            let selected = Set(request.fields["scope", default: []])
            let allowed = configuration.grants.filter {
                selected.contains($0.id) && LocalAPIExportPolicy.acceptableRoot($0.path)
                    && LocalAPIExportPolicy.safeText($0.label)
            }
            guard selected.isSubset(of: Set(allowed.map(\.id))) else {
                return .error(403, "A requested scope is not shared.")
            }
            let query: LocalAPIQuery
            do { query = try LocalAPIQuery(raw) } catch { return .error(400, "Use a query of at most 1024 bytes.") }
            sessions[id]?.passages.removeAll()
            guard !query.terms.isEmpty, !allowed.isEmpty else {
                return searchPage(
                    id, host: host, query: raw, selected: selected,
                    message:
                        "Choose at least one shared scope and enter search words. Empty queries never list the archive."
                )
            }
            var recent = sessions[id]?.searches.filter { clock().timeIntervalSince($0) < 60 } ?? []
            guard recent.count < 30 else { return .error(429, "Search limit reached. Wait one minute.") }
            guard !searchInFlight else { return .error(503, "Another search is running. Try again shortly.") }
            recent.append(clock())
            sessions[id]?.searches = recent
            searchInFlight = true
            defer { searchInFlight = false }
            do {
                let passages = try await source.search(query.text, allowed)
                guard active, !Task.isCancelled, sessions[id] != nil else {
                    return .error(503, "Sharing is stopped or the session expired.")
                }
                var output: [(String, LocalAPIPassage)] = []
                for passage in passages.prefix(200) {
                    guard let grant = allowed.first(where: { $0.id == passage.grantID }), passage.kind == grant.kind,
                        grant.kind.accepts(passage.record.kind),
                        LocalAPIExportPolicy.safeRecord(passage.record), passage.record.text.count <= 24_000,
                        await source.validate(passage, grant)
                    else { continue }
                    let opaque = UUID().uuidString
                    sessions[id]?.passages[opaque] = passage
                    output.append((opaque, passage))
                }
                guard active, sessions[id]?.expiry ?? .distantPast > clock() else {
                    return .error(503, "Sharing is stopped or the session expired.")
                }
                return searchPage(
                    id, host: host, query: raw, selected: selected, results: output,
                    message: output.isEmpty
                        ? "No matching shared passages. Some sources may be unavailable or excluded by the fixed export policy."
                        : "\(output.count) matching passages · up to 200 results · 32 query terms")
            } catch { return .error(503, "The selected sources could not be searched. Check Raphael on the Mac.") }
        }
        if request.path == "/passage" {
            guard request.fields["id"]?.count == 1, let opaque = request.fields["id"]?.first,
                let passage = sessions[id]?.passages[opaque],
                let grant = configuration.grants.first(where: { $0.id == passage.grantID }),
                await source.validate(passage, grant), active, sessions[id]?.expiry ?? .distantPast > clock(),
                LocalAPIExportPolicy.safeRecord(passage.record)
            else { return .error(404, "This passage is unavailable. Search again.") }
            let r = passage.record
            let e = LocalAPIHTML.escape
            return .init(
                status: 200,
                body: LocalAPIHTML.page(
                    title: r.title,
                    body: """
                        \(logout(id,host:host))<p><a href="/search">New scoped search</a></p><h1>\(e(r.title))</h1><p class="meta">\(e(passage.kind.label)) · \(e(r.source))<br>\(e(r.citation))</p><pre>\(e(r.text))</pre>
                        """))
        }
        return .error(404, "Page not found.")
    }
}
