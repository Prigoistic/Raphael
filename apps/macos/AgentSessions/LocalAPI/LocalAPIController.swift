import AppKit
import Combine
import SwiftUI

@MainActor
final class LocalAPIController: ObservableObject {
    static let shared = LocalAPIController()
    @Published private(set) var configuration: LocalAPIConfiguration
    @Published private(set) var isRunning = false
    @Published private(set) var isStarting = false
    @Published private(set) var passwordSaved = false
    @Published private(set) var isSavingPassword = false
    @Published private(set) var isCheckingPassword = false
    @Published private(set) var passwordCheckMessage: String?
    @Published private(set) var message = "Sharing is off. No server starts automatically."
    @Published private(set) var fileRoots: [PersonalSearchRoot] = []
    @Published private(set) var conversationChoices: [LocalAPIGrant] = []
    private var retrieval: LocalAPIRetrieval?
    private var server: LocalAPIHTTPServer?
    private var service: LocalAPIService?
    private var subscription: AnyCancellable?
    private var generation = UUID()
    private let defaults: UserDefaults
    private static let key = "Raphael.LocalAPI.Configuration.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        configuration =
            defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(LocalAPIConfiguration.self, from: $0) }
            ?? .init()
    }
    func configure(unified: UnifiedSessionIndexer, catalog: SessionProviderCatalog) {
        guard retrieval == nil else { return }
        retrieval = LocalAPIRetrieval(unified: unified, catalog: catalog)
        subscription = unified.$allSessions.receive(on: DispatchQueue.main).sink { [weak self] sessions in
            var seen = Set<String>()
            guard let self else { return }
            let paths: [(String, String, String)] = [
                ("cursor", "Cursor / all local conversations", CursorBackendDetector.cursorRoot(customRoot: self.defaults.string(forKey: PreferencesKey.Paths.cursorSessionsRootOverride)).path),
                ("grok", "Grok CLI / all local conversations", GrokSessionDiscovery(customRoot: self.defaults.string(forKey: PreferencesKey.Paths.grokSessionsRootOverride)).sessionsRoot().path)
            ]
            let providerChoices = paths.compactMap { provider, name, path -> LocalAPIGrant? in
                guard LocalAPIExportPolicy.acceptableRoot(path) else { return nil }
                return LocalAPIGrant(kind: .conversations, path: path, name: name, provider: provider, providerWide: true)
            }
            self.conversationChoices = (providerChoices + sessions.compactMap { session in
                guard !session.isHousekeeping, !session.isSubagent,
                    let path = session.rowProjectIdentity?.canonicalRootPath,
                    LocalAPIExportPolicy.acceptableRoot(path),
                    seen.insert(session.source.rawValue + ":" + path).inserted
                else { return nil }
                return LocalAPIGrant(
                    kind: .conversations, path: path,
                    name: "\(session.source.descriptor.shortLabel) / \(URL(fileURLWithPath:path).lastPathComponent)",
                    provider: session.source.rawValue)
            }).sorted { $0.label < $1.label }
        }
    }
    func prepareSettings() {
        if let data = defaults.data(forKey: "PersonalSearch.SourceRoots.v1"),
            let roots = try? JSONDecoder().decode([PersonalSearchRoot].self, from: data)
        {
            fileRoots = roots
        } else {
            fileRoots = PersonalSearchRoot.defaults().filter { FileManager.default.fileExists(atPath: $0.path) }
        }
        for g in configuration.grants
        where g.kind != .conversations && !fileRoots.contains(where: { $0.path == g.path }) { fileRoots.append(g.root) }
        do { passwordSaved = try LocalAPICredentialFile.load() != nil } catch { message = error.localizedDescription }
    }
    func allows(kind: LocalAPIKind, path: String, provider: String? = nil) -> Bool {
        configuration.grants.contains { $0.kind == kind && $0.path == path && $0.provider == provider }
    }
    func setAllowed(_ allowed: Bool, kind: LocalAPIKind, path: String, name: String, provider: String? = nil, providerWide: Bool? = nil) {
        stop()
        configuration.grants.removeAll { $0.kind == kind && $0.path == path && $0.provider == provider }
        if allowed {
            guard LocalAPIExportPolicy.acceptableRoot(path), configuration.grants.count < 32 else {
                message = "This root is excluded or the 32-scope limit was reached."
                return
            }
            configuration.grants.append(.init(kind: kind, path: path, name: name, provider: provider, providerWide: providerWide))
        }
        persist()
        message = "Source scope saved. Sharing is stopped; start it when ready."
    }
    func addNotesFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.prompt = "Choose folder"
        panel.message = "Choose a reviewed folder for browser sharing. New scopes remain off until selected."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let path = url.resolvingSymlinksInPath().standardizedFileURL.path
        guard LocalAPIExportPolicy.acceptableRoot(path) else {
            message = "Choose a specific project or notes folder outside excluded locations."
            return
        }
        if !fileRoots.contains(where: { $0.path == path }) {
            fileRoots.append(.init(path: path, name: url.lastPathComponent, mode: .notes))
        }
    }
    func apply(port: String, origin: String) {
        guard let port = UInt16(port) else {
            message = "Choose a port from 1024 to 65535."
            return
        }
        var value = configuration
        value.port = port
        value.publicOrigin = origin.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        do {
            try value.validate()
            stop()
            configuration = value
            persist()
            message = "Connection settings saved. Sharing is stopped."
        } catch { message = error.localizedDescription }
    }
    func checkPassword(_ password: String) async {
        guard !isSavingPassword, !isCheckingPassword else { return }
        let version = generation
        isCheckingPassword = true
        passwordCheckMessage = nil
        defer { isCheckingPassword = false }
        do {
            guard let saved = try LocalAPICredentialFile.load() else {
                passwordCheckMessage = String(localized: "No access password is saved. Save one first.")
                return
            }
            let verified = await Task.detached(priority: .userInitiated) { saved.verify(password) }.value
            guard generation == version else { return }
            guard verified else {
                passwordCheckMessage = String(
                    localized: "Does not match the saved password. Nothing was changed.")
                return
            }
            if let service {
                let current = await service.usesCredential(saved)
                guard generation == version else { return }
                passwordCheckMessage =
                    current
                    ? String(
                        localized:
                            "Matches the saved password and the running server. Use this exact password in the web login."
                    )
                    : String(
                        localized:
                            "Matches the saved password, but the server has not loaded those credentials. Stop and start sharing."
                    )
            } else {
                passwordCheckMessage = String(
                    localized: "Matches the saved password. Start sharing before signing in on the web.")
            }
        } catch {
            guard generation == version else { return }
            passwordCheckMessage = String(localized: "Could not read the saved password. Nothing was changed.")
        }
    }
    func savePassword(_ password: String) async {
        guard !isSavingPassword, !isCheckingPassword else { return }
        stop()
        isSavingPassword = true
        defer { isSavingPassword = false }
        do {
            let credential = try await Task.detached(priority: .userInitiated) {
                try LocalAPICredential.create(password)
            }.value
            try LocalAPICredentialFile.save(credential)
            guard let stored = try LocalAPICredentialFile.load(), credential.matches(stored) else {
                throw LocalAPIError.message(
                    "The password save could not be verified. Check the saved password before sharing.")
            }
            passwordSaved = true
            message = "Access password saved. Existing sessions are revoked."
        } catch { message = error.localizedDescription }
    }
    func start() {
        guard !isRunning, !isStarting, let retrieval else {
            if self.retrieval == nil { message = "Open the main Raphael workspace first." }
            return
        }
        do {
            try configuration.validate()
            guard let credential = try LocalAPICredentialFile.load() else {
                message = "Choose and save an access password first."
                return
            }
            let engine = try LocalAPIService(
                configuration: configuration, credential: credential, source: retrieval.source)
            let transport = try LocalAPIHTTPServer(
                port: configuration.port, handler: { request in await engine.handle(request) })
            let current = UUID()
            generation = current
            service = engine
            server = transport
            isStarting = true
            transport.start { [weak self] ready in
                Task { @MainActor in
                    guard let self, self.generation == current else { return }
                    self.isStarting = false
                    if ready {
                        self.isRunning = true
                        self.message =
                            "Listening only on 127.0.0.1:\(self.configuration.port). \(self.configuration.grants.count) source scopes shared."
                    } else {
                        self.stop()
                        self.message = "Could not listen on this port. Choose another port and try again."
                    }
                }
            }
        } catch { message = "Local API could not start. Check the port and the saved password." }
    }
    func stop() {
        generation = UUID()
        passwordCheckMessage = nil
        server?.stop()
        server = nil
        if let service { Task { await service.invalidate() } }
        service = nil
        isRunning = false
        isStarting = false
        message = "Sharing is off. All sessions and passage links are revoked."
    }
    func resetConfiguration() {
        stop()
        configuration = .init()
        persist()
        message = "Sharing is off and all source grants are cleared. The saved password is retained."
    }
    private func persist() {
        if let data = try? JSONEncoder().encode(configuration) { defaults.set(data, forKey: Self.key) }
    }
}

struct LocalAPISettingsView: View {
    @ObservedObject var controller: LocalAPIController = .shared
    @State private var password = ""
    @State private var port = ""
    @State private var origin = ""
    var body: some View {
        Form {
            Section {
                LabeledContent {
                    HStack(spacing: 8) {
                        Button("Stop and revoke sessions") { controller.stop() }
                            .disabled(!controller.isRunning && !controller.isStarting)
                        Button(controller.isStarting ? "Starting…" : "Start sharing") { controller.start() }
                            .disabled(controller.isRunning || controller.isStarting || !controller.passwordSaved
                                || controller.isSavingPassword)
                    }
                } label: {
                    Label {
                        Text(controller.isRunning ? "Sharing is running" : "Sharing is off")
                        Text(controller.message).textSelection(.enabled)
                    } icon: {
                        Image(systemName: controller.isRunning ? "network" : "lock.shield")
                            .foregroundStyle(controller.isRunning ? Color.green : Color.secondary)
                    }
                }
            } footer: {
                Text("Let Instinct search selected sources through an ordinary browser. Sharing starts off and requires your password.")
            }

            Section {
                SecureField(
                    "Password",
                    text: $password,
                    prompt: Text(controller.passwordSaved ? "Enter to check or replace" : "At least 16 characters")
                )
                .textContentType(.newPassword)
                HStack(spacing: 8) {
                    if let message = controller.passwordCheckMessage {
                        Text(message).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                    Spacer()
                    if controller.passwordSaved {
                        Button(controller.isCheckingPassword ? "Checking…" : "Check saved password") {
                            let value = password
                            password = ""
                            Task { await controller.checkPassword(value) }
                        }.disabled(password.isEmpty || controller.isSavingPassword || controller.isCheckingPassword)
                    }
                    Button(controller.isSavingPassword ? "Saving…" : "Save password") {
                        let value = password
                        password = ""
                        Task { await controller.savePassword(value) }
                    }.disabled(password.utf8.count < 16 || controller.isSavingPassword || controller.isCheckingPassword)
                }
            } header: {
                Text("Access password")
            } footer: {
                Text("Checking happens locally and never changes the password or sends it to the website. Keep it out of chat; save it in Instinct’s secure vault when you connect.")
            }

            Section {
                TextField("Loopback port", text: $port)
                TextField("Public HTTPS origin", text: $origin, prompt: Text("Optional"))
                    .help("Exact HTTPS hostname printed by your tunnel, without a trailing slash. Other hosts are rejected.")
                HStack {
                    Spacer()
                    Button("Apply connection settings") { controller.apply(port: port, origin: origin) }
                }
            } header: {
                Text("Connection")
            } footer: {
                Text("The server binds only to 127.0.0.1. Applying changes stops sharing and revokes sessions.")
            }

            Section {
                ForEach(controller.fileRoots) { root in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(root.name)
                        Text(root.path).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                    ForEach(root.mode == .notes ? [LocalAPIKind.notes] : [.memory, .instructions], id: \.self) { kind in
                        Toggle(
                            kind.label,
                            isOn: Binding(
                                get: { controller.allows(kind: kind, path: root.path) },
                                set: { controller.setAllowed($0, kind: kind, path: root.path, name: root.name) })
                        )
                        .disabled(!LocalAPIExportPolicy.acceptableRoot(root.path))
                    }
                }
                HStack {
                    Spacer()
                    Button("Add a reviewed notes folder…") { controller.addNotesFolder() }
                }
            } header: {
                Text("Shared file scopes")
            } footer: {
                Text("Every kind starts excluded. Choose small, reviewed roots; the fixed export policy rejects known secret patterns, system prompts and marked internal records. Unlabelled sensitive text still needs your review.")
            }

            Section {
                ForEach(controller.conversationChoices) { choice in
                    Toggle(
                        choice.name,
                        isOn: Binding(
                            get: { controller.allows(kind: .conversations, path: choice.path, provider: choice.provider) },
                            set: {
                                controller.setAllowed(
                                    $0, kind: .conversations, path: choice.path, name: choice.name,
                                    provider: choice.provider, providerWide: choice.providerWide)
                            })
                    )
                    .help(choice.path)
                }
                ForEach(
                    controller.configuration.grants.filter { g in
                        g.kind == .conversations
                            && !controller.conversationChoices.contains(where: {
                                $0.path == g.path && $0.provider == g.provider
                            })
                    }
                ) { grant in
                    LabeledContent(grant.label + " (currently unavailable)") {
                        Button("Remove") {
                            controller.setAllowed(
                                false, kind: grant.kind, path: grant.path, name: grant.name, provider: grant.provider)
                        }
                    }
                }
            } header: {
                Text("Conversations")
            } footer: {
                Text("Choose an exact project or all local conversations for Cursor or Grok. Only user and assistant dialogue is eligible; title-only chats, subagents, system and tool events are excluded.")
            }

            Section {
                let command = "cloudflared tunnel --url http://127.0.0.1:\(controller.configuration.port)"
                LabeledContent {
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(command, forType: .string)
                    }
                } label: {
                    Text("Tunnel command")
                    Text(command).font(.callout.monospaced()).textSelection(.enabled)
                }
                if let url = URL(string: controller.configuration.publicOrigin),
                    !controller.configuration.publicOrigin.isEmpty
                {
                    Link("Open shared search", destination: url)
                }
            } header: {
                Text("Connect through HTTPS")
            } footer: {
                Text("Start sharing, run a tunnel to the loopback port, paste its exact HTTPS origin above, then start sharing again. A quick tunnel changes address each run. The tunnel is separate from the Raphael website; stop sharing to disconnect immediately. Nothing is opened automatically.")
            }
        }
        .onAppear {
            controller.prepareSettings()
            port = String(controller.configuration.port)
            origin = controller.configuration.publicOrigin
        }
    }
}
