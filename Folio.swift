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
        let result = try ask("When does Harbor open?",[try Document(file)])
        guard result.answer.contains("9:45"), result.answer.contains("[1]") else { activity("Self-test failed"); exit(1) }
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
    @State private var docs = [Document]()
    @State private var history = [Exchange]()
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
                    Text("Document chat").font(.headline)
                    Spacer()
                    Button("Clear chat") { history = []; activity("Chat cleared") }.disabled(busy || history.isEmpty)
                }.padding(20)
                Divider()
                if history.isEmpty && !busy { welcome }
                else { transcript }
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
    }
    var sidebar: some View {
        VStack(alignment:.leading,spacing:18) {
            Label("Folio",systemImage:"books.vertical.fill").font(.system(size:25,weight:.bold,design:.serif))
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
                        Button { activity("Document removed and chat cleared"); docs.removeAll { $0.id == doc.id }; history = [] } label: {
                            Image(systemName:"xmark.circle")
                        }.buttonStyle(.plain).disabled(busy).help("Remove and clear chat")
                    }.padding(.vertical,6)
                }
            }
            if !docs.isEmpty {
                Button("Clear session") { activity("Session cleared"); docs = []; history = []; question = ""; issue = "" }.disabled(busy)
            }
            Divider()
            Label("On this Mac",systemImage:"lock.fill").font(.headline)
            Text("Qwen3 4B  ·  Offline\nNo saved chat history").font(.callout).foregroundColor(.secondary)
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
            }.onChange(of:status) { _ in reader.scrollTo("end") }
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
            Text("Each question uses up to 8 excerpts. Check citations for accuracy.")
                .font(.caption).foregroundColor(.secondary)
        }.padding(22)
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
                for (url,result) in zip(files,results) {
                    do { let doc = try result.get(); docs.append(doc); history = [] }
                    catch { issue += "\(url.lastPathComponent) — \(error.localizedDescription)\n" }
                }
                status = ""; focused = true
            }
        }
    }
    func submit() {
        let q = question.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !busy, !q.isEmpty, !docs.isEmpty else { return }
        let inputs = docs
        issue = ""; status = "Answering on this Mac…"
        DispatchQueue.global(qos:.userInitiated).async {
            let result = Result { try ask(q,inputs) }
            DispatchQueue.main.async {
                do { history.append(try result.get()); question = "" }
                catch { issue = error.localizedDescription }
                status = ""; focused = true
            }
        }
    }
}
