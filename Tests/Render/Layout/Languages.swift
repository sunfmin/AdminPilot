import Foundation

// The languages of `agent-xcode help render`'s matrix, read from the app's catalog as the app
// ships it: each `<language>.lproj` Xcode compiled from Apps/Shared/Localizable.xcstrings
// (`agent-xcode help l10n`).

/// The language the app is developed in, the catalog's sourceLanguage: the rows that name no
/// language are drawn in it.
let development = Bundle.main.developmentLocalization ?? "en"

/// Each language the app ships.
let shipped = Bundle.main.localizations.filter { $0 != "Base" }.sorted()

/// What the run asked the matrix to draw: `RENDER_LANGUAGES`, which the gate passes to the tests
/// as `TEST_RUNNER_RENDER_LANGUAGES`; `all`, a comma list, or empty for the default.
let asked = ProcessInfo.processInfo.environment["RENDER_LANGUAGES"] ?? ""

/// The languages the matrix draws, one row each: with `all`, each one the app ships; with a comma
/// list, those of it the app ships; by default, those of English and Simplified Chinese it
/// ships. The development language when that leaves none.
let languages: [String] = {
    if asked == "all" { return shipped }
    let named = asked.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    let wanted = named.isEmpty ? ["en", "zh-Hans"] : named
    let drawn = shipped.filter(wanted.contains)
    return drawn.isEmpty ? [development] : drawn
}()

/// The catalog's words for `key` in `language`, as a screen drawn in it shows them.
func word(_ key: LocalizedStringResource, in language: String) -> String {
    var key = key
    key.locale = Locale(identifier: language)
    return String(localized: key)
}
