import SwiftUI
import AppKit

extension PreferencesView {

    var codexCLITab: some View {
        Form {
            AgentDisabledNotice(isEnabled: codexAgentEnabled)
            Group {
                AgentToolSection(
                    name: "Codex CLI",
                    isCustom: !codexBinaryOverride.isEmpty,
                    customPath: $codexBinaryOverride,
                    placeholder: "/path/to/codex",
                    version: probeVersion?.description,
                    resolvedPath: resolvedCodexPath,
                    isMissing: probeState == .failure && probeVersion == nil,
                    installHint: "Install via npm: npm install -g @openai/codex-cli",
                    customPathError: codexBinaryValid ? nil : "Must be an executable file",
                    update: .init(title: agentUpdateButtonTitle(for: .codex), isBusy: isAgentUpdateBusy(.codex)) { runAgentUpdateFlow(for: .codex) },
                    onAuto: clearCodexBinaryOverride,
                    onChoose: pickCodexBinary,
                    onCheckVersion: probeCodex,
                    onClear: clearCodexBinaryOverride
                )
                .onSubmit { validateBinaryOverride(); commitCodexBinaryIfValid() }
                .onChange(of: codexBinaryOverride) { _, _ in validateBinaryOverride(); commitCodexBinaryIfValid() }

                Section {
                    SettingsFolderField(title: "Sessions Folder",
                                        path: $codexPath,
                                        prompt: "~/.codex/sessions",
                                        isValid: codexPathValid,
                                        invalidMessage: "Path must point to an existing folder",
                                        onChoose: pickCodexFolder)
                        .onSubmit {
                            validateCodexPath()
                            commitCodexPathIfValid()
                        }
                        .onChange(of: codexPath) { _, _ in
                            validateCodexPath()
                            codexPathDebounce?.cancel()
                            let work = DispatchWorkItem { commitCodexPathIfValid() }
                            codexPathDebounce = work
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
                        }
                } header: {
                    Text("Sessions")
                } footer: {
                    Text("Default: $CODEX_HOME/sessions or ~/.codex/sessions")
                }
            }
            .disabled(!codexAgentEnabled)
        }
    }

    private func clearCodexBinaryOverride() {
        codexBinaryOverride = ""
        validateBinaryOverride()
        resumeSettings.setBinaryOverride("")
        scheduleCodexProbe()
    }

    var claudeResumeTab: some View {
        Form {
            AgentDisabledNotice(isEnabled: claudeAgentEnabled)
            Group {
                AgentToolSection(
                    name: "Claude Code",
                    isCustom: !claudeSettings.binaryPath.isEmpty,
                    customPath: Binding(get: { claudeSettings.binaryPath }, set: { claudeSettings.setBinaryPath($0) }),
                    placeholder: "/path/to/claude",
                    version: claudeVersionString,
                    resolvedPath: claudeResolvedPath,
                    isMissing: claudeProbeState == .failure && claudeVersionString == nil,
                    installHint: "Download from claude.ai/download or install via npm: npm install -g @anthropic/claude-cli",
                    update: .init(title: agentUpdateButtonTitle(for: .claude), isBusy: isAgentUpdateBusy(.claude)) { runAgentUpdateFlow(for: .claude) },
                    onAuto: {
                        claudeSettings.setBinaryPath("")
                        scheduleClaudeProbe()
                    },
                    onChoose: pickClaudeBinary,
                    onCheckVersion: probeClaude,
                    onClear: { claudeSettings.setBinaryPath("") }
                )
                .onSubmit { scheduleClaudeProbe() }
                .onChange(of: claudeSettings.binaryPath) { _, _ in scheduleClaudeProbe() }

                Section {
                    SettingsFolderField(title: "Sessions Folder",
                                        path: $claudePath,
                                        prompt: "~/.claude",
                                        isValid: claudePathValid,
                                        invalidMessage: "Path must point to an existing folder",
                                        onChoose: pickClaudeFolder)
                        .onSubmit {
                            validateClaudePath()
                            commitClaudePathIfValid()
                        }
                        .onChange(of: claudePath) { _, _ in
                            validateClaudePath()
                            claudePathDebounce?.cancel()
                            let work = DispatchWorkItem { commitClaudePathIfValid() }
                            claudePathDebounce = work
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
                        }
                } header: {
                    Text("Sessions")
                }
            }
            .disabled(!claudeAgentEnabled)
        }
    }

    var antigravityCLITab: some View {
        Form {
            AgentDisabledNotice(isEnabled: antigravityAgentEnabled)
            Group {
                AgentToolSection(
                    name: "Antigravity CLI",
                    isCustom: !antigravitySettings.binaryOverride.isEmpty,
                    customPath: Binding(get: { antigravitySettings.binaryOverride }, set: { antigravitySettings.setBinaryOverride($0) }),
                    placeholder: "/path/to/agy",
                    version: antigravityVersionString,
                    resolvedPath: antigravityResolvedPath,
                    isMissing: antigravityProbeState == .failure && antigravityVersionString == nil,
                    installHint: "Binary name: agy · Install with the Antigravity CLI install script",
                    update: .init(title: agentUpdateButtonTitle(for: .antigravity), isBusy: isAgentUpdateBusy(.antigravity)) { runAgentUpdateFlow(for: .antigravity) },
                    onAuto: {
                        antigravitySettings.setBinaryOverride("")
                        scheduleAntigravityProbe()
                    },
                    onChoose: pickAntigravityBinary,
                    onCheckVersion: probeAntigravity,
                    onClear: { antigravitySettings.setBinaryOverride("") }
                )
                .onSubmit { scheduleAntigravityProbe() }
                .onChange(of: antigravitySettings.binaryOverride) { _, _ in scheduleAntigravityProbe() }

                Section {
                    SettingsFolderField(title: "Brain Folder",
                                        path: $antigravitySessionsPath,
                                        prompt: "~/.gemini/antigravity/brain",
                                        isValid: antigravitySessionsPathValid,
                                        invalidMessage: "Path must point to an existing folder",
                                        onChoose: pickAntigravitySessionsFolder)
                        .onSubmit {
                            validateAntigravitySessionsPath()
                            commitAntigravitySessionsPathIfValid()
                        }
                        .onChange(of: antigravitySessionsPath) { _, _ in
                            validateAntigravitySessionsPath()
                            antigravitySessionsPathDebounce?.cancel()
                            let work = DispatchWorkItem { commitAntigravitySessionsPathIfValid() }
                            antigravitySessionsPathDebounce = work
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
                        }
                } header: {
                    Text("Sessions")
                } footer: {
                    Text("A custom path replaces the brain folder only. CLI transcripts are always read from ~/.gemini/antigravity-cli/brain.")
                }
            }
            .disabled(!antigravityAgentEnabled)
        }
    }

    // MARK: - Antigravity Pickers

    func pickAntigravitySessionsFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Antigravity Artifact Directory", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the folder where Antigravity brain artifacts are stored", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true

        // Start at current override or default
        if !antigravitySessionsPath.isEmpty {
            let expanded = (antigravitySessionsPath as NSString).expandingTildeInPath
            panel.directoryURL = URL(fileURLWithPath: expanded)
        } else if let homeDir = FileManager.default.homeDirectoryForCurrentUser as URL? {
            panel.directoryURL = homeDir.appendingPathComponent(".gemini/antigravity/brain")
        }

        if panel.runModal() == .OK, let url = panel.url {
            antigravitySessionsPath = url.path
            validateAntigravitySessionsPath()
            commitAntigravitySessionsPathIfValid()
        }
    }

    // MARK: - Antigravity Path Validation

    func validateAntigravitySessionsPath() {
        guard !antigravitySessionsPath.isEmpty else {
            antigravitySessionsPathValid = true
            return
        }
        let expanded = (antigravitySessionsPath as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir)
        antigravitySessionsPathValid = exists && isDir.boolValue
    }

    func commitAntigravitySessionsPathIfValid() {
        guard antigravitySessionsPathValid else { return }
        // The @AppStorage binding will automatically persist the value
        // Antigravity indexer listens to UserDefaults changes and triggers its own refresh.
    }

}
