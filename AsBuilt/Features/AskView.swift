import AsBuiltCore
import SwiftUI

/// Ask the archive (Pro): plain questions, answered by the person's own AI from the archive's matching records, with
/// the assets, drawings, files and photos it mentions as links.
struct AskView: View {
    @Environment(Store.self) private var store
    @Environment(ProStore.self) private var pro
    @Environment(AssistantModel.self) private var assistant
    @State private var question = ""
    @State private var opened: RecordLink?
    @State private var showingSettings = false

    var body: some View {
        Group {
            if !pro.isPro {
                ScrollView { ProLock(feature: .ask).padding() }
            } else if !assistant.ready {
                ContentUnavailableView {
                    Label(assistant: "As-Built Assistant")
                } description: {
                    Text("Connect your own AI to ask about your archive, name your photos and draft reports. Choose Claude, ChatGPT or your own Ollama, add your key and agree to what's sent.")
                } actions: {
                    Button("Set it up") { showingSettings = true }.buttonStyle(.primaryPill)
                }
            } else {
                conversation
            }
        }
        .archiveBackground()
        .navigationTitle("As-Built Assistant")
        .toolbar {
            if pro.isPro {
                ToolbarItem { Button { showingSettings = true } label: { Label("Assistant settings", systemImage: "slider.horizontal.3") } }
                ToolbarItem { Button { assistant.messages = [] } label: { Label("New conversation", systemImage: "square.and.pencil") }.disabled(assistant.messages.isEmpty) }
            }
        }
        .sheet(isPresented: $showingSettings) { NavigationStack { AssistantSettingsView() } }
        .navigationDestination(item: $opened) { RecordView(link: $0) }
    }

    private var conversation: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if assistant.messages.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                IconTile(symbol: TypeSymbol.assistant, color: .violet, size: 52)
                                Text("Ask about your archive").font(.headline)
                                ForEach(["Which inspections are overdue?", "When was the reservoir last inspected?", "Which drawing shows the inlet valve?"], id: \.self) { s in
                                    Button(s) { question = s; submit() }.buttonStyle(.secondaryPill)
                                }
                            }
                            .padding(.top, 20)
                        }
                        ForEach(assistant.messages) { m in bubble(m).id(m.id) }
                        if assistant.working { ProgressView().padding() }
                        if let error = assistant.error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                    }
                    .padding()
                }
                .onChange(of: assistant.messages.count) { _, _ in
                    if let last = assistant.messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
            }
            Divider()
            HStack {
                TextField("Ask a question", text: $question, axis: .vertical)
                    .lineLimit(1...4)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(submit)
                Button(action: submit) { Image(systemName: "arrow.up.circle.fill").font(.title2) }
                    .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty || assistant.working)
            }
            .padding()
            Text("Answers come from \(assistant.settings.provider.label) and can be wrong: check the linked records.")
                .font(.caption2).foregroundStyle(.secondary).padding(.bottom, 6)
        }
        .environment(\.openURL, OpenURLAction { url in
            if let r = RecordLink(url: url) { opened = r; return .handled }
            return .systemAction
        })
    }

    private func submit() {
        let q = question
        question = ""
        Task { await assistant.ask(q, archive: store.archive) }
    }

    private func bubble(_ m: AssistantMessage) -> some View {
        HStack {
            if m.role == .user { Spacer(minLength: 40) }
            Text(m.role == .user ? AttributedString(m.text) : LinkedText.attributed(m.text, archive: store.archive))
                .textSelection(.enabled)
                .padding(10)
                .background(m.role == .user ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.1),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            if m.role == .assistant { Spacer(minLength: 40) }
        }
    }
}

/// A reply's `[asset:ID]` references as tappable names (asbuilt://asset/ID).
enum LinkedText {
    static func attributed(_ text: String, archive: Archive) -> AttributedString {
        var out = AttributedString()
        for piece in AssistantLinks.pieces(text) {
            switch piece {
            case .text(let s):
                out += (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
            case .link(let kind, let id):
                var link = AttributedString(name(kind, id, archive) ?? "(not found)")
                link.link = RecordLink.Kind(rawValue: kind.rawValue).map { RecordLink($0, id).url }
                out += link
            }
        }
        return out
    }

    static func name(_ kind: AssistantLinks.Kind, _ id: ID, _ a: Archive) -> String? {
        switch kind {
        case .asset: a.asset(id)?.name
        case .drawing: a.drawings[id]?.displayName
        case .file: a.files[id]?.fileName
        case .media: a.media[id]?.fileName
        }
    }
}
