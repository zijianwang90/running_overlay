import AppKit
import QuartzCore
import SwiftUI

struct MainEditorView: View {
    @EnvironmentObject private var project: ProjectDocument
    @EnvironmentObject private var componentDrafts: ComponentDraftLibrary
    @Environment(\.openWindow) private var openWindow
    @State private var showingExportProgress = false
    @State private var activePool: PoolKind = .media
    @AppStorage(EditorLayoutDefaults.poolPanelWidthKey) private var storedMediaPoolWidth: Double = 380
    @AppStorage(EditorLayoutDefaults.inspectorWidthKey) private var storedInspectorWidth: Double = 460
    @AppStorage(EditorLayoutDefaults.showsPoolPanelKey) private var showsPoolPanel = true
    @AppStorage(EditorLayoutDefaults.showsInspectorKey) private var showsInspector = true
    @State private var lastPlaybackTickTime: CFTimeInterval?

    private static let timelineMinHeight: CGFloat = 96
    private static let timelineIdealHeight: CGFloat = 110

    var body: some View {
        GeometryReader { geometry in
            let layout = EditorPaneLayout(
                availableWidth: geometry.size.width,
                preferredMediaWidth: CGFloat(storedMediaPoolWidth),
                preferredInspectorWidth: CGFloat(storedInspectorWidth),
                showsMedia: showsPoolPanel,
                showsInspector: showsInspector
            )
            VStack(spacing: 0) {
                VSplitView {
                    HStack(spacing: 0) {
                        if showsPoolPanel {
                            PoolPanelView(activePool: $activePool)
                                .frame(width: layout.mediaWidth)
                                .frame(maxHeight: .infinity)

                            HorizontalResizeHandle(
                                width: storedWidthBinding($storedMediaPoolWidth),
                                displayedWidth: layout.mediaWidth,
                                minWidth: EditorPaneLayout.mediaMinWidth,
                                maxWidth: layout.mediaMaxWidth,
                                sign: 1
                            )
                        }

                        PreviewCanvasView()
                            .frame(minWidth: EditorPaneLayout.previewMinWidth, minHeight: 320)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        if showsInspector {
                            HorizontalResizeHandle(
                                width: storedWidthBinding($storedInspectorWidth),
                                displayedWidth: layout.inspectorWidth,
                                minWidth: EditorPaneLayout.inspectorMinWidth,
                                maxWidth: layout.inspectorMaxWidth,
                                sign: -1
                            )

                            ParameterPanelView()
                                .frame(width: layout.inspectorWidth)
                                .frame(maxHeight: .infinity)
                                .clipped()
                        }
                    }
                    .frame(minHeight: 360, idealHeight: 800)
                    .splitResizeCursor(.resizeUpDown, edge: .bottom, thickness: 18)

                    TimelineView()
                        .frame(minHeight: Self.timelineMinHeight, idealHeight: Self.timelineIdealHeight)
                        .splitResizeCursor(.resizeUpDown, edge: .top, thickness: 18)
                }

                statusBar
            }
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    Button {
                        showsPoolPanel.toggle()
                    } label: {
                        Label(showsPoolPanel ? "Hide Pools" : "Show Pools", systemImage: "sidebar.left")
                    }
                    .help(showsPoolPanel ? "Hide Pools (Control-Command-S)" : "Show Pools (Control-Command-S)")
                }

                if showsPoolPanel {
                    ToolbarItem(placement: .navigation) {
                        PoolModeSwitch(activePool: $activePool)
                    }
                }

                ToolbarItem(placement: .principal) {
                    EditorProjectStatusLabel(name: project.projectDisplayName, isEdited: project.hasUnsavedChanges)
                        .font(EditorTheme.bodyFont)
                        .help(project.projectFileURL?.path ?? "Not saved yet")
                }
                .hidingSharedToolbarBackground()

                // Progress and Export stay separate toolbar items so the
                // native item spacing applies between them. Inside one
                // `ToolbarItemGroup` AppKit packs them edge to edge, which
                // reads as a single control.
                if let exportProgress = project.exportProgress {
                    ToolbarItem(placement: .primaryAction) {
                        ExportProgressButton(progress: exportProgress, isPresented: $showingExportProgress)
                    }

                    #if compiler(>=6.2)
                    EditorToolbarGroupSpacer()
                    #endif
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        project.showingExportDialog = true
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.up")
                            .labelStyle(.iconOnly)
                    }
                    .help("Export overlays")
                }

                #if compiler(>=6.2)
                EditorToolbarGroupSpacer()
                #endif

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showsInspector.toggle()
                    } label: {
                        Label(showsInspector ? "Hide Inspector" : "Show Inspector", systemImage: "sidebar.right")
                    }
                    .help(showsInspector ? "Hide Inspector (Option-Command-I)" : "Show Inspector (Option-Command-I)")
                }
            }
        }
        .frame(minWidth: EditorPaneLayout.minimumWindowWidth(
            showsMedia: showsPoolPanel,
            showsInspector: showsInspector
        ))
        .onChange(of: showsPoolPanel) { _, _ in widenWindowToFitPanels() }
        .onChange(of: showsInspector) { _, _ in widenWindowToFitPanels() }
        .background(EditorTheme.appBackground)
        .background(WindowDocumentEditedState(isEdited: project.hasUnsavedChanges))
        .background(EditorEscapeKeyMonitorView(project: project))
        .navigationTitle(project.projectDisplayName)
        .onAppear {
            RunningOverlayAppDelegate.reopenMainWindow = { openWindow(id: "main") }
            project.offerAutosaveRecoveryIfNeeded()
        }
        .overlay(alignment: .top) {
            VStack(spacing: 8) {
                if let errorNotice = project.errorNotice {
                    EditorErrorBannerView(message: errorNotice.message) {
                        project.dismissErrorNotice()
                    }
                    .id(errorNotice.id)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                if let toastMessage = project.toastMessage {
                    EditorToastView(message: toastMessage)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .padding(.top, 12)
        }
        .animation(.easeOut(duration: 0.18), value: project.toastMessage)
        .animation(.easeOut(duration: 0.18), value: project.errorNotice)
        .sheet(isPresented: $project.showingProjectSettings) {
            ProjectSettingsView()
                .environmentObject(project)
        }
        .sheet(isPresented: $project.showingExportDialog) {
            ExportDialogView()
                .environmentObject(project)
        }
        .sheet(isPresented: $componentDrafts.showingAIStudio) {
            ComponentAIGuideSheet()
                .environmentObject(componentDrafts)
                .environmentObject(project)
        }
        .sheet(item: $project.editorImportGuide) { guide in
            EditorImportGuideView(guide: guide, packageBookmark: project.editorPackageAccessBookmark)
        }
        .onKeyPress(.space) {
            guard !isTextInputFocused else { return .ignored }
            project.togglePlayback()
            return .handled
        }
        .onKeyPress("k") {
            guard !isTextInputFocused else { return .ignored }
            project.togglePlayback()
            return .handled
        }
        .onKeyPress("l") {
            guard !isTextInputFocused else { return .ignored }
            project.increaseForwardPlaybackRate()
            return .handled
        }
        .onKeyPress("j") {
            guard !isTextInputFocused else { return .ignored }
            project.decreaseForwardPlaybackRate()
            return .handled
        }
        .onKeyPress(.home) {
            guard !isTextInputFocused else { return .ignored }
            project.movePlayheadToStart()
            return .handled
        }
        .onKeyPress(.end) {
            guard !isTextInputFocused else { return .ignored }
            project.movePlayheadToEnd()
            return .handled
        }
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
            guard !isTextInputFocused else { return .ignored }
            let direction: EditorArrowKey
            switch press.key {
            case .leftArrow: direction = .left
            case .rightArrow: direction = .right
            case .upArrow: direction = .up
            default: direction = .down
            }
            let handled = project.handleArrowKey(direction, largeStep: press.modifiers.contains(.shift))
            return handled ? .handled : .ignored
        }
        .onKeyPress(.delete) {
            guard !isTextInputFocused, !isMediaPoolFocused else { return .ignored }
            project.deleteSelectedItem()
            return .handled
        }
        .onKeyPress(.deleteForward) {
            guard !isTextInputFocused, !isMediaPoolFocused else { return .ignored }
            project.deleteSelectedItem()
            return .handled
        }
        .onReceive(Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect()) { _ in
            let shouldDrive = project.isPlaying
                && !project.isPreviewingMediaPoolItem
                && project.previewMediaAtPlayhead() == nil
            guard shouldDrive else {
                lastPlaybackTickTime = nil
                return
            }
            let now = CACurrentMediaTime()
            defer { lastPlaybackTickTime = now }
            guard let last = lastPlaybackTickTime else { return }
            // Cap delta so a long stall doesn't fling the playhead forward.
            let delta = min(max(now - last, 0), 0.25)
            project.advancePlayback(by: delta)
        }
    }

    /// Binds a resize handle to a width stored as Double in user defaults.
    private func storedWidthBinding(_ stored: Binding<Double>) -> Binding<CGFloat> {
        Binding(get: { CGFloat(stored.wrappedValue) }, set: { stored.wrappedValue = Double($0) })
    }

    /// Showing a panel in a narrow window grows the window instead of
    /// squeezing the preview below its minimum width.
    private func widenWindowToFitPanels() {
        guard let window = NSApp.keyWindow, !window.styleMask.contains(.fullScreen) else { return }
        let required = EditorPaneLayout.minimumWindowWidth(showsMedia: showsPoolPanel, showsInspector: showsInspector)
        let shortfall = required - window.contentLayoutRect.width
        guard shortfall > 0 else { return }
        var frame = window.frame
        frame.size.width += shortfall
        if let screen = window.screen?.visibleFrame, frame.maxX > screen.maxX {
            frame.origin.x = max(screen.minX, screen.maxX - frame.width)
        }
        window.setFrame(frame, display: true, animate: true)
    }

    private var statusBar: some View {
        HStack(spacing: EditorTheme.space2) {
            Text(project.statusMessage)
                .foregroundStyle(EditorTheme.textSecondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            mcpStatusButton
            Button {
                project.showingProjectSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(EditorTheme.textSecondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .contentShape(Rectangle())
            .help("Project Settings")
        }
        .font(EditorTheme.captionFont)
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(EditorTheme.appChrome)
        .overlay(alignment: .top) {
            Divider()
                .overlay(EditorTheme.borderSubtle)
        }
    }

    private var mcpStatusButton: some View {
        let state = componentDrafts.mcpConnectionState
        let dotColor: Color
        let title: String
        let helpText: String
        switch state {
        case .connected(let clientName, let lastAction):
            dotColor = EditorTheme.successGreen
            title = "AI MCP · \(clientName)"
            helpText = "Connected to \(clientName) (\(lastAction)). Click to open AI Component Studio."
        case .recentlyActive(let clientName, let lastAction, _):
            dotColor = EditorTheme.accentBlue
            title = "AI MCP · \(clientName)"
            helpText = "Last MCP activity from \(clientName): \(lastAction). Click to open AI Component Studio."
        case .ready:
            dotColor = EditorTheme.textMuted
            title = "AI MCP"
            helpText = "Connect Claude Code, Codex, Claude Desktop, or Cursor via MCP to author live components."
        }

        return Button {
            componentDrafts.showingAIStudio = true
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 7, height: 7)
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(EditorTheme.accentBlue)
                Text(title)
                    .foregroundStyle(EditorTheme.textSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(EditorTheme.surfaceControl)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(EditorTheme.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .help(helpText)
    }

    private var isTextInputFocused: Bool {
        EditorEscapeKey.isTextInput(NSApp.keyWindow?.firstResponder)
    }

    /// The Media Pool list deletes its own selection.
    private var isMediaPoolFocused: Bool {
        MediaPoolKeyFocus.owns(NSApp.keyWindow?.firstResponder)
    }
}

/// A failed action. Unlike a toast it stays until dismissed, but it does not
/// block editing.
private struct EditorErrorBannerView: View {
    var message: String
    var dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(EditorTheme.dangerRed)
            Text(message)
                .font(EditorTheme.bodyFont)
                .foregroundStyle(EditorTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(EditorTheme.textSecondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Dismiss")
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 560)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(EditorTheme.surfaceRaised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(EditorTheme.dangerRed.opacity(0.6), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
        .padding(.horizontal, 16)
    }
}

// The compiler checks keep these buildable with SDKs older than macOS 26, which
// lack the APIs, as well as running on older systems.
private extension ToolbarContent {
    /// macOS 26 wraps toolbar items in a glass capsule, which suits controls but
    /// makes plain text such as the window title look like a button.
    @ToolbarContentBuilder
    func hidingSharedToolbarBackground() -> some ToolbarContent {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

#if compiler(>=6.2)
/// Separates trailing toolbar groups on macOS 26, where adjacent items otherwise
/// sit tightly together. The leading navigation cluster collapses a
/// `ToolbarSpacer`, so the pool switch uses content padding for its gap.
private struct EditorToolbarGroupSpacer: ToolbarContent {
    var body: some ToolbarContent {
        if #available(macOS 26, *) {
            ToolbarSpacer(.fixed, placement: .primaryAction)
        }
    }
}
#endif

/// The project name and edited state. "Edited" never truncates; a long name
/// or status message gives way first.
struct EditorProjectStatusLabel: View {
    var name: String
    var isEdited: Bool

    var body: some View {
        HStack(spacing: 6) {
            Text(name)
                .foregroundStyle(EditorTheme.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 220, alignment: .trailing)
                .fixedSize(horizontal: true, vertical: false)
            if isEdited {
                Text("Edited")
                    .fontWeight(.semibold)
                    .foregroundStyle(EditorTheme.textPrimary)
                    .fixedSize()
            }
        }
    }
}

/// Mirrors unsaved changes onto the window's close-button dot and routes the
/// close button through the unsaved-changes prompt.
private struct WindowDocumentEditedState: NSViewRepresentable {
    var isEdited: Bool

    func makeNSView(context: Context) -> NSView {
        NSView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        let isEdited = isEdited
        DispatchQueue.main.async {
            guard let window = nsView.window else { return }
            window.isDocumentEdited = isEdited
            EditorWindowCloseGuard.shared.install(on: window)
            EditorTitlebarDoubleClickGuard.shared.install(on: window)
        }
    }
}

/// Installs the editor window's Escape-to-deselect monitor for this project.
private struct EditorEscapeKeyMonitorView: NSViewRepresentable {
    var project: ProjectDocument

    func makeNSView(context: Context) -> NSView {
        NSView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        let project = project
        DispatchQueue.main.async {
            guard let window = nsView.window else { return }
            EditorEscapeKeyMonitor.shared.install(on: window, project: project)
        }
    }
}

private struct EditorToastView: View {
    var message: String

    var body: some View {
        Text(message)
            .font(EditorTheme.bodyFont.weight(.semibold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 560)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.black.opacity(0.82))
            )
            .shadow(color: .black.opacity(0.24), radius: 12, y: 6)
    }
}

private struct ExportProgressButton: View {
    let progress: ExportProgressState
    @Binding var isPresented: Bool

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            if progress.isCompleted {
                Label("Export Complete", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(EditorTheme.successGreen)
            } else {
                HStack(spacing: 6) {
                    ProgressView(value: progress.overallProgress)
                        .progressViewStyle(.linear)
                        .controlSize(.small)
                        .tint(EditorTheme.accentBlue)
                        .frame(width: 68)
                    Text("\(Int((progress.overallProgress * 100).rounded()))%")
                        .font(.caption.monospacedDigit())
                        .frame(width: 34, alignment: .trailing)
                }
            }
        }
        // Let the native toolbar supply its sizing and interaction surface.
        // Panel button chrome adds a second, oversized background here.
        .buttonStyle(.automatic)
        .accessibilityLabel(progress.isCompleted ? "Export Complete" : "Export Progress")
        .accessibilityValue(Text("\(Int((progress.overallProgress * 100).rounded()))%"))
        .help(progress.isCompleted ? "Export Complete" : "Export Progress")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            ExportProgressPopover(progress: progress)
        }
    }
}

private struct ExportProgressPopover: View {
    @EnvironmentObject private var project: ProjectDocument
    let progress: ExportProgressState

    private static let queueHeight: CGFloat = 220

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(progress.title)
                    .font(EditorTheme.sectionTitleFont)
                    .foregroundStyle(EditorTheme.textPrimary)
                Spacer()
                Text("\(progress.completedCount)/\(progress.items.count)")
                    .font(EditorTheme.numericFont)
                    .foregroundStyle(EditorTheme.textSecondary)
            }

            if project.isExporting {
                Button {
                    project.cancelExport()
                } label: {
                    Label("Cancel Export", systemImage: "xmark.circle")
                }
            }

            if progress.isCompleted {
                Label("Export complete", systemImage: "checkmark.circle.fill")
                    .font(EditorTheme.bodyStrongFont)
                    .foregroundStyle(EditorTheme.successGreen)
            } else {
                ProgressView(value: progress.overallProgress)
            }

            if let failureMessage = progress.failureMessage {
                Text(failureMessage)
                    .font(.caption)
                    .foregroundStyle(EditorTheme.dangerRed)
            }

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(progress.items) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.name)
                                    .lineLimit(1)
                                Spacer()
                                Text(item.status.rawValue)
                                    .foregroundStyle(statusColor(item.status))
                                Text("\(Int((item.progress * 100).rounded()))%")
                                    .monospacedDigit()
                                    .frame(width: 42, alignment: .trailing)
                            }
                            .font(.caption)
                            ProgressView(value: item.progress)
                        }
                    }
                }
                .padding(.trailing, 6)
            }
            .frame(height: Self.queueHeight)
        }
        .padding(14)
        .frame(width: 360)
        .background(EditorTheme.surfaceRaised)
    }

    private func statusColor(_ status: ExportProgressItemStatus) -> Color {
        switch status {
        case .queued:
            EditorTheme.textMuted
        case .exporting:
            EditorTheme.accentBlue
        case .completed:
            EditorTheme.successGreen
        case .failed:
            EditorTheme.dangerRed
        case .cancelled:
            EditorTheme.warningYellow
        }
    }
}

private struct HorizontalResizeHandle: View {
    private static let visualWidth: CGFloat = EditorPaneLayout.dividerWidth
    private static let hitWidth: CGFloat = 12

    @Binding var width: CGFloat
    let displayedWidth: CGFloat
    let minWidth: CGFloat
    let maxWidth: CGFloat
    let sign: CGFloat

    @State private var startWidth: CGFloat?

    var body: some View {
        EditorTheme.borderSubtle
            .frame(width: Self.visualWidth)
            .overlay {
                Color.clear
                    .frame(width: Self.hitWidth)
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        if hovering {
                            NSCursor.resizeLeftRight.push()
                        } else {
                            NSCursor.pop()
                        }
                    }
                    .gesture(
                        // Global space: the handle moves with the drag, so its
                        // local space would feed that movement back as jitter.
                        DragGesture(minimumDistance: 0, coordinateSpace: .global)
                            .onChanged { value in
                                if startWidth == nil {
                                    startWidth = displayedWidth
                                }
                                let proposed = (startWidth ?? displayedWidth) + sign * value.translation.width
                                width = min(max(proposed, minWidth), maxWidth)
                            }
                            .onEnded { _ in
                                startWidth = nil
                            }
                    )
            }
        .frame(maxHeight: .infinity)
    }
}

/// Resolves user-preferred pane widths against the actual window content width.
/// Preferences stay intact when the window shrinks, so widening restores them.
struct EditorPaneLayout {
    static let mediaMinWidth: CGFloat = 300
    static let inspectorMinWidth: CGFloat = 460
    static let previewMinWidth: CGFloat = 520
    static let paneMaxWidth: CGFloat = 720
    static let dividerWidth: CGFloat = 1
    static let minimumWindowWidth: CGFloat = 1300

    let mediaWidth: CGFloat
    let inspectorWidth: CGFloat
    let mediaMaxWidth: CGFloat
    let inspectorMaxWidth: CGFloat

    /// Hidden panes resolve to zero width and give their space to the preview.
    init(
        availableWidth: CGFloat,
        preferredMediaWidth: CGFloat,
        preferredInspectorWidth: CGFloat,
        showsMedia: Bool = true,
        showsInspector: Bool = true
    ) {
        let visibleDividers = CGFloat((showsMedia ? 1 : 0) + (showsInspector ? 1 : 0))
        let sideBudget = availableWidth - Self.previewMinWidth - visibleDividers * Self.dividerWidth
        let mediaReserve = showsMedia ? Self.mediaMinWidth : 0
        if showsInspector {
            inspectorWidth = min(
                max(preferredInspectorWidth, Self.inspectorMinWidth),
                min(Self.paneMaxWidth, max(Self.inspectorMinWidth, sideBudget - mediaReserve))
            )
        } else {
            inspectorWidth = 0
        }
        if showsMedia {
            mediaWidth = min(
                max(preferredMediaWidth, Self.mediaMinWidth),
                min(Self.paneMaxWidth, max(Self.mediaMinWidth, sideBudget - inspectorWidth))
            )
        } else {
            mediaWidth = 0
        }
        mediaMaxWidth = min(Self.paneMaxWidth, max(Self.mediaMinWidth, sideBudget - inspectorWidth))
        inspectorMaxWidth = min(Self.paneMaxWidth, max(Self.inspectorMinWidth, sideBudget - mediaWidth))
    }

    /// The window's minimum content width for the visible panes. With both
    /// panes visible it is `minimumWindowWidth`.
    static func minimumWindowWidth(showsMedia: Bool, showsInspector: Bool) -> CGFloat {
        if showsMedia && showsInspector {
            return minimumWindowWidth
        }
        var width = previewMinWidth
        if showsMedia { width += mediaMinWidth + dividerWidth }
        if showsInspector { width += inspectorMinWidth + dividerWidth }
        return width
    }
}

/// User-default keys for per-Mac editor layout preferences. These are UI
/// state, not project data, so they are not saved in project files.
enum EditorLayoutDefaults {
    static let poolPanelWidthKey = "editor.poolPanelWidth"
    static let inspectorWidthKey = "editor.inspectorWidth"
    static let showsPoolPanelKey = "editor.showsPoolPanel"
    static let showsInspectorKey = "editor.showsInspector"
}
