import SwiftUI
import AVKit

struct CatalogView: View {
    @ObservedObject var model: CatalogModel
    @State private var address = ""
    @FocusState private var editingAddress: Bool
    @State private var query = ""
    var body: some View {
        NavigationStack {
            List {
                if let manifest = model.manifest {
                    Section(manifest.name) {
                        ForEach(manifest.catalogs, id: \.self) { catalog in
                            Button(catalog.name ?? catalog.id) { Task { await model.load(catalog) } }
                        }
                        Button("Disconnect source", role: .destructive) { model.disconnect() }
                    }
                    Section("Titles") {
                        ForEach(model.titles.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }, id: \.self) { title in
                            if let url = model.manifestURL { NavigationLink { TitleView(title: title, manifest: url) } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: title.type == "series" ? "tv" : "film").font(.title2).foregroundStyle(.mint).frame(width: 45, height: 60).background(.mint.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                                    VStack(alignment: .leading) { Text(title.name).font(.headline); typeLabel(for: title.type).font(.caption).foregroundStyle(.secondary) }
                                }
                            } }
                        }
                        if !model.loading && model.titles.isEmpty { Text("Choose a catalogue above to browse.").foregroundStyle(.secondary) }
                    }
                } else {
                    Section("Connect a free, authorized add-on") {
                        Text("Browse catalogues natively. Only connect sources you are authorized to use; this app does not include streaming providers or bypass subscriptions.")
                        TextField("https://example.com/manifest.json", text: $address).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .focused($editingAddress)
                        Button("Connect") {
                            editingAddress = false
                            Task { await model.connect(address) }
                        }.disabled(model.loading || address.isEmpty)
                        Text("The source address stays in memory for this session. Requests go to that provider, without Streamio cookies or credentials.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if model.loading { ProgressView("Loading…") }
                if let error = model.error { Text(LocalizedStringKey(error)).foregroundStyle(.orange) }
            }.navigationTitle("Catalogue").searchable(text: $query, prompt: "Search loaded titles")
        }
    }

    private func typeLabel(for type: String) -> Text {
        switch type {
        case "movie": return Text("Movie")
        case "series": return Text("Series")
        default: return Text(verbatim: type)
        }
    }
}

struct TitleView: View {
    let title: CatalogTitle
    let manifest: URL
    @State private var streams: [StreamSource] = []
    @State private var episodes: [Episode] = []
    @State private var selectedEpisode: Episode?
    @State private var loading = false
    @State private var error: String?
    @State private var episodeError: String?
    @EnvironmentObject private var navigation: StreamioNavigation
    var body: some View {
        List {
            Section { Text(title.name).font(.title.bold()); if let description = title.description { Text(description) } }
            if title.type == "series" {
                Section("Episodes") {
                    ForEach(episodes) { episode in
                        Button { selectedEpisode = episode; Task { await fetch(id: episode.id) } } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                if let title = episode.title, !title.isEmpty { Text(verbatim: title) }
                                else { Text("Untitled episode") }
                                if let season = episode.season, let number = episode.episode { Text("Season \(season) · Episode \(number)").font(.caption).foregroundStyle(.secondary) }
                                if selectedEpisode?.id == episode.id { Text("Selected").font(.caption).foregroundStyle(.mint) }
                            }
                        }.disabled(loading)
                    }
                    if let episodeError { Text(LocalizedStringKey(episodeError)).foregroundStyle(.orange) }
                    if episodes.isEmpty && !loading { Button("Reload episodes") { Task { await loadEpisodes() } } }
                }
            }
            Section("Playback") {
                if title.type != "series" { Button("Find playable sources") { Task { await fetch(id: title.id) } }.disabled(loading) }
                if loading { ProgressView("Loading…") }
                ForEach(Array(streams.enumerated()), id: \.offset) { _, source in
                    if let url = source.playableURL {
                        Button { navigation.sheet = .player(url) } label: {
                            Label {
                                if let name = source.title ?? source.name { Text(verbatim: name) }
                                else { Text("Play") }
                            } icon: { Image(systemName: "play.fill") }
                        }
                    }
                }
                if let error { Text(LocalizedStringKey(error)).foregroundStyle(.orange) }
                Text("Only direct HTTPS streams are supported. Torrent, debrid, paid access and unsupported codecs are not enabled. A listed stream is not a playback guarantee.").font(.caption).foregroundStyle(.secondary)
            }
        }.navigationTitle(title.name).navigationBarTitleDisplayMode(.inline)
            .task { if title.type == "series" { await loadEpisodes() } }
    }
    private func loadEpisodes() async {
        loading = true; episodeError = nil; episodes = []; streams = []; selectedEpisode = nil
        defer { loading = false }
        do {
            let response = try await AddonClient().load(MetadataResponse.self, from: SourcePolicy.endpoint(manifest: manifest, components: ["meta", title.type, title.id]))
            episodes = EpisodeOrder.normalized(response.meta?.videos ?? [])
            if episodes.isEmpty { episodeError = "This source has not supplied any episodes." }
        } catch is CancellationError {} catch { episodeError = AddonError(error).messageKey }
    }
    private func fetch(id: String) async {
        loading = true; error = nil; streams = []
        defer { loading = false }
        do {
            let response = try await AddonClient().load(StreamResponse.self, from: SourcePolicy.endpoint(manifest: manifest, components: ["stream", title.type, id]))
            streams = response.streams.filter { $0.playableURL != nil }
            if streams.isEmpty { error = "No compatible direct HTTPS streams are available." }
        } catch is CancellationError {} catch { self.error = AddonError(error).messageKey }
    }
}
struct NativePlayer: View {
    @StateObject private var model: PlayerModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    init(url: URL) { _model = StateObject(wrappedValue: PlayerModel(url: url)) }
    var body: some View {
        NavigationStack {
            VStack { VideoPlayer(player: model.player); if model.failed { Text("Playback failed. The stream may be offline or unsupported.").padding() } }
                .navigationTitle("Player").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { dismiss() } }
        }.onAppear { model.player.play() }.onDisappear { model.player.pause(); model.player.replaceCurrentItem(with: nil) }
            .onChange(of: phase) { _, value in if value != .active { model.player.pause() } }
    }
}
@MainActor final class PlayerModel: ObservableObject {
    let player: AVPlayer
    @Published var failed = false
    private var observation: NSKeyValueObservation?
    init(url: URL) {
        let item = AVPlayerItem(url: url); player = AVPlayer(playerItem: item)
        observation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            let failed = item.status == .failed
            Task { @MainActor [weak self] in self?.failed = failed }
        }
    }
}
