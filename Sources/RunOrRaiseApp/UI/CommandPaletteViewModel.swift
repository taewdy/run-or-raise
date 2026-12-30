import Foundation

struct CommandPaletteResultItem: Identifiable, Equatable {
    let id: LauncherCommand.ID
    let title: String
    let subtitle: String
    let badgeText: String
    let targetDescription: String
    let resultType: CommandResultType
    let activationTarget: CommandActivationTarget
    let matchedRanges: [CommandMatchedRange]
}

enum PaletteMode {
    case apps
    case tabs
}

@MainActor
final class CommandPaletteViewModel: ObservableObject {
    @Published var query = "" {
        didSet { updateResults() }
    }
    @Published private(set) var results: [CommandSearchResult]
    @Published var selectedCommandID: LauncherCommand.ID?
    @Published private(set) var resultsRevision = 0
    @Published private(set) var selectionRevision = 0
    @Published private(set) var mode = PaletteMode.apps
    @Published private var appsLoading = false
    @Published private var tabsLoading = false
    @Published private var tabs = TabSnapshot(commands: [])

    var isLoading: Bool { mode == .apps ? appsLoading : tabsLoading }
    var message: String? { launchMessage ?? (mode == .tabs ? tabs.message : nil) }

    @Published private(set) var launchMessage: String?

    private let commandIndex: CommandIndex
    private let launcher: WorkspaceLaunching
    private let onCommandRun: () -> Void
    private let onClose: () -> Void
    private let refreshFreshnessInterval: TimeInterval
    private let now: () -> Date
    private let loadTabs: @Sendable () async -> TabSnapshot
    private var tabTask: Task<Void, Never>?
    private var launchID: UUID?
    private var refreshTask: Task<Void, Never>?
    private var refreshGeneration = 0
    private var currentApplication: CurrentApplicationContext?
    private var lastRefreshDate: Date?

    init(
        commandIndex: CommandIndex,
        launcher: WorkspaceLaunching,
        onCommandRun: @escaping () -> Void,
        onClose: @escaping () -> Void = {},
        refreshFreshnessInterval: TimeInterval = 10,
        now: @escaping () -> Date = Date.init,
        loadTabs: @escaping @Sendable () async -> TabSnapshot = TabProviderConfiguration.loadTabs
    ) {
        self.commandIndex = commandIndex
        self.launcher = launcher
        self.onCommandRun = onCommandRun
        self.onClose = onClose
        self.refreshFreshnessInterval = refreshFreshnessInterval
        self.now = now
        self.loadTabs = loadTabs
        self.results = commandIndex.searchResults("")
        self.selectedCommandID = results.first?.id
    }

    var resultItems: [CommandPaletteResultItem] {
        results.map(CommandPaletteResultItem.init)
    }

    var emptyStateText: String {
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return mode == .tabs ? "No open tabs found" : "No apps or windows indexed"
        }
        return "No matches for \"\(query)\""
    }

    var shouldShowResults: Bool {
        !results.isEmpty
    }

    var shouldShowLoadingState: Bool {
        isLoading && results.isEmpty && (mode == .tabs || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var shouldShowEmptyState: Bool {
        !shouldShowLoadingState && results.isEmpty
    }

    var shouldShowRefreshIndicator: Bool {
        isLoading && !results.isEmpty
    }

    func paletteOpened(currentApplication: CurrentApplicationContext? = nil) {
        endTabSearch()
        launchID = nil
        self.currentApplication = currentApplication
        refreshTask?.cancel()
        resetQueryAndResults()
        let hasVisibleResults = !results.isEmpty
        appsLoading = !hasVisibleResults

        guard shouldRefreshOnOpen(hasVisibleResults: hasVisibleResults) else {
            refreshTask = nil
            appsLoading = false
            return
        }

        refreshGeneration += 1
        let generation = refreshGeneration
        refreshTask = Task { [weak self] in
            guard let self else { return }
            await self.refreshCommandData(generation: generation)
        }
    }

    private func shouldRefreshOnOpen(hasVisibleResults: Bool) -> Bool {
        guard hasVisibleResults, let lastRefreshDate else {
            return true
        }
        return now().timeIntervalSince(lastRefreshDate) >= refreshFreshnessInterval
    }

    func toggleMode() {
        launchID = nil
        if mode == .tabs {
            endTabSearch()
            updateResults()
            return
        }

        mode = .tabs
        refreshTabs()
    }

    private func refreshTabs(message: String? = nil) {
        tabs = TabSnapshot(commands: [])
        tabsLoading = true
        updateResults()
        tabTask = Task { [weak self, loadTabs] in
            guard !Task.isCancelled else { return }
            let snapshot = await loadTabs()
            guard !Task.isCancelled, let self else { return }
            self.tabs = snapshot
            self.tabsLoading = false
            self.updateResults()
            self.launchMessage = message
            self.tabTask = nil
        }
    }

    private func endTabSearch() {
        tabTask?.cancel()
        tabTask = nil
        tabsLoading = false
        tabs = TabSnapshot(commands: [])
        mode = .apps
    }

    func cancelRefresh() {
        launchID = nil
        if mode == .tabs {
            endTabSearch()
            updateResults()
        }
        refreshTask?.cancel()
        refreshTask = nil
        refreshGeneration += 1
        appsLoading = false
    }

    func reset() {
        launchID = nil
        endTabSearch()
        resetQueryAndResults()
    }

    func selectNext() {
        moveSelection(by: 1)
    }

    func selectPrevious() {
        moveSelection(by: -1)
    }

    func runSelectedCommand() async {
        guard launchID == nil, let selectedCommand else { return }
        let id = UUID()
        launchID = id
        let result = await launcher.openOrRaise(selectedCommand)
        guard launchID == id else { return }
        launchID = nil
        if result == .tabUnavailable, mode == .tabs {
            refreshTabs(message: result.userMessage)
            return
        }
        launchMessage = result.userMessage
        guard result.didCompleteSelection else { return }

        if selectedCommand.resultType != .tab {
            commandIndex.recordSelection(selectedCommand)
        }
        onCommandRun()
    }

    func close() {
        onClose()
    }

    private var selectedCommand: LauncherCommand? {
        (results.first { $0.id == selectedCommandID } ?? results.first)?.command
    }

    private func moveSelection(by offset: Int) {
        guard !results.isEmpty else {
            selectedCommandID = nil
            return
        }

        let currentIndex = selectedCommandID.flatMap { selectedID in
            results.firstIndex { $0.id == selectedID }
        } ?? 0
        let nextIndex = min(max(currentIndex + offset, 0), results.count - 1)
        guard nextIndex != currentIndex else { return }

        selectedCommandID = results[nextIndex].id
        selectionRevision += 1
    }

    private func updateResults() {
        updateResults(preservingSelection: false)
    }

    private func updateResults(preservingSelection: Bool) {
        let previousSelection = selectedCommandID
        let previousSelectionIdentity = selectedCommand?.usageIdentity
        launchMessage = nil
        switch mode {
        case .apps:
            results = commandIndex.searchResults(query, currentApplication: currentApplication)
        case .tabs:
            results = tabs.results(for: query, preferredApp: currentApplication?.bundleIdentifier)
        }
        if preservingSelection,
           let preservedSelectionID = preservedSelectionID(
               matching: previousSelection,
               identity: previousSelectionIdentity
           ) {
            selectedCommandID = preservedSelectionID
        } else {
            selectedCommandID = results.first?.id
        }
        resultsRevision += 1
    }

    private func preservedSelectionID(
        matching previousSelection: LauncherCommand.ID?,
        identity previousSelectionIdentity: String?
    ) -> LauncherCommand.ID? {
        if let previousSelection,
           results.contains(where: { $0.id == previousSelection }) {
            return previousSelection
        }

        guard let previousSelectionIdentity else { return nil }
        return results.first {
            $0.command.usageIdentity == previousSelectionIdentity
        }?.id
    }

    private func resetQueryAndResults() {
        if query.isEmpty {
            updateResults()
        } else {
            query = ""
        }
    }

    private func refreshCommandData(generation: Int) async {
        let refreshedCommands = await Task.detached(priority: .userInitiated) { [commandIndex] in
            commandIndex.refreshedCommands()
        }.value

        guard !Task.isCancelled, generation == refreshGeneration else { return }
        commandIndex.replaceCommands(with: refreshedCommands)
        lastRefreshDate = now()
        if mode == .apps { updateResults(preservingSelection: true) }
        appsLoading = false
        refreshTask = nil
    }
}

private extension CommandPaletteResultItem {
    init(result: CommandSearchResult) {
        let command = result.command
        self.init(
            id: command.id,
            title: command.title,
            subtitle: command.subtitle,
            badgeText: command.resultType.paletteBadgeText,
            targetDescription: command.resultType.paletteTargetDescription,
            resultType: command.resultType,
            activationTarget: command.activationTarget,
            matchedRanges: result.matchedRanges
        )
    }
}

private extension CommandResultType {
    var paletteBadgeText: String {
        switch self {
        case .installedApplication:
            return "APP"
        case .runningApplication:
            return "RUNNING"
        case .runningWindow:
            return "WINDOW"
        case .tab:
            return "TAB"
        }
    }

    var paletteTargetDescription: String {
        switch self {
        case .installedApplication:
            return "Open application"
        case .runningApplication:
            return "Raise running app"
        case .runningWindow:
            return "Raise window"
        case .tab:
            return "Focus tab"
        }
    }
}
