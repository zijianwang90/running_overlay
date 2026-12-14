import AppKit
import SwiftUI

/// The in-app Marketplace module (ADR 0020, Marketplaces M3 and M4):
/// Discover, Components, Templates and My Library over the verified catalog,
/// with local search and filters, version details, explicit installation
/// and template application.
struct MarketplaceView: View {
    enum Section: Hashable {
        case discover
        case components
        case templates
        case library
    }

    @EnvironmentObject private var store: MarketplaceStore
    @EnvironmentObject private var project: ProjectDocument
    @State private var section: Section? = .discover
    @State private var query = MarketplaceBrowser.Query()
    @State private var selectedID: String?
    @State private var isSubmitting = false

    private let columns = [GridItem(.adaptive(minimum: 190, maximum: 260), spacing: EditorTheme.space3)]

    var body: some View {
        NavigationSplitView {
            List(selection: $section) {
                Label("Discover", systemImage: "sparkles").tag(Section.discover)
                Label("Components", systemImage: "square.stack.3d.up").tag(Section.components)
                Label("Templates", systemImage: "rectangle.3.group").tag(Section.templates)
                Label("My Library", systemImage: "tray.full")
                    .badge(store.updates.count)
                    .tag(Section.library)
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 180)
        } content: {
            VStack(spacing: 0) {
                statusBanner
                content
            }
            .navigationSplitViewColumnWidth(min: 420, ideal: 560)
            .toolbar { filterToolbar }
        } detail: {
            if let selectedID, let listing = store.listing(id: selectedID) {
                MarketplaceListingDetail(listingID: listing.id)
            } else if let selectedID, let item = store.installedItems.first(where: { $0.id == selectedID }) {
                MarketplaceDelistedDetail(item: item)
            } else {
                ContentUnavailableView("Select an Item", systemImage: "square.grid.2x2", description: Text("Details, versions and installation appear here."))
            }
        }
        .searchable(text: $query.text, placement: .toolbar, prompt: "Search components, templates and activities")
        .onAppear { store.open() }
        .onChange(of: section) { selectedID = nil }
        .sheet(isPresented: $isSubmitting) {
            MarketplaceSubmissionView()
                .environmentObject(store)
                .environmentObject(project)
        }
        .alert(item: $store.notice) { notice in
            Alert(title: Text(notice.title), message: Text(notice.message))
        }
        .frame(minWidth: 960, minHeight: 600)
    }

    // MARK: - Status

    @ViewBuilder
    private var statusBanner: some View {
        if let error = store.refreshError {
            let date = store.catalogDate?.formatted(date: .abbreviated, time: .shortened)
            banner(
                systemImage: "wifi.exclamationmark",
                tint: EditorTheme.warningYellow,
                text: date.map { "Showing the catalog saved \($0). Downloads are unavailable: \(error)" }
                    ?? "The Marketplace is unavailable: \(error) Local imports in the Overlay Pool still work."
            ) {
                Button("Retry") { Task { await store.refresh() } }
                    .disabled(store.isRefreshing)
            }
        } else if store.snapshot == nil, store.isRefreshing {
            banner(systemImage: "arrow.down.circle", tint: EditorTheme.accentBlue, text: "Loading the Marketplace catalog…") {
                ProgressView().controlSize(.small)
            }
        }
    }

    private func banner(systemImage: String, tint: Color, text: String, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: EditorTheme.space2) {
            Image(systemName: systemImage).foregroundStyle(tint)
            Text(text)
                .font(EditorTheme.captionFont)
                .foregroundStyle(EditorTheme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .padding(EditorTheme.space2)
        .background(EditorTheme.surfaceRaised)
    }

    // MARK: - Filters

    @ToolbarContentBuilder
    private var filterToolbar: some ToolbarContent {
        ToolbarItemGroup {
            let listings = store.latestListings
            Menu {
                Button("All Activities") { query.activity = nil }
                Divider()
                ForEach(MarketplaceBrowser.activities(in: listings, taxonomy: taxonomy), id: \.id) { activity in
                    Button(activity.name) { query.activity = activity.id }
                }
            } label: {
                Label(query.activity.map(store.activityName) ?? "All Activities", systemImage: "figure.run")
            }
            .help("Filter by activity")

            let tags = MarketplaceBrowser.tags(in: listings)
            if !tags.isEmpty {
                Menu {
                    Button("All Tags") { query.tag = nil }
                    Divider()
                    ForEach(tags, id: \.self) { tag in
                        Button(tag) { query.tag = tag }
                    }
                } label: {
                    Label(query.tag ?? "All Tags", systemImage: "tag")
                }
                .help("Filter by tag")
            }

            Button {
                Task { await store.refresh() }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .disabled(store.isRefreshing)
            .help("Fetch the latest catalog")

            Button {
                isSubmitting = true
            } label: {
                Label("Prepare Submission…", systemImage: "square.and.arrow.up")
            }
            .help("Package a component or template for review; nothing is uploaded")
        }
    }

    private var taxonomy: MarketplaceActivityTaxonomy {
        store.snapshot?.taxonomy ?? MarketplaceActivityTaxonomy(groups: [], activities: [])
    }

    private var isFiltering: Bool {
        !query.text.trimmingCharacters(in: .whitespaces).isEmpty || query.activity != nil || query.tag != nil
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch section ?? .discover {
        case .library:
            libraryList
        case .discover where !isFiltering:
            discover
        case .discover:
            grid(MarketplaceBrowser.filter(store.latestListings, query: query, taxonomy: taxonomy))
        case .components:
            grid(MarketplaceBrowser.filter(store.latestListings, query: query(of: .component), taxonomy: taxonomy))
        case .templates:
            grid(MarketplaceBrowser.filter(store.latestListings, query: query(of: .template), taxonomy: taxonomy))
        }
    }

    private func query(of type: MarketplaceListingManifest.Kind) -> MarketplaceBrowser.Query {
        var typed = query
        typed.type = type
        return typed
    }

    @ViewBuilder
    private var discover: some View {
        if let snapshot = store.snapshot {
            let collections = MarketplaceBrowser.discover(snapshot)
            ScrollView {
                VStack(alignment: .leading, spacing: EditorTheme.space5) {
                    ForEach(collections) { collection in
                        VStack(alignment: .leading, spacing: EditorTheme.space2) {
                            Text(collection.name).font(EditorTheme.sectionTitleFont)
                            if let description = collection.description {
                                Text(description)
                                    .font(EditorTheme.captionFont)
                                    .foregroundStyle(EditorTheme.textMuted)
                            }
                            cards(collection.listings)
                        }
                    }
                    VStack(alignment: .leading, spacing: EditorTheme.space2) {
                        Text("All Items").font(EditorTheme.sectionTitleFont)
                        cards(store.latestListings)
                    }
                }
                .padding(EditorTheme.space4)
            }
        } else {
            emptyCatalog
        }
    }

    @ViewBuilder
    private func grid(_ listings: [MarketplaceIndex.Listing]) -> some View {
        if store.snapshot == nil {
            emptyCatalog
        } else if listings.isEmpty {
            ContentUnavailableView.search
        } else {
            ScrollView {
                cards(listings).padding(EditorTheme.space4)
            }
        }
    }

    private func cards(_ listings: [MarketplaceIndex.Listing]) -> some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: EditorTheme.space3) {
            ForEach(listings, id: \.id) { listing in
                MarketplaceListingCard(listing: listing, isSelected: selectedID == listing.id) {
                    selectedID = listing.id
                }
            }
        }
    }

    private var emptyCatalog: some View {
        ContentUnavailableView {
            Label(store.isRefreshing ? "Loading…" : "No Catalog Yet", systemImage: "shippingbox")
        } description: {
            Text("The catalog is downloaded from the Marketplace the first time this window opens, then kept for offline browsing.")
        }
    }

    @ViewBuilder
    private var libraryList: some View {
        let items = store.installedItems.filter { item in
            guard isFiltering, let listing = store.listing(id: item.id, version: item.version) else { return !isFiltering }
            return !MarketplaceBrowser.filter([listing], query: query, taxonomy: taxonomy).isEmpty
        }
        if store.installedItems.isEmpty {
            ContentUnavailableView("Nothing Installed", systemImage: "tray", description: Text("Components and templates you install appear here and can be used in any project."))
        } else {
            let updates = Dictionary(store.updates.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            List(items, id: \.key, selection: $selectedID) { item in
                MarketplaceLibraryRow(item: item, update: updates[item.id])
                    .tag(item.id)
            }
        }
    }
}

// MARK: - Card

private struct MarketplaceListingCard: View {
    @EnvironmentObject private var store: MarketplaceStore
    let listing: MarketplaceIndex.Listing
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: EditorTheme.space2) {
                MarketplaceImage(listing: listing, path: "thumbnail.png")
                    .frame(height: 110)
                HStack(spacing: EditorTheme.space1) {
                    Text(listing.name)
                        .font(EditorTheme.bodyStrongFont)
                        .foregroundStyle(EditorTheme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if store.installedItems.contains(where: { $0.id == listing.id }) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(EditorTheme.successGreen)
                            .help("Installed")
                    }
                }
                Text("\(listing.type == .component ? "Component" : "Template") · \(listing.creator.name)")
                    .font(EditorTheme.captionFont)
                    .foregroundStyle(EditorTheme.textMuted)
                    .lineLimit(1)
                Text(listing.activities.prefix(3).map(store.activityName).joined(separator: " · "))
                    .font(EditorTheme.captionFont)
                    .foregroundStyle(EditorTheme.textSecondary)
                    .lineLimit(1)
            }
            .padding(EditorTheme.space2)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? EditorTheme.surfaceSelected : EditorTheme.surfaceRaised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isSelected ? EditorTheme.accentBlue : EditorTheme.borderSubtle, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A verified release image, loaded from the cache or the origin.
private struct MarketplaceImage: View {
    @EnvironmentObject private var store: MarketplaceStore
    let listing: MarketplaceIndex.Listing
    let path: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.black.opacity(0.45))
            if let data = store.image(path, of: listing), let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .padding(EditorTheme.space1)
            } else {
                Image(systemName: listing.type == .component ? "square.stack.3d.up" : "rectangle.3.group")
                    .font(.system(size: 22))
                    .foregroundStyle(EditorTheme.textMuted)
            }
        }
        .task(id: "\(listing.id)@\(listing.version)/\(path)") {
            await store.loadImage(path, of: listing)
        }
    }
}

// MARK: - Library row

private struct MarketplaceLibraryRow: View {
    @EnvironmentObject private var store: MarketplaceStore
    @EnvironmentObject private var project: ProjectDocument
    let item: MarketplaceLibrary.Item
    let update: MarketplaceLibrary.Update?

    var body: some View {
        HStack(spacing: EditorTheme.space3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(store.listing(id: item.id, version: item.version)?.name ?? item.id)
                    .font(EditorTheme.bodyStrongFont)
                Text("\(item.version) · \(item.explicit ? "Installed" : "Required by an installed template")")
                    .font(EditorTheme.captionFont)
                    .foregroundStyle(EditorTheme.textMuted)
                if let update, update.installedVersion == item.version {
                    Text("Version \(update.availableVersion) is available")
                        .font(EditorTheme.captionFont)
                        .foregroundStyle(EditorTheme.accentBlue)
                }
            }
            Spacer()
            if item.type == .component {
                Button("Add to Project") { store.addToProject(item, project: project) }
            } else {
                MarketplaceTemplateActions(item: item, prominent: false)
            }
            if item.explicit {
                Button("Uninstall", role: .destructive) { store.uninstall(item) }
            }
        }
        .padding(.vertical, EditorTheme.space1)
    }
}

// MARK: - Detail

private struct MarketplaceListingDetail: View {
    @EnvironmentObject private var store: MarketplaceStore
    @EnvironmentObject private var project: ProjectDocument
    let listingID: String
    @State private var selectedVersion: String?
    @State private var confirmingInstall: MarketplaceIndex.Listing?

    var body: some View {
        let versions = store.snapshot.map { MarketplaceBrowser.versions(of: listingID, in: $0.index) } ?? []
        if let listing = versions.first(where: { $0.version == selectedVersion }) ?? versions.first {
            ScrollView {
                VStack(alignment: .leading, spacing: EditorTheme.space4) {
                    MarketplaceImage(listing: listing, path: listing.preview == nil ? "thumbnail.png" : "preview.png")
                        .frame(height: 220)
                    header(listing)
                    actions(listing)
                    MarketplaceListingExtras(listing: listing)
                    Text(listing.description)
                        .font(EditorTheme.bodyFont)
                        .foregroundStyle(EditorTheme.textSecondary)
                        .textSelection(.enabled)
                    facts(listing)
                    inventorySection(listing)
                    versionList(versions, selected: listing.version)
                }
                .padding(EditorTheme.space4)
            }
            .id(listingID)
        }
    }

    private func header(_ listing: MarketplaceIndex.Listing) -> some View {
        VStack(alignment: .leading, spacing: EditorTheme.space1) {
            Text(listing.name).font(EditorTheme.panelTitleFont)
            Text("\(listing.type == .component ? "Component" : "Template") by \(listing.creator.name) · \(listing.version)")
                .font(EditorTheme.captionFont)
                .foregroundStyle(EditorTheme.textMuted)
            Text(listing.id)
                .font(EditorTheme.captionFont.monospaced())
                .foregroundStyle(EditorTheme.textMuted)
                .textSelection(.enabled)
        }
    }

    @ViewBuilder
    private func actions(_ listing: MarketplaceIndex.Listing) -> some View {
        let key = "\(listing.id)@\(listing.version)"
        HStack(spacing: EditorTheme.space2) {
            if let item = store.installedItem(id: listing.id, version: listing.version) {
                Label(item.explicit ? "Installed" : "Installed as a dependency", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(EditorTheme.successGreen)
                if item.type == .component {
                    Button("Add to Project") { store.addToProject(item, project: project) }
                        .buttonStyle(.borderedProminent)
                } else {
                    MarketplaceTemplateActions(item: item, prominent: true)
                }
                if item.explicit {
                    Button("Uninstall", role: .destructive) { store.uninstall(item) }
                } else if listing.type == .component {
                    Button("Install") { store.install(listing) }
                        .help("Keep this component even if the template that needs it is removed")
                }
            } else {
                switch MarketplaceBrowser.availability(of: listing) {
                case .available:
                    if store.installingKey == key {
                        ProgressView().controlSize(.small)
                        Text("Installing…").font(EditorTheme.captionFont)
                    } else if listing.type == .template {
                        installAllButton(listing)
                    } else {
                        Button("Install") { store.install(listing) }
                            .buttonStyle(.borderedProminent)
                            .disabled(store.installingKey != nil)
                    }
                case .requiresApp(let version):
                    Label("Requires Running Overlay Studio \(version) or later", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(EditorTheme.warningYellow)
                }
            }
        }
        .font(EditorTheme.bodyFont)
        .confirmationDialog(
            confirmingInstall.map { "Install \($0.name)?" } ?? "",
            isPresented: Binding(get: { confirmingInstall != nil }, set: { if !$0 { confirmingInstall = nil } }),
            presenting: confirmingInstall
        ) { listing in
            Button("Install All") { store.install(listing) }
        } message: { listing in
            Text(installSummary(listing))
        }
        if store.refreshError != nil, store.installedItem(id: listing.id, version: listing.version) == nil {
            Text("Installing needs a connection to the Marketplace.")
                .font(EditorTheme.captionFont)
                .foregroundStyle(EditorTheme.textMuted)
        }
    }

    @ViewBuilder
    private func installAllButton(_ listing: MarketplaceIndex.Listing) -> some View {
        if let inventory = store.inventory(of: listing), inventory.isComplete {
            Button("Install All…") { confirmingInstall = listing }
                .buttonStyle(.borderedProminent)
                .disabled(store.installingKey != nil)
            Text(Self.bytes(inventory.totalDownloadBytes))
                .font(EditorTheme.captionFont)
                .foregroundStyle(EditorTheme.textMuted)
        } else {
            Label("A component this template needs is not in the catalog.", systemImage: "exclamationmark.triangle")
                .foregroundStyle(EditorTheme.warningYellow)
        }
    }

    private func installSummary(_ listing: MarketplaceIndex.Listing) -> String {
        guard let inventory = store.inventory(of: listing) else { return "" }
        let downloads = inventory.downloads.map { "\($0.name) \($0.dependency.version)" }
        var lines = ["Downloads the template\(downloads.isEmpty ? "" : " and \(downloads.count) component(s): \(downloads.joined(separator: ", "))") — \(Self.bytes(inventory.totalDownloadBytes)) in total."]
        let ready = inventory.entries.filter { $0.status != .unavailable && !inventory.downloads.contains($0) }
        if !ready.isEmpty {
            lines.append("Already available: \(ready.map { "\($0.name) (\(Self.label($0.status)))" }.joined(separator: ", ")).")
        }
        lines.append("Installing does not change your project. Apply the template afterwards.")
        return lines.joined(separator: "\n\n")
    }

    static func label(_ status: MarketplaceBrowser.TemplateInventory.Status) -> String {
        switch status {
        case .bundled: "bundled with the app"
        case .embedded: "embedded in the template"
        case .installed: "installed"
        case .download(let size): "download, \(bytes(size))"
        case .unavailable: "not in the catalog"
        }
    }

    static func bytes(_ count: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(count), countStyle: .file)
    }

    @ViewBuilder
    private func inventorySection(_ listing: MarketplaceIndex.Listing) -> some View {
        if let inventory = store.inventory(of: listing), !inventory.entries.isEmpty {
            VStack(alignment: .leading, spacing: EditorTheme.space2) {
                Text("Components").font(EditorTheme.sectionTitleFont)
                ForEach(inventory.entries) { entry in
                    HStack(alignment: .firstTextBaseline, spacing: EditorTheme.space2) {
                        Image(systemName: Self.symbol(entry.status))
                            .foregroundStyle(entry.status == .unavailable ? EditorTheme.warningYellow : EditorTheme.textMuted)
                            .frame(width: 16)
                        Text("\(entry.name) \(entry.dependency.version)")
                            .font(EditorTheme.captionFont)
                            .foregroundStyle(EditorTheme.textSecondary)
                        Spacer()
                        Text(Self.label(entry.status))
                            .font(EditorTheme.captionFont)
                            .foregroundStyle(EditorTheme.textMuted)
                    }
                }
            }
        }
    }

    private static func symbol(_ status: MarketplaceBrowser.TemplateInventory.Status) -> String {
        switch status {
        case .bundled: "app.badge.checkmark"
        case .embedded: "doc.badge.gearshape"
        case .installed: "checkmark.circle"
        case .download: "arrow.down.circle"
        case .unavailable: "exclamationmark.triangle"
        }
    }

    private func facts(_ listing: MarketplaceIndex.Listing) -> some View {
        VStack(alignment: .leading, spacing: EditorTheme.space2) {
            fact("Activities", listing.activities.map(store.activityName).joined(separator: ", "))
            if !listing.tags.isEmpty {
                fact("Tags", listing.tags.joined(separator: ", "))
            }
            fact("License", listing.license)
            fact("Required data", listing.dataRequirements.required.isEmpty ? "None" : listing.dataRequirements.required.joined(separator: ", "))
            if !listing.dataRequirements.optional.isEmpty {
                fact("Optional data", listing.dataRequirements.optional.joined(separator: ", "))
            }
            activityFit(listing.dataRequirements)
            if let template = listing.template {
                fact("Layout", "\(template.componentInstanceCount) component instance(s)\(template.aspectRatio.map { " · \($0)" } ?? "")")
            }
            if let remix = listing.remixOf {
                fact("Remix of", "\(remix.id) \(remix.version)")
            }
            if let prompt = listing.prompt {
                fact("Design prompt", "Published under \(prompt.license)\(prompt.tool.map { " · \($0)" } ?? "")")
            }
            ForEach(Array(listing.credits.enumerated()), id: \.offset) { _, credit in
                fact("Credit", "\(credit.asset): \(credit.author) (\(credit.license))")
            }
            fact("Size", ByteCountFormatter.string(fromByteCount: Int64(listing.artifact.size), countStyle: .file))
            fact("Requires", "Running Overlay Studio \(listing.compatibility.minAppVersion) or later")
        }
    }

    /// How the current project's activity matches the listing's declared
    /// data. Shown only when an activity is loaded; never blocks installing.
    @ViewBuilder
    private func activityFit(_ requirements: MarketplaceDataRequirements) -> some View {
        if !project.activity.records.isEmpty {
            let required = OverlayComponentSignalAvailability.missing(requirements.required, in: project.activity)
            let optional = OverlayComponentSignalAvailability.missing(requirements.optional, in: project.activity)
            if required.isEmpty && optional.isEmpty {
                fact("This activity", "Has all declared data")
            } else {
                activityGaps(required: required, optional: optional)
            }
        }
    }

    private func activityGaps(required: [String], optional: [String]) -> some View {
        VStack(alignment: .leading, spacing: EditorTheme.space1) {
            if !required.isEmpty {
                fact("Missing here", required.joined(separator: ", "), valueColor: EditorTheme.warningYellow)
            }
            if !optional.isEmpty {
                fact("Optional, absent", optional.joined(separator: ", "))
            }
            Text("Based on the activity loaded in the project. Missing values show as “--” or are hidden.")
                .font(EditorTheme.captionFont)
                .foregroundStyle(EditorTheme.textMuted)
        }
    }

    private func fact(_ label: String, _ value: String, valueColor: Color = EditorTheme.textSecondary) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: EditorTheme.space2) {
            Text(label)
                .font(EditorTheme.captionFont)
                .foregroundStyle(EditorTheme.textMuted)
                .frame(width: 100, alignment: .leading)
            Text(value)
                .font(EditorTheme.captionFont)
                .foregroundStyle(valueColor)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func versionList(_ versions: [MarketplaceIndex.Listing], selected: String) -> some View {
        VStack(alignment: .leading, spacing: EditorTheme.space2) {
            Text("Versions").font(EditorTheme.sectionTitleFont)
            ForEach(versions, id: \.version) { version in
                Button {
                    selectedVersion = version.version
                } label: {
                    HStack {
                        Text(version.version).font(EditorTheme.numericFont)
                        if version.version == versions.first?.version {
                            Text("Latest").font(EditorTheme.captionFont).foregroundStyle(EditorTheme.accentBlue)
                        }
                        Spacer()
                        if store.installedItem(id: version.id, version: version.version) != nil {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(EditorTheme.successGreen)
                        }
                        if version.version == selected {
                            Image(systemName: "chevron.left").foregroundStyle(EditorTheme.textMuted)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// An installed release that the current catalog no longer lists.
private struct MarketplaceDelistedDetail: View {
    @EnvironmentObject private var store: MarketplaceStore
    @EnvironmentObject private var project: ProjectDocument
    @EnvironmentObject private var drafts: ComponentDraftLibrary
    let item: MarketplaceLibrary.Item

    var body: some View {
        VStack(alignment: .leading, spacing: EditorTheme.space3) {
            Text(item.id).font(EditorTheme.panelTitleFont)
            Text("\(item.version) is installed but no longer listed in the catalog. Installed copies keep working.")
                .font(EditorTheme.bodyFont)
                .foregroundStyle(EditorTheme.textSecondary)
            HStack {
                if item.type == .component {
                    Button("Add to Project") { store.addToProject(item, project: project) }
                    Button("Duplicate as Draft") { store.duplicate(item, drafts: drafts, withAI: false) }
                } else {
                    MarketplaceTemplateActions(item: item, prominent: false)
                }
                if item.explicit {
                    Button("Uninstall", role: .destructive) { store.uninstall(item) }
                }
                Button("Report a Problem…") { store.report(id: item.id, version: item.version) }
            }
            Spacer()
        }
        .padding(EditorTheme.space4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Apply and save actions for an installed template. Applying replaces the
/// overlay layout, so a non-empty layout asks first; either way it is one
/// undo point.
private struct MarketplaceTemplateActions: View {
    @EnvironmentObject private var store: MarketplaceStore
    @EnvironmentObject private var project: ProjectDocument
    let item: MarketplaceLibrary.Item
    let prominent: Bool
    @State private var confirmingApply = false

    var body: some View {
        Group {
            if prominent {
                applyButton.buttonStyle(.borderedProminent)
            } else {
                applyButton
            }
            Button("Add to My Templates") { store.addTemplateToMyTemplates(item, project: project) }
                .help("Save a copy to the Template pool without changing the project")
        }
        .confirmationDialog("Replace the current overlay layout?", isPresented: $confirmingApply) {
            Button("Apply Template") { store.applyTemplate(item, project: project) }
        } message: {
            Text("The template replaces every overlay in this project. You can undo this.")
        }
    }

    private var applyButton: some View {
        Button("Apply to Project") {
            if project.overlayLayout.elements.isEmpty {
                store.applyTemplate(item, project: project)
            } else {
                confirmingApply = true
            }
        }
    }
}

/// Window menu item that opens the Marketplace window.
struct MarketplaceCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(before: .windowArrangement) {
            Button("Marketplace") {
                openWindow(id: MarketplaceView.windowID)
            }
            .keyboardShortcut("m", modifiers: [.command, .shift])
            Divider()
        }
    }
}

extension MarketplaceView {
    static let windowID = "marketplace"
}
