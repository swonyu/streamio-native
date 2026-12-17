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
