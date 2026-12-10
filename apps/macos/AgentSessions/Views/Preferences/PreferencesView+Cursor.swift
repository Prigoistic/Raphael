import SwiftUI
import AppKit

extension PreferencesView {
    var cursorTab: some View {
        Form {
            AgentDisabledNotice(isEnabled: cursorAgentEnabled)
            Group {
                AgentToolSection(
                    name: "Cursor CLI",
                    isCustom: !cursorSettings.binaryPath.isEmpty,
                    customPath: Binding(get: { cursorSettings.binaryPath }, set: { cursorSettings.setBinaryPath($0) }),
                    placeholder: "/path/to/agent",
                    version: cursorVersionString,
                    resolvedPath: cursorResolvedPath,
                    isMissing: cursorProbeState == .failure && cursorVersionString == nil,
                    installHint: "Install Cursor Agent from cursor.com/download and ensure `cursor` is on PATH.",
                    customPathError: cursorProbeState == .failure ? "Invalid Cursor binary path." : nil,
                    onAuto: {
                        cursorSettings.setBinaryPath("")
                        scheduleCursorProbe()
                    },
                    onChoose: pickCursorBinary,
                    onCheckVersion: probeCursor
                )
                .onSubmit { scheduleCursorProbe() }
                .onChange(of: cursorSettings.binaryPath) { _, _ in scheduleCursorProbe() }

                Section {
                    AgentAvailabilityRow(source: .cursor)
                    LabeledContent("Transcripts") { SettingsPath(text: "~/.cursor/projects/*/agent-transcripts/") }
                    LabeledContent("Chat Metadata") { SettingsPath(text: "~/.cursor/chats/*/*/store.db") }
                    TextField("Custom Root", text: $cursorRootOverride, prompt: Text(verbatim: "~/.cursor"))
                } header: {
                    Text("Sessions")
                } footer: {
                    Text("Override the default ~/.cursor path. Most users should leave this empty.")
                }
            }
            .disabled(!cursorAgentEnabled)
        }
        .onAppear {
            scheduleCursorProbe()
        }
    }

    func pickCursorBinary() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Cursor CLI Binary", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the agent executable file", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/opt/homebrew/bin", isDirectory: true)

        if panel.runModal() == .OK, let url = panel.url {
            cursorSettings.setBinaryPath(url.path)
            scheduleCursorProbe()
        }
    }
}
