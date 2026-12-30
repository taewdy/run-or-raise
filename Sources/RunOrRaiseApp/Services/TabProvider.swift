import Foundation

struct AppTab: Equatable, Sendable {
    let id: String
    var containerID: String? = nil
    let title: String
    var detail: String = ""
}

protocol TabProvider: Sendable {
    var bundleIdentifier: String { get }
    var appName: String { get }
    var unavailableMessage: String { get }
    func listTabs() async throws -> [AppTab]
    func focusTab(_ tab: AppTab) async throws
}

extension TabProvider {
    var unavailableMessage: String { "\(appName) tabs unavailable." }

    func command(for tab: AppTab) -> LauncherCommand {
        let subtitle = tab.detail.isEmpty ? appName : "\(appName) · \(tab.detail)"
        return LauncherCommand(
            title: tab.title.isEmpty ? "Untitled" : tab.title,
            subtitle: subtitle,
            bundleIdentifier: bundleIdentifier,
            resultType: .tab,
            activationTarget: .tab(TabTarget(provider: self, tab: tab))
        )
    }
}

enum TabProviderError: Error {
    case unavailable
}

// Retain the exact provider that discovered the tab, including its configuration.
struct TabTarget: Equatable, Sendable {
    let provider: any TabProvider
    let tab: AppTab

    var bundleIdentifier: String { provider.bundleIdentifier }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.bundleIdentifier == rhs.bundleIdentifier && lhs.tab == rhs.tab
    }

    func focus() async -> Bool {
        do {
            try await provider.focusTab(tab)
            return true
        } catch {
            return false
        }
    }
}
