import AppKit
import SwiftUI

/// The AI client a user wants to author components with.
enum ComponentAIClient: String, CaseIterable, Identifiable {
    case claudeCode
    case codex
    case claudeDesktop
    case cursor
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .claudeCode: "Claude Code"
        case .codex: "Codex"
        case .claudeDesktop: "Claude Desktop"
        case .cursor: "Cursor"
        case .other: "Other AI"
        }
    }

    static let serverName = "running-overlay"

    /// The one-time connection instruction for MCP-capable clients, or nil
    /// when the client has no MCP and uses the copy/paste flow instead.
    func connectCommand(executablePath: String) -> String? {
        let quoted = "\"\(executablePath)\""
        switch self {
        case .claudeCode:
            return "claude mcp add \(Self.serverName) -- \(quoted) --mcp"
        case .codex:
            return "codex mcp add \(Self.serverName) -- \(quoted) --mcp"
        case .claudeDesktop, .cursor:
            let config: [String: Any] = [
                "mcpServers": [Self.serverName: ["command": executablePath, "args": ["--mcp"]]]
            ]
            let data = (try? JSONSerialization.data(
                withJSONObject: config,
                options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            )) ?? Data()
            return String(decoding: data, as: UTF8.self)
        case .other:
            return nil
        }
    }

    var connectHint: String {
        switch self {
        case .claudeCode, .codex:
            "Register once in Terminal — you do not need to keep a server running manually; \(label) launches it automatically:"
        case .claudeDesktop:
            "In Claude Desktop, open Settings › Developer › Edit Config, add this entry to claude_desktop_config.json, then restart Claude Desktop:"
        case .cursor:
            "In Cursor, open Settings › Tools & MCP › New MCP Server (or ~/.cursor/mcp.json), paste this entry, and save:"
        case .other:
            "Copy the authoring prompt, paste it into your AI chat together with your idea, then paste the component JSON it returns back here."
        }
    }

    static let verifyPrompt = "Call list_examples on running-overlay and tell me which component examples are available."

    struct StarterPrompt: Identifiable, Equatable {
        var id: String
        var title: String
        var subtitle: String
        var prompt: String
    }

    static let starterPrompts: [StarterPrompt] = [
        StarterPrompt(
            id: "hr-ring",
            title: "Heart-Rate Ring",
            subtitle: "BPM + zone arc + trend",
            prompt: examplePrompt
        ),
        StarterPrompt(
            id: "interval-pace",
            title: "Interval Pace Pill",
            subtitle: "Rep badge + live pace",
            prompt: """
            Use the running-overlay tools to build a compact dark glass interval banner: \
            show the current interval phase and rep counter on the left, live pace formatted \
            with metric("pace") in the center, and remaining interval time on the right. \
            Preview it at 150 s (work) and 320 s (rest), refine alignment, then save it as \
            a draft named interval-pace-pill.
            """
        ),
        StarterPrompt(
            id: "elevation-card",
            title: "Climb & Grade Card",
            subtitle: "Elevation + grade + gain",
            prompt: """
            Use the running-overlay tools to design a trail-running telemetry card showing \
            elevation gain, current altitude and live grade with a crisp SF Symbol icon and \
            customizable accent color. Preview it on the sample workout, refine typography, \
            then save it as a draft named climb-grade-card.
            """
        )
    ]

    static let examplePrompt = """
    Use the running-overlay tools to design a compact heart-rate card: a large BPM value, \
    a ring colored by heart-rate zone and a 60-second trend line. Preview it on the sample \
    workout, refine it, then save it as a draft named hr-ring.
    """

    /// The self-contained prompt for chat apps without MCP: procedure, guide
    /// and full specification, so the model needs no repository access.
    static func authoringPrompt() -> String {
        let sections: [(String, ComponentAuthoringGuide.Topic)] = [
            ("Authoring workflow", .workflow),
            ("Authoring guide", .guide),
            ("Specification", .spec)
        ]
        var text = """
        You are designing an overlay component for Running Overlay Studio, a macOS app that \
        draws sports data over running videos. Components are declarative JSON documents in \
        the ros.component/0.1 format described below. Reply with one complete component JSON \
        document in a single code block. Use your own id prefix (not "studio."), a semantic \
        version and an explicit license. You cannot run the validator here, so follow the \
        specification exactly.

        My request:
        [Describe the overlay you want here]
        """
        for (title, topic) in sections {
            guard let body = ComponentAuthoringGuide.text(for: topic) else { continue }
            text += "\n\n---\n\n# \(title)\n\n\(body)"
        }
        return text
    }
}

/// Interactive MCP status console and step-by-step onboarding sheet for
/// AI-assisted component authoring.
struct ComponentAIGuideSheet: View {
    @EnvironmentObject private var drafts: ComponentDraftLibrary
    @Environment(\.dismiss) private var dismiss
    @AppStorage("componentAIClient") private var clientRawValue = ComponentAIClient.claudeCode.rawValue
    @State private var selectedStarterID = ComponentAIClient.starterPrompts[0].id
    @State private var copiedKey: String?
    @State private var pasteMessage: (text: String, isError: Bool)?
    @State private var selfTestResult: ComponentAuthoringMCPServer.SelfTestResult?

    private var client: ComponentAIClient {
        ComponentAIClient(rawValue: clientRawValue) ?? .claudeCode
    }

    private var selectedStarter: ComponentAIClient.StarterPrompt {
        ComponentAIClient.starterPrompts.first { $0.id == selectedStarterID }
            ?? ComponentAIClient.starterPrompts[0]
    }

    private var executablePath: String {
        Bundle.main.executablePath ?? "/Applications/Running Overlay Studio.app/Contents/MacOS/RunningOverlay"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection
                .padding(.horizontal, EditorTheme.space5)
                .padding(.top, EditorTheme.space5)
                .padding(.bottom, EditorTheme.space3)

            Divider().overlay(EditorTheme.borderSubtle)

            ScrollView {
                VStack(alignment: .leading, spacing: EditorTheme.space4) {
                    liveStatusCard
                    liveSyncCard
                    clientGuideSection
                    workflowStrip
                }
                .padding(.horizontal, EditorTheme.space5)
                .padding(.vertical, EditorTheme.space4)
            }

            Divider().overlay(EditorTheme.borderSubtle)

            footerSection
                .padding(.horizontal, EditorTheme.space5)
                .padding(.vertical, EditorTheme.space3)
        }
        .frame(width: 600, height: 660)
        .background(EditorTheme.panelBackground)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: EditorTheme.space3) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(EditorTheme.accentBlueSoft)
                    .frame(width: 36, height: 36)
                Image(systemName: "sparkles")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(EditorTheme.accentBlue)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("AI Component Studio (MCP)")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(EditorTheme.textPrimary)
                Text("Connect an AI client once to design, preview, and live-reload custom overlays on your canvas.")
                    .font(EditorTheme.captionFont)
                    .foregroundStyle(EditorTheme.textMuted)
            }
            Spacer()
        }
    }

    // MARK: - Live Status & Self-Test

    private var liveStatusCard: some View {
        let state = drafts.mcpConnectionState
        let dotColor: Color
        let statusTitle: String
        let statusDetail: String
        switch state {
        case .connected(let clientName, let lastAction):
            dotColor = EditorTheme.successGreen
            statusTitle = "Connected to \(clientName)"
            statusDetail = "Last action: \(lastAction)"
        case .recentlyActive(let clientName, let lastAction, let updatedAt):
            dotColor = EditorTheme.accentBlue
            statusTitle = "Recently active · \(clientName)"
            statusDetail = "\(lastAction) · \(updatedAt.formatted(.relative(presentation: .named)))"
        case .ready:
            dotColor = EditorTheme.textMuted
            statusTitle = "Waiting for an AI client"
            statusDetail = "Built-in MCP server is ready. Register once below; your AI client starts it automatically."
        }

        let skiaReady = ComponentAuthoringMCPServer.isSkiaPreviewAvailable

        return VStack(alignment: .leading, spacing: EditorTheme.space2) {
            HStack(spacing: EditorTheme.space2) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 9, height: 9)
                VStack(alignment: .leading, spacing: 2) {
                    Text(statusTitle)
                        .font(EditorTheme.bodyStrongFont)
                        .foregroundStyle(EditorTheme.textPrimary)
                    Text(statusDetail)
                        .font(EditorTheme.captionFont)
                        .foregroundStyle(EditorTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button {
                    selfTestResult = ComponentAuthoringMCPServer.runSelfTest()
                } label: {
                    Label("Test MCP", systemImage: "checkmark.seal")
                        .font(EditorTheme.captionFont)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Run a built-in JSON-RPC handshake, validation, and PNG preview smoke test")
            }

            HStack(spacing: EditorTheme.space2) {
                statusPill(
                    icon: skiaReady ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                    color: skiaReady ? EditorTheme.successGreen : EditorTheme.warningYellow,
                    text: skiaReady ? "Skia PNG Preview Ready" : "No Skia Preview (validation & drafts only)"
                )
                statusPill(
                    icon: "doc.on.doc",
                    color: EditorTheme.textSecondary,
                    text: drafts.drafts.count == 1 ? "1 Draft" : "\(drafts.drafts.count) Drafts"
                )
                statusPill(
                    icon: "wrench.and.screwdriver",
                    color: EditorTheme.textSecondary,
                    text: "\(ComponentAuthoringMCPServer.tools.count) MCP Tools"
                )
            }

            if let selfTestResult {
                HStack(spacing: 6) {
                    Image(systemName: selfTestResult.passed ? "checkmark.circle.fill" : "xmark.octagon.fill")
                        .foregroundStyle(selfTestResult.passed ? EditorTheme.successGreen : EditorTheme.dangerRed)
                    Text(selfTestResult.summary)
                        .font(EditorTheme.captionFont)
                        .foregroundStyle(selfTestResult.passed ? EditorTheme.textPrimary : EditorTheme.dangerRed)
                        .textSelection(.enabled)
                }
                .padding(.top, 2)
            }
        }
        .padding(EditorTheme.space3)
        .background(
            RoundedRectangle(cornerRadius: EditorTheme.panelRadius, style: .continuous)
                .fill(EditorTheme.surfaceControl)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorTheme.panelRadius, style: .continuous)
                .stroke(EditorTheme.borderSubtle, lineWidth: 1)
        )
    }

    private func statusPill(icon: String, color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(color)
            Text(text)
                .font(EditorTheme.captionFont)
                .foregroundStyle(EditorTheme.textSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            Capsule()
                .fill(EditorTheme.panelHeader)
        )
    }

    // MARK: - Live Sync Controls

    private var liveSyncCard: some View {
        VStack(alignment: .leading, spacing: EditorTheme.space2) {
            Text("Live Canvas Sync")
                .font(EditorTheme.bodyStrongFont)
                .foregroundStyle(EditorTheme.textPrimary)

            Toggle(isOn: $drafts.autoReloadPlacedDrafts) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Hot-reload placed drafts on save")
                        .font(EditorTheme.captionFont.weight(.medium))
                        .foregroundStyle(EditorTheme.textPrimary)
                    Text("Updates instances on the canvas within 1 second while preserving placement and params (⌘Z reverts).")
                        .font(EditorTheme.captionFont)
                        .foregroundStyle(EditorTheme.textMuted)
                }
            }
            .toggleStyle(.checkbox)

            Toggle(isOn: $drafts.autoAddNewDrafts) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Auto-place brand-new drafts on canvas")
                        .font(EditorTheme.captionFont.weight(.medium))
                        .foregroundStyle(EditorTheme.textPrimary)
                    Text("When AI saves a new draft for the first time, add and select it on the canvas immediately.")
                        .font(EditorTheme.captionFont)
                        .foregroundStyle(EditorTheme.textMuted)
                }
            }
            .toggleStyle(.checkbox)
        }
        .padding(EditorTheme.space3)
        .background(
            RoundedRectangle(cornerRadius: EditorTheme.panelRadius, style: .continuous)
                .fill(EditorTheme.surfaceRaised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorTheme.panelRadius, style: .continuous)
                .stroke(EditorTheme.borderSubtle, lineWidth: 1)
        )
    }

    // MARK: - Step-by-Step Client Guide

    private var clientGuideSection: some View {
        VStack(alignment: .leading, spacing: EditorTheme.space3) {
            Picker("", selection: $clientRawValue) {
                ForEach(ComponentAIClient.allCases) { client in
                    Text(client.label).tag(client.rawValue)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)

            step(1, title: client == .other ? "Copy prompt & paste JSON" : "Connect once (no manual daemon)") {
                Text(client.connectHint)
                    .font(EditorTheme.captionFont)
                    .foregroundStyle(EditorTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let command = client.connectCommand(executablePath: executablePath) {
                    codeBlock(command, key: "connect")
                } else {
                    HStack(spacing: EditorTheme.space2) {
                        Button {
                            copy(ComponentAIClient.authoringPrompt(), key: "prompt")
                        } label: {
                            Label(copiedKey == "prompt" ? "Copied" : "Copy Authoring Prompt", systemImage: "doc.on.doc")
                        }
                        Button {
                            pasteFromClipboard()
                        } label: {
                            Label("Paste Component JSON", systemImage: "doc.on.clipboard")
                        }
                    }
                    .controlSize(.small)
                    if let pasteMessage {
                        Text(pasteMessage.text)
                            .font(EditorTheme.captionFont)
                            .foregroundStyle(pasteMessage.isError ? Color.orange : EditorTheme.successGreen)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                }
            }

            if client != .other {
                step(2, title: "Verify connection") {
                    Text("Send this message in \(client.label). When the status dot at the top turns green, MCP is live:")
                        .font(EditorTheme.captionFont)
                        .foregroundStyle(EditorTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    codeBlock(ComponentAIClient.verifyPrompt, key: "verify", monospaced: false)
                }

                step(3, title: "Start developing a component") {
                    Text("Pick a starter request or describe your own running overlay:")
                        .font(EditorTheme.captionFont)
                        .foregroundStyle(EditorTheme.textSecondary)

                    HStack(spacing: EditorTheme.space2) {
                        ForEach(ComponentAIClient.starterPrompts) { starter in
                            let isSelected = starter.id == selectedStarter.id
                            Button {
                                selectedStarterID = starter.id
                            } label: {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(starter.title)
                                        .font(EditorTheme.captionFont.weight(.semibold))
                                        .foregroundStyle(isSelected ? Color.white : EditorTheme.textPrimary)
                                    Text(starter.subtitle)
                                        .font(.system(size: 10))
                                        .foregroundStyle(isSelected ? Color.white.opacity(0.85) : EditorTheme.textMuted)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(isSelected ? EditorTheme.accentBlue : EditorTheme.surfaceControl)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(isSelected ? EditorTheme.accentBlue : EditorTheme.borderSubtle, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    codeBlock(selectedStarter.prompt, key: "starter-\(selectedStarter.id)", monospaced: false)
                }
            }
        }
    }

    // MARK: - Visual Workflow Strip

    private var workflowStrip: some View {
        VStack(alignment: .leading, spacing: EditorTheme.space2) {
            Text(client == .other ? "How Drafts Update Your Canvas" : "4 · Live Development Loop")
                .font(EditorTheme.bodyStrongFont)
                .foregroundStyle(EditorTheme.textPrimary)

            HStack(spacing: EditorTheme.space2) {
                workflowCard(
                    icon: "photo.on.rectangle.angled",
                    title: "AI Previews PNG",
                    detail: "Iterates with validate_component & render_component on sample workout data."
                )
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(EditorTheme.textMuted)
                workflowCard(
                    icon: "tray.and.arrow.down",
                    title: "Saves to Drafts",
                    detail: "Appears in Overlay Pool › Components › Drafts within 1 second."
                )
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(EditorTheme.textMuted)
                workflowCard(
                    icon: "dot.radiowaves.left.and.right",
                    title: "Live on Canvas",
                    detail: "Re-saving reloads placed instances in place while keeping your params."
                )
            }

            HStack(spacing: EditorTheme.space2) {
                Image(systemName: "lock.shield")
                    .foregroundStyle(EditorTheme.textMuted)
                Text("Previews use a synthetic workout and sample weather. Your activities and projects are never shared with the AI.")
                    .font(EditorTheme.captionFont)
                    .foregroundStyle(EditorTheme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)
        }
    }

    private func workflowCard(icon: String, title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(EditorTheme.accentBlue)
                Text(title)
                    .font(EditorTheme.captionFont.weight(.semibold))
                    .foregroundStyle(EditorTheme.textPrimary)
                    .lineLimit(1)
            }
            Text(detail)
                .font(.system(size: 10))
                .foregroundStyle(EditorTheme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: EditorTheme.controlRadius, style: .continuous)
                .fill(EditorTheme.surfaceControl)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorTheme.controlRadius, style: .continuous)
                .stroke(EditorTheme.borderSubtle, lineWidth: 1)
        )
    }

    // MARK: - Footer

    private var footerSection: some View {
        HStack(spacing: EditorTheme.space2) {
            Button("Show Drafts Folder") {
                try? drafts.store.ensureDirectory()
                NSWorkspace.shared.activateFileViewerSelecting([drafts.store.directory])
            }
            Button(copiedKey == "exec" ? "Copied Path" : "Copy Server Path") {
                copy(executablePath, key: "exec")
            }
            .help(executablePath)
            Spacer()
            Button("Done") { dismiss() }
                .keyboardShortcut(.defaultAction)
        }
    }

    // MARK: - Shared Helpers

    private func step<Content: View>(
        _ number: Int,
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .top, spacing: EditorTheme.space3) {
            Text("\(number)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(EditorTheme.textPrimary)
                .frame(width: 20, height: 20)
                .background(Circle().fill(EditorTheme.surfaceControl))
            VStack(alignment: .leading, spacing: EditorTheme.space2) {
                Text(title)
                    .font(EditorTheme.bodyStrongFont)
                    .foregroundStyle(EditorTheme.textPrimary)
                content()
            }
            Spacer(minLength: 0)
        }
    }

    private func codeBlock(_ text: String, key: String, monospaced: Bool = true) -> some View {
        HStack(alignment: .top, spacing: EditorTheme.space2) {
            Text(text)
                .font(monospaced ? .system(size: 11, design: .monospaced) : EditorTheme.captionFont)
                .foregroundStyle(EditorTheme.textPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                copy(text, key: key)
            } label: {
                Image(systemName: copiedKey == key ? "checkmark" : "doc.on.doc")
                    .frame(width: 16)
            }
            .buttonStyle(.borderless)
            .help("Copy")
        }
        .padding(EditorTheme.space2)
        .background(
            RoundedRectangle(cornerRadius: EditorTheme.controlRadius)
                .fill(EditorTheme.surfaceControl)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorTheme.controlRadius)
                .stroke(EditorTheme.borderSubtle, lineWidth: 1)
        )
    }

    private func copy(_ text: String, key: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedKey = key
    }

    private func pasteFromClipboard() {
        guard let text = NSPasteboard.general.string(forType: .string) else {
            pasteMessage = ("The clipboard has no text.", true)
            return
        }
        do {
            let draft = try drafts.saveDraft(fromPastedText: text)
            pasteMessage = ("Saved draft “\(draft.displayName)”. It is listed under Drafts.", false)
        } catch let error as OverlayComponentValidationError {
            pasteMessage = (
                "The component is invalid:\n" + error.diagnostics
                    .filter { $0.severity == .error }
                    .prefix(6)
                    .map { "\($0.path): \($0.message)" }
                    .joined(separator: "\n"),
                true
            )
        } catch {
            pasteMessage = (error.localizedDescription, true)
        }
    }
}
