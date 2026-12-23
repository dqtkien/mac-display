import AppKit
import Carbon.HIToolbox
import XCTest
@testable import MacDisplayCore

final class HotKeyComboTests: XCTestCase {
    func testDefaultGlyphFormatting() {
        XCTAssertEqual(HotKeyCombo.defaultToggleBuiltin.displayString, "⌃⌥⌘B")
        XCTAssertEqual(HotKeyCombo.defaultToggleExternal.displayString, "⌃⌥⌘E")
        XCTAssertEqual(HotKeyCombo.defaultCyclePowerMode.displayString, "⌃⌥⌘D")
        XCTAssertEqual(HotKeyCombo.defaultEnableAllDisplays.displayString, "⌃⌥⌘R")
    }

    func testCodableRoundTrip() throws {
        let original = HotKeyCombo(
            keyCode: UInt32(kVK_ANSI_D),
            carbonModifiers: UInt32(controlKey | optionKey | shiftKey | cmdKey)
        )
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(HotKeyCombo.self, from: data)
        XCTAssertEqual(decoded, original)
        XCTAssertEqual(decoded.displayString, "⌃⌥⇧⌘D")
    }

    func testModifierConversionAndRequirement() {
        let mods = HotKeyCombo.carbonModifiers(from: [.control, .command])
        let combo = HotKeyCombo(keyCode: UInt32(kVK_ANSI_B), carbonModifiers: mods)
        XCTAssertTrue(combo.hasRequiredModifier)
        XCTAssertEqual(combo.displayString, "⌃⌘B")

        let shiftOnly = HotKeyCombo(keyCode: UInt32(kVK_ANSI_B), carbonModifiers: UInt32(shiftKey))
        XCTAssertFalse(shiftOnly.hasRequiredModifier)
    }

    func testHotKeyActionStorageKeyRoundTrip() {
        let actions: [HotKeyAction] = [
            .toggleBuiltin,
            .toggleExternal,
            .cyclePowerMode,
            .enableAllDisplays,
            .toggleSpecificDisplay(stableKey: "34B54CC5-5B56-4B8D-86E7-8B5F7B55A753")
        ]
        for action in actions {
            XCTAssertEqual(HotKeyAction.fromStorageKey(action.storageKey), action)
        }
    }
}
