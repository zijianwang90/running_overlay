import SwiftUI
import UniformTypeIdentifiers

struct OverlayPoolView: View {
    @EnvironmentObject private var project: ProjectDocument
    @EnvironmentObject private var componentDrafts: ComponentDraftLibrary
    @Environment(\.openWindow) private var openWindow
    @State private var activeCategory: OverlayCategory = .metrics
    @State private var alert: ComponentAlert?

    private struct ComponentAlert {
        var title: String
        var message: String
    }

    private let columns = [
        GridItem(.flexible(), spacing: EditorTheme.space2),
        GridItem(.flexible(), spacing: EditorTheme.space2)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            EditorPanelHeader(title: "Overlay Pool") {
                Text("Add overlays")
                    .font(EditorTheme.captionFont)
                    .foregroundStyle(EditorTheme.textMuted)
                    .lineLimit(1)
            }

            VStack(alignment: .leading, spacing: EditorTheme.space3) {
                HStack {
                    Spacer()
                    Picker("", selection: $activeCategory) {
                        ForEach(OverlayCategory.allCases) { category in
                            Text(category.label)
                                .font(EditorTheme.bodyStrongFont)
                                .tag(category)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .tint(EditorTheme.accentBlue)
                    .frame(maxWidth: 392)
                    .frame(height: 24)
                    Spacer()
                }

                if activeCategory == .components {
                    aiStudioCard
                    Button {
                        openWindow(id: MarketplaceView.windowID)
                    } label: {
                        Label("Browse Marketplace", systemImage: "bag")
                            .frame(maxWidth: .infinity)
                    }
                    .help("Find and install community components (⇧⌘M)")
                }

                ScrollView {
                    if activeCategory == .components {
                        VStack(alignment: .leading, spacing: EditorTheme.space3) {
                            componentSectionHeader("My Components")
                            if project.projectComponentEntries.isEmpty {
                                Text("Imported and duplicated components appear here.")
                                    .font(EditorTheme.captionFont)
                                    .foregroundStyle(EditorTheme.textMuted)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                LazyVGrid(columns: columns, spacing: EditorTheme.space2) {
                                    ForEach(project.projectComponentEntries) { entry in
                                        projectComponentTile(entry)
                                    }
                                }
                            }
                            draftsSection
                            librarySection("Basics", items: OverlayComponentLibraryItem.decor)
                        }
                        .padding(.bottom, EditorTheme.space4)
                    } else {
                        let sections = activeCategory == .metrics
                            ? OverlayComponentLibraryItem.metricSections
                            : OverlayComponentLibraryItem.visualSections
                        LazyVStack(alignment: .leading, spacing: EditorTheme.space3) {
                            ForEach(sections) { section in
                                librarySection(section.title, items: section.items)
                            }
                        }
                        .padding(.bottom, EditorTheme.space4)
                    }
                }
            }
            .padding(.horizontal, EditorTheme.panelPaddingX)
            .padding(.vertical, EditorTheme.space3)
        }
        .background(EditorTheme.panelBackground)
        .alert(
            alert?.title ?? "Component",
            isPresented: Binding(
                get: { alert != nil },
                set: { if !$0 { alert = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                alert = nil
            }
        } message: {
            Text(alert?.message ?? "")
        }
    }

    @ViewBuilder
    private func librarySection(_ title: String, items: [OverlayComponentLibraryItem]) -> some View {
        componentSectionHeader(title)
        LazyVGrid(columns: columns, spacing: EditorTheme.space2) {
            ForEach(items) { item in
                OverlayComponentAddTile(
                    displayName: item.displayName,
                    hint: item.hint,
                    systemImage: item.systemImage,
                    libraryItem: item
                ) {
                    project.addComponentFromLibrary(item)
                }
            }
        }
    }

    /// Compact status and onboarding entry for the built-in MCP server so
    /// users can see connection status and open the setup guide without using
    /// a terminal first.
    private var aiStudioCard: some View {
        let state = componentDrafts.mcpConnectionState
        let badgeColor: Color
        let badgeText: String
        let detailText: String
        switch state {
        case .connected(let clientName, let lastAction):
            badgeColor = EditorTheme.successGreen
            badgeText = "Connected · \(clientName)"
            detailText = lastAction
        case .recentlyActive(let clientName, let lastAction, let updatedAt):
            badgeColor = EditorTheme.accentBlue
            badgeText = "Recent · \(clientName)"
            detailText = "\(lastAction) · \(updatedAt.formatted(.relative(presentation: .named)))"
        case .ready:
            badgeColor = EditorTheme.textMuted
            badgeText = "MCP Ready"
            detailText = "Connect Claude Code, Codex, Claude Desktop, or Cursor for live component authoring."
        }

        return VStack(alignment: .leading, spacing: EditorTheme.space2) {
            HStack(spacing: EditorTheme.space2) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(EditorTheme.accentBlue)
                Text("AI Component Studio")
                    .font(EditorTheme.bodyStrongFont)
                    .foregroundStyle(EditorTheme.textPrimary)
                Spacer(minLength: 4)
                HStack(spacing: 5) {
                    Circle()
                        .fill(badgeColor)
                        .frame(width: 6, height: 6)
                    Text(badgeText)
                        .font(EditorTheme.captionFont)
                        .foregroundStyle(EditorTheme.textSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(
                    Capsule()
                        .fill(EditorTheme.panelHeader)
                )
            }

            Text(detailText)
                .font(EditorTheme.captionFont)
                .foregroundStyle(EditorTheme.textMuted)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: EditorTheme.space2) {
                Button {
                    componentDrafts.showingAIStudio = true
                } label: {
                    Label("MCP Guide & Setup…", systemImage: "book.pages")
                        .font(EditorTheme.captionFont)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(EditorTheme.accentBlue)
                .help("Open the MCP setup guide, live diagnostics, and starter prompts")

                Button {
                    importComponent()
                } label: {
                    Label("Import…", systemImage: "square.and.arrow.down")
                        .font(EditorTheme.captionFont)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Import a .rocomponent package (folder or ZIP) or component JSON file")

                Spacer(minLength: 0)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: EditorTheme.panelRadius, style: .continuous)
                .fill(EditorTheme.surfaceControl)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorTheme.panelRadius, style: .continuous)
                .stroke(EditorTheme.borderSubtle, lineWidth: 1)
        )
    }

    /// Drafts saved by an AI client or by hand, shown live from the drafts
    /// folder. The section stays out of the way until a draft exists.
    @ViewBuilder
    private var draftsSection: some View {
        if !componentDrafts.drafts.isEmpty {
            HStack {
                componentSectionHeader("Drafts")
                if componentDrafts.autoAddNewDrafts {
                    Text("Auto-place on")
                        .font(EditorTheme.captionFont)
                        .foregroundStyle(EditorTheme.successGreen)
                }
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([componentDrafts.store.directory])
                } label: {
                    Image(systemName: "folder")
                        .font(EditorTheme.captionFont)
                }
                .buttonStyle(.plain)
                .foregroundStyle(EditorTheme.textSecondary)
                .help("Show Drafts Folder")
            }
            LazyVGrid(columns: columns, spacing: EditorTheme.space2) {
                ForEach(componentDrafts.drafts) { draft in
                    draftTile(draft)
                }
            }
        }
    }

    private func draftTile(_ draft: ComponentDraft) -> some View {
        let isValid = draft.reference != nil
        let isOnCanvas = isValid && componentDrafts.isDraftOnCanvas(draft, in: project)
        let hasConflict = isValid && componentDrafts.hasConflictingComponent(draft, in: project)
        let errorCount: Int
        if case let .invalid(diagnostics) = draft.status {
            errorCount = max(diagnostics.count, 1)
        } else {
            errorCount = 0
        }
        let hint: String
        if !isValid {
            hint = errorCount == 1 ? "1 error" : "\(errorCount) errors"
        } else if hasConflict {
            hint = "id already in project · use a new id to remix"
        } else if isOnCanvas {
            hint = "live on canvas · \(draft.modified.formatted(.relative(presentation: .named)))"
        } else {
            hint = "draft · \(draft.modified.formatted(.relative(presentation: .named)))"
        }
        return OverlayComponentAddTile(
            displayName: draft.displayName,
            hint: hint,
            systemImage: isValid ? (isOnCanvas ? "dot.radiowaves.left.and.right" : "sparkles") : "exclamationmark.triangle"
        ) {
            if isValid {
                project.addComponentFromDraft(draft)
            } else if case let .invalid(diagnostics) = draft.status {
                alert = ComponentAlert(
                    title: "Draft “\(draft.id)” Is Invalid",
                    message: diagnostics.map { "\($0.path): \($0.message)" }.joined(separator: "\n")
                )
            }
        }
        .contextMenu {
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([draft.url])
            }
            Button("Delete Draft", role: .destructive) {
                do {
                    try componentDrafts.delete(draft)
                } catch {
                    alert = ComponentAlert(title: "Could Not Delete Draft", message: error.localizedDescription)
                }
            }
        }
    }

    private func componentSectionHeader(_ title: String) -> some View {
        Text(title)
            .font(EditorTheme.bodyStrongFont)
            .foregroundStyle(EditorTheme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func projectComponentTile(_ entry: OverlayComponentProjectEntry) -> some View {
        OverlayComponentAddTile(
            displayName: entry.displayName,
            hint: entry.instanceCount == 1 ? "1 instance" : "\(entry.instanceCount) instances",
            systemImage: "square.stack.3d.up"
        ) {
            project.addComponentFromProject(entry)
        }
        .contextMenu {
            Button("Export Component…") {
                exportComponent(entry)
            }
            Button("Remove All Instances", role: .destructive) {
                project.removeProjectComponent(entry)
            }
        }
    }

    private func importComponent() {
        let panel = NSOpenPanel()
        panel.title = "Import Component"
        panel.prompt = "Import"
        panel.message = "Choose a .rocomponent package (folder or ZIP) or a component JSON file."
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json, .zip]
            + [UTType(filenameExtension: "rocomponent")].compactMap { $0 }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            _ = try SecurityScopedURLAccess.withAccess(to: url) {
                try project.importComponentPackage(at: url)
            }
        } catch let error as OverlayComponentValidationError {
            alert = ComponentAlert(
                title: "Component Import Failed",
                message: error.diagnostics
                    .filter { $0.severity == .error }
                    .map { "\($0.path): \($0.message)" }
                    .joined(separator: "\n")
            )
        } catch {
            alert = ComponentAlert(
                title: "Component Import Failed",
                message: error.localizedDescription
            )
        }
    }

    private func exportComponent(_ entry: OverlayComponentProjectEntry) {
        let panel = NSSavePanel()
        panel.title = "Export Component"
        panel.prompt = "Export"
        panel.nameFieldStringValue = "\(entry.displayName).rocomponent"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try SecurityScopedURLAccess.withAccess(to: url) {
                if FileManager.default.fileExists(atPath: url.path) {
                    try FileManager.default.removeItem(at: url)
                }
                try OverlayComponentPackageWriter.write(entry.reference, to: url)
            }
        } catch {
            alert = ComponentAlert(
                title: "Component Export Failed",
                message: error.localizedDescription
            )
        }
    }
}

enum OverlayCategory: String, CaseIterable, Identifiable {
    case metrics
    case visuals
    case components

    var id: String { rawValue }

    var label: String {
        switch self {
        case .metrics: "Metrics"
        case .visuals: "Visuals"
        case .components: "Components"
        }
    }
}

/// Add tile for a bundled or project component. Bundled definitions are
/// read-only; the Inspector offers "Duplicate to My Components".
struct OverlayComponentAddTile: View {
    let displayName: String
    let hint: String
    let systemImage: String
    var libraryItem: OverlayComponentLibraryItem? = nil
    var action: () -> Void

    @ObservedObject private var thumbnailCache = OverlayComponentThumbnailCache.shared

    var body: some View {
        Button(action: action) {
            HStack(spacing: EditorTheme.space3) {
                if let libraryItem, let thumbnail = thumbnailCache.image(for: libraryItem) {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .padding(4)
                        .frame(width: 52, height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.black.opacity(0.45))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(EditorTheme.borderSubtle, lineWidth: 1)
                        )
                } else {
                    Image(systemName: systemImage)
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(EditorTheme.textPrimary)
                        .frame(width: 22)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(displayName)
                        .font(EditorTheme.bodyStrongFont)
                        .foregroundStyle(EditorTheme.textPrimary)
                        .lineLimit(1)
                    Text(hint)
                        .font(EditorTheme.captionFont)
                        .foregroundStyle(EditorTheme.textMuted)
                        .lineLimit(1)
                }

                Spacer(minLength: EditorTheme.space1)

                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(EditorTheme.textSecondary)
                    .frame(width: 18, alignment: .center)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(OverlayTileButtonStyle())
        .help("Add \(displayName)")
    }
}

private struct OverlayTileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? EditorTheme.surfacePressed : background)
            .clipShape(RoundedRectangle(cornerRadius: EditorTheme.controlRadius))
            .overlay {
                RoundedRectangle(cornerRadius: EditorTheme.controlRadius)
                    .stroke(EditorTheme.borderSubtle, lineWidth: 1)
            }
            .opacity(configuration.isPressed ? 0.88 : 1)
    }

    private var background: Color {
        EditorTheme.surfaceControl
    }
}
