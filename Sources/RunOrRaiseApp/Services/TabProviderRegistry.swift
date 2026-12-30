import Foundation

struct TabProviderRegistry: Sendable {
    let providers: [any TabProvider]

    init(providers: [any TabProvider]) {
        var seen = Set<String>()
        self.providers = providers.filter { seen.insert($0.bundleIdentifier.lowercased()).inserted }
    }

    func load() async -> TabSnapshot {
        await withTaskGroup(of: (Int, TabSnapshot).self) { group in
            for (index, provider) in providers.enumerated() {
                group.addTask {
                    do {
                        let tabs = try await provider.listTabs()
                        return (index, TabSnapshot(commands: tabs.map(provider.command)))
                    } catch {
                        return (index, TabSnapshot(commands: [], message: provider.unavailableMessage))
                    }
                }
            }

            // Concurrent discovery should not change the default ordering between searches.
            var snapshots = Array(repeating: TabSnapshot(commands: []), count: providers.count)
            for await (index, snapshot) in group {
                snapshots[index] = snapshot
            }
            return TabSnapshot(
                commands: snapshots.flatMap(\.commands),
                message: snapshots.compactMap(\.message).first
            )
        }
    }
}
