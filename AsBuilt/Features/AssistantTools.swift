import AsBuiltCore
import SwiftUI

/// The web app's AI document tools (0.6, Pro): suggest a file's name, summarise it, read a drawing's details, name a
/// drawing set. Each sends the file's text only, with the person's own assistant, and changes nothing until they
/// choose to keep what it says.
struct AssistantGate<Content: View>: View {
    @Environment(ProStore.self) private var pro
    @Environment(AssistantModel.self) private var assistant
    /// Also needs the pictures consent.
    var pictures = false
    @ViewBuilder var content: () -> Content
    @State private var settingUp = false

    var body: some View {
        if !pro.isPro {
            ProLock(feature: pictures ? .photos : .ask).listRowInsets(EdgeInsets())
        } else if !assistant.ready || (pictures && !assistant.picturesReady) {
            Button { settingUp = true } label: {
                Label(assistant: assistant.ready ? "Allow As-Built Assistant to see pictures" : "Set up As-Built Assistant")
            }
                .sheet(isPresented: $settingUp) { NavigationStack { AssistantSettingsView() } }
        } else {
            content()
        }
    }
}

/// A row that runs one tool and shows it's working, and its error if any.
struct ToolButton: View {
    let title: LocalizedStringKey
    let symbol: String
    let action: () async throws -> Void
    @State private var working = false
    @State private var error: String?

    var body: some View {
        Button {
            working = true
            error = nil
            Task {
                do { try await action() } catch { self.error = error.localizedDescription }
                working = false
            }
        } label: {
            HStack {
                Label { Text(title) } icon: { Image(glyph: symbol) }
                if working { Spacer(); ProgressView() }
            }
        }
        .disabled(working)
        if let error { Text(error).font(.caption).foregroundStyle(.red) }
    }
}

struct FileAssistantSection: View {
    @Environment(Store.self) private var store
    @Environment(AssistantModel.self) private var assistant
    let id: ID
    @State private var name: String?
    @State private var summary: String?

    var body: some View {
        if let f = store.archive.files[id] {
            Section {
                AssistantGate {
                    ToolButton(title: "Suggest a name", symbol: "character.cursor.ibeam") {
                        let reply = try await assistant.run(AssistantDocuments.nameRequest(fileName: f.fileName, text: f.text))
                        name = AssistantDocuments.cleanTitle(reply)
                        if name == nil { throw AssistantError.unreadable }
                    }
                    if let name {
                        LabeledContent("Suggested", value: name)
                        Button("Rename to this") {
                            if let n = FileNames.rename(f.fileName, to: name) { store.change { $0.files[id]?.fileName = n } }
                            self.name = nil
                        }
                    }
                    if f.text?.isEmpty == false {
                        ToolButton(title: "Summarise", symbol: "text.append") {
                            guard let prompt = AssistantDocuments.summaryRequest(fileName: f.fileName, text: f.text) else { return }
                            summary = AssistantDocuments.cleanSummary(try await assistant.run(prompt))
                            if summary == nil { throw AssistantError.unreadable }
                        }
                    }
                    if let summary {
                        Text(summary).textSelection(.enabled)
                        Button("Add to notes") {
                            store.change { a in
                                let old = a.files[id]?.notes ?? ""
                                a.files[id]?.notes = old.isEmpty ? summary : old + "\n\n" + summary
                            }
                            self.summary = nil
                        }
                    }
                }
            } header: {
                Text("As-Built Assistant")
            } footer: {
                Text("Sends this file's name and up to \(AssistantDocuments.textLimit) characters of its text, never the file. Nothing changes until you choose.")
            }
        }
    }
}

/// In the drawing editor: the assistant reads the drawing's sheet and fills its empty fields.
struct DrawingAssistantRow: View {
    @Environment(Store.self) private var store
    @Environment(AssistantModel.self) private var assistant
    @Binding var drawing: Drawing
    @Binding var filled: [String]?

    var body: some View {
        if let fileID = drawing.fileID, let f = store.archive.files[fileID] {
            AssistantGate {
                ToolButton(title: "Read the sheet with As-Built Assistant", symbol: TypeSymbol.assistant) {
                    let reply = try await assistant.run(AssistantDocuments.drawingRequest(fileName: f.fileName, text: f.text))
                    guard let details = AssistantDocuments.cleanDrawing(reply) else { throw AssistantError.unreadable }
                    filled = drawing.fillEmpty(from: details)
                }
            }
        }
    }
}

/// On a drawing set (0.7): a question answered from its sheets, with the sheets it mentions as links.
struct AskSetSection: View {
    @Environment(Store.self) private var store
    @Environment(AssistantModel.self) private var assistant
    let id: ID
    @State private var question = ""
    @State private var asked = ""
    @State private var answer: String?

    private var trimmed: String { question.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Section {
            AssistantGate {
                TextField("Which sheet shows the inlet valve?", text: $question, axis: .vertical).lineLimit(1...4)
                ToolButton(title: "Ask this set", symbol: TypeSymbol.assistant) {
                    let q = trimmed
                    guard !q.isEmpty, let prompt = AssistantContext.askSet(q, setID: id, archive: store.archive) else { return }
                    answer = try await assistant.run(prompt)
                    asked = q
                }
                .disabled(trimmed.isEmpty)
                if let answer {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(asked).font(.caption).foregroundStyle(.secondary)
                        Text(LinkedText.attributed(answer, archive: store.archive)).textSelection(.enabled)
                    }
                }
            }
        } header: {
            Text("Ask")
        } footer: {
            Text("Sends the sheets' numbers and titles, and the text of those that match your question. Answers can be wrong: check the sheet.")
        }
    }
}

/// On a drawing set: the assistant names it from its sheets and cover sheet.
struct SetAssistantSection: View {
    @Environment(Store.self) private var store
    @Environment(AssistantModel.self) private var assistant
    let id: ID
    @State private var suggestion: (name: String, description: String?)?

    var body: some View {
        if let set = store.archive.drawingSets[id] {
            Section {
                AssistantGate {
                    ToolButton(title: "Name this set", symbol: TypeSymbol.assistant) {
                        let sheets = store.archive.sheets(of: id).map { (number: $0.number, title: $0.title) }
                        let file = set.fileID.flatMap { store.archive.files[$0] }
                        let reply = try await assistant.run(AssistantDocuments.setRequest(
                            sheets: sheets, coverText: file?.text, fileName: file?.fileName ?? set.name))
                        guard let s = AssistantDocuments.cleanSetName(reply) else { throw AssistantError.unreadable }
                        suggestion = s
                    }
                    if let s = suggestion {
                        LabeledContent("Suggested", value: s.name)
                        if let d = s.description { Text(d).font(.callout).foregroundStyle(.secondary) }
                        Button("Use this name") {
                            store.change { a in
                                a.drawingSets[id]?.name = s.name
                                if let d = s.description, (a.drawingSets[id]?.notes ?? "").isEmpty { a.drawingSets[id]?.notes = d }
                            }
                            suggestion = nil
                        }
                    }
                }
            } header: {
                Text("As-Built Assistant")
            } footer: {
                Text("Sends the sheets' numbers and titles and the cover sheet's text, never the drawings.")
            }
        }
    }
}
