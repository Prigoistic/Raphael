import SwiftUI
import CoreServices

extension PreferencesView {

    var generalTab: some View {
        Form {
            Section("Appearance") {
                Picker("Theme", selection: Binding(
                    get: { indexer.appAppearance },
                    set: { indexer.setAppearance($0) }
                )) {
                    ForEach(AppAppearance.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
            }

            Section {
                Picker("Terminal App", selection: Binding(
                    get: {
                        let kind = ResumePreferenceHelpers.resolveTerminalKind()
                        if detectedTerminals.contains(where: { $0.kind == kind }) {
                            return kind
                        }
                        return detectedTerminals.first?.kind ?? .terminalApp
                    },
                    set: { kind in
                        ResumePreferenceHelpers.setTerminalKind(kind)
                        let preferITerm = (kind == .iterm2)
                        let codexMode: CodexLaunchMode
                        switch kind {
                        case .iterm2:      codexMode = .iterm
                        case .warp:        codexMode = .warp
                        case .warpPreview: codexMode = .warpPreview
                        case .ghostty:     codexMode = .ghostty
                        default:           codexMode = .terminal
                        }
                        resumeSettings.setLaunchMode(codexMode)
                        claudeSettings.setPreferITerm(preferITerm)
                        opencodeSettings.setPreferITerm(preferITerm)
                        copilotSettings.setPreferITerm(preferITerm)
                        antigravitySettings.setPreferITerm(preferITerm)
                        cursorSettings.setPreferITerm(preferITerm)
                        piSettings.setPreferITerm(preferITerm)
                    }
                )) {
                    ForEach(detectedTerminals) { terminal in
                        Text(terminal.displayName).tag(terminal.kind)
                    }
                }
            } header: {
                Text("Resume")
            } footer: {
                Text("Used by Resume for every CLI agent.")
            }

            Section {
                let enabledCount = SessionSource.allCases.filter { agentEnablementBinding(for: $0).wrappedValue }.count
                ForEach(SessionSourceRegistry.ordered, id: \.descriptor.source) { adapter in
                    agentEnableToggle(title: adapter.descriptor.shortLabel,
                                      source: adapter.descriptor.source,
                                      isOn: agentEnablementBinding(for: adapter.descriptor.source),
                                      enabledCount: enabledCount)
                }
            } header: {
                Text("Active CLI agents")
            } footer: {
                Text("Disabled agents are hidden across the app and background work is paused.")
            }
        }
        .onAppear {
            if detectedTerminals.isEmpty {
                Task.detached {
                    let terminals = detectInstalledTerminals()
                    await MainActor.run {
                        detectedTerminals = terminals
                    }
                }
            }
        }
    }

    var agentCockpitTab: some View {
        Form {
            Section {
                Toggle("Detect running agents", isOn: $codexActiveSessionsEnabled)
            } footer: {
                Text("Reads local agent processes and presence files. Remote sessions without local records do not appear.")
            }

            Section {
                Picker("Show activity in", selection: $quotaMeterPlacementRaw) {
                    ForEach(QuotaMeterPlacement.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                Toggle("Reduce transparency", isOn: $cockpitReduceTransparency)
            } footer: {
                Text("The notch opens quick local search: hover to preview, click to type. The desktop panel shows running agents.")
            }

            Section {
                SettingsFolderField(title: "Presence folder",
                                    path: $codexActiveRegistryRootOverride,
                                    prompt: String(localized: "Default"),
                                    onChoose: pickCodexActiveRegistryFolder)
                    .onSubmit { validateCodexActiveRegistryRootOverride() }
            } footer: {
                Text("Leave blank for the default. Memory and project folders are managed in Search → Sources.")
            }
        }
    }

    var advancedTab: some View {
        Form {
            Section("Saved Sessions") {
                Toggle("Save also keeps locally", isOn: $starPinsSessions)
                    .help("When enabled, saving a session also archives its source files into Raphael storage so it cannot disappear when the upstream CLI prunes history.")
                Picker("Stop syncing after inactivity", selection: $stopSyncAfterInactivityMinutes) {
                    Text("10 min").tag(10)
                    Text("30 min").tag(30)
                    Text("60 min").tag(60)
                }
                .help("After a saved session stops changing upstream for this long, Raphael stops syncing the local copy. If it changes later, syncing resumes.")
                Toggle("Remove from Saved deletes local copy", isOn: $unstarRemovesArchive)
                    .help("When enabled, removing a session from Saved also deletes the local archive copy. By default, removing from Saved is non-destructive.")
            }

            Section {
                Toggle("Index full tool I/O for recent sessions", isOn: Binding(
                    get: { UserDefaults.standard.bool(forKey: PreferencesKey.Advanced.enableRecentToolIOIndex) },
                    set: { UserDefaults.standard.set($0, forKey: PreferencesKey.Advanced.enableRecentToolIOIndex) }
                ))
                .help("Build a token-based index over tool inputs and outputs for sessions from the last 90 days. Improves Instant search but may increase disk usage and indexing time. Older indexed tool I/O is retained up to 25 MB.")
                Toggle("Include large tool outputs in global search", isOn: Binding(
                    get: { UserDefaults.standard.bool(forKey: PreferencesKey.Advanced.enableDeepToolOutputSearch) },
                    set: { UserDefaults.standard.set($0, forKey: PreferencesKey.Advanced.enableDeepToolOutputSearch) }
                ))
                .help("When enabled, global search continues scanning large tool outputs in the background after showing indexed results. This can be noticeably slower on large histories.")
            } header: {
                Text("Search")
            } footer: {
                Text("Finds more matches inside large tool outputs. Leave off to keep search responsive.")
            }

            Section {
                Toggle("Hide Dock icon", isOn: Binding(
                    get: { UserDefaults.standard.object(forKey: PreferencesKey.Advanced.hideDockIcon) as? Bool ?? false },
                    set: { DockIconPreferenceController.setDockIconHidden($0) }
                ))
            } footer: {
                Text("The notch or a pinned activity panel keeps Raphael reachable. Without either, the panel moves to the notch.")
            }

            Section {
                Toggle("Allow restoring archived Claude sessions", isOn: Binding(
                    get: { UserDefaults.standard.bool(forKey: PreferencesKey.Advanced.allowClaudeArchiveRestore) },
                    set: { UserDefaults.standard.set($0, forKey: PreferencesKey.Advanced.allowClaudeArchiveRestore) }
                ))
                .help("Raphael is otherwise read-only. Enabling this lets it modify Claude Desktop's session metadata to un-archive a session. Best done while Claude Desktop is quit, since Claude may overwrite the change. Your transcripts are never altered.")
            } header: {
                Text("Claude Archived Sessions")
            } footer: {
                Text("Off by default. Raphael only writes to Claude's files when this is enabled.")
            }

            Section {
                LabeledContent("Core index") {
                    Button("Rebuild Core Index…") { showCoreIndexRebuildConfirm = true }
                        .help("Clear and rebuild the core sessions index. Use only when indexing appears corrupted.")
                }
                LabeledContent("All settings") {
                    Button("Reset to Defaults…") { showingResetConfirm = true }
                }
            } header: {
                Text("Repair")
            } footer: {
                Text("Rebuilding is CPU-intensive. Use it only when the index appears corrupted.")
            }
        }
    }

    var unifiedTab: some View {
        Form {
            Section("Sessions") {
                Picker("Modified Date", selection: $modifiedDisplay) {
                    ForEach(SessionIndexer.ModifiedDisplay.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: modifiedDisplay) { _, newValue in
                    indexer.setModifiedDisplay(newValue)
                }
            }

            Section {
                Picker("Agent Accents", selection: Binding(
                    get: { stripMonochromeGlobal ? 1 : 0 },
                    set: { stripMonochromeGlobal = ($0 == 1) }
                )) {
                    Text("Color").tag(0)
                    Text("Monochrome").tag(1)
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Appearance")
            } footer: {
                Text("Affects usage strips, source labels, and Agent column colors in Sessions.")
            }

            Section("Session View") {
                Picker("Auto-scroll in Session View", selection: Binding(
                    get: { UserDefaults.standard.string(forKey: PreferencesKey.Unified.sessionViewAutoScrollTarget) ?? SessionViewAutoScrollTarget.lastUserPrompt.rawValue },
                    set: { UserDefaults.standard.set($0, forKey: PreferencesKey.Unified.sessionViewAutoScrollTarget) }
                )) {
                    ForEach(SessionViewAutoScrollTarget.allCases) { option in
                        Text(option.title).tag(option.rawValue)
                    }
                }
                .help("When opening a session without a search query, choose which prompt to jump to in Session view")
                Toggle("Show inline image thumbnails in Session view", isOn: $inlineSessionImageThumbnailsEnabled)
                    .help("Thumbnails load after scrolling stops to reduce CPU and I/O during fast scroll.")
            }

            Section("Columns") {
                Toggle("Session titles", isOn: $columnVisibility.showTitleColumn)
                Toggle("Project names", isOn: $columnVisibility.showProjectColumn)
                Toggle("Source column", isOn: Binding(
                    get: { UserDefaults.standard.bool(forKey: PreferencesKey.Unified.showSourceColumn) },
                    set: { UserDefaults.standard.set($0, forKey: PreferencesKey.Unified.showSourceColumn) }
                ))
                Toggle("Message counts", isOn: $columnVisibility.showMsgsColumn)
                Toggle("Modified date", isOn: $columnVisibility.showModifiedColumn)
                Toggle("Size column", isOn: Binding(
                    get: { UserDefaults.standard.object(forKey: PreferencesKey.Unified.showSizeColumn) as? Bool ?? true },
                    set: { UserDefaults.standard.set($0, forKey: PreferencesKey.Unified.showSizeColumn) }
                ))
                Toggle("Save", isOn: Binding(
                    get: { UserDefaults.standard.object(forKey: PreferencesKey.Unified.showStarColumn) as? Bool ?? true },
                    set: { UserDefaults.standard.set($0, forKey: PreferencesKey.Unified.showStarColumn) }
                ))
                .help("Show or hide the Save button. Saved sessions can be kept locally to prevent upstream pruning from removing them.")
            }

            Section("Filters") {
                Toggle("Hide 0-message sessions", isOn: $hideZeroMessageSessionsPref)
                    .onChange(of: hideZeroMessageSessionsPref) { _, _ in indexer.recomputeNow() }
                Toggle("Hide 1–2 message sessions", isOn: $hideLowMessageSessionsPref)
                    .onChange(of: hideLowMessageSessionsPref) { _, _ in indexer.recomputeNow() }
                Toggle("Hide housekeeping-only sessions", isOn: Binding(
                    get: { !showHousekeepingSessions },
                    set: { showHousekeepingSessions = !$0 }
                ))
                .onChange(of: showHousekeepingSessions) { _, _ in indexer.recomputeNow() }
                .help("Exclude sessions that contain no assistant output and no meaningful prompt content (for example Codex rollouts that only captured preamble, or Claude local-command-only transcripts)")
                Toggle("Hide sessions without tool calls (strict)", isOn: Binding(
                    get: { UserDefaults.standard.bool(forKey: PreferencesKey.Unified.hasCommandsOnly) },
                    set: { UserDefaults.standard.set($0, forKey: PreferencesKey.Unified.hasCommandsOnly) }
                ))
                .help("Exclude sessions that contain no recorded tool/command calls. Strict: Claude and Antigravity are excluded unless tool calls are present in the parsed transcript.")
                Toggle("Skip preambles when parsing (Codex + Claude)", isOn: Binding(
                    get: {
                        let defaults = UserDefaults.standard
                        return defaults.object(forKey: PreferencesKey.Unified.skipAgentsPreamble) == nil || defaults.bool(forKey: PreferencesKey.Unified.skipAgentsPreamble)
                    },
                    set: { UserDefaults.standard.set($0, forKey: PreferencesKey.Unified.skipAgentsPreamble); indexer.recomputeNow() }
                ))
                .help("Ignore Codex Agents.md instructions and Claude local-command caveats when deriving titles and jumping to the first prompt (content remains visible)")
            }

            Section("Rich Transcript") {
                Toggle("Enable review cards for Codex internal review JSON", isOn: $transcriptEnableReviewCards)
                Toggle("Enable file-link click targets in transcript", isOn: $transcriptEnableLinkification)
                    .help("Turn file path references like Foo.swift:56 into clickable links that open in your editor.")
                Toggle("Show line numbers for code and diff blocks", isOn: $transcriptEnableCodeDiffLineNumbers)
                Picker("Preferred Editor", selection: Binding(
                    get: { IDEOpener.Target(rawValue: transcriptPreferredIDETargetRaw) ?? .systemDefault },
                    set: { transcriptPreferredIDETargetRaw = $0.rawValue }
                )) {
                    Text("System Default").tag(IDEOpener.Target.systemDefault)
                    Text("Cursor").tag(IDEOpener.Target.cursor)
                    Text("VS Code").tag(IDEOpener.Target.vscode)
                }
                TextField("Editor CLI Override", text: $transcriptIDEBinaryOverridePath, prompt: Text("Optional binary path"))
                    .help("Optional override for the Cursor or VS Code CLI binary used for line-targeted opens.")
            }
        }
    }

}

private extension PreferencesView {
    /// THE one place this pane names the `…AgentEnabled` `@AppStorage` properties.
    /// Exhaustive on purpose: a new source must say which preference its row reads
    /// instead of falling through a `default:` onto somebody else's toggle.
    func agentEnablementBinding(for source: SessionSource) -> Binding<Bool> {
        switch source {
        case .codex:       return $codexAgentEnabled
        case .claude:      return $claudeAgentEnabled
        case .antigravity: return $antigravityAgentEnabled
        case .opencode:    return $openCodeAgentEnabled
        case .hermes:      return $hermesAgentEnabled
        case .copilot:     return $copilotAgentEnabled
        case .droid:       return $droidAgentEnabled
        case .openclaw:    return $openClawAgentEnabled
        case .cursor:      return $cursorAgentEnabled
        case .pi:          return $piAgentEnabled
        case .kimi:        return $kimiAgentEnabled
        case .grok:        return $grokAgentEnabled
        case .qwen:        return $qwenAgentEnabled
        case .devin:       return $devinAgentEnabled
        case .fx:          return $fxAgentEnabled
        case .cline:       return $clineAgentEnabled
        case .deepseekHarness: return $deepSeekHarnessAgentEnabled
        }
    }

    func agentEnableToggle(title: String, source: SessionSource, isOn: Binding<Bool>, enabledCount: Int) -> some View {
        let availability = AgentEnablement.availabilityStatus(for: source)
        let isCurrentlyOn = isOn.wrappedValue
        let canDisable = !(enabledCount == 1 && isCurrentlyOn)
        let canEnable = availability.isAvailable || isCurrentlyOn

        return Toggle(isOn: Binding(
            get: { isOn.wrappedValue },
            set: { newValue in
                _ = AgentEnablement.setEnabled(source, enabled: newValue)
            }
        )) {
            Label {
                Text(verbatim: title)
                Text(availability.statusText)
            } icon: {
                let tab = PreferencesTab(source: source)
                SettingsIconTile(systemName: tab.iconName, color: tab.tileColor)
            }
        }
        .disabled(!(canDisable && canEnable))
    }
}

// MARK: - Terminal detection helpers

struct DetectedTerminal: Identifiable {
    let kind: TerminalKind
    var id: String { kind.rawValue }
    var displayName: String { kind.displayName }
}

private func detectInstalledTerminals() -> [DetectedTerminal] {
    let candidates: [TerminalKind] = [.terminalApp, .iterm2, .warp, .warpPreview, .ghostty]
    return candidates.filter { kind in
        guard let bundle = kind.bundleIdentifier else { return false }
        return isTerminalInstalled(bundleId: bundle)
    }.map { DetectedTerminal(kind: $0) }
}

private func isTerminalInstalled(bundleId: String) -> Bool {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
    process.arguments = ["kMDItemCFBundleIdentifier == '\(bundleId)'"]
    let pipe = Pipe()
    process.standardOutput = pipe
    try? process.run()
    process.waitForExit()
    let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    return !output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
}
