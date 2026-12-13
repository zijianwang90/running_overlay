import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Guided submission (Marketplace M5): choose a project component or a saved
/// template, describe it, credit its assets, optionally publish the design
/// prompt, then review every public file, the validator result and privacy
/// findings before exporting a reviewable package. Nothing is uploaded.
struct MarketplaceSubmissionView: View {
    enum Step: Int, CaseIterable {
        case source, details, data, prompt, review

        var title: String {
            switch self {
            case .source: "Choose"
            case .details: "Details"
            case .data: "Data & Credits"
            case .prompt: "Prompt"
            case .review: "Review & Export"
            }
        }
    }

    enum Kind: String, CaseIterable, Identifiable {
        case component = "Component"
        case template = "Template"
        var id: String { rawValue }
    }

    @EnvironmentObject private var store: MarketplaceStore
    @EnvironmentObject private var project: ProjectDocument
    @Environment(\.dismiss) private var dismiss
    @AppStorage("marketplace.submission.creatorID") private var creatorID = ""
    @AppStorage("marketplace.submission.creatorName") private var creatorName = ""

    @State private var step: Step = .source
    @State private var kind: Kind = .component
    @State private var selection: String?
    @State private var submission: MarketplaceSubmission?
    @State private var analysis = MarketplaceSubmissionBuilder.Analysis()
    @State private var package: MarketplaceSubmissionBuilder.Package?
    @State private var tagsText = ""
    @State private var extraSignalsText = ""
    @State private var acknowledged = false
    @State private var previewPath: String?
    @State private var isRendering = false
    @State private var message: String?
    @State private var exported: URL?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                content
                    .padding(EditorTheme.space4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            footer
        }
        .frame(width: 780, height: 640)
    }

    // MARK: - Chrome

    private var header: some View {
        HStack(spacing: EditorTheme.space2) {
            Text("Prepare a Marketplace Submission").font(EditorTheme.panelTitleFont)
            Spacer()
            ForEach(Step.allCases, id: \.self) { item in
                Text(item.title)
                    .font(EditorTheme.captionFont)
                    .foregroundStyle(item == step ? EditorTheme.accentBlue : EditorTheme.textMuted)
            }
        }
        .padding(EditorTheme.space3)
    }

    private var footer: some View {
        HStack {
            if let message {
                Text(message)
                    .font(EditorTheme.captionFont)
                    .foregroundStyle(EditorTheme.textSecondary)
                    .lineLimit(2)
            }
            Spacer()
            Button("Cancel") { dismiss() }
                .keyboardShortcut(.cancelAction)
            if step != .source {
                Button("Back") { move(by: -1) }
            }
            if step == .review {
                Button("Export…") { export() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canExport)
            } else {
                Button("Next") { move(by: 1) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canAdvance)
            }
        }
        .padding(EditorTheme.space3)
    }

    private var canExport: Bool {
        guard let package, package.isValid else { return false }
        return package.findings.isEmpty || acknowledged
    }

    private var licenseOptions: [String] {
        let choices: [String] = MarketplaceSubmissionBuilder.licenseChoices
        let current: String = submission?.license ?? ""
        if current.isEmpty || choices.contains(current) { return choices }
        return choices + [current]
    }

    private static func isImagePath(_ path: String?) -> Bool {
        guard let path else { return false }
        return path.hasSuffix(".png") || path.hasSuffix(".jpg") || path.hasSuffix(".jpeg")
    }

    private var canAdvance: Bool {
        switch step {
        case .source:
            guard selection != nil, store.snapshot != nil else { return false }
            let validCreator: Bool = MarketplaceContract.matches(creatorID, MarketplaceContract.slugPattern)
            let hasName: Bool = !creatorName.trimmingCharacters(in: .whitespaces).isEmpty
            return validCreator && hasName
        case .details:
            guard let submission else { return false }
            return !submission.activities.isEmpty && !submission.name.isEmpty && !submission.description.isEmpty
        case .data, .prompt, .review:
            return true
        }
    }

    private func move(by delta: Int) {
        message = nil
        if step == .source, delta > 0 { startDraft() }
        guard let next = Step(rawValue: step.rawValue + delta) else { return }
        if delta > 0, step == .details { syncTags() }
        step = next
        if next == .data { refreshAnalysis() }
        if next == .review { syncSignals(); Task { await prepareReview() } }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .source: sourceStep
        case .details: detailsStep
        case .data: dataStep
        case .prompt: promptStep
        case .review: reviewStep
        }
    }

    // MARK: - Source

    private struct Candidate: Identifiable {
        var id: String
        var title: String
        var subtitle: String
    }

    private var componentCandidates: [(Candidate, OverlayComponentReference)] {
        var seen: Set<String> = []
        return project.overlayLayout.elements.compactMap { element in
            guard let reference = element.component?.reference, reference.source != .bundled,
                  seen.insert("\(reference.id)@\(reference.version)|\(reference.digest)").inserted else { return nil }
            let origin = reference.distribution.map { "Remix of \($0.listingId) \($0.version)" }
                ?? (reference.source == .imported ? "Imported" : "Project component")
            return (Candidate(id: "\(reference.id)@\(reference.version)|\(reference.digest)", title: element.component?.displayName ?? reference.id, subtitle: "\(reference.id) \(reference.version) · \(origin)"), reference)
        }
    }

    private var templateCandidates: [(Candidate, OverlayTemplate)] {
        project.overlayTemplates.map { template in
            (Candidate(id: template.id.uuidString, title: template.name, subtitle: "\(template.elements.count) overlay(s)"), template)
        }
    }

    private var sourceStep: some View {
        VStack(alignment: .leading, spacing: EditorTheme.space3) {
            Text("Submissions are prepared on this Mac. Only the files shown in the review step are exported; the project, activity data, videos, bookmarks, API keys and AI chat history are never included.")
                .font(EditorTheme.captionFont)
                .foregroundStyle(EditorTheme.textSecondary)
            if store.snapshot == nil {
                Label("Open the Marketplace catalog once so the activity list and installed components are available for validation.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(EditorTheme.warningYellow)
            }
            GroupBox("Creator") {
                Grid(alignment: .leading, horizontalSpacing: EditorTheme.space2, verticalSpacing: EditorTheme.space2) {
                    GridRow {
                        Text("Creator ID")
                        TextField("lowercase-slug, e.g. your GitHub name", text: $creatorID)
                    }
                    GridRow {
                        Text("Display name")
                        TextField("Shown as the author", text: $creatorName)
                    }
                }
                .font(EditorTheme.bodyFont)
            }
            Picker("Type", selection: $kind) {
                ForEach(Kind.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .onChange(of: kind) { selection = nil }

            let candidates = kind == .component ? componentCandidates.map(\.0) : templateCandidates.map(\.0)
            if candidates.isEmpty {
                Text(kind == .component
                     ? "Add an imported, project or Marketplace component to the current project first. Bundled components cannot be submitted."
                     : "Save a template in the Template pool first.")
                    .font(EditorTheme.bodyFont)
                    .foregroundStyle(EditorTheme.textMuted)
            } else {
                ForEach(candidates) { candidate in
                    Button { selection = candidate.id } label: {
                        HStack {
                            Image(systemName: selection == candidate.id ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(EditorTheme.accentBlue)
                            VStack(alignment: .leading) {
                                Text(candidate.title).font(EditorTheme.bodyStrongFont)
                                Text(candidate.subtitle).font(EditorTheme.captionFont).foregroundStyle(EditorTheme.textMuted)
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func startDraft() {
        let creator = MarketplaceCreator(id: creatorID, name: creatorName.trimmingCharacters(in: .whitespaces))
        let appVersion = MarketplaceBrowser.hostAppVersion
        var draft: MarketplaceSubmission?
        if kind == .component, let reference = componentCandidates.first(where: { $0.0.id == selection })?.1 {
            draft = MarketplaceSubmissionBuilder.draft(
                component: reference, creator: creator, library: store.library, appVersion: appVersion,
                registry: MarketplaceRemixRegistry(library: store.library)
            )
        } else if kind == .template, let template = templateCandidates.first(where: { $0.0.id == selection })?.1 {
            draft = MarketplaceSubmissionBuilder.draft(template: template, creator: creator, appVersion: appVersion)
        }
        if submission?.source != draft?.source || submission?.creator != creator {
            submission = draft
            tagsText = draft?.tags.joined(separator: ", ") ?? ""
            extraSignalsText = ""
            package = nil
        }
    }

    // MARK: - Details

    private func binding<Value>(_ keyPath: WritableKeyPath<MarketplaceSubmission, Value>, default value: Value) -> Binding<Value> {
        Binding(
            get: { submission?[keyPath: keyPath] ?? value },
            set: { submission?[keyPath: keyPath] = $0 }
        )
    }

    @ViewBuilder
    private var detailsStep: some View {
        if let submission {
            VStack(alignment: .leading, spacing: EditorTheme.space3) {
                Grid(alignment: .leading, horizontalSpacing: EditorTheme.space2, verticalSpacing: EditorTheme.space2) {
                    GridRow { Text("Name"); TextField("Name", text: binding(\.name, default: "")) }
                    GridRow { Text("Slug"); TextField("lowercase-slug", text: binding(\.slug, default: "")) }
                    GridRow { Text("Version"); TextField("1.0.0", text: binding(\.version, default: "")) }
                    GridRow { Text("Listing ID"); Text(submission.id).font(EditorTheme.captionFont.monospaced()).textSelection(.enabled) }
                    GridRow { Text("Tags"); TextField("comma-separated, e.g. card, dark", text: $tagsText) }
                    GridRow { Text("Requires app"); TextField("1.0.0", text: binding(\.minAppVersion, default: "")) }
                }
                Text("Description").font(EditorTheme.sectionTitleFont)
                TextEditor(text: binding(\.description, default: ""))
                    .frame(height: 70)
                    .border(EditorTheme.borderSubtle)
                if let remix = submission.remixOf {
                    Label("Remix of \(remix.id) \(remix.version). It keeps the original license and asset credits; the listing records the original.", systemImage: "arrow.triangle.branch")
                        .font(EditorTheme.captionFont)
                        .foregroundStyle(EditorTheme.textSecondary)
                }
                activityPicker
                licenseEditor
            }
            .font(EditorTheme.bodyFont)
        }
    }

    private var activityPicker: some View {
        VStack(alignment: .leading, spacing: EditorTheme.space1) {
            Text("Activities").font(EditorTheme.sectionTitleFont)
            let activities = store.snapshot?.taxonomy.activities ?? []
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), alignment: .leading)], alignment: .leading) {
                ForEach(activities, id: \.id) { activity in
                    Toggle(activity.name, isOn: Binding(
                        get: { submission?.activities.contains(activity.id) ?? false },
                        set: { on in
                            submission?.activities.removeAll { $0 == activity.id }
                            if on { submission?.activities.append(activity.id) }
                        }
                    ))
                    .toggleStyle(.checkbox)
                }
            }
        }
    }

    private var licenseEditor: some View {
        VStack(alignment: .leading, spacing: EditorTheme.space1) {
            HStack {
                Text("License").font(EditorTheme.sectionTitleFont)
                Picker("", selection: Binding(
                    get: { submission?.license ?? "MIT" },
                    set: { license in
                        guard var current = submission else { return }
                        current.license = license
                        current.licenseText = MarketplaceSubmissionBuilder.licenseText(for: license, holder: current.creator.name)
                        submission = current
                    }
                )) {
                    ForEach(licenseOptions, id: \.self) { Text($0).tag($0) }
                }
                .frame(width: 180)
                .disabled(submission?.remixOf != nil)
            }
            TextEditor(text: binding(\.licenseText, default: ""))
                .font(EditorTheme.captionFont.monospaced())
                .frame(height: 110)
                .border(EditorTheme.borderSubtle)
        }
    }

    private func syncTags() {
        submission?.tags = tagsText.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty }
            .reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
    }

    // MARK: - Data and credits

    private func refreshAnalysis() {
        guard let current = submission, let activities = store.snapshot?.activitiesData else { return }
        analysis = MarketplaceSubmissionBuilder.analyze(current, library: store.library, activitiesData: activities)
        submission?.credits = MarketplaceSubmissionBuilder.mergeCredits(current.credits, slots: analysis.creditSlots)
        if current.requiredSignals.isEmpty, current.optionalSignals.isEmpty {
            submission?.requiredSignals = analysis.boundSignals
        }
    }

    private var dataStep: some View {
        VStack(alignment: .leading, spacing: EditorTheme.space3) {
            dependencySection
            signalSection
            creditSection
        }
        .font(EditorTheme.bodyFont)
    }

    @ViewBuilder
    private var dependencySection: some View {
        ForEach(analysis.diagnostics, id: \.description) { diagnostic in
            Label(diagnostic.message, systemImage: "xmark.octagon").foregroundStyle(EditorTheme.warningYellow)
        }
        if !analysis.dependencies.isEmpty {
            Text("Components in this template").font(EditorTheme.sectionTitleFont)
            ForEach(analysis.dependencies, id: \.key) { dependency in
                Text(Self.dependencyLabel(dependency))
                    .font(EditorTheme.captionFont)
                    .foregroundStyle(EditorTheme.textSecondary)
            }
        }
    }

    private static func dependencyLabel(_ dependency: MarketplaceDependency) -> String {
        "\(dependency.id) \(dependency.version) — \(dependency.source.rawValue)"
    }

    private var allSignals: [String] {
        let required: [String] = submission?.requiredSignals ?? []
        let optional: [String] = submission?.optionalSignals ?? []
        return Set(required + optional + analysis.boundSignals).sorted()
    }

    @ViewBuilder
    private var signalSection: some View {
        Text("Data requirements").font(EditorTheme.sectionTitleFont)
        Text("Signals the bindings use. Mark a signal optional when the overlay still works without it.")
            .font(EditorTheme.captionFont)
            .foregroundStyle(EditorTheme.textMuted)
        ForEach(allSignals, id: \.self) { signal in
            signalRow(signal)
        }
        TextField("Other optional signals selected by parameters, comma-separated", text: $extraSignalsText)
    }

    private func signalRow(_ signal: String) -> some View {
        Picker(signal, selection: signalBinding(signal)) {
            Text("Required").tag(0)
            Text("Optional").tag(1)
        }
        .pickerStyle(.segmented)
        .frame(width: 460)
    }

    private func signalBinding(_ signal: String) -> Binding<Int> {
        Binding(
            get: { submission?.optionalSignals.contains(signal) == true ? 1 : 0 },
            set: { optional in
                submission?.requiredSignals.removeAll { $0 == signal }
                submission?.optionalSignals.removeAll { $0 == signal }
                if optional == 1 {
                    submission?.optionalSignals.append(signal)
                } else {
                    submission?.requiredSignals.append(signal)
                }
            }
        )
    }

    private var credits: [MarketplaceCredit] { submission?.credits ?? [] }

    @ViewBuilder
    private var creditSection: some View {
        Text("Asset credits").font(EditorTheme.sectionTitleFont)
        if credits.isEmpty {
            Text("No images need credit.").font(EditorTheme.captionFont).foregroundStyle(EditorTheme.textMuted)
        }
        ForEach(Array(credits.indices), id: \.self) { index in
            creditRow(index)
        }
    }

    private func creditRow(_ index: Int) -> some View {
        let credit = credits[index]
        let title: String = credit.component.map { "\($0) · \(credit.asset)" } ?? credit.asset
        return VStack(alignment: .leading, spacing: 2) {
            Text(title).font(EditorTheme.captionFont.monospaced())
            HStack {
                TextField("Author", text: creditBinding(index, \.author))
                TextField("SPDX license", text: creditBinding(index, \.license)).frame(width: 140)
                TextField("Source URL (optional)", text: creditSourceBinding(index))
            }
        }
    }

    private func creditSourceBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: { submission?.credits[safe: index]?.source ?? "" },
            set: { submission?.credits[index].source = $0.isEmpty ? nil : $0 }
        )
    }

    private func creditBinding(_ index: Int, _ keyPath: WritableKeyPath<MarketplaceCredit, String>) -> Binding<String> {
        Binding(
            get: { submission?.credits[safe: index]?[keyPath: keyPath] ?? "" },
            set: { submission?.credits[index][keyPath: keyPath] = $0 }
        )
    }

    private func syncSignals() {
        let extra = extraSignalsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        for signal in extra where !(submission?.requiredSignals.contains(signal) ?? true) && !(submission?.optionalSignals.contains(signal) ?? true) {
            submission?.optionalSignals.append(signal)
        }
        submission?.requiredSignals.sort()
        submission?.optionalSignals.sort()
    }

    // MARK: - Prompt

    private var promptStep: some View {
        VStack(alignment: .leading, spacing: EditorTheme.space3) {
            Toggle("Publish the design prompt", isOn: Binding(
                get: { submission?.prompt != nil },
                set: { submission?.prompt = $0 ? (submission?.prompt ?? .init(text: "")) : nil }
            ))
            .toggleStyle(.switch)
            Text("Optional. The prompt is published as plain text in prompt.md under its own license. Readers see it as untrusted text; viewing or installing never runs it. Remove anything private before publishing — chat history is never included automatically.")
                .font(EditorTheme.captionFont)
                .foregroundStyle(EditorTheme.textSecondary)
            if submission?.prompt != nil {
                Text("Prompt").font(EditorTheme.sectionTitleFont)
                TextEditor(text: promptBinding(\.text)).frame(height: 140).border(EditorTheme.borderSubtle)
                Text("Iteration notes").font(EditorTheme.sectionTitleFont)
                TextEditor(text: promptBinding(\.notes)).frame(height: 80).border(EditorTheme.borderSubtle)
                HStack {
                    TextField("Prompt license (SPDX)", text: promptBinding(\.license)).frame(width: 200)
                    TextField("Tool (optional), e.g. Claude", text: promptBinding(\.tool))
                }
            }
        }
        .font(EditorTheme.bodyFont)
    }

    private func promptBinding(_ keyPath: WritableKeyPath<MarketplaceSubmission.Prompt, String>) -> Binding<String> {
        Binding(
            get: { submission?.prompt?[keyPath: keyPath] ?? "" },
            set: { submission?.prompt?[keyPath: keyPath] = $0 }
        )
    }

    // MARK: - Review

    @MainActor
    private func prepareReview() async {
        guard let current = submission else { return }
        if current.thumbnail.isEmpty {
            isRendering = true
            let rendered = await MarketplaceSubmissionThumbnail.render(current.source)
            isRendering = false
            if let rendered { submission?.thumbnail = rendered }
        }
        rebuildPackage()
    }

    private func rebuildPackage() {
        guard let current = submission, let snapshot = store.snapshot else { return }
        do {
            let known = Set(snapshot.index.listings.map { "\($0.id)@\($0.version)" })
            package = try MarketplaceSubmissionBuilder.prepare(current, library: store.library, activitiesData: snapshot.activitiesData, knownListings: known)
            acknowledged = false
            previewPath = previewPath.flatMap { package?.files[$0] == nil ? nil : $0 } ?? "manifest.json"
        } catch {
            package = nil
            message = MarketplaceStore.explain(error)
        }
    }

    @ViewBuilder
    private var reviewStep: some View {
        VStack(alignment: .leading, spacing: EditorTheme.space3) {
            HStack(spacing: EditorTheme.space2) {
                Text("Thumbnail").font(EditorTheme.sectionTitleFont)
                if isRendering { ProgressView().controlSize(.small) }
                Spacer()
                Button("Render with Sample Data") {
                    submission?.thumbnail = Data()
                    Task { await prepareReview() }
                }
                Button("Choose PNG…") { chooseImage(preview: false) }
                Button(submission?.preview == nil ? "Add Preview…" : "Remove Preview") {
                    if submission?.preview == nil { chooseImage(preview: true) } else { submission?.preview = nil; rebuildPackage() }
                }
            }
            if let data = submission?.thumbnail, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).frame(height: 120)
                    .background(Color.black.opacity(0.45))
            } else if !isRendering {
                Text("No thumbnail yet. Rendering needs the Skia renderer; otherwise choose a PNG.")
                    .font(EditorTheme.captionFont).foregroundStyle(EditorTheme.warningYellow)
            }

            if let package {
                validation(package)
                privacy(package)
                files(package)
            }
            if let exported {
                HStack {
                    Label("Exported to \(exported.lastPathComponent)", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(EditorTheme.successGreen)
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([exported]) }
                }
                Text("Open a pull request that adds the release folder to the content repository. Reviewers check design quality, accuracy, rights and privacy before it is listed.")
                    .font(EditorTheme.captionFont).foregroundStyle(EditorTheme.textSecondary)
            }
        }
        .font(EditorTheme.bodyFont)
    }

    @ViewBuilder
    private func validation(_ package: MarketplaceSubmissionBuilder.Package) -> some View {
        if package.isValid {
            Label("Passes the catalog validator.", systemImage: "checkmark.seal").foregroundStyle(EditorTheme.successGreen)
        } else {
            Text("Fix before exporting").font(EditorTheme.sectionTitleFont)
            ForEach(package.diagnostics, id: \.description) { diagnostic in
                Label("\(diagnostic.field.isEmpty ? diagnostic.file : diagnostic.field): \(diagnostic.message)", systemImage: "xmark.octagon")
                    .font(EditorTheme.captionFont)
                    .foregroundStyle(EditorTheme.warningYellow)
                    .textSelection(.enabled)
            }
        }
    }

    @ViewBuilder
    private func privacy(_ package: MarketplaceSubmissionBuilder.Package) -> some View {
        if !package.findings.isEmpty {
            Text("Privacy review").font(EditorTheme.sectionTitleFont)
            ForEach(package.findings) { finding in
                Label("\(finding.location): \(finding.kind.rawValue) — \(finding.excerpt)", systemImage: "eye.trianglebadge.exclamationmark")
                    .font(EditorTheme.captionFont)
                    .foregroundStyle(EditorTheme.warningYellow)
            }
            Toggle("I reviewed these details and want to publish them", isOn: $acknowledged)
                .toggleStyle(.checkbox)
        }
    }

    private func files(_ package: MarketplaceSubmissionBuilder.Package) -> some View {
        VStack(alignment: .leading, spacing: EditorTheme.space2) {
            Text("Public files (\(package.directory))").font(EditorTheme.sectionTitleFont)
            HStack(alignment: .top, spacing: EditorTheme.space3) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(package.files.keys.sorted(), id: \.self) { path in
                        Button {
                            previewPath = path
                        } label: {
                            HStack {
                                Text(path).font(EditorTheme.captionFont.monospaced())
                                Spacer()
                                Text(MarketplaceListingDetailFormat.bytes(package.files[path]?.count ?? 0))
                                    .font(EditorTheme.captionFont).foregroundStyle(EditorTheme.textMuted)
                            }
                            .padding(.vertical, 2)
                            .background(previewPath == path ? EditorTheme.surfaceSelected : Color.clear)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(width: 240)
                filePreview(package)
            }
        }
    }

    @ViewBuilder
    private func filePreview(_ package: MarketplaceSubmissionBuilder.Package) -> some View {
        let data = previewPath.flatMap { package.files[$0] } ?? Data()
        if Self.isImagePath(previewPath), let image = NSImage(data: data) {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: .infinity, maxHeight: 220)
        } else {
            ScrollView {
                Text(String(decoding: data.prefix(64 * 1024), as: UTF8.self))
                    .font(EditorTheme.captionFont.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 220)
            .background(EditorTheme.surfaceRaised)
        }
    }

    private func chooseImage(preview: Bool) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = try? Data(contentsOf: url), let png = MarketplaceSubmissionThumbnail.cleanPNG(data) else {
            message = "That image could not be read."
            return
        }
        if preview { submission?.preview = png } else { submission?.thumbnail = png }
        rebuildPackage()
    }

    private func export() {
        guard let package, let submission else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Export Here"
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        do {
            exported = try MarketplaceSubmissionBuilder.export(package, submission: submission, to: folder)
            message = nil
        } catch {
            message = MarketplaceStore.explain(error)
        }
    }
}

enum MarketplaceListingDetailFormat {
    static func bytes(_ count: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(count), countStyle: .file)
    }
}

/// Thumbnails rendered locally from the shared synthetic workout, and chosen
/// images re-encoded as PNG without metadata.
enum MarketplaceSubmissionThumbnail {
    static let sampleElapsedTime: TimeInterval = 420

    static func render(_ source: MarketplaceSubmission.Source) async -> Data? {
        let activity = ComponentAuthoringFixture.workout()
        switch source {
        case .component(let reference):
            #if canImport(CSkiaBridge)
            guard let definition = OverlayComponentRegistry.definition(for: reference) else { return nil }
            let parameters = (try? ComponentCommandRunner.validatedParameters([:], definition: definition)) ?? [:]
            return try? ComponentCommandRunner.renderPNG(
                reference: reference,
                parameters: parameters,
                activity: activity,
                elapsedTime: sampleElapsedTime,
                weather: ComponentAuthoringFixture.weather,
                scale: 2
            ).png
            #else
            _ = reference
            return nil
            #endif
        case .template(let template):
            let reference = template.referenceResolution
            let width = 1280.0
            let height = reference.map { width * Double($0.height) / Double(max($0.width, 1)) } ?? 720
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("marketplace-thumbnail-\(UUID().uuidString).png")
            defer { try? FileManager.default.removeItem(at: url) }
            do {
                try await SwiftUIOverlayVideoExporter.exportFramePNG(
                    overlayLayout: template.layout,
                    activity: activity,
                    elapsedTime: sampleElapsedTime,
                    size: CGSize(width: width, height: min(height.rounded(), 4096)),
                    outputURL: url,
                    weatherPayload: ComponentAuthoringFixture.weather
                )
                return try cleanPNG(Data(contentsOf: url))
            } catch {
                return nil
            }
        }
    }

    /// Decodes any image and writes a PNG without text or EXIF metadata,
    /// scaled down to the catalog's 4096 px limit.
    static func cleanPNG(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: MarketplaceCatalogBuilder.maximumImageDimension,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
