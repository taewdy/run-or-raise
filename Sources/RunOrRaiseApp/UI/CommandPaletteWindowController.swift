import AppKit
import SwiftUI

@MainActor
final class CommandPaletteWindowController: CommandPaletteWindowControlling {
    private let commandIndex: CommandIndex
    private let workspaceLauncher: WorkspaceLaunching
    private var window: NSPanel?
    private var viewModel: CommandPaletteViewModel?

    init(commandIndex: CommandIndex, workspaceLauncher: WorkspaceLaunching) {
        self.commandIndex = commandIndex
        self.workspaceLauncher = workspaceLauncher
    }

    func toggle() {
        let state = CommandPaletteWindowState(
            isVisible: window?.isVisible == true,
            isKey: window?.isKeyWindow == true
        )

        switch CommandPaletteTogglePolicy.action(for: state) {
        case .selectNext:
            viewModel?.selectNext()
        case .show:
            show()
        }
    }

    func show() {
        let currentApplication = NSWorkspace.shared.frontmostApplication.map {
            CurrentApplicationContext(
                bundleIdentifier: $0.bundleIdentifier,
                processIdentifier: $0.processIdentifier
            )
        }
        let panel = window ?? makePanel()
        viewModel?.paletteOpened(currentApplication: currentApplication)
        center(panel)
        NSApplication.shared.activate()
        panel.makeKeyAndOrderFront(nil)
    }

    private func hide() {
        viewModel?.cancelRefresh()
        window?.orderOut(nil)
    }

    private func makePanel() -> NSPanel {
        let viewModel = CommandPaletteViewModel(
            commandIndex: commandIndex,
            launcher: workspaceLauncher,
            onCommandRun: { [weak self] in self?.hide() },
            onClose: { [weak self] in self?.hide() }
        )
        let panel = CommandPalettePanel(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 330),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.paletteViewModel = viewModel
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: CommandPaletteView(viewModel: viewModel))

        self.viewModel = viewModel
        self.window = panel
        return panel
    }

    private func center(_ panel: NSPanel) {
        guard let screenFrame = activeScreenFrame() else {
            panel.center()
            return
        }

        let x = screenFrame.midX - panel.frame.width / 2
        let y = screenFrame.midY - panel.frame.height / 2
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func activeScreenFrame() -> NSRect? {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first { screen in
            screen.frame.contains(mouseLocation)
        }?.visibleFrame ?? NSScreen.main?.visibleFrame
    }
}

struct CommandPaletteWindowState: Equatable {
    let isVisible: Bool
    let isKey: Bool
}

enum CommandPaletteToggleAction: Equatable {
    case show
    case selectNext
}

enum CommandPaletteTogglePolicy {
    static func action(for state: CommandPaletteWindowState) -> CommandPaletteToggleAction {
        guard state.isVisible, state.isKey else {
            return .show
        }
        return .selectNext
    }
}

private final class CommandPalettePanel: NSPanel {
    weak var paletteViewModel: CommandPaletteViewModel?

    override func sendEvent(_ event: NSEvent) {
        guard event.type == .keyDown, handlePaletteKey(event) else {
            super.sendEvent(event)
            return
        }
    }

    private func handlePaletteKey(_ event: NSEvent) -> Bool {
        guard isVisible, let key = PaletteKey(event: event) else { return false }

        switch key {
        case .toggleMode:
            if !event.isARepeat { paletteViewModel?.toggleMode() }
        case .down:
            paletteViewModel?.selectNext()
        case .up:
            paletteViewModel?.selectPrevious()
        case .submit:
            Task { [weak paletteViewModel] in
                await paletteViewModel?.runSelectedCommand()
            }
        case .escape:
            paletteViewModel?.close()
        }
        return true
    }
}

enum PaletteKey: Equatable {
    case toggleMode
    case up
    case down
    case submit
    case escape

    init?(event: NSEvent) {
        self.init(keyCode: event.keyCode, modifiers: event.modifierFlags)
    }

    init?(keyCode: UInt16, modifiers: NSEvent.ModifierFlags = []) {
        switch keyCode {
        case 48 where modifiers.intersection([.command, .control, .option, .shift]).isEmpty:
            self = .toggleMode
        case 53:
            self = .escape
        case 36, 76:
            self = .submit
        case 125:
            self = .down
        case 126:
            self = .up
        default:
            return nil
        }
    }
}
