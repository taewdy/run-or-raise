import Foundation

struct ITermTabProvider: AutomationTabProvider {
    let appName = "iTerm2"
    let bundleIdentifier = "com.googlecode.iterm2"

    private struct Row: Decodable {
        let session: String
        let title: String
        let name: String
        let folder: String

        var appTab: AppTab {
            let label = title.isEmpty ? name : title
            let detail = [name, folder].filter { !$0.isEmpty && $0 != label }.joined(separator: " · ")
            return AppTab(id: session, title: label, detail: detail)
        }
    }

    func decodeTabs(from data: Data) throws -> [AppTab] {
        try JSONDecoder().decode([Row].self, from: data).map(\.appTab)
    }

    func focusArguments(for tab: AppTab) throws -> [String] {
        [tab.id]
    }

    // iTerm2 exposes stable session IDs, but only positional tab indexes.
    // Check all panes on selection in case the active pane changed during search.
    static let script = """
    function folderName(session) {
        try {
            const path = session.variable({named: "path"}) || ""
            return path.split("/").filter(Boolean).pop() || ""
        } catch (_) {
            return ""
        }
    }

    function run(args) {
        const app = Application(args.shift())
        if (!app.running()) return args.length ? "false" : "[]"
        const rows = []
        for (const w of app.windows()) {
            for (const tab of w.tabs()) {
                if (args.length) {
                    if (!tab.sessions.uniqueID().includes(args[0])) continue
                    tab.select()
                    if (w.miniaturized()) w.miniaturized = false
                    w.select()
                    app.activate()
                    return "true"
                }
                const session = tab.currentSession
                rows.push({
                    session: session.uniqueID(),
                    title: tab.title() || "",
                    name: session.name() || "",
                    folder: folderName(session)
                })
            }
        }
        return args.length ? "false" : JSON.stringify(rows)
    }
    """
}
