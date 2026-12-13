import AppKit
import SwiftUI

/// Prompt, JSON, Duplicate, Remix with AI and Report actions for a listing
/// (Marketplace M5). Prompts and JSON are verified release files shown as
/// plain, untrusted text; nothing in them is executed or rendered as Markdown.
struct MarketplaceListingExtras: View {
    @EnvironmentObject private var store: MarketplaceStore
    @EnvironmentObject private var drafts: ComponentDraftLibrary
    let listing: MarketplaceIndex.Listing
    @State private var showingPrompt = false
    @State private var showingJSON = false

    var body: some View {
        VStack(alignment: .leading, spacing: EditorTheme.space2) {
            HStack(spacing: EditorTheme.space2) {
                if listing.prompt != nil {
                    Button(showingPrompt ? "Hide Design Prompt" : "Show Design Prompt") { showingPrompt.toggle() }
                }
                Button("View JSON") { showingJSON = true }
                remixButtons
                Spacer()
                Button("Report a Problem…") { store.report(id: listing.id, version: listing.version) }
                    .help("Opens the Marketplace issue form in your browser with this listing's ID")
            }
            .font(EditorTheme.captionFont)
            if showingPrompt, let prompt = listing.prompt {
                MarketplacePromptBox(listing: listing, prompt: prompt)
            }
        }
        .sheet(isPresented: $showingJSON) {
            MarketplaceJSONSheet(listing: listing)
                .environmentObject(store)
        }
    }

    @ViewBuilder
    private var remixButtons: some View {
        if listing.type == .component, let item = store.installedItem(id: listing.id, version: listing.version) {
            Button("Duplicate as Draft") { store.duplicate(item, drafts: drafts, withAI: false) }
                .help("Creates an editable draft with a new ID; the original stays installed")
            Button("Remix with AI…") { store.duplicate(item, drafts: drafts, withAI: true) }
                .help("Creates a draft, copies a starter prompt and opens AI Component Studio")
        }
    }
}

/// The author's published design prompt as untrusted plain text.
struct MarketplacePromptBox: View {
    @EnvironmentObject private var store: MarketplaceStore
    let listing: MarketplaceIndex.Listing
    let prompt: MarketplaceIndex.PromptReference
    @State private var text: String?
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: EditorTheme.space2) {
            HStack {
                Label(caption, systemImage: "text.quote")
                    .font(EditorTheme.captionFont)
                    .foregroundStyle(EditorTheme.textMuted)
                Spacer()
                Button("Copy Prompt") { copy() }
                    .disabled(text == nil)
            }
            Text("Untrusted text from the author. Viewing or installing never runs it; read it before pasting it anywhere.")
                .font(EditorTheme.captionFont)
                .foregroundStyle(EditorTheme.warningYellow)
            body(for: text)
        }
        .padding(EditorTheme.space2)
        .background(EditorTheme.surfaceRaised)
        .task(id: "\(listing.id)@\(listing.version)") { await load() }
    }

    private var caption: String {
        let tool = prompt.tool.map { " · \($0)" } ?? ""
        return "Design prompt · \(prompt.license)\(tool)"
    }

    @ViewBuilder
    private func body(for text: String?) -> some View {
        if let text {
            ScrollView {
                Text(verbatim: text)
                    .font(EditorTheme.captionFont.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 200)
        } else if let failure {
            Text(verbatim: failure).font(EditorTheme.captionFont).foregroundStyle(EditorTheme.warningYellow)
        } else {
            ProgressView().controlSize(.small)
        }
    }

    private func load() async {
        do {
            let data = try await store.releaseFile("prompt.md", of: listing)
            text = String(decoding: data, as: UTF8.self)
        } catch {
            failure = MarketplaceStore.explain(error)
        }
    }

    private func copy() {
        guard let text else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// The listing's index entry and its component or layout JSON.
struct MarketplaceJSONSheet: View {
    enum Document: String, CaseIterable, Identifiable {
        case listing = "Listing"
        case payload = "Definition"
        var id: String { rawValue }
    }

    @EnvironmentObject private var store: MarketplaceStore
    @Environment(\.dismiss) private var dismiss
    let listing: MarketplaceIndex.Listing
    @State private var document: Document = .payload
    @State private var payload: String?
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: EditorTheme.space2) {
            HStack {
                Text("\(listing.name) \(listing.version)").font(EditorTheme.panelTitleFont)
                Spacer()
                Picker("", selection: $document) {
                    ForEach(Document.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 220)
            }
            Text(verbatim: payloadPath)
                .font(EditorTheme.captionFont.monospaced())
                .foregroundStyle(EditorTheme.textMuted)
            ScrollView {
                Text(verbatim: shownText)
                    .font(EditorTheme.captionFont.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(EditorTheme.surfaceRaised)
            HStack {
                Spacer()
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(shownText, forType: .string)
                }
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(EditorTheme.space4)
        .frame(width: 720, height: 560)
        .task { await load() }
    }

    private var payloadPath: String {
        let file = listing.type == .component ? "component.json" : "layout.rotemplate"
        return document == .listing ? "catalog/index.json entry" : "\(listing.path)/\(file)"
    }

    private var shownText: String {
        switch document {
        case .listing:
            return Self.listingJSON(listing)
        case .payload:
            return payload ?? failure ?? "Loading…"
        }
    }

    static func listingJSON(_ listing: MarketplaceIndex.Listing) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(listing) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    private func load() async {
        let file = listing.type == .component ? "component.json" : "layout.rotemplate"
        do {
            payload = String(decoding: try await store.releaseFile(file, of: listing), as: UTF8.self)
        } catch {
            failure = MarketplaceStore.explain(error)
        }
    }
}
