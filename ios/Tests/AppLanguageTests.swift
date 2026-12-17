import SwiftUI
import XCTest
@testable import Streamio

final class AppLanguageTests: XCTestCase {
    func testDeviceChoiceInheritsLocaleAndDirection() {
        let locale = Locale(identifier: "ar_SA")
        XCTAssertEqual(AppLanguage.system.locale(inheriting: locale), locale)
        XCTAssertEqual(AppLanguage.system.direction(inheriting: .rightToLeft), .rightToLeft)
        XCTAssertEqual(AppLanguage.system.direction(inheriting: .leftToRight), .leftToRight)
        XCTAssertNil(AppLanguage(rawValue: ""))
        XCTAssertNil(AppLanguage(rawValue: "unsupported"))
    }

    func testExplicitChoicesMatchTheShippedLanguagesAndRetainRegion() {
        let locale = Locale(identifier: "en_SA")
        XCTAssertEqual(AppLanguage.allCases.map(\.rawValue), ["system", "en", "ar"])
        for language in [AppLanguage.english, .arabic] {
            let resolved = language.locale(inheriting: locale)
            XCTAssertEqual(resolved.language.languageCode?.identifier, language.rawValue)
            XCTAssertEqual(resolved.region, locale.region)
        }
        XCTAssertEqual(AppLanguage.english.direction(inheriting: .rightToLeft), .leftToRight)
        XCTAssertEqual(AppLanguage.arabic.direction(inheriting: .leftToRight), .rightToLeft)
    }
}
