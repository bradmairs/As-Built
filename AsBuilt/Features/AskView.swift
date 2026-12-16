import AsBuiltCore
import SwiftUI

/// Ask the archive (Pro): plain questions, answered by the person's own AI from the archive's matching records, with
/// the assets, drawings, files and photos it mentions as links.
struct AskView: View {
    @Environment(Store.self) private var store
    @Environment(ProStore.self) private var pro
    @Environment(AssistantModel.self) private var assistant
    @State private var question = ""
    @State private var opened: OpenedRecord?
    @State private var showingSettings = false

    var body: some View {
        Group {
            if !pro.isPro {
                ScrollView { ProLock(feature: .ask).padding() }
            } else if !assistant.ready {
                ContentUnavailableView {
                    Label("Connect your AI", systemImage: "sparkles")
                } description: {
                    Text("Choose Claude, ChatGPT or your own Ollama, add your key and agree to what's sent.")
                } actions: {
                    Button("Set up the assistant") { showingSettings = true }.buttonStyle(.borderedProminent)
                }
            } else {
                conversation
            }
        }
        .archiveBackground()
        .navigationTitle("Ask")
        .toolbar {
            if pro.isPro {
                ToolbarItem { Button { showingSettings = true } label: { Label("Assistant settings", systemImage: "slider.horizontal.3") } }
                ToolbarItem { Button { assistant.messages = [] } label: { Label("New conversation", systemImage: "square.and.pencil") }.disabled(assistant.messages.isEmpty) }
            }
        }
        .sheet(isPresented: $showingSettings) { NavigationStack { AssistantSettingsView() } }
        .navigationDestination(item: $opened) { $0.destination }
    }

    private var conversation: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if assistant.messages.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Ask about your archive").font(.headline)
                                ForEach(["Which inspections are overdue?", "When was the reservoir last inspected?", "Which drawing shows the inlet valve?"], id: \.self) { s in
                                    Button(s) { question = s; submit() }.buttonStyle(.bordered)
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
            if let r = OpenedRecord(url: url) { opened = r; return .handled }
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
                link.link = URL(string: "asbuilt://\(kind.rawValue)/\(id)")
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

/// A record opened from a link in a reply.
struct OpenedRecord: Hashable {
    let kind: AssistantLinks.Kind
    let id: ID

    init?(url: URL) {
        guard url.scheme == "asbuilt", let host = url.host(), let kind = AssistantLinks.Kind(rawValue: host) else { return nil }
        let id = url.lastPathComponent
        guard !id.isEmpty, id != "/" else { return nil }
        self.kind = kind
        self.id = id
    }

    @ViewBuilder var destination: some View {
        switch kind {
        case .asset: AssetDetailView(id: id)
        case .drawing: DrawingDetailView(id: id)
        case .file: FileDetailView(id: id)
        case .media: MediaDetailView(id: id)
        }
    }
}
