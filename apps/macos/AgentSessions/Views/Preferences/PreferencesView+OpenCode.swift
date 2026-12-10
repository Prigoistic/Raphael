import SwiftUI
import AppKit

extension PreferencesView {
    var openCodeTab: some View {
        Form {
            AgentDisabledNotice(isEnabled: openCodeAgentEnabled)
            Group {
                AgentToolSection(
                    name: "OpenCode CLI",
                    isCustom: !opencodeSettings.binaryPath.isEmpty,
                    customPath: Binding(get: { opencodeSettings.binaryPath }, set: { opencodeSettings.setBinaryPath($0) }),
                    placeholder: "/path/to/opencode",
                    version: opencodeVersionString,
                    resolvedPath: opencodeResolvedPath,
                    isMissing: opencodeProbeState == .failure && opencodeVersionString == nil,
                    installHint: "Install via pip: pip install opencode-ai",
                    update: .init(title: agentUpdateButtonTitle(for: .opencode), isBusy: isAgentUpdateBusy(.opencode)) { runAgentUpdateFlow(for: .opencode) },
                    onAuto: {
                        opencodeSettings.setBinaryPath("")
                        scheduleOpenCodeProbe()
                    },
                    onChoose: pickOpenCodeBinary,
                    onCheckVersion: probeOpenCode,
                    onClear: { opencodeSettings.setBinaryPath("") }
                )
                .onSubmit { scheduleOpenCodeProbe() }
                .onChange(of: opencodeSettings.binaryPath) { _, _ in scheduleOpenCodeProbe() }

                Section {
                    LabeledContent("Status") { Text(OpenCodePresenceIntegrationModel.shared.status) }
                } header: {
                    Text("Live Sessions")
                } footer: {
                    Text("Terminal sessions report the selected conversation and working or idle state through the automatic TUI integration. The desktop app reports working sessions only.")
                }

                Section {
                    openCodeStorageBackendRow
                    SettingsFolderField(title: "Sessions Folder",
                                        path: $opencodeSessionsPath,
                                        prompt: String(localized: "Default"),
                                        isValid: opencodeSessionsPathValid,
                                        invalidMessage: "Path must point to an existing folder",
                                        onChoose: pickOpenCodeSessionsFolder)
                        .onSubmit {
                            validateOpenCodeSessionsPath()
                            commitOpenCodeSessionsPathIfValid()
                        }
                        .onChange(of: opencodeSessionsPath) { _, _ in
                            validateOpenCodeSessionsPath()
                            opencodeSessionsPathDebounce?.cancel()
                            let work = DispatchWorkItem { commitOpenCodeSessionsPathIfValid() }
                            opencodeSessionsPathDebounce = work
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
                        }
                } header: {
                    Text("Sessions")
                } footer: {
                    Text("Default: ~/.local/share/opencode/storage/session")
                }

                Section("Resume") {
                    Toggle("If resume fails, try continue in working directory", isOn: Binding(
                        get: { opencodeSettings.fallbackPolicy == .resumeThenContinue },
                        set: { opencodeSettings.setFallbackPolicy($0 ? .resumeThenContinue : .resumeOnly) }
                    ))
                    .help("When enabled, falls back to opencode --continue if --resume is unavailable")
                }
            }
            .disabled(!openCodeAgentEnabled)
        }
        .onAppear {
            scheduleOpenCodeProbe()
        }
    }

    @ViewBuilder
    var openCodeStorageBackendRow: some View {
        let customRoot = opencodeSessionsPath.isEmpty ? nil : opencodeSessionsPath
        switch OpenCodeBackendDetector.detect(customRoot: customRoot) {
        case .sqlite:
            let dbURL = OpenCodeBackendDetector.dbURL(customRoot: customRoot)
            let size = (try? FileManager.default.attributesOfItem(atPath: dbURL.path)[.size] as? Int) ?? 0
            let sizeMB = String(format: "%.1f MB", Double(size) / 1_000_000.0)
            LabeledContent {
                Label { Text("SQLite (\(sizeMB))") } icon: { Image(systemName: "cylinder.fill").foregroundStyle(.green) }
            } label: {
                Text("Storage")
                Text(verbatim: dbURL.path).truncationMode(.middle)
            }
        case .json:
            LabeledContent("Storage") {
                Label("JSON (legacy)", systemImage: "doc.text.fill")
            }
        case .none:
            LabeledContent("Storage") {
                Label("Not found", systemImage: "questionmark.circle")
            }
        }
    }

    // MARK: - OpenCode Probe

    func probeOpenCode() {
        if opencodeProbeState == .probing { return }
        opencodeProbeState = .probing
        opencodeVersionString = nil
        opencodeResolvedPath = nil
        let override = opencodeSettings.binaryPath.isEmpty ? nil : opencodeSettings.binaryPath
        DispatchQueue.global(qos: .userInitiated).async {
            let env = OpenCodeCLIEnvironment()
            let result = env.probe(customPath: override)
            DispatchQueue.main.async {
                switch result {
                case .success(let res):
                    self.opencodeVersionString = res.versionString
                    self.opencodeResolvedPath = res.binaryURL.path
                    self.opencodeProbeState = .success
                    self.openCodeCLIAvailable = true
                case .failure:
                    self.opencodeVersionString = nil
                    self.opencodeResolvedPath = nil
                    self.opencodeProbeState = .failure
                    self.openCodeCLIAvailable = false
                }
            }
        }
    }

    func scheduleOpenCodeProbe() {
        opencodeProbeDebounce?.cancel()
        let work = DispatchWorkItem { probeOpenCode() }
        opencodeProbeDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    // MARK: - OpenCode Pickers

    func pickOpenCodeBinary() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select OpenCode CLI Binary", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the opencode executable file", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false

        // Suggest common locations
        if let homeDir = FileManager.default.homeDirectoryForCurrentUser as URL? {
            panel.directoryURL = homeDir.appendingPathComponent(".local/bin")
        }

        if panel.runModal() == .OK, let url = panel.url {
            opencodeSettings.setBinaryPath(url.path)
            scheduleOpenCodeProbe()
        }
    }

    func pickOpenCodeSessionsFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select OpenCode Sessions Directory", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose a folder where OpenCode session logs are stored", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true

        // Start at current override or default
        if !opencodeSessionsPath.isEmpty {
            let expanded = (opencodeSessionsPath as NSString).expandingTildeInPath
            panel.directoryURL = URL(fileURLWithPath: expanded)
        } else if let homeDir = FileManager.default.homeDirectoryForCurrentUser as URL? {
            panel.directoryURL = homeDir.appendingPathComponent(".local/share/opencode/storage/session")
        }

        if panel.runModal() == .OK, let url = panel.url {
            opencodeSessionsPath = url.path
            validateOpenCodeSessionsPath()
            commitOpenCodeSessionsPathIfValid()
        }
    }

    // MARK: - OpenCode Path Validation

    func validateOpenCodeSessionsPath() {
        guard !opencodeSessionsPath.isEmpty else {
            opencodeSessionsPathValid = true
            return
        }
        let expanded = (opencodeSessionsPath as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir)
        opencodeSessionsPathValid = exists && isDir.boolValue
    }

    func commitOpenCodeSessionsPathIfValid() {
        guard opencodeSessionsPathValid else { return }
        // The @AppStorage binding will automatically persist the value
        // OpenCodeSessionIndexer listens to UserDefaults changes and triggers its own refresh
    }
}
