import SwiftUI
import AppKit

extension PreferencesView {
    var droidCLITab: some View {
        Form {
            AgentDisabledNotice(isEnabled: droidAgentEnabled)
            Group {
                AgentToolSection(
                    name: "Droid CLI",
                    isCustom: !droidSettings.binaryPath.isEmpty,
                    customPath: Binding(get: { droidSettings.binaryPath }, set: { droidSettings.setBinaryPath($0) }),
                    placeholder: "/path/to/droid",
                    version: droidVersionString,
                    resolvedPath: droidResolvedPath,
                    isMissing: droidProbeState == .failure && droidVersionString == nil,
                    installHint: "Install Droid (Factory CLI) and ensure `droid` is available on your PATH, or set a custom binary path here.",
                    customPathError: droidProbeState == .failure ? "Unable to execute the specified binary. Check the path and try again." : nil,
                    update: .init(title: agentUpdateButtonTitle(for: .droid), isBusy: isAgentUpdateBusy(.droid)) { runAgentUpdateFlow(for: .droid) },
                    onAuto: {
                        droidSettings.setBinaryPath("")
                        scheduleDroidProbe()
                    },
                    onChoose: pickDroidBinary,
                    onCheckVersion: probeDroid
                )
                .onSubmit { scheduleDroidProbe() }
                .onChange(of: droidSettings.binaryPath) { _, _ in scheduleDroidProbe() }

                Section {
                    SettingsFolderField(title: "Sessions Folder",
                                        path: $droidSessionsPath,
                                        prompt: "~/.factory/sessions",
                                        isValid: droidSessionsPathValid,
                                        invalidMessage: "Folder does not exist or is not a directory.",
                                        onChoose: pickDroidSessionsFolder)
                        .onSubmit {
                            validateDroidSessionsPath()
                            commitDroidSessionsPathIfValid()
                        }
                        .onChange(of: droidSessionsPath) { _, _ in
                            droidSessionsPathDebounce?.cancel()
                            let work = DispatchWorkItem {
                                validateDroidSessionsPath()
                                commitDroidSessionsPathIfValid()
                            }
                            droidSessionsPathDebounce = work
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
                        }
                    SettingsFolderField(title: "Projects Folder",
                                        path: $droidProjectsPath,
                                        prompt: "~/.factory/projects",
                                        isValid: droidProjectsPathValid,
                                        invalidMessage: "Folder does not exist or is not a directory.",
                                        onChoose: pickDroidProjectsFolder)
                        .onSubmit {
                            validateDroidProjectsPath()
                            commitDroidProjectsPathIfValid()
                        }
                        .onChange(of: droidProjectsPath) { _, _ in
                            droidProjectsPathDebounce?.cancel()
                            let work = DispatchWorkItem {
                                validateDroidProjectsPath()
                                commitDroidProjectsPathIfValid()
                            }
                            droidProjectsPathDebounce = work
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
                        }
                } header: {
                    Text("Sessions")
                } footer: {
                    Text("The projects folder is optional and scanned best-effort for exported `droid exec --output-format stream-json` logs. Only files matching Droid’s stream-json schema are imported.")
                }
            }
            .disabled(!droidAgentEnabled)
        }
        .onAppear {
            scheduleDroidProbe()
        }
    }

    var openClawCLITab: some View {
        Form {
            AgentDisabledNotice(isEnabled: openClawAgentEnabled)
            Group {
                Section {
                    Toggle("Show deleted OpenClaw sessions", isOn: Binding(
                        get: { UserDefaults.standard.bool(forKey: PreferencesKey.Advanced.includeOpenClawDeletedSessions) },
                        set: { UserDefaults.standard.set($0, forKey: PreferencesKey.Advanced.includeOpenClawDeletedSessions) }
                    ))
                } footer: {
                    Text("OpenClaw deletes sessions after 30 days. Deleted sessions show a badge.")
                }

                AgentToolSection(
                    name: "OpenClaw CLI",
                    isCustom: !openClawBinaryPath.isEmpty,
                    customPath: $openClawBinaryPath,
                    placeholder: "/path/to/openclaw",
                    version: openClawVersionString,
                    resolvedPath: openClawResolvedPath,
                    isMissing: openClawProbeState == .failure && openClawVersionString == nil,
                    installHint: "Install OpenClaw (or clawdbot) and ensure `openclaw`/`clawdbot` is available on PATH, or set a custom binary path.",
                    customPathError: !openClawBinaryValid ? "Must be an executable file."
                        : openClawProbeState == .failure ? "Unable to execute the specified binary. Check the path and try again." : nil,
                    update: .init(title: agentUpdateButtonTitle(for: .openclaw), isBusy: isAgentUpdateBusy(.openclaw)) { runAgentUpdateFlow(for: .openclaw) },
                    onAuto: clearOpenClawBinaryPath,
                    onChoose: pickOpenClawBinary,
                    onCheckVersion: probeOpenClaw,
                    onClear: clearOpenClawBinaryPath
                )
                .onSubmit {
                    validateOpenClawBinaryPath()
                    commitOpenClawBinaryPathIfValid()
                }
                .onChange(of: openClawBinaryPath) { _, _ in
                    validateOpenClawBinaryPath()
                    commitOpenClawBinaryPathIfValid()
                }

                Section {
                    SettingsFolderField(title: "Sessions Folder",
                                        path: $openClawSessionsPath,
                                        prompt: "~/.openclaw",
                                        isValid: openClawSessionsPathValid,
                                        invalidMessage: "Folder does not exist or is not a directory.",
                                        onChoose: pickOpenClawSessionsFolder)
                        .onSubmit {
                            validateOpenClawSessionsPath()
                            commitOpenClawSessionsPathIfValid()
                        }
                        .onChange(of: openClawSessionsPath) { _, _ in
                            openClawSessionsPathDebounce?.cancel()
                            let work = DispatchWorkItem {
                                validateOpenClawSessionsPath()
                                commitOpenClawSessionsPathIfValid()
                            }
                            openClawSessionsPathDebounce = work
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
                        }
                } header: {
                    Text("Sessions")
                } footer: {
                    Text("Default: $OPENCLAW_STATE_DIR, ~/.openclaw, or ~/.clawdbot")
                }
            }
            .disabled(!openClawAgentEnabled)
        }
        .onAppear {
            scheduleOpenClawProbe()
        }
    }

    private func clearOpenClawBinaryPath() {
        openClawBinaryPath = ""
        validateOpenClawBinaryPath()
        scheduleOpenClawProbe()
    }
    func pickDroidBinary() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Droid CLI Binary", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the droid executable file", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false

        panel.directoryURL = URL(fileURLWithPath: "/opt/homebrew/bin", isDirectory: true)

        if panel.runModal() == .OK, let url = panel.url {
            droidSettings.setBinaryPath(url.path)
            scheduleDroidProbe()
        }
    }

    func pickDroidSessionsFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Droid Sessions Directory", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose a folder where Droid session logs are stored", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true

        if !droidSessionsPath.isEmpty {
            let expanded = (droidSessionsPath as NSString).expandingTildeInPath
            panel.directoryURL = URL(fileURLWithPath: expanded)
        } else {
            panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".factory/sessions")
        }

        if panel.runModal() == .OK, let url = panel.url {
            droidSessionsPath = url.path
            validateDroidSessionsPath()
            commitDroidSessionsPathIfValid()
        }
    }

    func pickDroidProjectsFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Droid Projects Directory", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose a folder to scan for stream-json logs", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true

        if !droidProjectsPath.isEmpty {
            let expanded = (droidProjectsPath as NSString).expandingTildeInPath
            panel.directoryURL = URL(fileURLWithPath: expanded)
        } else {
            panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".factory/projects")
        }

        if panel.runModal() == .OK, let url = panel.url {
            droidProjectsPath = url.path
            validateDroidProjectsPath()
            commitDroidProjectsPathIfValid()
        }
    }

    func pickOpenClawBinary() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select OpenClaw CLI Binary", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the openclaw or clawdbot executable file", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false

        panel.directoryURL = URL(fileURLWithPath: "/opt/homebrew/bin", isDirectory: true)

        if panel.runModal() == .OK, let url = panel.url {
            openClawBinaryPath = url.path
            validateOpenClawBinaryPath()
            commitOpenClawBinaryPathIfValid()
        }
    }

    func pickOpenClawSessionsFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select OpenClaw Sessions Directory", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the OpenClaw state folder (contains agents/*/sessions)", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true

        if !openClawSessionsPath.isEmpty {
            let expanded = (openClawSessionsPath as NSString).expandingTildeInPath
            panel.directoryURL = URL(fileURLWithPath: expanded)
        } else {
            panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".openclaw")
        }

        if panel.runModal() == .OK, let url = panel.url {
            openClawSessionsPath = url.path
            validateOpenClawSessionsPath()
            commitOpenClawSessionsPathIfValid()
        }
    }

    func validateDroidSessionsPath() {
        guard !droidSessionsPath.isEmpty else {
            droidSessionsPathValid = true
            return
        }
        let expanded = (droidSessionsPath as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir)
        droidSessionsPathValid = exists && isDir.boolValue
    }

    func validateDroidProjectsPath() {
        guard !droidProjectsPath.isEmpty else {
            droidProjectsPathValid = true
            return
        }
        let expanded = (droidProjectsPath as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir)
        droidProjectsPathValid = exists && isDir.boolValue
    }

    func validateOpenClawBinaryPath() {
        guard !openClawBinaryPath.isEmpty else {
            openClawBinaryValid = true
            return
        }
        let expanded = (openClawBinaryPath as NSString).expandingTildeInPath
        openClawBinaryValid = FileManager.default.isExecutableFile(atPath: expanded)
    }

    func validateOpenClawSessionsPath() {
        guard !openClawSessionsPath.isEmpty else {
            openClawSessionsPathValid = true
            return
        }
        let expanded = (openClawSessionsPath as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir)
        openClawSessionsPathValid = exists && isDir.boolValue
    }

    func commitDroidSessionsPathIfValid() {
        guard droidSessionsPathValid else { return }
        // @AppStorage persists automatically; indexers update on refresh.
    }

    func commitDroidProjectsPathIfValid() {
        guard droidProjectsPathValid else { return }
        // @AppStorage persists automatically; indexers update on refresh.
    }

    func commitOpenClawBinaryPathIfValid() {
        guard openClawBinaryValid else { return }
        scheduleOpenClawProbe()
    }

    func commitOpenClawSessionsPathIfValid() {
        guard openClawSessionsPathValid else { return }
        // @AppStorage persists automatically; OpenClawSessionIndexer listens to UserDefaults changes.
    }
}
