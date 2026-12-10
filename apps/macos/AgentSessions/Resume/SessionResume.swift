import AppKit

/// Resumes a saved session in its original CLI, in the terminal chosen in Settings.
@MainActor
enum SessionResume {
    /// The agent name shown in Resume affordances. `?? "CLI"` is the old switch's
    /// `default:` and is load-bearing, not cosmetic: droid and openclaw carry no label
    /// (they never resume), and any future label-less source lands here too.
    static func agentLabel(_ source: SessionSource) -> String {
        source.descriptor.resumeAgentLabel ?? "CLI"
    }

    /// Whether this *session* can be resumed.
    ///
    /// `descriptor.supportsResume` is a source-level PRE-gate and is strictly WEAKER than
    /// the per-session predicates below (Task 2 review I1): codex excludes side chats and
    /// VS Code sessions, claude excludes workflow subagents, antigravity requires a
    /// derivable conversation ID. The descriptor guard is prepended, never substituted —
    /// substituting it would sprout broken Resume affordances on exactly those subtypes.
    static func canResume(_ s: Session, antigravityCLISessionID: String? = nil) -> Bool {
        guard s.source.descriptor.supportsResume else { return false }
        switch s.source {
        case .codex:
            return canResumeCodexInCLI(s)
        case .claude:
            return !s.isClaudeWorkflowSubagent
        case .opencode, .hermes, .copilot, .cursor, .pi, .kimi, .grok, .fx:
            return s.source != .cursor || s.surface != .acp
        case .qwen:
            return QwenResumeEligibility.canResume(s)
        case .devin:
            // session.id is the `sessions.id` slug, which `--resume` accepts directly.
            return true
        case .antigravity:
            return (antigravityCLISessionID ?? AntigravitySessionIDHelper.deriveSessionID(from: s)) != nil
        case .droid, .openclaw, .cline, .deepseekHarness:
            // Old `default: return false`. Unreachable — the descriptor guard above already
            // refused both — but written out so a new source must declare its own
            // per-session rule instead of silently inheriting "never resumable".
            return false
        }
    }

    static func canResumeCodexInCLI(_ session: Session) -> Bool {
        !session.isSideChat && session.codexSurface != .vscode
    }

    static func workingDirectory(for session: Session) -> URL? {
        switch session.source {
        case .claude:
            return ClaudeSessionIDHelper.projectRoot(for: session)
        case .codex:
            if let wd = CodexResumeSettings.shared.effectiveWorkingDirectory(for: session), !wd.isEmpty {
                return URL(fileURLWithPath: wd)
            }
            return nil
        case .opencode:
            return OpenCodeSettings.shared.effectiveWorkingDirectory(for: session)
        case .hermes:
            return HermesSettings.shared.effectiveWorkingDirectory(for: session)
        case .copilot:
            return CopilotSettings.shared.effectiveWorkingDirectory(for: session)
        case .cursor:
            return CursorSettings.shared.effectiveWorkingDirectory(for: session)
        case .pi:
            return PiSettings.shared.effectiveWorkingDirectory(for: session)
        case .antigravity:
            return AntigravityCLISettings.shared.effectiveWorkingDirectory(for: session)
        default:
            guard let path = session.cwd, !path.isEmpty else { return nil }
            return URL(fileURLWithPath: path)
        }
    }

    static func resume(_ s: Session) {
        guard !s.isClaudeWorkflowSubagent else { return }
        guard s.source.descriptor.supportsResume else { return }
        guard s.surface != .acp else { return }
        // Captured at click time, not at report time. A Warp cold start
        // activates Warp and deactivates us, so by the time a failure comes back
        // (3s later, more if Gatekeeper is verifying) `NSApp.keyWindow` is nil
        // and the alert would go app-modal on top of Warp — or attach itself to
        // whatever unrelated window of ours happened to become key.
        let presentingWindow = NSApp.keyWindow ?? NSApp.mainWindow
        switch s.source {
        case .codex:
            Task { @MainActor in
                switch await CodexResumeCoordinator.shared.quickLaunchInTerminal(session: s) {
                case .launched:
                    break
                case .needsConfiguration(let message), .failure(let message):
                    reportResumeFailure(launched: false, error: message, source: s.source, in: presentingWindow)
                }
            }
        case .opencode:
            let settings = OpenCodeSettings.shared
            let sid = s.id
            let wd = settings.effectiveWorkingDirectory(for: s)
            let bin = settings.binaryPath.isEmpty ? nil : settings.binaryPath
            let input = OpenCodeResumeInput(sessionID: sid, workingDirectory: wd, binaryOverride: bin)
            Task { @MainActor in
                let launcher: OpenCodeTerminalLaunching = {
                    switch ResumePreferenceHelpers.resolveTerminalKind() {
                    case .iterm2:                  return OpenCodeITermLauncher()
                    case .warp:                    return OpenCodeWarpLauncher()
                    case .warpPreview:             return OpenCodeWarpPreviewLauncher()
                    case .ghostty:                 return OpenCodeGhosttyLauncher()
                    case .terminalApp, .unknown:   return OpenCodeTerminalLauncher()
                    }
                }()
                let coord = OpenCodeResumeCoordinator(env: OpenCodeCLIEnvironment(), builder: OpenCodeResumeCommandBuilder(), launcher: launcher)
                let result = await coord.resumeInTerminal(input: input, policy: settings.fallbackPolicy, dryRun: false)
                reportResumeFailure(launched: result.launched, error: result.error, source: s.source, in: presentingWindow)
            }
        case .hermes:
            let settings = HermesSettings.shared
            let sid = s.id
            let wd = workingDirectory(for: s)
            let bin = settings.binaryPath.isEmpty ? nil : settings.binaryPath
            let input = HermesResumeInput(sessionID: sid, workingDirectory: wd, binaryOverride: bin)
            Task { @MainActor in
                let launcher: HermesTerminalLaunching = {
                    switch ResumePreferenceHelpers.resolveTerminalKind() {
                    case .iterm2:                  return HermesITermLauncher()
                    case .warp:                    return HermesWarpLauncher()
                    case .warpPreview:             return HermesWarpPreviewLauncher()
                    case .ghostty:                 return HermesGhosttyLauncher()
                    case .terminalApp, .unknown:   return HermesTerminalLauncher()
                    }
                }()
                let coord = HermesResumeCoordinator(env: HermesCLIEnvironment(), builder: HermesResumeCommandBuilder(), launcher: launcher)
                let result = await coord.resumeInTerminal(input: input, policy: settings.fallbackPolicy, dryRun: false)
                reportResumeFailure(launched: result.launched, error: result.error, source: s.source, in: presentingWindow)
            }
        case .copilot:
            let settings = CopilotSettings.shared
            let sid = s.id
            let wd = settings.effectiveWorkingDirectory(for: s)
            let bin = settings.binaryPath.isEmpty ? nil : settings.binaryPath
            let input = CopilotResumeInput(sessionID: sid, workingDirectory: wd, binaryOverride: bin)
            Task { @MainActor in
                let launcher: CopilotTerminalLaunching = {
                    switch ResumePreferenceHelpers.resolveTerminalKind() {
                    case .iterm2:                  return CopilotITermLauncher()
                    case .warp:                    return CopilotWarpLauncher()
                    case .warpPreview:             return CopilotWarpPreviewLauncher()
                    case .ghostty:                 return CopilotGhosttyLauncher()
                    case .terminalApp, .unknown:   return CopilotTerminalLauncher()
                    }
                }()
                let coord = CopilotResumeCoordinator(env: CopilotCLIEnvironment(), builder: CopilotResumeCommandBuilder(), launcher: launcher)
                let result = await coord.resumeInTerminal(input: input, policy: settings.fallbackPolicy, dryRun: false)
                reportResumeFailure(launched: result.launched, error: result.error, source: s.source, in: presentingWindow)
            }
        case .cursor:
            let settings = CursorSettings.shared
            let sid = s.id
            let wd = settings.effectiveWorkingDirectory(for: s)
            let bin = settings.binaryPath.isEmpty ? nil : settings.binaryPath
            let input = CursorResumeInput(sessionID: sid, workingDirectory: wd, binaryOverride: bin)
            Task { @MainActor in
                let launcher: CursorTerminalLaunching = {
                    switch ResumePreferenceHelpers.resolveTerminalKind() {
                    case .iterm2:                  return CursorITermLauncher()
                    case .warp:                    return CursorWarpLauncher()
                    case .warpPreview:             return CursorWarpPreviewLauncher()
                    case .ghostty:                 return CursorGhosttyLauncher()
                    case .terminalApp, .unknown:   return CursorTerminalLauncher()
                    }
                }()
                let coord = CursorResumeCoordinator(env: CursorCLIEnvironment(), builder: CursorResumeCommandBuilder(), launcher: launcher)
                let result = await coord.resumeInTerminal(input: input, policy: settings.fallbackPolicy, dryRun: false)
                reportResumeFailure(launched: result.launched, error: result.error, source: s.source, in: presentingWindow)
            }
        case .pi:
            let settings = PiSettings.shared
            let sid = s.id
            let wd = settings.effectiveWorkingDirectory(for: s)
            let bin = settings.binaryPath.isEmpty ? nil : settings.binaryPath
            let sessionDirectory = settings.copyCommandPlan(sessionID: sid)?.sessionDirectory
            let input = PiResumeInput(sessionID: sid, workingDirectory: wd, binaryOverride: bin, sessionDirectory: sessionDirectory)
            Task { @MainActor in
                let launcher: PiTerminalLaunching = {
                    switch ResumePreferenceHelpers.resolveTerminalKind() {
                    case .iterm2:                  return PiITermLauncher()
                    case .warp:                    return PiWarpLauncher()
                    case .warpPreview:             return PiWarpPreviewLauncher()
                    case .ghostty:                 return PiGhosttyLauncher()
                    case .terminalApp, .unknown:   return PiTerminalLauncher()
                    }
                }()
                let coord = PiResumeCoordinator(env: PiCLIEnvironment(), builder: PiResumeCommandBuilder(), launcher: launcher)
                let result = await coord.resumeInTerminal(input: input, policy: settings.fallbackPolicy, dryRun: false)
                reportResumeFailure(launched: result.launched, error: result.error, source: s.source, in: presentingWindow)
            }
        case .kimi:
            let settings = KimiSettings.shared
            let sid = s.id
            let wd = workingDirectory(for: s)
            let bin = settings.binaryPath.isEmpty ? nil : settings.binaryPath
            let input = KimiResumeInput(sessionID: sid, workingDirectory: wd, binaryOverride: bin)
            Task { @MainActor in
                let launcher: KimiTerminalLaunching = {
                    switch ResumePreferenceHelpers.resolveTerminalKind() {
                    case .iterm2:                  return KimiITermLauncher()
                    case .warp:                    return KimiWarpLauncher()
                    case .warpPreview:             return KimiWarpPreviewLauncher()
                    case .ghostty:                 return KimiGhosttyLauncher()
                    case .terminalApp, .unknown:   return KimiTerminalLauncher()
                    }
                }()
                let coord = KimiResumeCoordinator(env: KimiCLIEnvironment(), builder: KimiResumeCommandBuilder(), launcher: launcher)
                let result = await coord.resumeInTerminal(input: input, dryRun: false)
                reportResumeFailure(launched: result.launched, error: result.error, source: s.source, in: presentingWindow)
            }
        case .grok:
            let settings = GrokSettings.shared
            let sid = s.id
            let wd = workingDirectory(for: s)
            let bin = settings.binaryPath.isEmpty ? nil : settings.binaryPath
            let input = GrokResumeInput(sessionID: sid, workingDirectory: wd, binaryOverride: bin)
            Task { @MainActor in
                let launcher: GrokTerminalLaunching = {
                    switch ResumePreferenceHelpers.resolveTerminalKind() {
                    case .iterm2:                  return GrokITermLauncher()
                    case .warp:                    return GrokWarpLauncher()
                    case .warpPreview:             return GrokWarpPreviewLauncher()
                    case .ghostty:                 return GrokGhosttyLauncher()
                    case .terminalApp, .unknown:   return GrokTerminalLauncher()
                    }
                }()
                let coord = GrokResumeCoordinator(env: GrokCLIEnvironment(), builder: GrokResumeCommandBuilder(), launcher: launcher)
                let result = await coord.resumeInTerminal(input: input, dryRun: false)
                reportResumeFailure(launched: result.launched, error: result.error, source: s.source, in: presentingWindow)
            }
        case .qwen:
            let storageContext = QwenResumeEligibility.configuredStorageContext()
            guard QwenResumeEligibility.canResume(s, storageContext: storageContext) else { return }
            let settings = QwenSettings.shared
            let input = QwenResumeInput(
                sessionID: s.id,
                workingDirectory: workingDirectory(for: s),
                binaryOverride: settings.binaryPath.isEmpty ? nil : settings.binaryPath,
                storageEnvironmentOverride: storageContext.environmentOverride
            )
            Task { @MainActor in
                let launcher: QwenTerminalLaunching = {
                    switch ResumePreferenceHelpers.resolveTerminalKind() {
                    case .iterm2:                return QwenITermLauncher()
                    case .warp:                  return QwenWarpLauncher()
                    case .warpPreview:           return QwenWarpPreviewLauncher()
                    case .ghostty:               return QwenGhosttyLauncher()
                    case .terminalApp, .unknown: return QwenTerminalLauncher()
                    }
                }()
                let coordinator = QwenResumeCoordinator(
                    environment: QwenCLIEnvironment(),
                    builder: QwenResumeCommandBuilder(),
                    launcher: launcher
                )
                let result = await coordinator.resumeInTerminal(input: input)
                reportResumeFailure(launched: result.launched, error: result.error,
                                    source: s.source, in: presentingWindow)
            }
        case .devin:
            let settings = DevinSettings.shared
            let sid = s.id
            let wd = workingDirectory(for: s)
            let bin = settings.binaryPath.isEmpty ? nil : settings.binaryPath
            let input = DevinResumeInput(sessionID: sid, workingDirectory: wd, binaryOverride: bin)
            Task { @MainActor in
                let launcher: DevinTerminalLaunching = {
                    switch ResumePreferenceHelpers.resolveTerminalKind() {
                    case .iterm2:                  return DevinITermLauncher()
                    case .warp:                    return DevinWarpLauncher()
                    case .warpPreview:             return DevinWarpPreviewLauncher()
                    case .ghostty:                 return DevinGhosttyLauncher()
                    case .terminalApp, .unknown:   return DevinTerminalLauncher()
                    }
                }()
                let coord = DevinResumeCoordinator(env: DevinCLIEnvironment(), builder: DevinResumeCommandBuilder(), launcher: launcher)
                let result = await coord.resumeInTerminal(input: input, dryRun: false)
                reportResumeFailure(launched: result.launched, error: result.error, source: s.source, in: presentingWindow)
            }
        case .fx:
            let settings = FxSettings.shared
            let input = FxResumeInput(
                sessionID: s.id,
                workingDirectory: workingDirectory(for: s),
                binaryOverride: settings.binaryPath.isEmpty ? nil : settings.binaryPath
            )
            Task { @MainActor in
                let launcher: FxTerminalLaunching = {
                    switch ResumePreferenceHelpers.resolveTerminalKind() {
                    case .iterm2:                return FxITermLauncher()
                    case .warp:                  return FxWarpLauncher()
                    case .warpPreview:           return FxWarpPreviewLauncher()
                    case .ghostty:               return FxGhosttyLauncher()
                    case .terminalApp, .unknown: return FxTerminalLauncher()
                    }
                }()
                let coord = FxResumeCoordinator(env: FxCLIEnvironment(), builder: FxResumeCommandBuilder(), launcher: launcher)
                let result = await coord.resumeInTerminal(input: input, dryRun: false)
                reportResumeFailure(launched: result.launched, error: result.error, source: s.source, in: presentingWindow)
            }
        case .antigravity:
            let settings = AntigravityCLISettings.shared
            let sid = AntigravitySessionIDHelper.deriveSessionID(from: s)
            let wd = settings.effectiveWorkingDirectory(for: s)
            let bin = settings.binaryOverride.isEmpty ? nil : settings.binaryOverride
            let input = AntigravityResumeInput(sessionID: sid, workingDirectory: wd, binaryOverride: bin)
            Task { @MainActor in
                let launcher: AntigravityTerminalLaunching = {
                    switch ResumePreferenceHelpers.resolveTerminalKind() {
                    case .iterm2:                  return AntigravityITermLauncher()
                    case .warp:                    return AntigravityWarpLauncher()
                    case .warpPreview:             return AntigravityWarpPreviewLauncher()
                    case .ghostty:                 return AntigravityGhosttyLauncher()
                    case .terminalApp, .unknown:   return AntigravityTerminalLauncher()
                    }
                }()
                let coord = AntigravityResumeCoordinator(env: AntigravityCLIEnvironment(), builder: AntigravityResumeCommandBuilder(), launcher: launcher)
                let result = await coord.resumeInTerminal(input: input, dryRun: false)
                reportResumeFailure(launched: result.launched, error: result.error, source: s.source, in: presentingWindow)
            }
        case .claude:
            let settings = ClaudeResumeSettings.shared
            let sid = ClaudeSessionIDHelper.deriveSessionID(from: s)
            let wd = ClaudeSessionIDHelper.projectRoot(for: s)
            let bin = settings.binaryPath.isEmpty ? nil : settings.binaryPath
            let input = ClaudeResumeInput(sessionID: sid, workingDirectory: wd, binaryOverride: bin)
            Task { @MainActor in
                let launcher: ClaudeTerminalLaunching = {
                    switch ResumePreferenceHelpers.resolveTerminalKind() {
                    case .iterm2:                  return ClaudeITermLauncher()
                    case .warp:                    return ClaudeWarpLauncher()
                    case .warpPreview:             return ClaudeWarpPreviewLauncher()
                    case .ghostty:                 return ClaudeGhosttyLauncher()
                    case .terminalApp, .unknown:   return ClaudeTerminalLauncher()
                    }
                }()
                let coord = ClaudeResumeCoordinator(env: ClaudeCLIEnvironment(), builder: ClaudeResumeCommandBuilder(), launcher: launcher)
                let result = await coord.resumeInTerminal(input: input, policy: settings.fallbackPolicy, dryRun: false)
                reportResumeFailure(launched: result.launched, error: result.error, source: s.source, in: presentingWindow)
            }
        case .droid, .openclaw, .cline, .deepseekHarness:
            // Old `default: return` (SPEC §6.C). Neither has a resume path, and the
            // `supportsResume` guard above already returned — but the arm is written out so
            // a new source fails to compile here instead of quietly doing nothing
            // behind a Resume menu item that its own descriptor said it supports.
            return
        }
    }

    /// Every resume coordinator returns a result carrying a user-facing error
    /// string, and every call site used to discard it — so a CLI that could not
    /// be found, a Warp that refused the launch, or a session with no working
    /// directory all produced the same thing on screen: nothing at all. Removing
    /// the launch-failure retry made that worse, since users previously got at
    /// least *a* terminal.
    private static func reportResumeFailure(launched: Bool, error: String?, source: SessionSource, in window: NSWindow?) {
        guard !launched else { return }
        ActionAlert.present(error ?? "\(agentLabel(source)) could not resume this session.", in: window)
    }
}

@MainActor
enum ActionAlert {
    /// `preferredWindow` is the window the action started from. Attaching the
    /// sheet there keeps a late failure tied to its origin, and lets it wait
    /// politely if the user has since switched apps, rather than throwing an
    /// app-modal panel over whatever they are now looking at.
    static func present(_ message: String, in preferredWindow: NSWindow? = nil) {
        let alert = NSAlert()
        alert.messageText = message
        if let window = preferredWindow ?? NSApp.keyWindow, window.isVisible {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }
}
