import Foundation
import Combine

struct SavedTitle: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String
    var url: URL
    var addedAt = Date()
}

enum LinkPolicy {
    static func website(_ input: String) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = SourcePolicy.publicHTTPS(text),
              let host = url.host?.lowercased(),
              url.query == nil, url.fragment == nil,
              url.path.isEmpty || url.path == "/",
              host.utf8.count <= 253,
              host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy({ label in
                  (1...63).contains(label.utf8.count) && label.first != "-" && label.last != "-" &&
                  label.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 }
              }) else { return nil }
        return URL(string: "https://\(host)")
    }

    static func bookmark(_ text: String, for website: URL?) -> URL? {
        guard let website, let origin = self.website(website.absoluteString),
              let url = SourcePolicy.publicHTTPS(text.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.host?.lowercased() == origin.host, url.query == nil else { return nil }
        return url
    }
}

@MainActor final class LibraryStore: ObservableObject {
    @Published private(set) var items: [SavedTitle] = []
    private(set) var readError: String?
    @Published private(set) var writeError: String?
    var error: String? { readError ?? writeError }
    private let file: URL
    @Published private(set) var website: URL?
    private let preferences: UserDefaults?
    private static let websiteKey = "library.website"

    init(file: URL? = nil, preferences: UserDefaults? = nil) {
        let store = preferences ?? (file == nil ? .standard : nil)
        self.preferences = store
        website = store?.string(forKey: Self.websiteKey).flatMap(LinkPolicy.website)
        self.file = file ?? URL.documentsDirectory.appending(path: "library.json")
        do {
            items = try JSONDecoder().decode([SavedTitle].self, from: Data(contentsOf: self.file))
        } catch CocoaError.fileReadNoSuchFile {
            // Only a missing file is a new library. An inaccessible file may contain bookmarks.
        } catch {
            readError = "Your saved library could not be read. It has not been overwritten."
        }
    }
    @discardableResult
    func configureWebsite(_ address: String) -> Bool {
        guard let home = LinkPolicy.website(address) else { return false }
        preferences?.set(home.absoluteString, forKey: Self.websiteKey)
        website = home
        return true
    }

    func clearWebsite() {
        preferences?.removeObject(forKey: Self.websiteKey)
        website = nil
    }

    func bookmark(_ text: String) -> URL? {
        LinkPolicy.bookmark(text, for: website)
    }

    @discardableResult
    func add(title: String, url: URL) -> Bool {
        guard bookmark(url.absoluteString) != nil else { return false }
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return false }
        if items.contains(where: { $0.url == url }) {
            // The link is already saved. Keep its original title and identity.
            writeError = nil
            return true
        }
        return persist(items + [SavedTitle(title: title, url: url)])
    }

    func remove(_ item: SavedTitle) {
        guard items.contains(where: { $0.id == item.id }) else { return }
        persist(items.filter { $0.id != item.id })
    }

    @discardableResult
    private func persist(_ updated: [SavedTitle]) -> Bool {
        guard readError == nil else { return false }
        do {
            let data = try JSONEncoder().encode(updated)
            try data.write(to: file, options: [.atomic, .completeFileProtection])
            items = updated
            writeError = nil
            return true
        } catch {
            writeError = "Your change could not be saved. Please try again."
            return false
        }
    }
}
