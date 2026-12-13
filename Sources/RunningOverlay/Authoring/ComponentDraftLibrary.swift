import Combine
import Darwin
import Foundation

/// Live view of the component drafts folder and `--mcp` server activity for the
/// editor UI.
///
/// The folder is polled once per second; a draft whose file changes while the
/// app runs is pushed into the open project, so instances added from it
/// update in place as an AI client keeps editing. Changes that happened while
/// the app was closed are not applied to existing instances.
@MainActor
final class ComponentDraftLibrary: ObservableObject {
    enum MCPConnectionState: Equatable {
        case connected(clientName: String, lastAction: String)
        case recentlyActive(clientName: String, lastAction: String, updatedAt: Date)
        case ready
    }

    @Published private(set) var drafts: [ComponentDraft] = []
    @Published private(set) var mcpActivity: ComponentMCPActivity?
    @Published var showingAIStudio = false
    @Published var autoReloadPlacedDrafts: Bool
    @Published var autoAddNewDrafts: Bool

    let store: ComponentDraftStore
    private let processAliveCheck: (Int32) -> Bool
    private weak var project: ProjectDocument?
    private var fingerprint: [String: String]?
    private var timer: Timer?

    init(
        store: ComponentDraftStore = ComponentDraftStore(),
        autoReloadPlacedDrafts: Bool = true,
        autoAddNewDrafts: Bool = false,
        processAliveCheck: @escaping (Int32) -> Bool = ComponentDraftLibrary.defaultProcessAliveCheck
    ) {
        self.store = store
        self.autoReloadPlacedDrafts = autoReloadPlacedDrafts
        self.autoAddNewDrafts = autoAddNewDrafts
        self.processAliveCheck = processAliveCheck
    }

    var mcpConnectionState: MCPConnectionState {
        guard let activity = mcpActivity else { return .ready }
        let age = Date().timeIntervalSince(activity.updatedAt)
        if activity.state == .connected, age < 12 * 3600, processAliveCheck(activity.pid) {
            return .connected(clientName: activity.displayClientName, lastAction: activity.lastAction)
        }
        if age < 600 {
            return .recentlyActive(
                clientName: activity.displayClientName,
                lastAction: activity.lastAction,
                updatedAt: activity.updatedAt
            )
        }
        return .ready
    }

    nonisolated static func defaultProcessAliveCheck(_ pid: Int32) -> Bool {
        guard pid > 0 else { return false }
        if kill(pid, 0) == 0 {
            return true
        }
        return errno == EPERM
    }

    func start(project: ProjectDocument, interval: TimeInterval = 1) {
        self.project = project
        try? store.ensureDirectory()
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Rescans MCP telemetry and the drafts folder. When a draft file changes
    /// after the baseline scan, placed instances reload in place (when enabled)
    /// and brand-new valid drafts can auto-place on the canvas.
    func refresh() {
        let latestActivity = store.mcpActivity()
        if latestActivity != mcpActivity {
            mcpActivity = latestActivity
        }

        let current = store.fingerprint()
        guard current != fingerprint else { return }
        let previous = fingerprint
        fingerprint = current
        drafts = store.drafts()
        guard let previous, let project else { return }
        for draft in drafts {
            let key = draft.url.lastPathComponent
            guard previous[key] != current[key], draft.reference != nil else { continue }
            if isDraftOnCanvas(draft, in: project) {
                if autoReloadPlacedDrafts {
                    project.reloadComponentDefinition(from: draft)
                }
            } else if previous[key] == nil, autoAddNewDrafts, !hasConflictingComponent(draft, in: project) {
                project.addComponentFromDraft(draft)
            }
        }
    }

    /// True when an instance on the canvas was added from this draft.
    func isDraftOnCanvas(_ draft: ComponentDraft, in project: ProjectDocument) -> Bool {
        guard let reference = draft.reference else { return false }
        return project.overlayLayout.elements.contains { element in
            guard let placed = element.component?.reference else { return false }
            return placed.source != .bundled && placed.draft == draft.id && placed.id == reference.id
        }
    }

    /// True when the open project already carries a component with the
    /// draft's id that is not linked to this draft (imported, installed, or
    /// another draft). Such a draft never rewrites those instances; the UI
    /// asks the author to pick a new id for a remix.
    func hasConflictingComponent(_ draft: ComponentDraft, in project: ProjectDocument) -> Bool {
        guard let reference = draft.reference else { return false }
        return project.overlayLayout.elements.contains { element in
            guard let placed = element.component?.reference else { return false }
            return placed.source != .bundled && placed.draft != draft.id && placed.id == reference.id
        }
    }

    @discardableResult
    func saveDraft(fromPastedText text: String) throws -> ComponentDraft {
        let draft = try store.saveDraft(fromPastedText: text)
        refresh()
        return draft
    }

    func delete(_ draft: ComponentDraft) throws {
        try store.delete(draft)
        refresh()
    }
}
