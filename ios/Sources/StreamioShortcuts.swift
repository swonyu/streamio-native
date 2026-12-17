import AppIntents
import SwiftUI

@MainActor
final class StreamioNavigation: ObservableObject {
    enum Tab: Hashable { case discover, catalogue, library, about }
    enum Route { case library, search(String) }
    enum Sheet: Hashable, Identifiable {
        case saveTitle, website(URL), player(URL)
        var id: Self { self }
    }
    struct CataloguePage: Hashable {
        let title: CatalogTitle
        let manifest: URL
    }

    @Published var tab = Tab.discover
    @Published var query = ""
    @Published var discoverPath: [CataloguePage] = []
    @Published var libraryFilter = ""
    @Published var sheet: Sheet?
    @Published var removal: SavedTitle?
    private var pendingRoute: Route?

    func open(_ route: Route) {
        // Let the person finish their bookmark before a shortcut switches screens.
        if sheet == .saveTitle {
            pendingRoute = route
            return
        }
        pendingRoute = nil
        sheet = nil
        removal = nil
        switch route {
        case .library:
            libraryFilter = ""
            tab = .library
        case .search(let title):
            discoverPath.removeAll()
            query = title
            tab = .discover
        }
    }

    func sheetDidDismiss() {
        guard let route = pendingRoute else { return }
        open(route)
    }
}

// Only a foreground window claims a shortcut. A cold launch keeps it until then.
@MainActor
final class StreamioShortcutInbox: ObservableObject {
    struct Request: Identifiable {
        let id = UUID()
        let route: StreamioNavigation.Route
    }

    static let shared = StreamioShortcutInbox()
    @Published private(set) var request: Request?

    func send(_ route: StreamioNavigation.Route) {
        request = Request(route: route)
    }

    func deliver(to navigation: StreamioNavigation) {
        guard let request else { return }
        self.request = nil
        navigation.open(request.route)
    }
}

struct OpenStreamioLibrary: AppIntent {
    static let title: LocalizedStringResource = "Open My Library"
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground }
    @available(*, deprecated)
    static var openAppWhenRun: Bool { true }

    @MainActor
    func perform() async throws -> some IntentResult {
        StreamioShortcutInbox.shared.send(.library)
        return .result()
    }
}

struct SearchStreamioTitles: AppIntent {
    static let title: LocalizedStringResource = "Search Titles"
    static let description = IntentDescription("Search includes your saved titles and the currently loaded catalogue.")
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground }
    @available(*, deprecated)
    static var openAppWhenRun: Bool { true }

    @Parameter(title: "Title", requestValueDialog: "Which title would you like to find?")
    var query: String

    @MainActor
    func perform() async throws -> some IntentResult {
        let title = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            throw $query.needsValueError("Which title would you like to find?")
        }
        StreamioShortcutInbox.shared.send(.search(title))
        return .result()
    }
}

struct StreamioShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenStreamioLibrary(),
            phrases: ["Open my library in \(.applicationName)"],
            shortTitle: "Open My Library",
            systemImageName: "bookmark"
        )
        AppShortcut(
            intent: SearchStreamioTitles(),
            phrases: ["Search titles in \(.applicationName)"],
            shortTitle: "Search Titles",
            systemImageName: "magnifyingglass"
        )
    }
}
