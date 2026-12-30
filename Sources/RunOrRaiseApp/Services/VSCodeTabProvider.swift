import AppKit
import Darwin
import Foundation

struct VSCodeTabProvider: TabProvider {
    let appName = "VS Code"
    let bundleIdentifier = "com.microsoft.VSCode"
    let unavailableMessage = "For VS Code tabs, enable the RunOrRaise Tabs extension in VS Code."

    var directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".run-or-raise")

    private struct Row: Decodable {
        let id: String
        let title: String
        let detail: String
    }

    func listTabs() async throws -> [AppTab] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        let sockets = names.filter { $0.hasPrefix("vscode-") && $0.hasSuffix(".sock") }
        let windows = await withTaskGroup(of: [AppTab]?.self) { group in
            for socket in sockets {
                group.addTask { tabs(socket: socket) }
            }
            var windows: [[AppTab]] = []
            for await window in group {
                if let window { windows.append(window) }
            }
            return windows
        }
        if windows.isEmpty, !NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty {
            throw TabProviderError.unavailable
        }
        return windows.flatMap { $0 }
    }

    private func tabs(socket: String) -> [AppTab]? {
        guard let data = request("list", socket: socket),
              let rows = try? JSONDecoder().decode([Row].self, from: data) else { return nil }
        return rows.map { row in
            AppTab(id: row.id, containerID: socket, title: row.title, detail: row.detail)
        }
    }

    func focusTab(_ tab: AppTab) async throws {
        guard let socket = tab.containerID,
              let data = request("focus \(tab.id)", socket: socket),
              try JSONDecoder().decode(Bool.self, from: data) else {
            throw TabProviderError.unavailable
        }
    }

    // Each VS Code window owns a private local socket. Exchange one line for one JSON response.
    private func request(_ line: String, socket name: String) -> Data? {
        let path = directory.appendingPathComponent(name).path
        var address = sockaddr_un()
        guard path.utf8.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var enabled: Int32 = 1
        var timeout = timeval(tv_sec: 2, tv_usec: 0)
        guard setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout.size(ofValue: enabled))) == 0,
              setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout.size(ofValue: timeout))) == 0
        else { return nil }
        let length = socklen_t(address.sun_len)
        let status = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, length) }
        }
        var uid: uid_t = 0
        var gid: gid_t = 0
        guard status == 0, getpeereid(fd, &uid, &gid) == 0, uid == getuid() else { return nil }

        let request = Data((line + "\n").utf8)
        let written = request.withUnsafeBytes { send(fd, $0.baseAddress, $0.count, 0) }
        guard written == request.count else { return nil }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 8192)
        while data.count < 4 * 1024 * 1024 {
            let count = recv(fd, &buffer, buffer.count, 0)
            guard count >= 0 else { return nil }
            if count == 0 { return data }
            data.append(buffer, count: count)
        }
        return nil
    }
}
