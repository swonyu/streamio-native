import SwiftUI

enum AppLanguage: String, CaseIterable {
    case system
    case english = "en"
    case arabic = "ar"

    var name: Text {
        switch self {
        case .system: return Text("Use device language")
        case .english, .arabic:
            var text = AttributedString(self == .english ? "English" : "العربية")
            text.languageIdentifier = rawValue
            return Text(text)
        }
    }

    func locale(inheriting deviceLocale: Locale) -> Locale {
        guard self != .system else { return deviceLocale }
        return Locale(languageCode: Locale.LanguageCode(rawValue), languageRegion: deviceLocale.region)
    }

    func direction(inheriting deviceDirection: LayoutDirection) -> LayoutDirection {
        switch self {
        case .system: return deviceDirection
        case .english: return .leftToRight
        case .arabic: return .rightToLeft
        }
    }
}

struct LanguageRoot: View {
    @AppStorage("streamio.interfaceLanguage") private var storedLanguage = ""
    @Environment(\.locale) private var deviceLocale
    @Environment(\.layoutDirection) private var deviceDirection

    var body: some View {
        let selection = AppLanguage(rawValue: storedLanguage)
        let language = selection ?? .system
        Group {
            if let selection {
                RootView(language: selection, selectLanguage: select)
            } else {
                NavigationStack { LanguageChoices(selection: nil, select: select) }
            }
        }
        .environment(\.locale, language.locale(inheriting: deviceLocale))
        .environment(\.layoutDirection, language.direction(inheriting: deviceDirection))
    }

    private func select(_ option: AppLanguage) {
        storedLanguage = option.rawValue
    }
}

struct LanguageChoices: View {
    @Environment(\.dismiss) private var dismiss
    let selection: AppLanguage?
    let select: (AppLanguage) -> Void

    var body: some View {
        List {
            Section {
                ForEach(AppLanguage.allCases, id: \.self) { option in
                    Button {
                        select(option)
                        if selection != nil { dismiss() }
                    } label: {
                        HStack {
                            option.name.foregroundStyle(.primary)
                            Spacer()
                            if option == selection {
                                Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityHidden(true)
                            }
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel(option.name)
                    .accessibilityAddTraits(option == selection ? .isSelected : [])
                    .accessibilityIdentifier("language-" + option.rawValue)
                }
            } footer: {
                if selection == nil { Text("You can change the language later in About.") }
            }
        }
        .navigationTitle("App language")
    }
}
