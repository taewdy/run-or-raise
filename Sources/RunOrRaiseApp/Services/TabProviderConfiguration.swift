import Foundation

struct TabProviderConfiguration {
    static let builtIns: [any TabProvider] = [
        ChromiumTabProvider.chrome,
        VSCodeTabProvider(),
        ITermTabProvider()
    ]

    let registry: TabProviderRegistry
    let warning: String?

    static func loadTabs() async -> TabSnapshot {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".run-or-raise/chromium-browsers.json")
        let configuration = TabProviderConfiguration(file: url)
        var snapshot = await configuration.registry.load()
        if let warning = configuration.warning { snapshot.message = warning }
        return snapshot
    }

    init(file: URL) {
        do {
            let data = try Data(contentsOf: file)
            let browsers = try JSONDecoder().decode([ChromiumTabProvider].self, from: data)
            guard browsers.allSatisfy(Self.isValid) else { throw CocoaError(.fileReadCorruptFile) }
            registry = TabProviderRegistry(providers: Self.builtIns + browsers)
            warning = nil
        } catch CocoaError.fileReadNoSuchFile {
            registry = TabProviderRegistry(providers: Self.builtIns)
            warning = nil
        } catch {
            registry = TabProviderRegistry(providers: Self.builtIns)
            warning = "Couldn’t load \(file.lastPathComponent). Check the file format and permissions."
        }
    }

    private static func isValid(_ browser: ChromiumTabProvider) -> Bool {
        !browser.appName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            browser.bundleIdentifier.wholeMatch(of: /[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+/) != nil
    }
}
