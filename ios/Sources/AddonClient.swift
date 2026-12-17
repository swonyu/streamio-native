import Foundation
import Combine

struct AddonCatalog: Decodable, Identifiable, Hashable {
    let type: String
    let id: String
    let name: String?
}
struct AddonManifest: Decodable { let name: String; let catalogs: [AddonCatalog] }
struct CatalogTitle: Decodable, Identifiable, Hashable {
    let id: String
    let type: String
    let name: String
    let description: String?
    let poster: String?
}
struct CatalogResponse: Decodable { let metas: [CatalogTitle] }
struct StreamSource: Decodable, Identifiable {
    let name: String?
    let title: String?
    let url: String?
    let infoHash: String?
    var id: String { [url, name, title, infoHash].compactMap { $0 }.joined(separator: "|") }
    var playableURL: URL? { guard infoHash == nil, let url else { return nil }; return SourcePolicy.publicHTTPS(url) }
}
struct StreamResponse: Decodable { let streams: [StreamSource] }

enum SourcePolicy {
    static func publicHTTPS(_ string: String) -> URL? {
        guard let u = URL(string: string), u.scheme == "https", let host = u.host?.lowercased(),
              u.user == nil, u.password == nil, u.port == nil || u.port == 443,
              host.contains("."), !host.contains(":"), !host.hasSuffix(".local"), !host.hasSuffix(".localhost"),
              !host.hasSuffix(".internal"), host.split(separator: ".").last?.allSatisfy({ $0.isNumber }) == false else { return nil }
        return u
    }
    static func endpoint(manifest: URL, components: [String]) -> URL {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        var parts = URLComponents(url: manifest.deletingLastPathComponent(), resolvingAgainstBaseURL: false)!
        parts.query = nil; parts.fragment = nil
        parts.percentEncodedPath += (parts.percentEncodedPath.hasSuffix("/") ? "" : "/") + components.map { $0.addingPercentEncoding(withAllowedCharacters: allowed)! }.joined(separator: "/") + ".json"
        return parts.url!
    }
}

enum AddonError: LocalizedError {
    case unsafe, response, oversized, offline, timedOut

    init(_ error: Error) {
        if let error = error as? AddonError { self = error; return }
        switch (error as? URLError)?.code {
        case .notConnectedToInternet, .networkConnectionLost: self = .offline
        case .timedOut: self = .timedOut
        default: self = .response
        }
    }

    var messageKey: String {
        switch self {
        case .unsafe: return "Use a public HTTPS source without credentials."
        case .response: return "The source could not be loaded. Check its address and availability."
        case .oversized: return "This source returned too much data."
        case .offline: return "Check your internet connection and try again."
        case .timedOut: return "The source took too long to respond. Try again."
        }
    }

    var errorDescription: String? { NSLocalizedString(messageKey, comment: "") }
}
final class SameOriginRedirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard let url = request.url, SourcePolicy.publicHTTPS(url.absoluteString) != nil, url.host == task.originalRequest?.url?.host else { completionHandler(nil); return }
        completionHandler(request)
    }
}
struct AddonClient {
    func load<T: Decodable>(_ type: T.Type, from url: URL) async throws -> T {
        guard SourcePolicy.publicHTTPS(url.absoluteString) != nil else { throw AddonError.unsafe }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        let session = URLSession(configuration: config, delegate: SameOriginRedirects(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url); request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (bytes, response) = try await session.bytes(for: request)
        guard let response = response as? HTTPURLResponse, response.statusCode == 200 else { throw AddonError.response }
        guard response.expectedContentLength <= 2_000_000 else { throw AddonError.oversized }
        var data = Data()
        for try await byte in bytes { if data.count >= 2_000_000 { throw AddonError.oversized }; data.append(byte) }
        return try JSONDecoder().decode(type, from: data)
    }
}

@MainActor final class CatalogModel: ObservableObject {
    @Published var manifest: AddonManifest?
    @Published var manifestURL: URL?
    @Published var titles: [CatalogTitle] = []
    @Published var loading = false
    @Published var error: String?
    private var revision = UUID()
    func connect(_ text: String) async {
        let ticket = UUID(); revision = ticket; loading = true; error = nil; titles = []; manifest = nil; manifestURL = nil
        defer { if revision == ticket { loading = false } }
        do {
            guard let url = SourcePolicy.publicHTTPS(text.trimmingCharacters(in: .whitespacesAndNewlines)), url.lastPathComponent == "manifest.json", url.query == nil, url.fragment == nil else { throw AddonError.unsafe }
            let value = try await AddonClient().load(AddonManifest.self, from: url)
            guard ticket == revision else { return }; manifest = value; manifestURL = url
        } catch { if ticket == revision { self.error = AddonError(error).messageKey } }
    }
    func load(_ catalog: AddonCatalog) async {
        guard let url = manifestURL else { return }
        let ticket = UUID(); revision = ticket; loading = true; error = nil; titles = []
        defer { if revision == ticket { loading = false } }
        do {
            let value = try await AddonClient().load(CatalogResponse.self, from: SourcePolicy.endpoint(manifest: url, components: ["catalog", catalog.type, catalog.id]))
            guard ticket == revision else { return }
            var seen = Set<String>(); titles = value.metas.filter { seen.insert($0.type + ":" + $0.id).inserted }
        } catch { if ticket == revision { self.error = AddonError(error).messageKey } }
    }
    func disconnect() { revision = UUID(); manifest = nil; manifestURL = nil; titles = []; error = nil; loading = false }
}

struct Episode: Decodable, Identifiable, Hashable {
    let id: String
    let title: String?
    let season: Int?
    let episode: Int?
    let released: String?
}
struct TitleMetadata: Decodable { let videos: [Episode]? }
struct MetadataResponse: Decodable { let meta: TitleMetadata? }
enum EpisodeOrder {
    static func normalized(_ episodes: [Episode]) -> [Episode] {
        var seen = Set<String>()
        return episodes.filter { !$0.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && seen.insert($0.id).inserted }
            .sorted {
                let left = ($0.season ?? Int.max, $0.episode ?? Int.max, $0.released ?? "", $0.id)
                let right = ($1.season ?? Int.max, $1.episode ?? Int.max, $1.released ?? "", $1.id)
                return left < right
            }
    }
}
