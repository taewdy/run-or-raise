import Foundation
import Testing
@testable import RunOrRaiseApp

@Suite("Tab provider registry")
struct TabProviderRegistryTests {
    @Test("a new provider can list, filter and focus its own tab through the workspace launcher")
    @MainActor
    func customProvider() async throws {
        let tab = AppTab(id: "17", containerID: "window", title: "Project", detail: "example")
        let first = TestProvider(bundleIdentifier: "test.first", tabs: [tab])
        let second = TestProvider(bundleIdentifier: "test.second", tabs: [tab])
        let registry = TabProviderRegistry(providers: [first, second])
        let snapshot = await registry.load()
        #expect(snapshot.commands.map(\.bundleIdentifier) == ["test.first", "test.second"])
        let matches = snapshot.results(for: "project", preferredApp: second.bundleIdentifier)
        let selected = try #require(matches.first?.command)
        #expect(selected.subtitle == "Test · example")
        let result = await NSWorkspaceLauncher().openOrRaise(selected)
        #expect(result.didCompleteSelection)
        #expect(await first.focused.isEmpty)
        #expect(await second.focused == [tab])
    }

    @Test("a provider failure does not discard other results or misroute a stale tab")
    @MainActor
    func isolatedFailures() async throws {
        let failed = TestProvider(bundleIdentifier: "test.failed", tabs: nil)
        let tab = AppTab(id: "closed", title: "")
        let available = TestProvider(bundleIdentifier: "test.available", tabs: [tab])
        let registry = TabProviderRegistry(providers: [failed, available])
        let snapshot = await registry.load()
        #expect(snapshot.message == failed.unavailableMessage)
        #expect(snapshot.commands.map(\.title) == ["Untitled"])
        let command = try #require(snapshot.commands.first)
        #expect(await NSWorkspaceLauncher().openOrRaise(command) == .tabUnavailable)
        #expect(await failed.focused.isEmpty)
    }

    @Test("the first provider for a bundle wins and duplicate registrations do not add results")
    func duplicates() async {
        let original = TestProvider(bundleIdentifier: "test.app", tabs: [AppTab(id: "1", title: "First")])
        let duplicate = TestProvider(bundleIdentifier: "test.app", tabs: [AppTab(id: "2", title: "Second")])
        let registry = TabProviderRegistry(providers: [original, duplicate])
        #expect(await registry.load().commands.map(\.title) == ["First"])
    }
}

private actor TestProvider: TabProvider {
    let bundleIdentifier: String
    let appName = "Test"
    let tabs: [AppTab]?
    private(set) var focused: [AppTab] = []

    init(bundleIdentifier: String, tabs: [AppTab]?) {
        self.bundleIdentifier = bundleIdentifier
        self.tabs = tabs
    }

    func listTabs() throws -> [AppTab] {
        guard let tabs else { throw CocoaError(.fileReadUnknown) }
        return tabs
    }

    func focusTab(_ tab: AppTab) throws {
        guard tab.id != "closed" else { throw CocoaError(.fileNoSuchFile) }
        focused.append(tab)
    }
}
