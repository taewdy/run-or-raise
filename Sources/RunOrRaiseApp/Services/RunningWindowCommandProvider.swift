import AppKit
import CoreGraphics
import Foundation

struct RunningWindowSnapshot: Equatable {
    let appName: String
    let bundleIdentifier: String?
    let processIdentifier: pid_t
    let windowIdentifier: CGWindowID?
    let title: String
}

struct RunningAccessibilityWindowSnapshot: Equatable {
    let windowIdentifier: CGWindowID?
    let title: String
}

final class RunningWindowCommandProvider: CommandProviding {
    private let snapshots: () -> [RunningWindowSnapshot]

    init(snapshots: @escaping () -> [RunningWindowSnapshot] = RunningWindowCommandProvider.currentSnapshots) {
        self.snapshots = snapshots
    }

    func commands() -> [LauncherCommand] {
        snapshots()
            .map(makeCommand)
            .sorted { lhs, rhs in
                lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
    }

    static func currentSnapshots() -> [RunningWindowSnapshot] {
        guard let windowInfo = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return []
        }

        return snapshots(
            from: windowInfo,
            runningApplications: RunningApplicationCommandProvider.currentSnapshots(),
            accessibilityWindows: accessibilityWindowSnapshots
        )
    }

    static func snapshots(
        from windowInfo: [[String: Any]],
        accessibilityWindows: (pid_t) -> [RunningAccessibilityWindowSnapshot]
    ) -> [RunningWindowSnapshot] {
        snapshots(
            from: windowInfo,
            runningApplications: visibleApplications(from: windowInfo).map(RunningApplicationSnapshot.init),
            accessibilityWindows: accessibilityWindows
        )
    }

    static func snapshots(
        from windowInfo: [[String: Any]],
        runningApplications: [RunningApplicationSnapshot],
        accessibilityWindows: (pid_t) -> [RunningAccessibilityWindowSnapshot]
    ) -> [RunningWindowSnapshot] {
        var accessibilityCache: [pid_t: [RunningAccessibilityWindowSnapshot]] = [:]

        let coreGraphicsSnapshots = windowInfo.compactMap { info in
            makeSnapshot(from: info) { processIdentifier, windowIdentifier in
                guard let windowIdentifier else { return nil }
                if accessibilityCache[processIdentifier] == nil {
                    accessibilityCache[processIdentifier] = accessibilityWindows(processIdentifier)
                }
                return accessibilityCache[processIdentifier]?
                    .first { $0.windowIdentifier == windowIdentifier }?
                    .title
            }
        }

        let accessibilitySnapshots = accessibilitySnapshots(
            from: runningApplications,
            accessibilityWindows: accessibilityWindows,
            accessibilityCache: &accessibilityCache
        )
        return mergedWindows(visible: coreGraphicsSnapshots, accessible: accessibilitySnapshots)
    }

    private static func mergedWindows(
        visible: [RunningWindowSnapshot],
        accessible: [RunningWindowSnapshot]
    ) -> [RunningWindowSnapshot] {
        let visibleIDs = Dictionary(grouping: visible, by: \.processIdentifier)
            .mapValues { Set($0.compactMap(\.windowIdentifier)) }
        var matchedIDs: [pid_t: Set<CGWindowID>] = [:]
        var titleCounts: [pid_t: [String: Int]] = [:]
        let additional = accessible.filter { window in
            let pid = window.processIdentifier
            guard let id = window.windowIdentifier else {
                titleCounts[pid, default: [:]][window.title, default: 0] += 1
                return true
            }
            guard visibleIDs[pid]?.contains(id) == true else { return true }
            matchedIDs[pid, default: []].insert(id)
            return false
        }

        // Some apps expose only AX titles. Keep the focusable AX representation,
        // pairing one window at a time so equally titled windows aren't collapsed.
        let remaining = visible.filter { window in
            let pid = window.processIdentifier
            if let id = window.windowIdentifier, matchedIDs[pid]?.contains(id) == true { return true }
            guard let count = titleCounts[pid]?[window.title], count > 0 else { return true }
            titleCounts[pid]?[window.title] = count - 1
            return false
        }
        return remaining + additional
    }

    private static func makeSnapshot(
        from info: [String: Any],
        accessibilityTitle: (pid_t, CGWindowID?) -> String? = { _, _ in nil }
    ) -> RunningWindowSnapshot? {
        guard
            let processIdentifier = pid(from: info[kCGWindowOwnerPID as String]),
            let layer = int(from: info[kCGWindowLayer as String]),
            layer == 0
        else {
            return nil
        }

        let windowIdentifier = int(from: info[kCGWindowNumber as String]).map(CGWindowID.init)
        let title = title(
            from: info[kCGWindowName as String] as? String,
            processIdentifier: processIdentifier,
            windowIdentifier: windowIdentifier,
            accessibilityTitle: accessibilityTitle
        )
        guard !title.isEmpty else { return nil }

        let runningApplication = NSRunningApplication(processIdentifier: processIdentifier)
        let ownerName = (info[kCGWindowOwnerName as String] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let appName = runningApplication?.localizedName ?? ownerName
        guard let appName, !appName.isEmpty else { return nil }

        return RunningWindowSnapshot(
            appName: appName,
            bundleIdentifier: runningApplication?.bundleIdentifier,
            processIdentifier: processIdentifier,
            windowIdentifier: windowIdentifier,
            title: title
        )
    }

    private static func title(
        from coreGraphicsTitle: String?,
        processIdentifier: pid_t,
        windowIdentifier: CGWindowID?,
        accessibilityTitle: (pid_t, CGWindowID?) -> String?
    ) -> String {
        let title = coreGraphicsTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !title.isEmpty {
            return title
        }
        return accessibilityTitle(processIdentifier, windowIdentifier)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private static func accessibilitySnapshots(
        from runningApplications: [RunningApplicationSnapshot],
        accessibilityWindows: (pid_t) -> [RunningAccessibilityWindowSnapshot],
        accessibilityCache: inout [pid_t: [RunningAccessibilityWindowSnapshot]]
    ) -> [RunningWindowSnapshot] {
        visibleApplications(from: runningApplications).flatMap { app in
            if accessibilityCache[app.processIdentifier] == nil {
                accessibilityCache[app.processIdentifier] = accessibilityWindows(app.processIdentifier)
            }

            return (accessibilityCache[app.processIdentifier] ?? []).compactMap { snapshot -> RunningWindowSnapshot? in
                let title = snapshot.title.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty else { return nil }
                return RunningWindowSnapshot(
                    appName: app.appName,
                    bundleIdentifier: app.bundleIdentifier,
                    processIdentifier: app.processIdentifier,
                    windowIdentifier: snapshot.windowIdentifier,
                    title: title
                )
            }
        }
    }

    private static func visibleApplications(from windowInfo: [[String: Any]]) -> [VisibleApplication] {
        var seen = Set<pid_t>()
        return windowInfo.compactMap { info in
            guard
                let processIdentifier = pid(from: info[kCGWindowOwnerPID as String]),
                let layer = int(from: info[kCGWindowLayer as String]),
                layer == 0,
                seen.insert(processIdentifier).inserted
            else {
                return nil
            }

            let runningApplication = NSRunningApplication(processIdentifier: processIdentifier)
            let ownerName = (info[kCGWindowOwnerName as String] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let appName = runningApplication?.localizedName ?? ownerName
            guard let appName, !appName.isEmpty else { return nil }

            return VisibleApplication(
                appName: appName,
                bundleIdentifier: runningApplication?.bundleIdentifier,
                processIdentifier: processIdentifier
            )
        }
    }

    private static func visibleApplications(from runningApplications: [RunningApplicationSnapshot]) -> [VisibleApplication] {
        var seen = Set<pid_t>()
        return runningApplications.compactMap { snapshot in
            guard
                seen.insert(snapshot.processIdentifier).inserted,
                !snapshot.localizedName.isEmpty
            else {
                return nil
            }

            return VisibleApplication(
                appName: snapshot.localizedName,
                bundleIdentifier: snapshot.bundleIdentifier,
                processIdentifier: snapshot.processIdentifier
            )
        }
    }

    private static func accessibilityWindowSnapshots(processIdentifier: pid_t) -> [RunningAccessibilityWindowSnapshot] {
        let applicationElement = AXUIElementCreateApplication(processIdentifier)
        var rawWindows: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(
            applicationElement,
            kAXWindowsAttribute as CFString,
            &rawWindows
        )
        guard result == .success, let windows = rawWindows as? [AXUIElement] else { return [] }

        return windows.compactMap { window in
            guard let title = axTitle(window), !title.isEmpty else { return nil }
            return RunningAccessibilityWindowSnapshot(
                windowIdentifier: axWindowIdentifier(window),
                title: title
            )
        }
    }

    private static func axTitle(_ window: AXUIElement) -> String? {
        var rawTitle: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(
            window,
            kAXTitleAttribute as CFString,
            &rawTitle
        )
        guard result == .success else { return nil }
        return rawTitle as? String
    }

    private static func axWindowIdentifier(_ window: AXUIElement) -> CGWindowID? {
        var rawIdentifier: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(
            window,
            "AXWindowNumber" as CFString,
            &rawIdentifier
        )
        guard result == .success else { return nil }

        if let identifier = rawIdentifier as? CGWindowID {
            return identifier
        }
        if let identifier = rawIdentifier as? Int {
            return CGWindowID(identifier)
        }
        if let identifier = rawIdentifier as? NSNumber {
            return CGWindowID(identifier.uint32Value)
        }
        return nil
    }

    private static func pid(from value: Any?) -> pid_t? {
        int(from: value).map(pid_t.init)
    }

    private static func int(from value: Any?) -> Int? {
        if let value = value as? Int {
            return value
        }
        if let value = value as? Int32 {
            return Int(value)
        }
        if let value = value as? NSNumber {
            return value.intValue
        }
        return nil
    }

    private func makeCommand(_ snapshot: RunningWindowSnapshot) -> LauncherCommand {
        LauncherCommand(
            title: snapshot.title,
            subtitle: "Window in \(snapshot.appName)",
            bundleIdentifier: snapshot.bundleIdentifier,
            resultType: .runningWindow,
            activationTarget: .runningWindow(
                bundleIdentifier: snapshot.bundleIdentifier,
                processIdentifier: snapshot.processIdentifier,
                windowIdentifier: snapshot.windowIdentifier
            )
        )
    }
}

private struct VisibleApplication {
    let appName: String
    let bundleIdentifier: String?
    let processIdentifier: pid_t
}

private extension RunningApplicationSnapshot {
    init(_ app: VisibleApplication) {
        self.init(
            localizedName: app.appName,
            bundleIdentifier: app.bundleIdentifier,
            processIdentifier: app.processIdentifier
        )
    }
}
