import Testing
@testable import RunOrRaiseApp

@Suite("Command palette keyboard handling")
struct CommandPaletteKeyboardTests {
    @Test("only a plain Tab changes search mode")
    func tabTogglesMode() {
        #expect(PaletteKey(keyCode: 48) == .toggleMode)
        #expect(PaletteKey(keyCode: 48, modifiers: .command) == nil)
        #expect(PaletteKey(keyCode: 48, modifiers: .control) == nil)
        #expect(PaletteKey(keyCode: 48, modifiers: .shift) == nil)
    }

    @Test("return keys submit the selected command")
    func returnKeysSubmitSelectedCommand() {
        #expect(PaletteKey(keyCode: 36) == .submit)
        #expect(PaletteKey(keyCode: 76) == .submit)
    }
}
