import XCTest
@testable import Streamio
final class AddonTests: XCTestCase {
    func testSourcePolicyRejectsUnsafeURLs() {
        for url in ["http://example.com", "https://127.0.0.1", "https://[::1]", "https://test.local", "https://localhost", "https://user:pass@example.com", "https://example.com:8080"] { XCTAssertNil(SourcePolicy.publicHTTPS(url), url) }
        XCTAssertNotNil(SourcePolicy.publicHTTPS("https://media.example.com/movie.m3u8"))
    }
    func testEndpointEncodesIdentifierAsSingleSegment() {
        let url = SourcePolicy.endpoint(manifest: URL(string: "https://example.com/addon/manifest.json")!, components: ["catalog", "movie", "a/b?x=1"])
        XCTAssertEqual(url.absoluteString, "https://example.com/addon/catalog/movie/a%2Fb%3Fx%3D1.json")
    }
    func testManifestAndCatalogueDecode() throws {
        let manifest = try JSONDecoder().decode(AddonManifest.self, from: Data(#"{"name":"Fixture","catalogs":[{"type":"movie","id":"public","name":"Public domain"}]}"#.utf8))
        XCTAssertEqual(manifest.catalogs.count, 1)
        let catalog = try JSONDecoder().decode(CatalogResponse.self, from: Data(#"{"metas":[{"id":"fixture","type":"movie","name":"Test title"}]}"#.utf8))
        XCTAssertEqual(catalog.metas.first?.name, "Test title")
    }
    func testOnlyDirectHTTPSStreamsPlayable() throws {
        let response = try JSONDecoder().decode(StreamResponse.self, from: Data(#"{"streams":[{"url":"https://media.example.com/film.m3u8"},{"infoHash":"hash"},{"url":"http://media.example.com/film.mp4"},{"url":"file:///tmp/secret"}]}"#.utf8))
        XCTAssertEqual(response.streams.filter { $0.playableURL != nil }.count, 1)
    }
}
