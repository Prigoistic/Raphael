import SwiftUI
import AppKit

extension PreferencesView {
    var clineTab: some View {
        Form {
            AgentDisabledNotice(isEnabled: clineAgentEnabled)
            AgentToolSection(
                name: "Cline CLI",
                isCustom: !clineSettings.binaryPath.isEmpty,
                customPath: Binding(get: { clineSettings.binaryPath }, set: { clineSettings.setBinaryPath($0) }),
                placeholder: "/path/to/cline",
                version: clineVersionString,
                resolvedPath: clineResolvedPath,
                isMissing: clineProbeState == .failure && clineVersionString == nil,
                installHint: "Install the Cline CLI and ensure `cline` is on PATH. Desktop sessions are found without the CLI when ~/.cline/data/sessions exists.",
                customPathError: clineProbeState == .failure ? "Invalid Cline binary path." : nil,
                footer: "Cline sessions are browsed locally. Resume in Terminal is not offered for this source.",
                onAuto: {
                    clineSettings.setBinaryPath("")
                    scheduleClineProbe()
                },
                onChoose: pickClineBinary,
                onCheckVersion: probeCline
            )
            .onSubmit { scheduleClineProbe() }
            .onChange(of: clineSettings.binaryPath) { _, _ in scheduleClineProbe() }

            Section {
                AgentAvailabilityRow(source: .cline)
                SettingsFolderField(title: "Sessions Folder",
                                    path: $clineSessionsPath,
                                    prompt: "~/.cline/data/sessions",
                                    isValid: clineSessionsPathValid,
                                    invalidMessage: "Choose an existing directory.",
                                    onChoose: pickClineSessionsFolder)
                    .onSubmit {
                        validateClineSessionsPath()
                        commitClineSessionsPathIfValid()
                    }
                    .onChange(of: clineSessionsPath) { _, _ in scheduleClineSessionsPathValidation() }
            } header: {
                Text("Sessions")
            } footer: {
                Text("Cline writes one folder per session, holding <session-id>.json beside <session-id>.messages.json. The default is $CLINE_DATA_DIR/sessions, or ~/.cline/data/sessions; a custom folder overrides both.")
            }
        }
        .onAppear {
            clineSessionsPath = UserDefaults.standard.string(forKey: ClinePreferencesKey.sessionsRootOverride) ?? ""
            validateClineSessionsPath()
            scheduleClineProbe()
        }
    }

    func pickClineBinary() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Cline CLI Binary", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the cline executable file", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/opt/homebrew/bin", isDirectory: true)

        if panel.runModal() == .OK, let url = panel.url {
            clineSettings.setBinaryPath(url.path)
            scheduleClineProbe()
        }
    }

    func validateClineSessionsPath() {
        clineSessionsPathValid = ClineSessionsRootPreference.isValid(clineSessionsPath)
    }

    func commitClineSessionsPathIfValid() {
        guard clineSessionsPathValid else { return }
        _ = ClineSessionsRootPreference.commit(clineSessionsPath)
    }

    func scheduleClineSessionsPathValidation() {
        clineSessionsPathDebounce?.cancel()
        let work = DispatchWorkItem {
            validateClineSessionsPath()
            commitClineSessionsPathIfValid()
        }
        clineSessionsPathDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func pickClineSessionsFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Cline Sessions Directory", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the Cline sessions folder", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        if !clineSessionsPath.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: (clineSessionsPath as NSString).expandingTildeInPath)
        } else {
            panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".cline/data/sessions")
        }

        if panel.runModal() == .OK, let url = panel.url {
            clineSessionsPath = url.path
            validateClineSessionsPath()
            commitClineSessionsPathIfValid()
        }
    }
}
