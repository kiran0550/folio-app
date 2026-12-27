import Foundation

struct Chat: Codable, Identifiable {
    var id = UUID()
    var docs = [Document]()
    var history = [Exchange]()
    var updated = Date()
    var title: String {
        String((history.first?.question ?? docs.first?.name ?? "New chat").prefix(80))
    }
}

struct SessionStore {
    var folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Folio/Sessions", isDirectory: true)

    private func file(_ id: UUID) -> URL {
        folder.appendingPathComponent(id.uuidString + ".json")
    }

    func save(_ chat: Chat) throws {
        var directory = folder
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try directory.setResourceValues(flags)
        try JSONEncoder().encode(chat).write(to: file(chat.id), options: .atomic)
        activity("Session saved turns=\(chat.history.count)")
    }

    func remove(_ id: UUID) throws {
        try FileManager.default.removeItem(at: file(id))
        activity("Session deleted")
    }

    func load() throws -> (chats: [Chat], skipped: Int) {
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        } catch CocoaError.fileReadNoSuchFile { return ([], 0) }
        var chats = [Chat]()
        var skipped = 0
        for url in files where url.pathExtension == "json" {
            guard let data = try? Data(contentsOf: url),
                  let chat = try? JSONDecoder().decode(Chat.self, from: data),
                  file(chat.id).lastPathComponent == url.lastPathComponent else {
                skipped += 1
                continue
            }
            chats.append(chat)
        }
        activity("Restored sessions=\(chats.count) skipped=\(skipped)")
        return (chats.sorted { $0.updated > $1.updated }, skipped)
    }
}
