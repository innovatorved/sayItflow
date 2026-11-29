import XCTest
@testable import SayItFlow

final class VocabularyStoreTests: XCTestCase {
    private static let defaultsKey = "sayitflow.customVocabulary"
    private var previousRawData: Data?

    override func setUp() {
        super.setUp()
        previousRawData = UserDefaults.standard.data(forKey: Self.defaultsKey)
        VocabularyStore.invalidateCache()
    }

    override func tearDown() {
        if let previousRawData {
            UserDefaults.standard.set(previousRawData, forKey: Self.defaultsKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.defaultsKey)
        }
        VocabularyStore.invalidateCache()
        super.tearDown()
    }

    func testCachedCaseCorrectionsApplyAndInvalidateOnSave() {
        VocabularyStore.save(Vocabulary(terms: ["SayItFlow", "SwiftUI", "PostgreSQL"]))
        let first = VocabularyStore.applyCaseCorrections(to: "I love sayitflow and swiftui with postgresql.")
        XCTAssertEqual(first, "I love SayItFlow and SwiftUI with PostgreSQL.")

        // Update vocabulary and verify cache invalidates immediately
        VocabularyStore.save(Vocabulary(terms: ["Xcode"]))
        let second = VocabularyStore.applyCaseCorrections(to: "Open xcode and sayitflow.")
        XCTAssertEqual(second, "Open Xcode and sayitflow.")
    }

    func testSymbolBoundaryTermsMatchCorrectly() {
        VocabularyStore.save(Vocabulary(terms: ["C++", ".NET", "@SayItFlow"]))
        let output = VocabularyStore.applyCaseCorrections(to: "We write c++ and .net with @sayitflow.")
        XCTAssertEqual(output, "We write C++ and .NET with @SayItFlow.")
    }
}
