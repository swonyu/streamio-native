import XCTest
@testable import Streamio
final class EpisodeTests: XCTestCase {
    func testEpisodesUseProviderIDsAndSeasonOrder() throws {
        let json = #"{"meta":{"videos":[{"id":"show:2:1","season":2,"episode":1},{"id":"show:1:2","season":1,"episode":2,"title":"Second"},{"id":"show:1:1","season":1,"episode":1},{"id":"show:1:1","season":1,"episode":1},{"id":" ","season":0,"episode":0}]}}"#
        let response = try JSONDecoder().decode(MetadataResponse.self, from: Data(json.utf8))
        let episodes = EpisodeOrder.normalized(response.meta!.videos!)
        XCTAssertEqual(episodes.map(\.id), ["show:1:1", "show:1:2", "show:2:1"])
        XCTAssertEqual(SourcePolicy.endpoint(manifest: URL(string: "https://example.com/manifest.json")!, components: ["stream", "series", episodes[1].id]).absoluteString, "https://example.com/stream/series/show%3A1%3A2.json")
    }
    func testMissingMetadataAndVideosAreEmpty() throws {
        XCTAssertNil(try JSONDecoder().decode(MetadataResponse.self, from: Data(#"{"meta":null}"#.utf8)).meta)
        XCTAssertNil(try JSONDecoder().decode(MetadataResponse.self, from: Data(#"{"meta":{}}"#.utf8)).meta?.videos)
    }
}
