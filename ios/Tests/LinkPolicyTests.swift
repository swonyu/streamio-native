import XCTest
@testable import Streamio

final class LinkPolicyTests: XCTestCase {
    func testDisabledUntilWebsiteIsConfigured() throws {
        XCTAssertNil(LinkPolicy.bookmark("https://example.org/title", for: nil))
        let site = try XCTUnwrap(LinkPolicy.website("  https://EXAMPLE.org:443/  "))
        XCTAssertEqual(site.absoluteString, "https://example.org")
        XCTAssertNotNil(LinkPolicy.bookmark("https://example.org/#/detail/movie/tt123", for: site))
        for link in ["http://example.org", "https://example.org.evil.test", "https://other.example.org",
                     "javascript:alert(1)", "https://user@example.org", "https://example.org:8443",
                     "https://example.org/title?session=example"] {
            XCTAssertNil(LinkPolicy.bookmark(link, for: site), link)
        }
    }

    func testWebsiteRequiresPublicRootWithoutCredentialsOrParameters() {
        for address in ["", "http://example.org", "https://localhost", "https://127.0.0.1",
                        "https://server.local", "https://server.local.", "https://user@example.org",
                        "https://example.org/path", "https://example.org?demo=1", "https://example.org/#title"] {
            XCTAssertNil(LinkPolicy.website(address), address)
        }
    }

    @MainActor func testLibraryRoundTripAndWebsiteChange() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: file)
            defaults.removePersistentDomain(forName: suite)
        }

        let store = LibraryStore(file: file, preferences: defaults)
        let title = try XCTUnwrap(URL(string: "https://example.org/title"))
        store.add(title: "Before setup", url: title)
        XCTAssertTrue(store.items.isEmpty)
        XCTAssertTrue(store.configureWebsite("https://example.org"))
        store.add(title: " Movie ", url: title)
        store.add(title: "Again", url: title)
        XCTAssertEqual(store.items.count, 1)
        XCTAssertEqual(store.items.first?.title, "Movie")
        let restored = LibraryStore(file: file, preferences: defaults)
        XCTAssertEqual(restored.items, store.items)
        XCTAssertEqual(restored.bookmark(title.absoluteString), title)
        restored.clearWebsite()
        XCTAssertNil(restored.bookmark(title.absoluteString))
        XCTAssertTrue(restored.configureWebsite("https://example.net"))
        XCTAssertNil(restored.bookmark(title.absoluteString))
        XCTAssertEqual(restored.items.count, 1)
        restored.remove(try XCTUnwrap(restored.items.first))
        XCTAssertTrue(LibraryStore(file: file).items.isEmpty)
    }
}

final class LibraryStoreTests: XCTestCase {
    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: folder) }
        return folder
    }

    @MainActor func testFirstSaveCanRetryWithoutReopeningLibrary() throws {
        let parent = try temporaryFolder().appendingPathComponent("missing")
        let file = parent.appendingPathComponent("library.json")
        let store = LibraryStore(file: file)
        XCTAssertTrue(store.configureWebsite("https://example.org"))
        let link = try XCTUnwrap(store.bookmark("https://example.org/title"))
        XCTAssertNil(store.error)
        XCTAssertFalse(store.add(title: "Title", url: link))
        XCTAssertNotNil(store.writeError)
        XCTAssertNil(store.readError)
        XCTAssertTrue(store.items.isEmpty)

        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: false)
        XCTAssertTrue(store.add(title: "Title", url: link))
        XCTAssertNil(store.error)
        XCTAssertEqual(store.items.map(\.url), [link])
        XCTAssertEqual(LibraryStore(file: file).items, store.items)
    }

    @MainActor func testFailedChangesKeepSavedTitlesAndCanRetry() throws {
        let folder = try temporaryFolder()
        let parent = folder.appendingPathComponent("active")
        let backup = folder.appendingPathComponent("backup")
        let file = parent.appendingPathComponent("library.json")
        let manager = FileManager.default
        try manager.createDirectory(at: parent, withIntermediateDirectories: false)
        let store = LibraryStore(file: file)
        XCTAssertTrue(store.configureWebsite("https://example.org"))
        let first = try XCTUnwrap(store.bookmark("https://example.org/first"))
        let second = try XCTUnwrap(store.bookmark("https://example.org/second"))
        XCTAssertTrue(store.add(title: "First", url: first))
        let saved = try XCTUnwrap(store.items.first)
        let original = try Data(contentsOf: file)

        try manager.moveItem(at: parent, to: backup)
        XCTAssertFalse(store.add(title: "Second", url: second))
        XCTAssertEqual(store.items, [saved])
        XCTAssertNotNil(store.writeError)
        XCTAssertFalse(store.add(title: "Duplicate", url: first))
        XCTAssertEqual(store.items, [saved])
        XCTAssertNotNil(store.writeError)
        store.remove(saved)
        XCTAssertNotNil(store.writeError)
        XCTAssertEqual(store.items, [saved])

        try manager.moveItem(at: backup, to: parent)
        XCTAssertTrue(store.add(title: "Duplicate", url: first))
        XCTAssertNil(store.error)
        XCTAssertEqual(store.items, [saved])
        XCTAssertEqual(try Data(contentsOf: file), original)
        store.remove(saved)
        XCTAssertNil(store.error)
        XCTAssertTrue(store.items.isEmpty)
        XCTAssertEqual(try JSONDecoder().decode([SavedTitle].self, from: Data(contentsOf: file)), [])
    }

    @MainActor func testUnreadableLibraryBlocksAddAndRemove() throws {
        let file = try temporaryFolder().appendingPathComponent("library.json")
        let damaged = Data("[{".utf8)
        try damaged.write(to: file)
        let store = LibraryStore(file: file)
        let readError = try XCTUnwrap(store.readError)
        XCTAssertTrue(store.configureWebsite("https://example.org"))
        let link = try XCTUnwrap(store.bookmark("https://example.org/title"))
        XCTAssertFalse(store.add(title: "Title", url: link))
        XCTAssertEqual(try Data(contentsOf: file), damaged)
        store.remove(SavedTitle(title: "Title", url: link))
        XCTAssertEqual(try Data(contentsOf: file), damaged)
        XCTAssertEqual(store.error, readError)
        XCTAssertTrue(store.items.isEmpty)
    }

    @MainActor func testDeniedReadDoesNotBecomeAnEmptyLibraryWhenAccessReturns() throws {
        let folder = try temporaryFolder()
        let file = folder.appendingPathComponent("library.json")
        let link = try XCTUnwrap(URL(string: "https://example.org/first"))
        let original = try JSONEncoder().encode([SavedTitle(title: "First", url: link)])
        try original.write(to: file)
        let manager = FileManager.default
        try manager.setAttributes([.posixPermissions: 0], ofItemAtPath: folder.path)
        let store = LibraryStore(file: file)
        try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)

        XCTAssertNotNil(store.readError)
        XCTAssertTrue(store.configureWebsite("https://example.org"))
        let second = try XCTUnwrap(store.bookmark("https://example.org/second"))
        XCTAssertFalse(store.add(title: "Second", url: second))
        XCTAssertEqual(try Data(contentsOf: file), original)
    }

    @MainActor func testSaveRetryReloadsNewerBookmarksBeforeApplyingDraft() throws {
        let folder = try temporaryFolder()
        let file = folder.appendingPathComponent("library.json")
        let store = LibraryStore(file: file)
        XCTAssertTrue(store.configureWebsite("https://example.org"))
        let first = try XCTUnwrap(store.bookmark("https://example.org/first"))
        let other = try XCTUnwrap(store.bookmark("https://example.org/other"))
        let draft = try XCTUnwrap(store.bookmark("https://example.org/draft"))
        XCTAssertTrue(store.add(title: "First", url: first))

        let manager = FileManager.default
        try manager.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        XCTAssertFalse(store.add(title: "Draft", url: draft))
        try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        let failure = try XCTUnwrap(store.writeError)
        let newer = store.items + [SavedTitle(title: "Other", url: other)]
        let replacement = try JSONEncoder().encode(newer)
        try replacement.write(to: file)

        XCTAssertFalse(store.add(title: "Draft", url: draft))
        XCTAssertNotEqual(try XCTUnwrap(store.writeError), failure)
        XCTAssertEqual(try Data(contentsOf: file), replacement)
        XCTAssertEqual(store.items, newer)
        XCTAssertTrue(store.add(title: "Draft", url: draft))
        XCTAssertNil(store.error)
        XCTAssertEqual(LibraryStore(file: file).items.map(\.url), [first, other, draft])
    }

    @MainActor func testNewlyAppearedFileAndLaterRemovalBothCheckForChanges() throws {
        let file = try temporaryFolder().appendingPathComponent("library.json")
        let store = LibraryStore(file: file)
        XCTAssertTrue(store.configureWebsite("https://example.org"))
        let first = try XCTUnwrap(store.bookmark("https://example.org/first"))
        let second = try XCTUnwrap(store.bookmark("https://example.org/second"))
        let saved = SavedTitle(title: "First", url: first)
        let appeared = try JSONEncoder().encode([saved])
        try appeared.write(to: file)
        XCTAssertFalse(store.add(title: "Second", url: second))
        XCTAssertEqual(try Data(contentsOf: file), appeared)
        XCTAssertEqual(store.items, [saved])

        let other = SavedTitle(title: "Second", url: second)
        let replacement = try JSONEncoder().encode([saved, other])
        try replacement.write(to: file)
        store.remove(saved)
        XCTAssertNotNil(store.writeError)
        XCTAssertEqual(try Data(contentsOf: file), replacement)
        XCTAssertEqual(store.items, [saved, other])
        store.remove(saved)
        XCTAssertNil(store.error)
        XCTAssertEqual(LibraryStore(file: file).items, [other])
    }

    @MainActor func testMissingOrDamagedReplacementKeepsLastReadableTitles() throws {
        let file = try temporaryFolder().appendingPathComponent("library.json")
        let store = LibraryStore(file: file)
        XCTAssertTrue(store.configureWebsite("https://example.org"))
        let first = try XCTUnwrap(store.bookmark("https://example.org/first"))
        let second = try XCTUnwrap(store.bookmark("https://example.org/second"))
        XCTAssertTrue(store.add(title: "First", url: first))
        let saved = try XCTUnwrap(store.items.first)
        let original = try Data(contentsOf: file)
        try FileManager.default.removeItem(at: file)
        XCTAssertFalse(store.add(title: "Second", url: second))
        XCTAssertFalse(store.add(title: "Duplicate", url: first))
        XCTAssertNotNil(store.writeError)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertEqual(store.items, [saved])

        let damaged = Data("[{".utf8)
        try damaged.write(to: file)
        XCTAssertFalse(store.add(title: "Duplicate", url: first))
        XCTAssertNotNil(store.writeError)
        store.remove(saved)
        XCTAssertEqual(try Data(contentsOf: file), damaged)
        XCTAssertEqual(store.items, [saved])
        XCTAssertNotNil(store.writeError)
        try original.write(to: file)
        XCTAssertTrue(store.add(title: "Second", url: second))
        XCTAssertNil(store.error)
        XCTAssertEqual(LibraryStore(file: file).items.map(\.url), [first, second])
    }

    @MainActor func testCachedDuplicateCannotDismissDraftAfterReplacement() throws {
        let file = try temporaryFolder().appendingPathComponent("library.json")
        let store = LibraryStore(file: file)
        XCTAssertTrue(store.configureWebsite("https://example.org"))
        let link = try XCTUnwrap(store.bookmark("https://example.org/first"))
        let other = try XCTUnwrap(store.bookmark("https://example.org/other"))
        XCTAssertTrue(store.add(title: "First", url: link))
        let original = try XCTUnwrap(store.items.first)
        let edited = SavedTitle(id: original.id, title: "Edited", url: other)
        let replacement = try JSONEncoder().encode([edited])
        try replacement.write(to: file)

        XCTAssertFalse(store.add(title: "Draft", url: link))
        XCTAssertNotNil(store.writeError)
        XCTAssertEqual(store.items, [edited])
        store.remove(original)
        XCTAssertEqual(try Data(contentsOf: file), replacement)
        XCTAssertTrue(store.add(title: "Draft", url: link))
        XCTAssertNil(store.error)
        XCTAssertEqual(LibraryStore(file: file).items.map(\.url), [other, link])
    }

    @MainActor func testDuplicateIDsCannotReplaceOrRemoveSavedTitles() throws {
        let file = try temporaryFolder().appendingPathComponent("library.json")
        let first = SavedTitle(title: "First", url: try XCTUnwrap(URL(string: "https://example.org/first")))
        let other = SavedTitle(id: first.id, title: "Other", url: try XCTUnwrap(URL(string: "https://example.org/other")))
        try JSONEncoder().encode([first]).write(to: file)
        let store = LibraryStore(file: file)
        let ambiguous = try JSONEncoder().encode([first, other])
        try ambiguous.write(to: file)

        store.remove(first)
        XCTAssertEqual(store.items, [first])
        XCTAssertNotNil(store.writeError)
        let reopened = LibraryStore(file: file)
        XCTAssertNotNil(reopened.readError)
        XCTAssertTrue(reopened.items.isEmpty)
        reopened.remove(first)
        XCTAssertEqual(try Data(contentsOf: file), ambiguous)
    }
}
