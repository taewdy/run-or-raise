import AppKit
import Foundation

protocol AutomationTabProvider: TabProvider {
    static var script: String { get }
    func decodeTabs(from data: Data) throws -> [AppTab]
    func focusArguments(for tab: AppTab) throws -> [String]
}

extension AutomationTabProvider {
    var unavailableMessage: String {
        "\(appName) tabs unavailable. Check Privacy & Security → Automation."
    }

    func listTabs() async throws -> [AppTab] {
        guard let data = try run(arguments: []) else { return [] }
        return try decodeTabs(from: data)
    }

    func focusTab(_ tab: AppTab) async throws {
        let arguments = try focusArguments(for: tab)
        guard let data = try run(arguments: arguments),
              try JSONDecoder().decode(Bool.self, from: data) else {
            throw TabProviderError.unavailable
        }
    }

    private func run(arguments: [String]) throws -> Data? {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty
        else { return nil }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", Self.script, "--", bundleIdentifier] + arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        DispatchQueue.global().asyncAfter(deadline: .now() + 15) { [weak process] in
            if let process, process.isRunning { process.terminate() }
        }
        let data = try output.fileHandleForReading.readToEnd()
        process.waitUntilExit()
        guard process.terminationStatus == 0, let data else { throw CocoaError(.fileReadUnknown) }
        return data
    }
}
