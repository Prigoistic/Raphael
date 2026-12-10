import SwiftUI
import AppKit

extension PreferencesView {
    var fxTab: some View {
        Form {
            AgentDisabledNotice(isEnabled: fxAgentEnabled)
            AgentToolSection(
                name: "fx CLI",
                isCustom: !fxSettings.binaryPath.isEmpty,
                customPath: Binding(get: { fxSettings.binaryPath }, set: { fxSettings.setBinaryPath($0) }),
                placeholder: "/path/to/fx",
                version: fxVersionString,
                resolvedPath: fxResolvedPath,
                isMissing: fxProbeState == .failure && fxVersionString == nil,
                installHint: "Install it from fx.sh and ensure `fx` is on PATH.",
                customPathError: fxProbeState == .failure ? "Invalid fx binary path." : nil,
                footer: "Used for the copied resume command and Resume in Terminal. fx resumes by session id (`--resume`), falling back to `--continue` for the latest session in the workspace.",
                onAuto: {
                    fxSettings.setBinaryPath("")
                    scheduleFxProbe()
                },
                onChoose: pickFxBinary,
                onCheckVersion: probeFx
            )
            .onSubmit { scheduleFxProbe() }
            .onChange(of: fxSettings.binaryPath) { _, _ in scheduleFxProbe() }

            Section {
                AgentAvailabilityRow(source: .fx)
                SettingsFolderField(title: "Sessions Folder",
                                    path: $fxSessionsPath,
                                    prompt: "~/.fx/sessions",
                                    isValid: fxSessionsPathValid,
                                    invalidMessage: "Choose an existing directory.",
                                    onChoose: pickFxSessionsFolder)
                    .onSubmit {
                        validateFxSessionsPath()
                        commitFxSessionsPathIfValid()
                    }
                    .onChange(of: fxSessionsPath) { _, _ in scheduleFxSessionsPathValidation() }
            } header: {
                Text("Sessions")
            } footer: {
                Text("fx writes one folder per session, holding checkpoint.json beside session.json. Override only when it lives elsewhere: choose the sessions folder or the .fx data folder.")
            }
        }
        .onAppear {
            scheduleFxProbe()
        }
    }

    func pickFxBinary() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select fx CLI Binary", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the fx executable file", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/opt/homebrew/bin", isDirectory: true)

        if panel.runModal() == .OK, let url = panel.url {
            fxSettings.setBinaryPath(url.path)
            scheduleFxProbe()
        }
    }

    func validateFxSessionsPath() {
        guard !fxSessionsPath.isEmpty else {
            fxSessionsPathValid = true
            return
        }
        let expanded = (fxSessionsPath as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        fxSessionsPathValid = FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir) && isDir.boolValue
    }

    func commitFxSessionsPathIfValid() {
        guard fxSessionsPathValid else { return }
        UserDefaults.standard.set(fxSessionsPath, forKey: FxPreferencesKey.sessionsRootOverride)
    }

    func scheduleFxSessionsPathValidation() {
        fxSessionsPathDebounce?.cancel()
        let work = DispatchWorkItem {
            validateFxSessionsPath()
            commitFxSessionsPathIfValid()
        }
        fxSessionsPathDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func pickFxSessionsFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select fx Sessions Directory", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the fx sessions folder", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        if !fxSessionsPath.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: (fxSessionsPath as NSString).expandingTildeInPath)
        } else {
            panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".fx/sessions")
        }

        if panel.runModal() == .OK, let url = panel.url {
            fxSessionsPath = url.path
            validateFxSessionsPath()
            commitFxSessionsPathIfValid()
        }
    }
}
