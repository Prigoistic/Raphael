import SwiftUI
import AppKit

struct SettingsIconTile: View {
    let systemName: String
    let color: Color
    var size: CGFloat = 20

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(color.gradient)
            .overlay {
                Image(systemName: systemName)
                    .font(.system(size: size * 0.55, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .environment(\.colorScheme, .light)
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct SettingsPath: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.callout.monospaced())
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
            .textSelection(.enabled)
    }
}

struct SettingsErrorText: View {
    let text: LocalizedStringResource

    var body: some View {
        Label { Text(text) } icon: { Image(systemName: "exclamationmark.triangle.fill") }
            .font(.callout)
            .foregroundStyle(.red)
    }
}

struct AgentDisabledNotice: View {
    let isEnabled: Bool

    var body: some View {
        if !isEnabled {
            Section {
                Label {
                    Text("This agent is disabled in General → Active CLI agents.")
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
        }
    }
}

struct AgentAvailabilityRow: View {
    let source: SessionSource

    var body: some View {
        let status = AgentEnablement.availabilityStatus(for: source)
        LabeledContent("Status") {
            Label {
                Text(status.statusText)
            } icon: {
                Image(systemName: status.isAvailable ? "checkmark.circle.fill" : "xmark.circle")
                    .foregroundStyle(status.isAvailable ? Color.green : Color.secondary)
            }
        }
    }
}

struct SettingsFolderField: View {
    let title: LocalizedStringResource
    @Binding var path: String
    let prompt: String
    var isValid: Bool = true
    var invalidMessage: LocalizedStringResource = "Choose an existing folder."
    let onChoose: () -> Void

    var body: some View {
        LabeledContent {
            HStack(spacing: 8) {
                TextField(String(localized: title), text: $path, prompt: Text(verbatim: prompt))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                Button("Choose…", action: onChoose)
            }
            .frame(maxWidth: 300)
        } label: {
            Text(title)
            if !isValid {
                Text(invalidMessage).foregroundStyle(.red)
            }
        }
    }
}

/// The command-line binary section every agent pane shares: auto-detected or a custom path.
struct AgentToolSection: View {
    struct Update {
        let title: LocalizedStringResource
        let isBusy: Bool
        let action: () -> Void
    }

    let name: String
    let isCustom: Bool
    @Binding var customPath: String
    let placeholder: String
    let version: String?
    let resolvedPath: String?
    let isMissing: Bool
    let installHint: LocalizedStringResource
    var customPathError: LocalizedStringResource? = nil
    var update: Update? = nil
    var footer: LocalizedStringResource? = nil
    let onAuto: () -> Void
    let onChoose: () -> Void
    let onCheckVersion: () -> Void
    var onClear: (() -> Void)? = nil

    var body: some View {
        Section {
            Picker("Binary Source", selection: Binding(
                get: { isCustom },
                set: { $0 ? onChoose() : onAuto() }
            )) {
                Text("Auto").tag(false)
                Text("Custom").tag(true)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            if isCustom { customRows } else { detectedRows }
        } header: {
            Text(verbatim: name)
        } footer: {
            if let footer { Text(footer) }
        }
    }

    @ViewBuilder
    private var detectedRows: some View {
        LabeledContent {
            Text(verbatim: version ?? "unknown").monospaced()
        } label: {
            Text("Detected")
            if let resolvedPath {
                Text(verbatim: resolvedPath).truncationMode(.middle)
            }
        }
        if isMissing {
            Label {
                Text("\(name) not found")
                Text(installHint)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
        }
        HStack(spacing: 8) {
            Spacer()
            Button("Check Version", action: onCheckVersion)
            if let update {
                Button(update.title, action: update.action).disabled(update.isBusy)
            }
            Button("Copy Path") {
                guard let resolvedPath else { return }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(resolvedPath, forType: .string)
            }
            .disabled(resolvedPath == nil)
            Button("Reveal") {
                guard let resolvedPath else { return }
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: resolvedPath)])
            }
            .disabled(resolvedPath == nil)
        }
    }

    @ViewBuilder
    private var customRows: some View {
        LabeledContent {
            HStack(spacing: 8) {
                TextField("Path", text: $customPath, prompt: Text(verbatim: placeholder))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                Button("Choose…", action: onChoose)
                if let onClear {
                    Button("Clear", action: onClear)
                }
            }
            .frame(maxWidth: 320)
        } label: {
            Text("Path")
            if let customPathError {
                Text(customPathError).foregroundStyle(.red)
            }
        }
    }
}

struct SettingsAboutHeader: View {
    let version: String?

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            RaphaelWordmark(ink: Surface.ink).frame(height: 48)
            if let version {
                Text("Version \(version)")
                    .font(RaphaelType.font(14, .italic))
                    .foregroundStyle(Surface.inkSoft)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}
