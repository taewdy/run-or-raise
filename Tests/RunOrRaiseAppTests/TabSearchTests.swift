import Foundation
import Testing
@testable import RunOrRaiseApp

@Suite("Tab search")
struct TabSearchTests {
    @Test("Chrome retains IDs and searchable domains without keeping URL paths or parameters")
    func chromeSnapshot() throws {
        let data = Data("""
        [
          {"window":"1","tab":"7","title":"Dashboard","url":"https://example.org/private?key=secret"},
          {"window":"2","tab":"8","title":"Dashboard","url":"https://example.org/other"}
        ]
        """.utf8)
        let provider = ChromiumTabProvider.chrome
        let tabs = try provider.decodeTabs(from: data)
        let snapshot = TabSnapshot(commands: tabs.map(provider.command))
        let results = snapshot.results(for: "example.org", preferredApp: nil)

        #expect(results.count == 2)
        #expect(results.allSatisfy { $0.command.subtitle == "Chrome · example.org" })
        #expect(snapshot.results(for: "secret", preferredApp: nil).isEmpty)
        #expect(try tabs.map(provider.focusArguments) == [["1", "7"], ["2", "8"]])
    }

    @Test("iTerm2 tabs with matching names keep distinct session targets and searchable folders")
    func itermSnapshot() throws {
        let data = Data("""
        [
          {"session":"s1","title":"zsh","name":"zsh","folder":"project-one"},
          {"session":"s2","title":"zsh","name":"server","folder":"project-two"},
          {"session":"s3","title":"","name":"shell","folder":""}
        ]
        """.utf8)
        let provider = ITermTabProvider()
        let tabs = try provider.decodeTabs(from: data)
        let snapshot = TabSnapshot(commands: tabs.map(provider.command))
        #expect(snapshot.commands.map(\.title) == ["zsh", "zsh", "shell"])
        #expect(snapshot.commands.map(\.subtitle) == [
            "iTerm2 · project-one", "iTerm2 · server · project-two", "iTerm2"
        ])
        let matches = snapshot.results(for: "project-two", preferredApp: nil)
        #expect(matches.map(\.command) == [snapshot.commands[1]])
        #expect(try provider.focusArguments(for: tabs[1]) == ["s2"])
        #expect(matches.first?.command.bundleIdentifier == "com.googlecode.iterm2")
    }

    @Test("iTerm2 is prioritised when it was frontmost")
    func itermRanking() {
        let terminal = ITermTabProvider().command(for: AppTab(id: "s", title: "Notes"))
        let chrome = ChromiumTabProvider.chrome.command(for: AppTab(id: "t", containerID: "w", title: "Notes"))
        let snapshot = TabSnapshot(commands: [chrome, terminal])
        let matches = snapshot.results(for: "notes", preferredApp: "com.googlecode.iterm2")
        #expect(matches.map(\.command) == [terminal, chrome])
    }

    @Test("tab activation keeps exact routing metadata without requiring window Accessibility")
    func tabActivationDecision() {
        let provider = VSCodeTabProvider()
        let tab = AppTab(id: "a", containerID: "vscode-1.sock", title: "main.swift", detail: "example")
        let target = TabTarget(provider: provider, tab: tab)
        let command = provider.command(for: tab)
        #expect(CommandActivationDecider.decision(for: command, isAccessibilityTrusted: false) == .focusTab(target))
        #expect(!WorkspaceLaunchResult.tabUnavailable.didCompleteSelection)
    }

    @Test("a closed editor window cannot be focused")
    func closedVSCodeWindow() async {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let service = VSCodeTabProvider(directory: directory)
        let tab = AppTab(id: "a", containerID: "vscode-1.sock", title: "main.swift")
        await #expect(throws: TabProviderError.self) { try await service.focusTab(tab) }
    }
}
