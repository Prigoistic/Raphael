import SwiftUI
import AppKit

extension PreferencesView {
    var qwenTab: some View {
        Form {
            AgentDisabledNotice(isEnabled: qwenAgentEnabled)
            AgentToolSection(
                name: "Qwen Code",
                isCustom: !qwenSettings.binaryPath.isEmpty,
                customPath: Binding(get: { qwenSettings.binaryPath }, set: { qwenSettings.setBinaryPath($0) }),
                placeholder: "/path/to/qwen",
                version: qwenVersionString,
                resolvedPath: qwenResolvedPath,
                isMissing: qwenProbeState == .failure && qwenVersionString == nil,
                installHint: "Ensure `qwen` is on PATH.",
                customPathError: qwenProbeState == .failure ? "Invalid Qwen Code binary path." : nil,
                footer: "Active chats resume with the CLI's `--resume <id>`, or `--continue` when the working directory is known. Archived chats stay browsable and searchable but cannot be resumed in place.",
                onAuto: {
                    qwenSettings.setBinaryPath("")
                    scheduleQwenProbe()
                },
                onChoose: pickQwenBinary,
                onCheckVersion: probeQwen
            )
            .onSubmit { scheduleQwenProbe() }
            .onChange(of: qwenSettings.binaryPath) { _, _ in scheduleQwenProbe() }

            Section {
                AgentAvailabilityRow(source: .qwen)
                SettingsFolderField(title: "Sessions Folder",
                                    path: $qwenSessionsPath,
                                    prompt: "~/.qwen/projects",
                                    isValid: qwenSessionsPathValid,
                                    invalidMessage: "Choose an existing directory.",
                                    onChoose: pickQwenSessionsFolder)
                    .onSubmit {
                        validateQwenSessionsPath()
                        commitQwenSessionsPathIfValid()
                    }
                    .onChange(of: qwenSessionsPath) { _, _ in scheduleQwenSessionsPathValidation() }
            } header: {
                Text("Sessions")
            } footer: {
                Text("Qwen Code stores one JSONL transcript per session under each project's chats folder. Override only for a relocated QWEN_HOME or a copied projects folder; a copy not named projects stays browse-only.")
            Text("QWEN_RUNTIME_DIR is not auto-detected. If you use it, choose that runtime folder's projects folder here.")
            }
        }
        .onAppear {
            scheduleQwenProbe()
        }
    }

    func pickQwenBinary() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Qwen Code Binary", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the qwen executable file", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: "/opt/homebrew/bin", isDirectory: true)
        if panel.runModal() == .OK, let url = panel.url {
            qwenSettings.setBinaryPath(url.path)
            scheduleQwenProbe()
        }
    }

    func validateQwenSessionsPath() {
        guard !qwenSessionsPath.isEmpty else {
            qwenSessionsPathValid = true
            return
        }
        let expanded = (qwenSessionsPath as NSString).expandingTildeInPath
        var isDirectory: ObjCBool = false
        qwenSessionsPathValid = FileManager.default.fileExists(atPath: expanded, isDirectory: &isDirectory)
            && isDirectory.boolValue
    }

    func commitQwenSessionsPathIfValid() {
        guard qwenSessionsPathValid else { return }
        UserDefaults.standard.set(qwenSessionsPath, forKey: QwenPreferencesKey.sessionsRootOverride)
    }

    func scheduleQwenSessionsPathValidation() {
        qwenSessionsPathDebounce?.cancel()
        let work = DispatchWorkItem {
            validateQwenSessionsPath()
            commitQwenSessionsPathIfValid()
        }
        qwenSessionsPathDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func pickQwenSessionsFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Qwen Code Projects Directory", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the Qwen Code projects folder", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = qwenSessionsPath.isEmpty
            ? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".qwen/projects")
            : URL(fileURLWithPath: (qwenSessionsPath as NSString).expandingTildeInPath)
        if panel.runModal() == .OK, let url = panel.url {
            qwenSessionsPath = url.path
            validateQwenSessionsPath()
            commitQwenSessionsPathIfValid()
        }
    }
}
