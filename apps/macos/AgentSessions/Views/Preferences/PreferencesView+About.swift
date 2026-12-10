import SwiftUI
import AppKit

extension PreferencesView {

    var aboutTab: some View {
        Form {
            Section {
                SettingsAboutHeader(version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String)
                HStack(spacing: 16) {
                    aboutLink("GitHub", "https://github.com/Prigoistic/Raphael")
                    aboutLink("MIT License", "https://github.com/Prigoistic/Raphael/blob/main/LICENSE")
                    aboutLink("Security & Privacy", "https://github.com/Prigoistic/Raphael/blob/main/SECURITY.md")
                }
                .frame(maxWidth: .infinity)
            } footer: {
                HStack(spacing: 4) {
                    Text("Built on")
                    aboutLink("Agent Sessions by Alexander Malakhov", "https://github.com/jazzyalex/agent-sessions")
                }
                .frame(maxWidth: .infinity)
            }

            Section("Updates") {
                if updaterController.hasGentleReminder {
                    Label {
                        Text("An update is available")
                    } icon: {
                        Image(systemName: "exclamationmark.circle").foregroundStyle(Ink.secondary)
                    }
                }
                Toggle("Automatically install updates", isOn: Binding(
                    get: { updaterController.autoUpdateEnabled },
                    set: { updaterController.autoUpdateEnabled = $0 }
                ))
                .disabled(updaterController.updater == nil)
                LabeledContent("Updates") {
                    Button("Check for Updates…") { updaterController.checkForUpdates(nil) }
                }
            }

            Section {
                LabeledContent("Pending reports") { Text("\(crashPendingCount)").monospacedDigit() }
                HStack(spacing: 8) {
                    Button("Raphael issue tracker") {
                        UpdateCheckModel.shared.openURL("https://github.com/Prigoistic/Raphael/issues")
                    }
                    Spacer()
                    Button("Clear Pending") { showCrashClearConfirm = true }
                        .disabled(crashPendingCount == 0)
                    Button("Export Report") { exportLatestCrashReport() }
                        .disabled(crashPendingCount == 0)
                }
            } header: {
                Text("Crash Reports")
            } footer: {
                Text("Crash reports stay on this Mac. Export a report to review it before sharing anything.")
            }
        }
        .onAppear {
            refreshCrashDiagnosticsState()
        }
        .alert("Crash Reports", isPresented: $showCrashSendResult) {
            Button("Close", role: .cancel) {}
        } message: {
            Text(crashSendResultMessage)
        }
        .alert("Clear Pending Crash Reports?", isPresented: $showCrashClearConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Clear", role: .destructive) {
                clearPendingCrashReports()
            }
        } message: {
            Text("This removes all queued crash reports from local storage.")
        }
        .alert("Export Failed", isPresented: $showCrashExportError) {
            Button("Close", role: .cancel) {}
        } message: {
            Text(crashExportErrorMessage)
        }
    }

    private func aboutLink(_ title: LocalizedStringResource, _ url: String) -> some View {
        Button { UpdateCheckModel.shared.openURL(url) } label: { Text(title) }
            .buttonStyle(.plain)
            .foregroundStyle(Ink.primary)
            .underline()
    }
}
