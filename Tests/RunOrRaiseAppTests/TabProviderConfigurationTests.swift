import Foundation
import Testing
@testable import RunOrRaiseApp

@Suite("Tab provider configuration")
struct TabProviderConfigurationTests {
    private var file: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
    }

    @Test("missing optional configuration loads the built-ins without warnings")
    func defaults() {
        let config = TabProviderConfiguration(file: file)
        #expect(config.warning == nil)
        #expect(config.registry.providers.map(\.appName) == ["Chrome", "VS Code", "iTerm2"])
    }

    @Test("a browser can be added and removed without rebuilding or overriding built-ins")
    func configuredBrowser() throws {
        let url = file
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("""
        [
          {"appName":"Example Browser","bundleIdentifier":"test.browser"},
          {"appName":"Another Chrome","bundleIdentifier":"com.google.chrome"}
        ]
        """.utf8).write(to: url)
        let config = TabProviderConfiguration(file: url)
        #expect(config.warning == nil)
        #expect(config.registry.providers.map(\.appName) == ["Chrome", "VS Code", "iTerm2", "Example Browser"])
        let browser = try #require(config.registry.providers.last as? ChromiumTabProvider)
        let tab = AppTab(id: "tab", containerID: "window", title: "Example")
        let command = browser.command(for: tab)
        #expect(command.bundleIdentifier == "test.browser")
        #expect(command.subtitle == "Example Browser")
        #expect(try browser.focusArguments(for: tab) == ["window", "tab"])
        try Data("[]".utf8).write(to: url)
        #expect(TabProviderConfiguration(file: url).registry.providers.count == 3)
    }

    @Test("invalid browser configuration cannot disrupt built-ins", arguments: [
        "{",
        #"[{"appName":"","bundleIdentifier":"test.browser"}]"#,
        #"[{"appName":"Bad","bundleIdentifier":"bad/name"}]"#
    ])
    func malformed(_ json: String) throws {
        let url = file
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(json.utf8).write(to: url)
        let config = TabProviderConfiguration(file: url)
        #expect(config.warning != nil)
        #expect(config.registry.providers.map(\.appName) == ["Chrome", "VS Code", "iTerm2"])
    }
}
