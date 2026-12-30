import Foundation

struct ChromiumTabProvider: AutomationTabProvider, Decodable {
    static let chrome = ChromiumTabProvider(appName: "Chrome", bundleIdentifier: "com.google.Chrome")

    let appName: String
    let bundleIdentifier: String

    private struct Row: Decodable {
        let window: String
        let tab: String
        let title: String
        let url: String

        var appTab: AppTab {
            let host = URL(string: url)?.host ?? ""
            return AppTab(id: tab, containerID: window, title: title.isEmpty ? host : title, detail: host)
        }
    }

    func decodeTabs(from data: Data) throws -> [AppTab] {
        try JSONDecoder().decode([Row].self, from: data).map(\.appTab)
    }

    func focusArguments(for tab: AppTab) throws -> [String] {
        guard let window = tab.containerID else { throw TabProviderError.unavailable }
        return [window, tab.id]
    }

    // Query whole columns per window to avoid an Apple event for every tab.
    // Resolve the current position again on focus because tabs can be reordered.
    static let script = """
    function run(args) {
        const chrome = Application(args.shift())
        const rows = []
        if (!chrome.running()) return args.length ? "false" : "[]"
        for (const w of chrome.windows()) {
            if (w.mode() !== "normal") continue
            const window = String(w.id())
            if (args.length && window !== args[0]) continue
            const ids = w.tabs.id().map(String)
            if (args.length) {
                const index = ids.indexOf(args[1])
                if (index < 0) return "false"
                w.activeTabIndex = index + 1
                if (w.minimized()) w.minimized = false
                w.index = 1
                chrome.activate()
                return "true"
            }
            const titles = w.tabs.title()
            const urls = w.tabs.url()
            if (ids.join(",") !== w.tabs.id().join(",")) continue
            ids.forEach((tab, i) => rows.push({window, tab, title: titles[i] || "", url: urls[i] || ""}))
        }
        return args.length ? "false" : JSON.stringify(rows)
    }
    """
}
