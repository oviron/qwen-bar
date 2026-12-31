import XCTest

final class LocalizationTests: XCTestCase {
    private let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func strings(_ language: String) throws -> [String: String] {
        let url = root.appendingPathComponent("Localization/\(language).lproj/Localizable.strings")
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        return try XCTUnwrap(plist as? [String: String])
    }

    private func appSource() throws -> String {
        try String(contentsOf: root.appendingPathComponent("Sources/QwenBar/QwenBarApp.swift"), encoding: .utf8)
    }

    /// Keys of `String(localized:)` in the app. An interpolated value becomes `%@`: all of them are strings.
    private func usedKeys() throws -> Set<String> {
        let source = try appSource()
        let literal = try NSRegularExpression(pattern: #"String\(\s*localized:\s*"((?:\\\((?:[^()]|\([^()]*\))*\)|[^"\\])*)""#)
        let matches = literal.matches(in: source, range: NSRange(source.startIndex..., in: source))
        XCTAssertEqual(matches.count, source.components(separatedBy: "localized:").count - 1, "A key was not recognised")
        return Set(
            matches.map { match in
                String(source[Range(match.range(at: 1), in: source)!])
                    .replacingOccurrences(of: #"\\\((?:[^()]|\([^()]*\))*\)"#, with: "%@", options: .regularExpression)
            })
    }

    func testEveryLanguageHasExactlyTheStringsOfTheApp() throws {
        let used = try usedKeys()
        XCTAssertFalse(used.isEmpty)
        for language in ["en", "ru"] {
            let table = try strings(language)
            XCTAssertEqual(Set(table.keys), used, language)
            for (key, value) in table {
                XCTAssertFalse(value.isEmpty, "\(language): \(key)")
                XCTAssertEqual(
                    value.components(separatedBy: "%@").count, key.components(separatedBy: "%@").count, "\(language): \(key)")
            }
        }
    }

    func testRussianIsTranslated() throws {
        for (key, value) in try strings("ru") { XCTAssertNotEqual(key, value) }
    }

    func testNoTextBypassesLocalization() throws {
        XCTAssertNil(try appSource().range(of: "\\p{Cyrillic}", options: .regularExpression))
    }
}
