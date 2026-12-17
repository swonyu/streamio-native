import AppIntents
import SwiftUI
import SafariServices

@main struct StreamioApp: App {
    @StateObject private var library = LibraryStore()
    var body: some Scene { WindowGroup { LanguageRoot().environmentObject(library).tint(.mint).preferredColorScheme(.dark) } }
}

struct SecureBrowser: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.preferredControlTintColor = .systemMint
        return controller
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

struct RootView: View {
    let language: AppLanguage
    let selectLanguage: (AppLanguage) -> Void
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var shortcuts = StreamioShortcutInbox.shared
    @StateObject private var navigation = StreamioNavigation()
    @StateObject private var catalogue = CatalogModel()

    var body: some View {
        TabView(selection: $navigation.tab) {
            HomeView(catalogue: catalogue)
                .tabItem { Label("Discover", systemImage: "sparkles.tv") }.tag(StreamioNavigation.Tab.discover)
            CatalogView(model: catalogue)
                .tabItem { Label("Catalogue", systemImage: "rectangle.stack") }.tag(StreamioNavigation.Tab.catalogue)
            LibraryView()
                .tabItem { Label("My Library", systemImage: "bookmark") }.tag(StreamioNavigation.Tab.library)
            NavigationStack { SettingsView(language: language, selectLanguage: selectLanguage) }
                .tabItem { Label("About", systemImage: "gearshape") }.tag(StreamioNavigation.Tab.about)
        }
        .sheet(item: $navigation.sheet, onDismiss: navigation.sheetDidDismiss) { sheet in
            switch sheet {
            case .saveTitle: AddTitleView()
            case .website(let url): SecureBrowser(url: url).ignoresSafeArea()
            case .player(let url): NativePlayer(url: url)
            }
        }
        .environmentObject(navigation)
        .onChange(of: scenePhase == .active ? shortcuts.request?.id : nil, initial: true) { _, requestID in
            if requestID != nil { shortcuts.deliver(to: navigation) }
        }
    }
}

struct HomeView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var navigation: StreamioNavigation
    @EnvironmentObject private var library: LibraryStore
    @ObservedObject var catalogue: CatalogModel

    private var searchTerm: String {
        navigation.query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack(path: $navigation.discoverPath) {
            List {
                if searchTerm.isEmpty {
                    if library.items.isEmpty && !typeSize.isAccessibilitySize {
                        Section {
                            CinemaArtwork()
                                .modifier(SurfaceCard())
                                .frame(maxWidth: 600)
                                .frame(maxWidth: .infinity)
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Color.clear)
                        }
                    }
                    Section {
                        Button { navigation.open(.library) } label: {
                            Label("My Library", systemImage: "bookmark")
                        }
                        browseCatalogue
                    }
                    if !library.items.isEmpty {
                        Section("Recently saved") {
                            ForEach(library.items.sorted { $0.addedAt > $1.addedAt }.prefix(3)) { item in
                                savedRow(item)
                            }
                        }
                    }
                    Section {
                        if let website = library.website {
                            Button { navigation.sheet = .website(website) } label: {
                                Label("Open website", systemImage: "safari")
                            }
                        } else {
                            Button { navigation.tab = .about } label: {
                                Label("Set up website", systemImage: "safari")
                            }
                        }
                    }
                } else {
                    searchResults
                }
                if let error = library.readError {
                    Section { Text(LocalizedStringKey(error)).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Streamio")
            .searchable(text: $navigation.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search titles")
            .navigationDestination(for: StreamioNavigation.CataloguePage.self) { page in
                TitleView(title: page.title, manifest: page.manifest)
            }
        }
    }

    @ViewBuilder private var searchResults: some View {
        let matches = TitleSearchResults(query: searchTerm, saved: library.items, catalogue: catalogue.titles)
        if !matches.saved.isEmpty {
            Section("My Library") { ForEach(matches.saved) { item in savedRow(item) } }
        }
        if let manifest = catalogue.manifestURL, !matches.catalogue.isEmpty {
            Section("Catalogue") {
                ForEach(matches.catalogue, id: \.self) { title in
                    NavigationLink(value: StreamioNavigation.CataloguePage(title: title, manifest: manifest)) {
                        Label(title.name, systemImage: title.type == "series" ? "tv" : "film")
                    }
                }
            }
        }
        if catalogue.loading {
            ProgressView("Loading…")
        } else if matches.saved.isEmpty && matches.catalogue.isEmpty && library.readError == nil {
            ContentUnavailableView {
                Label("No matching titles", systemImage: "magnifyingglass")
            } description: {
                Text("Search includes your saved titles and the currently loaded catalogue.")
            } actions: {
                browseCatalogue
            }
            .listRowBackground(Color.clear)
        }
    }

    private func savedRow(_ item: SavedTitle) -> some View {
        Button {
            if let link = library.bookmark(item.url.absoluteString) { navigation.sheet = .website(link) }
            else { navigation.tab = .about }
        } label: {
            Label(item.title, systemImage: "bookmark")
        }
    }

    private var browseCatalogue: some View {
        Button { navigation.tab = .catalogue } label: {
            Label("Browse catalogue", systemImage: "rectangle.stack")
        }
    }
}

struct TitleSearchResults {
    let saved: [SavedTitle]
    let catalogue: [CatalogTitle]

    init(query: String, saved: [SavedTitle], catalogue: [CatalogTitle]) {
        self.saved = saved.filter { $0.title.localizedStandardContains(query) }
            .sorted { $0.addedAt > $1.addedAt }
        self.catalogue = catalogue.filter { $0.name.localizedStandardContains(query) }
    }
}

struct LibraryView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var navigation: StreamioNavigation
    var filtered: [SavedTitle] {
        library.items.filter { navigation.libraryFilter.isEmpty || $0.title.localizedStandardContains(navigation.libraryFilter) }
            .sorted { $0.addedAt > $1.addedAt }
    }
    var body: some View {
        NavigationStack {
            Group {
                if let error = library.readError { ContentUnavailableView("Library needs attention", systemImage: "exclamationmark.triangle", description: Text(LocalizedStringKey(error))) }
                else if library.items.isEmpty { ContentUnavailableView("No saved titles yet", systemImage: "bookmark", description: Text("Tap + to save a title link. Your library stays on this device.")) }
                else {
                    List(filtered) { item in
                        let link = library.bookmark(item.url.absoluteString)
                        Button {
                            if let link { navigation.sheet = .website(link) }
                            else { navigation.tab = .about }
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(item.title).foregroundStyle(.primary)
                                    Text(item.url.host ?? "").font(.caption).foregroundStyle(.secondary)
                                    if link == nil {
                                        Text("Choose this website in About to open the link.").font(.caption)
                                    }
                                }
                            } icon: {
                                Image(systemName: "play.rectangle.fill").foregroundStyle(.mint)
                            }.padding(.vertical, 8)
                        }.swipeActions { Button("Remove", role: .destructive) { navigation.removal = item } }
                    }.overlay { if filtered.isEmpty { ContentUnavailableView("No matching titles", systemImage: "magnifyingglass") } }
                }
            }.navigationTitle("My Library").searchable(text: $navigation.libraryFilter, prompt: "Search saved titles")
                .safeAreaInset(edge: .top) {
                    if let error = library.writeError { LibraryWriteNotice(message: error) }
                }
                .toolbar { Button { navigation.sheet = .saveTitle } label: { Label("Save title", systemImage: "plus") }.disabled(library.readError != nil) }
                .alert("Remove saved title?", isPresented: Binding(get: { navigation.removal != nil }, set: { if !$0 { navigation.removal = nil } })) {
                    Button("Cancel", role: .cancel) { navigation.removal = nil }
                    Button("Remove", role: .destructive) { if let item = navigation.removal { library.remove(item) }; navigation.removal = nil }
                } message: { Text("This removes the bookmark from this device only.") }
        }
    }
}

private struct LibraryWriteNotice: View {
    let message: String

    var body: some View {
        Label(LocalizedStringKey(message), systemImage: "exclamationmark.triangle")
            .foregroundStyle(.orange)
            .padding()
            .frame(maxWidth: .infinity)
            .background(.regularMaterial, ignoresSafeAreaEdges: [])
    }
}

struct AddTitleView: View {
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var link = ""
    @State private var saveError: String?
    var body: some View {
        NavigationStack {
            Form {
                if library.website == nil { WebsiteSection() }
                Section("Save for later") {
                    TextField("Title", text: $title)
                    TextField("https://example.org/…", text: $link).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section { Text("Save an HTTPS link from your chosen website. Leave out query strings. Saving a link does not download media.") }
            }
            .safeAreaInset(edge: .top) {
                if let saveError { LibraryWriteNotice(message: saveError) }
            }
            .navigationTitle("Save title").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let url = library.bookmark(link) else { return }
                        if library.add(title: title, url: url) { dismiss() }
                        else { saveError = library.error }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || library.bookmark(link) == nil)
                }
            }
        }
    }
}

private struct WebsiteSection: View {
    @EnvironmentObject private var library: LibraryStore
    @State private var address = ""

    var body: some View {
        Section {
            if let site = library.website {
                Text(site.absoluteString).textSelection(.enabled)
                Button("Remove website", role: .destructive) { library.clearWebsite() }
            } else {
                TextField("https://example.org", text: $address)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("website-address")
                Button("Use this website") {
                    if library.configureWebsite(address) { address = "" }
                }
                .disabled(LinkPolicy.website(address) == nil)
                .accessibilityIdentifier("website-save")
            }
        } header: {
            Text("Website")
        } footer: {
            if library.website == nil {
                Text("Enter the HTTPS home address of a website you trust. Leave out paths, passwords and query strings.")
            } else {
                Text("This website opens only when you choose it. Removing it keeps your bookmarks on this device.")
            }
        }
    }
}

struct SettingsView: View {
    let language: AppLanguage
    let selectLanguage: (AppLanguage) -> Void

    var body: some View {
        List {
            Section {
                NavigationLink {
                    LanguageChoices(selection: language, select: selectLanguage)
                } label: {
                    LabeledContent {
                        language.name
                    } label: {
                        Label("App language", systemImage: "globe")
                    }
                }
                .accessibilityLabel(Text("App language"))
                .accessibilityValue(language.name)
                .accessibilityIdentifier("app-language-settings")
            }
            WebsiteSection()
            Section("Siri Shortcuts") {
                ShortcutsLink().accessibilityIdentifier("streamio-shortcuts")
            }
            Section("Streamio for iPhone · 0.1") {
                Text("Native companion preview").font(.headline)
                Text("Native catalogues and direct HTTPS playback from authorized add-ons, local bookmarks and secure website access. Series episodes are supported when supplied by the source. Account sync is not yet supported.")
            }
            Section("Privacy") {
                Label("Bookmarks stored on this device", systemImage: "iphone")
                Label("No analytics SDK or advertising", systemImage: "hand.raised")
                Text("Your chosen website handles sign-in and has its own privacy policy. Bookmarks stay on this device.")
            }
            Section("Availability") { Text("Playback depends on your authorized provider. This app respects subscriptions and source restrictions.") }
        }.navigationTitle("About")
    }
}
