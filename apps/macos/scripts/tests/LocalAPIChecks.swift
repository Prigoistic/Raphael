import Foundation

private final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var time = Date()
    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return time
    }
    func advance(_ seconds: TimeInterval) {
        lock.lock()
        time = time.addingTimeInterval(seconds)
        lock.unlock()
    }
}
private actor SearchSpy {
    var selected: [String] = []
    func set(_ grants: [LocalAPIGrant]) { selected = grants.map(\.id) }
}

@main struct LocalAPIChecks {
    static var count = 0
    static func require(_ value: Bool, _ message: String) throws {
        guard value else { throw LocalAPIError.message("Check failed: " + message) }
        count += 1
    }
    static func request(
        _ method: String = "GET", _ path: String = "/", cookie: String? = nil, form: String? = nil,
        origin: String = "http://127.0.0.1:4778", host: String = "127.0.0.1:4778"
    ) throws -> LocalAPIRequest {
        var text = "\(method) \(path) HTTP/1.1\r\nHost: \(host)\r\n"
        if let cookie { text += "Cookie: \(cookie)\r\n" }
        if let form {
            text +=
                "Origin: \(origin)\r\nContent-Type: application/x-www-form-urlencoded\r\nContent-Length: \(form.utf8.count)\r\n"
        }
        return try LocalAPIRequest.parse(Data((text + "\r\n" + (form ?? "")).utf8))!
    }
    /// Independent HTML form encoding: UTF-8 bytes, plus for space, percent escapes.
    static func formEncode(_ text: String) -> String {
        text.utf8.map { byte -> String in
            if (65...90).contains(byte) || (97...122).contains(byte) || (48...57).contains(byte)
                || [42, 45, 46, 95].contains(byte)
            {
                return String(UnicodeScalar(byte))
            }
            return byte == 32 ? "+" : String(format: "%%%02X", byte)
        }.joined()
    }
    static func csrf(_ html: String) throws -> String {
        let regex = try NSRegularExpression(pattern: #"name="csrf" value="([^"]+)""#)
        guard let m = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
            let r = Range(m.range(at: 1), in: html)
        else { throw LocalAPIError.message("No CSRF token.") }
        return String(html[r])
    }
    static func login(
        _ service: LocalAPIService, password: String, origin: String = "http://127.0.0.1:4778",
        host: String = "127.0.0.1:4778"
    ) async throws -> String {
        let page = await service.handle(try request(host: host))
        let form = "csrf=\(formEncode(try csrf(page.body)))&password=\(formEncode(password))"
        let response = await service.handle(try request("POST", "/login", form: form, origin: origin, host: host))
        try require(response.status == 303, "password login works")
        let header = response.headers["Set-Cookie"] ?? ""
        try require(
            ["HttpOnly", "Secure", "SameSite=Strict", "Path=/", "Max-Age=1800"].allSatisfy { header.contains($0) },
            "secure expiring cookie")
        return String(header.split(separator: ";")[0])
    }
    static func main() async {
        do {
            if CommandLine.arguments.contains("--serve-fixture") {
                try await serve()
                return
            }
            try await checks()
            print("Local API: \(count) behavior checks passed; isolated synthetic sources only.")
        } catch {
            fputs("Local API check failed: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }
    static func checks() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "raphael-api-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appendingPathComponent("notes.md")
        try "# Returning thread\nThe atlas needle belongs to the reference archive.\n".write(
            to: path, atomically: true, encoding: .utf8)
        let providerGrant = LocalAPIGrant(kind: .conversations, path: root.resolvingSymlinksInPath().path, name: "Cursor fixture", provider: "cursor", providerWide: true)
        try require(providerGrant.matchesConversation(provider: "cursor", project: nil, transcript: path.resolvingSymlinksInPath().path), "provider scope admits unattributed transcript under its root")
        try require(providerGrant.matchesConversation(provider: "cursor", project: "/", transcript: path.resolvingSymlinksInPath().path), "provider scope admits home project transcripts")
        try require(!providerGrant.matchesConversation(provider: "grok", project: nil, transcript: path.path), "provider scope rejects another provider")
        try require(!providerGrant.matchesConversation(provider: "cursor", project: nil, transcript: "/outside/chat.jsonl"), "provider scope rejects transcripts outside its root")
        let projectGrant = LocalAPIGrant(kind: .conversations, path: root.path, name: "Project fixture", provider: "cursor")
        try require(!projectGrant.matchesConversation(provider: "cursor", project: nil, transcript: path.path), "project scope still rejects unattributed transcripts")
        let grant = LocalAPIGrant(kind: .notes, path: root.path, name: "Example notes")
        var configuration = LocalAPIConfiguration()
        configuration.port = 4778
        configuration.grants = [grant]
        let password = "fixture-password-strong-2026"
        let credential = try LocalAPICredential.create(password)
        try require(credential.verify(password), "KDF verifies correct password")
        try require(!credential.verify("wrong"), "KDF rejects incorrect password")
        try require(credential.salt.count == 32 && credential.verifier.count == 32, "salted 256-bit verifier")
        try require(
            !(String(data: try JSONEncoder().encode(credential), encoding: .utf8) ?? "").contains(password),
            "stored verifier contains no plaintext password")
        var shortRejected = false
        do { _ = try LocalAPICredential.create("short") } catch { shortRejected = true }
        try require(shortRejected, "short passwords rejected")
        try require(
            try request("GET", "/search?q=%22atlas+needle%22").fields["q"] == ["\"atlas needle\""],
            "GET forms decode spaces in phrases")
        try require(
            try request("GET", "/search?q=C%2B%2B").fields["q"] == ["C++"], "encoded literal plus signs preserved")
        try require(
            LocalAPIResponse.error(400, "Bad request").headers["Referrer-Policy"] == nil
                && String(data: LocalAPIResponse.error(400, "Bad request").data, encoding: .utf8)!.contains(
                    "Referrer-Policy: strict-origin"),
            "origin-only referrer policy preserves browser POST Origin")
        try require(
            try LocalAPIRequest.parse(Data("GET / HTTP/1.1\r\nHost: localhost".utf8)) == nil, "partial requests wait")
        for raw in [
            "GET / HTTP/1.1\r\nHost: a\r\nHost: b\r\n\r\n",
            "POST / HTTP/1.1\r\nHost: a\r\nTransfer-Encoding: chunked\r\nContent-Length: 0\r\n\r\n",
            "GET / HTTP/1.1\r\nHost: a\r\n\r\nGET / HTTP/1.1\r\n\r\n", "GET //evil.test/ HTTP/1.1\r\nHost: a\r\n\r\n",
            "POST / HTTP/1.1\r\nHost: a\r\nContent-Length: -1\r\n\r\n",
        ] {
            var rejected = false
            do { _ = try LocalAPIRequest.parse(Data(raw.utf8)) } catch { rejected = true }
            try require(rejected, "ambiguous HTTP framing rejected")
        }
        try require(
            try LocalAPIQuery((1...40).map { "word\($0)" }.joined(separator: " ")).terms.count == 32, "32 term cap")
        try require(try LocalAPIQuery("\"atlas needle\"").terms == ["atlas needle"], "phrase retained")
        for (name, text) in [
            ("secret", "api_key = abcdefghijklmnopqrstuvwxyz"), ("prompt", "<system>hidden</system>"),
            ("ops", "# Internal operations\nprivate notes"), ("key", "-----BEGIN PRIVATE KEY-----"),
            ("role", "{\"role\":\"system\",\"text\":\"hidden\"}"),
        ] {
            try require(!LocalAPIExportPolicy.safeText(text), "fixed content exclusion: " + name)
        }
        try require(
            !LocalAPIExportPolicy.safePath(root.appendingPathComponent("internal/MEMORY.md").path),
            "internal paths excluded")
        try require(
            !LocalAPIExportPolicy.safePath(root.appendingPathComponent("system-prompt.md").path),
            "system prompt filename excluded")
        try require(!LocalAPIKind.notes.accepts(.instruction), "notes scope does not include instructions")
        try require(
            !LocalAPIExportPolicy.safePath(root.appendingPathComponent(".env.local").path), "environment files excluded"
        )
        try require(
            !LocalAPIExportPolicy.dialogueAllowed(
                kind: "assistant", role: "assistant", rawJSON: #"{"channel":"analysis","text":"hidden reasoning"}"#),
            "assistant analysis channel excluded")
        try require(
            !LocalAPIExportPolicy.dialogueAllowed(
                kind: "assistant", role: "assistant", rawJSON: #"{"type":"thinking","text":"hidden reasoning"}"#),
            "thinking events excluded")
        try require(
            LocalAPIExportPolicy.dialogueAllowed(
                kind: "assistant", role: "assistant", rawJSON: #"{"channel":"final","text":"visible reply"}"#),
            "final assistant dialogue eligible")
        try require(
            !LocalAPIExportPolicy.dialogueAllowed(kind: "meta", role: "system", rawJSON: "{}"), "system events excluded"
        )
        try require(LocalAPIExportPolicy.readFile(path.path, root: root.path) != nil, "safe bounded file read")
        let index = try PersonalMemoryIndex(url: root.appendingPathComponent("index.sqlite"))
        _ = try await index.refresh(roots: [grant.root])
        try require(try await index.search("atlas").count == 1, "fixture indexed")
        _ = try await index.refresh(roots: [grant.root], exportFilter: { _, _ in false })
        try require(try await index.search("atlas").isEmpty, "new policy purges unchanged indexed passages")
        _ = try await index.refresh(
            roots: [grant.root],
            exportFilter: { url, text in LocalAPIExportPolicy.safePath(url.path) && LocalAPIExportPolicy.safeText(text)
            })
        let record = try await index.search("atlas")[0]
        let revision = LocalAPIExportPolicy.revision(path)!
        let passage = LocalAPIPassage(record: record, grantID: grant.id, kind: .notes, revision: revision)
        let spy = SearchSpy()
        let source = LocalAPIDataSource(
            search: { _, grants in
                await spy.set(grants)
                return [passage]
            }, validate: { p, g in LocalAPIExportPolicy.readFile(p.record.path, root: g.path)?.1 == p.revision })
        let examples = [
            "Spaces are allowed 2026", "literal+plus&equals=2026!", "quotes'\"#?%/\\<> 2026",
            "Grüße-記憶-👁️-2026 ", "éééééééééééé", "pass-w/actual+%0D%0A-literal",
            "semi;colon:@[]?!2026", "combining-e\u{301}-2026-test",
        ]
        for example in examples {
            let request = try request("POST", "/login", form: "password=" + formEncode(example))
            try require(
                Array(request.form["password"]!.first!.utf8) == Array(example.utf8), "password UTF-8 form roundtrip")
            let candidate = try LocalAPICredential.create(example)
            let roundtrip = try JSONDecoder().decode(LocalAPICredential.self, from: JSONEncoder().encode(candidate))
            try require(candidate.matches(roundtrip), "stored credential version roundtrip")
            let engine = try LocalAPIService(configuration: configuration, credential: candidate, source: source)
            try require(await engine.usesCredential(roundtrip), "native check recognizes active credential")
            try require(!(await engine.usesCredential(credential)), "native check rejects another credential version")
            _ = try await login(engine, password: example)
            await engine.invalidate()
            try require(!(await engine.usesCredential(candidate)), "stopped engine is not reported as current")
        }
        let clock = TestClock()
        let service = try LocalAPIService(
            configuration: configuration, credential: credential, source: source, clock: { clock.now() })
        try require(await service.handle(try request("GET", "/search")).status == 303, "unauthenticated search denied")
        try require(await service.handle(try request(host: "evil.test")).status == 403, "DNS rebinding host rejected")
        let initial = await service.handle(try request())
        let wrongOrigin = await service.handle(
            try request(
                "POST", "/login", form: "csrf=\(try csrf(initial.body))&password=\(password)",
                origin: "https://evil.test"))
        try require(wrongOrigin.status == 403, "cross-origin login denied")
        let cookie = try await login(service, password: password)
        let empty = await service.handle(try request("GET", "/search", cookie: cookie))
        try require(!empty.body.contains("Returning thread"), "empty query cannot enumerate archive")
        let noScope = await service.handle(try request("GET", "/search?q=atlas", cookie: cookie))
        let selectedBeforeSearch = await spy.selected
        try require(
            !noScope.body.contains("Returning thread") && selectedBeforeSearch.isEmpty,
            "missing per-query scope exposes no records")
        try require(
            await service.handle(try request("GET", "/search?q=atlas&scope=unshared", cookie: cookie)).status == 403,
            "unshared scope rejected")
        let results = await service.handle(try request("GET", "/search?q=atlas&scope=\(grant.id)", cookie: cookie))
        try require(
            results.status == 200 && results.body.contains("Returning thread"), "scoped HTML search returns evidence")
        try require(await spy.selected == [grant.id], "only selected scopes reach retrieval")
        let regex = try NSRegularExpression(pattern: #"/passage\?id=([A-Fa-f0-9-]+)"#)
        let m = regex.firstMatch(in: results.body, range: NSRange(results.body.startIndex..., in: results.body))!
        let opaque = String(results.body[Range(m.range(at: 1), in: results.body)!])
        try require(!opaque.contains(record.path) && opaque != record.id, "passage IDs are opaque")
        let detail = await service.handle(try request("GET", "/passage?id=\(opaque)", cookie: cookie))
        try require(
            detail.status == 200 && detail.body.contains("atlas needle") && detail.body.contains(path.path),
            "HTML passage retains original citation")
        try require(
            await service.handle(try request("GET", "/passage?id=../../etc/passwd", cookie: cookie)).status == 404,
            "arbitrary path cannot resolve")
        let second = try await login(service, password: password)
        try require(
            await service.handle(try request("GET", "/passage?id=\(opaque)", cookie: second)).status == 404,
            "passage capability bound to issuing session")
        try require(
            await service.handle(try request("GET", "/search", cookie: cookie + "x")).status == 303,
            "tampered cookie rejected")
        try "# Returning thread\napi_key = abcdefghijklmnopqrstuvwxyz\n".write(
            to: path, atomically: true, encoding: .utf8)
        try require(
            await service.handle(try request("GET", "/passage?id=\(opaque)", cookie: cookie)).status == 404,
            "changed unsafe source invalidates cached passage")
        clock.advance(1801)
        try require(
            await service.handle(try request("GET", "/search", cookie: cookie)).status == 303,
            "expired session rejected")
        await service.invalidate()
        try require(await service.handle(try request()).status == 503, "stop revokes all access")
        let throttled = try LocalAPIService(configuration: configuration, credential: credential, source: source)
        for _ in 0..<8 {
            let page = await throttled.handle(try request())
            let bad = await throttled.handle(
                try request("POST", "/login", form: "csrf=\(try csrf(page.body))&password=incorrect"))
            try require(bad.status == 401, "incorrect password rejected")
        }
        let page = await throttled.handle(try request())
        let locked = await throttled.handle(
            try request("POST", "/login", form: "csrf=\(try csrf(page.body))&password=incorrect"))
        try require(locked.status == 429, "failed-login throttle")
        try require(LocalAPIHTML.escape("<script>\"&'") == "&lt;script&gt;&quot;&amp;&#39;", "source HTML escaped")
        var none = configuration
        none.grants = []
        let defaultService = try LocalAPIService(configuration: none, credential: credential, source: source)
        let noneCookie = try await login(defaultService, password: password)
        let nonePage = await defaultService.handle(try request("GET", "/search?q=atlas", cookie: noneCookie))
        try require(
            nonePage.body.contains("No sources are shared") && !nonePage.body.contains("Returning thread"),
            "all scopes excluded by default")
        var unsafe = record
        unsafe.text = "<system>hidden source</system>"
        let unsafeRecord = unsafe
        let unsafeSource = LocalAPIDataSource(
            search: { _, _ in [.init(record: unsafeRecord, grantID: grant.id, kind: .notes, revision: revision)] },
            validate: { _, _ in true })
        let guarded = try LocalAPIService(configuration: configuration, credential: credential, source: unsafeSource)
        let guardedCookie = try await login(guarded, password: password)
        let guardedPage = await guarded.handle(
            try request("GET", "/search?q=atlas&scope=\(grant.id)", cookie: guardedCookie))
        try require(
            !guardedPage.body.contains("hidden source") && !guardedPage.body.contains("Returning thread"),
            "service independently rejects unsafe source output")
    }
    static func serve() async throws {
        guard let portAt = CommandLine.arguments.firstIndex(of: "--port"),
            let port = UInt16(CommandLine.arguments[portAt + 1]),
            let passAt = CommandLine.arguments.firstIndex(of: "--password-file")
        else { throw LocalAPIError.message("Fixture requires port and password file.") }
        let password = try String(contentsOfFile: CommandLine.arguments[passAt + 1], encoding: .utf8)
            .trimmingCharacters(in: .newlines)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("raphael-api-browser-fixture")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("MEMORY.md")
        try "# The returning thread\nThe atlas needle points back to the original design sketch.\n".write(
            to: file, atomically: true, encoding: .utf8)
        let grant = LocalAPIGrant(id: "example-notes", kind: .notes, path: root.path, name: "Example archive")
        var config = LocalAPIConfiguration()
        config.port = port
        config.grants = [grant]
        if let at = CommandLine.arguments.firstIndex(of: "--origin") {
            config.publicOrigin = CommandLine.arguments[at + 1]
        }
        try "# Excluded\napi_key = synthetic_do_not_export_123456\n".write(
            to: root.appendingPathComponent("blocked.md"), atomically: true, encoding: .utf8)
        let index = try PersonalMemoryIndex(url: root.appendingPathComponent("fixture.sqlite"))
        let source = LocalAPIDataSource(
            search: { q, grants in
                guard grants.contains(where: { $0.id == grant.id }) else { return [] }
                _ = try await index.refresh(
                    roots: [grant.root],
                    exportFilter: { url, text in
                        LocalAPIExportPolicy.safePath(url.path) && LocalAPIExportPolicy.safeText(text)
                            && grant.kind.accepts(PersonalMemoryIndex.kind(at: url))
                    })
                return try await index.search(q, limit: 200).compactMap { record in
                    guard let (_, revision) = LocalAPIExportPolicy.readFile(record.path, root: grant.path) else {
                        return nil
                    }
                    return LocalAPIPassage(record: record, grantID: grant.id, kind: .notes, revision: revision)
                }
            }, validate: { p, g in LocalAPIExportPolicy.readFile(p.record.path, root: g.path)?.1 == p.revision })
        let service = try LocalAPIService(
            configuration: config, credential: LocalAPICredential.create(password), source: source)
        let server = try LocalAPIHTTPServer(port: port, handler: { await service.handle($0) })
        server.start { ready in
            print(ready ? "Synthetic Local API fixture ready." : "Fixture listen failed.")
            fflush(stdout)
        }
        while !Task.isCancelled { try await Task.sleep(nanoseconds: 1_000_000_000) }
    }
}
