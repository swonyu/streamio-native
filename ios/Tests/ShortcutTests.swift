import AppIntents
import XCTest
@testable import Streamio

@MainActor
final class ShortcutTests: XCTestCase {
    func testSearchAndLibraryIntentsNavigateToTheirRoots() async throws {
        let navigation = StreamioNavigation()
        let otherWindow = StreamioNavigation()
        let inbox = StreamioShortcutInbox.shared
        let source = URL(string: "https://example.org/manifest.json")!
        let item = CatalogTitle(id: "one", type: "movie", name: "One", description: nil, poster: nil)
        navigation.tab = .catalogue
        navigation.discoverPath = [.init(title: item, manifest: source)]
        navigation.sheet = .player(source)

        let search = SearchStreamioTitles()
        search.query = "  القمر  "
        _ = try await search.perform()
        inbox.deliver(to: navigation)
        inbox.deliver(to: otherWindow)
        XCTAssertTrue(otherWindow.query.isEmpty)
        XCTAssertEqual(navigation.tab, .discover)
        XCTAssertEqual(navigation.query, "القمر")
        XCTAssertTrue(navigation.discoverPath.isEmpty)
        XCTAssertNil(navigation.sheet)

        navigation.libraryFilter = "old filter"
        _ = try await OpenStreamioLibrary().perform()
        inbox.deliver(to: navigation)
        XCTAssertEqual(navigation.tab, .library)
        XCTAssertTrue(navigation.libraryFilter.isEmpty)
        search.query = "  \n"
        do {
            _ = try await search.perform()
            XCTFail("An empty title should request a value.")
        } catch {
            XCTAssertNil(inbox.request)
            XCTAssertEqual(navigation.tab, .library)
        }
    }

    func testLatestShortcutWaitsForBookmarkEditor() {
        let navigation = StreamioNavigation()
        navigation.tab = .library
        navigation.sheet = .saveTitle
        navigation.open(.library)
        navigation.open(.search("Two"))
        XCTAssertEqual(navigation.sheet, .saveTitle)
        XCTAssertEqual(navigation.tab, .library)
        XCTAssertTrue(navigation.query.isEmpty)

        navigation.sheet = nil
        navigation.sheetDidDismiss()
        XCTAssertEqual(navigation.tab, .discover)
        XCTAssertEqual(navigation.query, "Two")

        navigation.sheet = .saveTitle
        navigation.open(.search("Superseded"))
        navigation.sheet = nil
        navigation.open(.library)
        navigation.sheetDidDismiss()
        XCTAssertEqual(navigation.tab, .library)
    }

    func testSearchIncludesSavedAndLoadedTitles() {
        let first = SavedTitle(title: "Café", url: URL(string: "https://example.org")!, addedAt: Date(timeIntervalSince1970: 1))
        let recent = SavedTitle(title: "Café Two", url: URL(string: "https://example.org")!, addedAt: Date(timeIntervalSince1970: 2))
        let other = SavedTitle(title: "Another title", url: URL(string: "https://example.org")!)
        let loaded = CatalogTitle(id: "a", type: "movie", name: "Café Stories", description: nil, poster: nil)
        let unrelated = CatalogTitle(id: "b", type: "movie", name: "Another film", description: nil, poster: nil)
        let results = TitleSearchResults(query: "CAFE", saved: [first, other, recent], catalogue: [unrelated, loaded])
        XCTAssertEqual(results.saved, [recent, first])
        XCTAssertEqual(results.catalogue, [loaded])
        let missing = TitleSearchResults(query: "missing", saved: [first], catalogue: [loaded])
        XCTAssertTrue(missing.saved.isEmpty)
        XCTAssertTrue(missing.catalogue.isEmpty)
    }
}
