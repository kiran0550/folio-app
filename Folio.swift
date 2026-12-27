import SwiftUI
import UniformTypeIdentifiers
import PDFKit

@main struct Launcher {
    @MainActor static func main() throws {
        activity("Starting offline session • Qwen3 4B • CPU")
        guard CommandLine.arguments.contains("--self-test") else { Folio.main(); return }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
        defer { try? FileManager.default.removeItem(at:file) }
        let data = NSMutableData()
        let consumer = CGDataConsumer(data:data)!
        var rect = CGRect(x:0,y:0,width:400,height:200)
        let context = CGContext(consumer:consumer,mediaBox:&rect,nil)!
        context.beginPDFPage(nil)
        NSGraphicsContext.current = NSGraphicsContext(cgContext:context,flipped:false)
        ("The Harbor opens at 9:45 am on Tuesdays." as NSString).draw(at:NSPoint(x:10,y:100))
        NSGraphicsContext.current = nil
        context.endPDFPage()
        context.closePDF()
        try data.write(to:file)
        let docs = [try Document(file)]
        let result = try ask("When does Harbor open?",docs)
        guard result.answer.contains("9:45"), result.answer.contains("[1]") else { activity("Self-test failed"); exit(1) }
        let store = SessionStore(folder: file.deletingPathExtension())
        defer { try? FileManager.default.removeItem(at:store.folder) }
        let first = Chat(docs:docs, history:[result])
        let second = Chat(docs:docs)
        try store.save(first)
        try store.save(second)
        let restored = try store.load().chats
        guard restored.count == 2, restored.first(where: { $0.id == second.id })?.history.isEmpty == true,
              let saved = restored.first(where: { $0.id == first.id }),
              saved.history.first?.sources.first?.id == docs.first?.parts.first?.id else { exit(1) }
        let follow = try ask("And on which day does it open at that time?",saved.docs,history:saved.history)
        guard follow.answer.lowercased().contains("tuesday"), follow.answer.contains("[1]") else { exit(1) }
        try store.remove(first.id)
        guard try store.load().chats.map(\.id) == [second.id] else { exit(1) }
        activity("Self-test passed")
    }
}
struct Folio: App {
    var body: some Scene {
        Window("Folio", id:"folio") { Desk().frame(minWidth:820,minHeight:560) }
            .defaultSize(width:1030,height:700)
    }
}
struct Desk: View {
    @State private var chat = Chat()
    @State private var saved = [Chat]()
    @State private var loaded = false
    @State private var unsaved = false
    @State private var confirmDelete = false
    @State private var removing: Document?
    private let store = SessionStore()
    var docs: [Document] { chat.docs }
    var history: [Exchange] { chat.history }
    @State private var question = ""
    @State private var status = ""
    @State private var issue = ""
    @FocusState private var focused: Bool
    let pine = Color(red:0.09,green:0.37,blue:0.31)
    var busy: Bool { !status.isEmpty }
    var body: some View {
        HStack(spacing:0) {
            sidebar
            Divider()
            VStack(spacing:0) {
                HStack {
                    Text(chat.title).font(.headline).lineLimit(1)
                    Spacer()
                    Button("Clear chat") { chat.history = []; save() }.disabled(busy || history.isEmpty)
                }.padding(20)
                Divider()
                if history.isEmpty && !busy { welcome }
                else { transcript }
                if unsaved {
                    HStack {
                        Text("Save failed. Retry before switching or quitting.").foregroundColor(.red)
                        Button("Retry") { save() }.disabled(busy)
                    }
                }
                if !issue.isEmpty {
                    HStack {
                        Text(issue).foregroundColor(.red)
                        Spacer()
                        Button("Dismiss") { issue = "" }
                    }.padding(.horizontal,24)
                }
                composer
            }.background(Color(nsColor:.textBackgroundColor))
        }.tint(pine)
        .onAppear { restore() }
        .alert("Delete this session?", isPresented:$confirmDelete) {
            Button("Delete", role:.destructive) { deleteSession() }
            Button("Cancel", role:.cancel) {}
        } message: { Text("Removes the saved conversation and its local text copies. Original files stay untouched.") }
        .alert("Remove document and clear this chat?", isPresented: Binding(get:{ removing != nil }, set:{ if !$0 { removing = nil } }), presenting:removing) { doc in
            Button("Remove", role:.destructive) {
                chat.docs.removeAll { $0.id == doc.id }
                chat.history = []
                save()
            }
            Button("Cancel",role:.cancel) {}
        }
    }
    var sidebar: some View {
        VStack(alignment:.leading,spacing:12) {
            Label("Folio",systemImage:"books.vertical.fill").font(.system(size:25,weight:.bold,design:.serif))
            Menu {
                Button("Empty session") { switchTo(Chat()) }
                Button("Use current documents") { switchTo(Chat(docs:docs)); save() }.disabled(docs.isEmpty)
            } label: { Label("New chat", systemImage:"square.and.pencil") }
            .disabled(busy || unsaved)
            ScrollView {
                LazyVStack(spacing:4) {
                    ForEach(saved) { session in
                        Button { switchTo(session) } label: {
                            VStack(alignment:.leading,spacing:3) {
                                Text(session.title).lineLimit(1)
                                Text("\(session.history.count) answers · \(session.docs.count) files").font(.caption).foregroundColor(.secondary)
                            }.frame(maxWidth:.infinity,alignment:.leading).padding(7)
                                .background(RoundedRectangle(cornerRadius:7).fill(session.id == chat.id ? pine.opacity(0.18) : Color.clear))
                        }.buttonStyle(.plain).disabled(busy || unsaved).help(session.title)
                    }
                }
            }
            if saved.contains(where: { $0.id == chat.id }) {
                Button("Delete session", role:.destructive) { confirmDelete = true }.disabled(busy)
            }
            Divider()
            Button(action:pick) {
                Label("Add documents",systemImage:"plus").frame(maxWidth:.infinity).padding(.vertical,5)
            }.buttonStyle(.borderedProminent).disabled(busy)
            Text("SOURCES  ·  \(docs.count)").font(.caption.bold()).foregroundColor(.secondary)
            ScrollView {
                ForEach(docs) { doc in
                    HStack {
                        Image(systemName:"doc.text")
                        Text(doc.name).lineLimit(2).truncationMode(.middle).help(doc.name)
                        Spacer()
                        Button { removing = doc } label: {
                            Image(systemName:"xmark.circle")
                        }.buttonStyle(.plain).disabled(busy).help("Remove and clear chat")
                    }.padding(.vertical,6)
                }
            }
            Divider()
            VStack(alignment:.leading) {
            Label("On this Mac",systemImage:"lock.fill").font(.headline)
            Text("Qwen3 4B  ·  Offline\nChats and text saved locally").font(.callout).foregroundColor(.secondary)
            }
        }.padding(20).frame(width:245).background(pine.opacity(0.07))
    }
    var welcome: some View {
        VStack(spacing:16) {
            Spacer()
            Image(systemName:"doc.text.magnifyingglass").font(.system(size:46)).foregroundColor(.secondary)
            Text(docs.isEmpty ? "Ask your documents" : "What would you like to know?")
                .font(.system(size:29,weight:.semibold,design:.serif))
            if docs.isEmpty {
                Text("Add a text-based PDF, TXT, Markdown or CSV file.\nChoose files stored outside synced folders.")
                    .multilineTextAlignment(.center).foregroundColor(.secondary).lineSpacing(5)
                Button("Choose files…", action:pick).controlSize(.large)
            } else {
                Button("Summarize the main points") { question = "Summarize the main points."; submit() }
                Button("Find key dates and deadlines") { question = "Which dates and deadlines are mentioned?"; submit() }
            }
            Spacer()
        }.frame(maxWidth:.infinity)
    }
    var transcript: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment:.leading,spacing:22) {
                    ForEach(history) { item in
                        Text(item.question).font(.title3.bold())
                        Text(item.answer).lineSpacing(4).textSelection(.enabled)
                        DisclosureGroup("View excerpts (\(item.sources.count))") {
                            ForEach(Array(item.sources.enumerated()), id:\.offset) { index, source in
                                VStack(alignment:.leading,spacing:6) {
                                    Text("[\(index+1)] \(source.label)").bold()
                                    Text(source.text).textSelection(.enabled)
                                }.frame(maxWidth:.infinity,alignment:.leading).padding(10)
                            }
                        }
                        Divider()
                    }
                    if busy { HStack { ProgressView().controlSize(.small); Text(status) } }
                    Color.clear.frame(height:1).id("end")
                }.frame(maxWidth:.infinity,alignment:.leading).padding(26)
            }.onAppear { reader.scrollTo("end") }.id(chat.id).onChange(of:status) { _ in reader.scrollTo("end") }
        }
    }
    var composer: some View {
        VStack(spacing:10) {
            HStack {
                TextField("Ask a question about your files…",text:$question)
                    .textFieldStyle(.plain).font(.body).focused($focused).onSubmit(submit)
                Button(action:submit) { Image(systemName:"arrow.up").font(.headline).padding(5) }
                    .buttonStyle(.borderedProminent).disabled(question.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }.disabled(busy || docs.isEmpty).padding(12)
                .background(RoundedRectangle(cornerRadius:14).stroke(Color.secondary.opacity(0.4)))
            Text("Uses up to 6 previous turns and 8 excerpts. Check citations for accuracy.")
                .font(.caption).foregroundColor(.secondary)
        }.padding(22)
    }
    func restore() {
        guard !loaded else { return }
        loaded = true
        do {
            let result = try store.load()
            saved = result.chats
            if let latest = saved.first { chat = latest }
            if result.skipped > 0 { issue = "Some sessions could not be opened. Their files are unchanged." }
        } catch { issue = "Could not read saved sessions." }
    }
    func switchTo(_ next: Chat) {
        guard next.id != chat.id else { return }
        chat = next
        question = ""
        issue = ""
        focused = true
        activity("Session switched turns=\(history.count)")
    }
    func save() {
        chat.updated = Date()
        do {
            if docs.isEmpty {
                if saved.contains(where: { $0.id == chat.id }) { try store.remove(chat.id) }
                saved.removeAll { $0.id == chat.id }
                chat = Chat()
            } else {
                try store.save(chat)
                saved.removeAll { $0.id == chat.id }
                saved.insert(chat, at:0)
            }
            unsaved = false
        } catch { unsaved = true; activity("Session save failed") }
    }
    func deleteSession() {
        do {
            try store.remove(chat.id)
            saved.removeAll { $0.id == chat.id }
            unsaved = false
            switchTo(saved.first ?? Chat())
        } catch { issue = "Could not delete this session." }
    }
    func pick() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.pdf,.plainText,.commaSeparatedText,UTType(filenameExtension:"md") ?? .text]
        guard panel.runModal() == .OK else { return }
        let files = panel.urls
        activity("Import started files=\(files.count)")
        status = "Reading files…"; issue = ""
        DispatchQueue.global(qos:.userInitiated).async {
            let results = files.map { url in Result { try Document(url) } }
            DispatchQueue.main.async {
                let before = docs.count
                for (url,result) in zip(files,results) {
                    do { let doc = try result.get(); chat.docs.append(doc) }
                    catch { issue += "\(url.lastPathComponent) — \(error.localizedDescription)\n" }
                }
                if docs.count > before { save() }
                status = ""; focused = true
            }
        }
    }
    func submit() {
        let q = question.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !busy, !q.isEmpty, !docs.isEmpty else { return }
        let inputs = docs
        let previous = history
        issue = ""; status = "Answering on this Mac…"
        DispatchQueue.global(qos:.userInitiated).async {
            let result = Result { try ask(q,inputs,history:previous) }
            DispatchQueue.main.async {
                do { chat.history.append(try result.get()); question = ""; save() }
                catch { issue = error.localizedDescription }
                status = ""; focused = true
            }
        }
    }
}
