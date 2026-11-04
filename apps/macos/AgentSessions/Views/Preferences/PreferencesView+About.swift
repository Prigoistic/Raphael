import SwiftUI
import AppKit

extension PreferencesView {

    var aboutTab: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("About")
                .font(.title2)
                .fontWeight(.semibold)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    if let appIcon = NSImage(named: NSImage.applicationIconName) {
                        Image(nsImage: appIcon)
                            .resizable()
                            .frame(width: 16, height: 16)
                            .cornerRadius(3)
                    }
                    Text("Raphael")
                        .font(.headline)
                        .fontWeight(.semibold)
                }
                Divider()
            }
            VStack(alignment: .leading, spacing: 12) {
                labeledRow("Version:") {
                    if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                        Text(version)
                            .font(.system(.body, design: .monospaced))
                    } else {
                        Text("Unknown")
                            .foregroundStyle(.secondary)
                    }
                }

                labeledRow("Security & Privacy:") {
                    Button("Security & Privacy") {
                        UpdateCheckModel.shared.openURL("https://github.com/Prigoistic/Raphael/blob/main/SECURITY.md")
                    }
                    .buttonStyle(.link)
                }

                labeledRow("License:") {
                    Button("MIT License") {
                        UpdateCheckModel.shared.openURL("https://github.com/Prigoistic/Raphael/blob/main/LICENSE")
                    }
                    .buttonStyle(.link)
                }

                labeledRow("GitHub:") {
                    Button("github.com/Prigoistic/Raphael") {
                        UpdateCheckModel.shared.openURL("https://github.com/Prigoistic/Raphael")
                    }
                    .buttonStyle(.link)
                }

                labeledRow("Built on:") {
                    Button("Agent Sessions by Alexander Malakhov") {
                        UpdateCheckModel.shared.openURL("https://github.com/jazzyalex/agent-sessions")
                    }
                    .buttonStyle(.link)
                }
            }

            sectionHeader("Updates")
            VStack(alignment: .leading, spacing: 12) {
                if updaterController.hasGentleReminder {
                    PreferenceCallout(
                        iconName: "exclamationmark.circle.fill",
                        tint: .blue,
                        backgroundColor: Color.blue.opacity(0.12)
                    ) {
                        Text("An update is available")
                            .font(.subheadline)
                            .foregroundStyle(.blue)
                    }
                }

                HStack(spacing: 12) {
                    Toggle("Auto-Update", isOn: Binding(
                        get: { updaterController.autoUpdateEnabled },
                        set: { updaterController.autoUpdateEnabled = $0 }
                    ))
                    .toggleStyle(.checkbox)
                    .help("Automatically download and install app updates")
                    .disabled(updaterController.updater == nil)

                    Button("Check for Updates...") {
                        updaterController.checkForUpdates(nil)
                    }
                    .buttonStyle(.bordered)
                    .help("Check for new versions and install updates")
                }
            }

            sectionHeader("Local diagnostics")
            VStack(alignment: .leading, spacing: LayoutTokens.md) {
                Text("Crash reports stay on this Mac. Export a report to review it before sharing anything.")
                    .font(.caption).foregroundStyle(.secondary)
                labeledRow("Pending reports:") { Text("\(crashPendingCount)").monospacedDigit() }
                HStack(spacing: LayoutTokens.md) {
                    Button("Export Report") { exportLatestCrashReport() }
                        .disabled(crashPendingCount == 0)
                    Button("Raphael issue tracker") {
                        UpdateCheckModel.shared.openURL("https://github.com/Prigoistic/Raphael/issues")
                    }
                    Button("Clear Pending") { showCrashClearConfirm = true }
                        .disabled(crashPendingCount == 0)
                }.buttonStyle(.bordered)
            }

            Spacer()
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

}
