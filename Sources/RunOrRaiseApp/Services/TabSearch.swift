import Foundation

struct TabSnapshot: Sendable {
    let commands: [LauncherCommand]
    var message: String?

    func results(for query: String, preferredApp: String?) -> [CommandSearchResult] {
        let matches = FuzzyCommandMatcher(commands: commands).searchResults(query)
        guard let preferredApp else { return matches }
        // Swift's stable sort preserves the matcher's ranking within each group.
        return matches.sorted {
            $0.command.bundleIdentifier == preferredApp && $1.command.bundleIdentifier != preferredApp
        }
    }
}
