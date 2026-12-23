import XCTest
@testable import MacDisplayCore

final class DisplayPowerPlannerTests: XCTestCase {
    private let builtin = DisplaySnapshot(displayID: 1, isBuiltin: true, isActive: true, isManuallyDisabled: false)
    private let ext1 = DisplaySnapshot(displayID: 2, isBuiltin: false, isActive: true, isManuallyDisabled: false)
    private let ext2 = DisplaySnapshot(displayID: 3, isBuiltin: false, isActive: true, isManuallyDisabled: false)
    private let virtual = DisplaySnapshot(displayID: 99, isBuiltin: false, isActive: true, isManuallyDisabled: false, isVirtual: true)

    func testBlocksTurningOffLastActivePhysicalDisplay() {
        let plan = DisplayPowerPlanner.planToggle(displayID: 1, targetEnabled: false, displays: [builtin])
        XCTAssertFalse(plan.isAllowed)

        // Virtual screen must NOT count as keeping a physical screen alive.
        let planWithVirtual = DisplayPowerPlanner.planToggle(displayID: 1, targetEnabled: false, displays: [builtin, virtual])
        XCTAssertFalse(planWithVirtual.isAllowed)
    }

    func testAllowsTurningOffBuiltinWhenExternalActive() {
        let plan = DisplayPowerPlanner.planToggle(displayID: 1, targetEnabled: false, displays: [builtin, ext1])
        XCTAssertEqual(plan, .allowed(changes: [DisplayPowerChange(displayID: 1, enabled: false)]))
    }

    func testCyclePowerModeProgression() {
        // allOn -> externalOnly
        let step1 = DisplayPowerPlanner.planCyclePowerMode(displays: [builtin, ext1])
        XCTAssertEqual(step1.nextMode, .externalOnly)
        XCTAssertEqual(step1.plan, .allowed(changes: [DisplayPowerChange(displayID: 1, enabled: false)]))

        // externalOnly -> builtinOnly
        let builtinOff = DisplaySnapshot(displayID: 1, isBuiltin: true, isActive: false, isManuallyDisabled: true)
        let step2 = DisplayPowerPlanner.planCyclePowerMode(displays: [builtinOff, ext1])
        XCTAssertEqual(step2.nextMode, .builtinOnly)
        XCTAssertEqual(step2.plan, .allowed(changes: [
            DisplayPowerChange(displayID: 1, enabled: true),
            DisplayPowerChange(displayID: 2, enabled: false)
        ]))

        // builtinOnly -> allOn
        let extOff = DisplaySnapshot(displayID: 2, isBuiltin: false, isActive: false, isManuallyDisabled: true)
        let step3 = DisplayPowerPlanner.planCyclePowerMode(displays: [builtin, extOff])
        XCTAssertEqual(step3.nextMode, .allOn)
        XCTAssertEqual(step3.plan, .allowed(changes: [DisplayPowerChange(displayID: 2, enabled: true)]))
    }

    func testExternalConnectAutomationTurnsOffBuiltinWhenConfigured() {
        var settings = AppSettings()
        settings.externalConnectAction = .doNothing
        XCTAssertNil(
            DisplayPowerPlanner.planExternalChange(
                previousExternalCount: 0,
                currentDisplays: [builtin, ext1],
                settings: settings
            )
        )

        settings.externalConnectAction = .turnOffBuiltin
        let plan = DisplayPowerPlanner.planExternalChange(
            previousExternalCount: 0,
            currentDisplays: [builtin, ext1],
            settings: settings
        )
        XCTAssertEqual(plan, .allowed(changes: [DisplayPowerChange(displayID: 1, enabled: false)]))

        // Does not re-fire when going from 1 -> 2 external displays.
        XCTAssertNil(
            DisplayPowerPlanner.planExternalChange(
                previousExternalCount: 1,
                currentDisplays: [builtin, ext1, ext2],
                settings: settings
            )
        )
    }

    func testDisconnectSafetyNetReenablesBuiltin() {
        var settings = AppSettings()
        settings.autoReenableBuiltinOnDisconnect = true
        let builtinOff = DisplaySnapshot(displayID: 1, isBuiltin: true, isActive: false, isManuallyDisabled: true)

        let plan = DisplayPowerPlanner.planExternalChange(
            previousExternalCount: 1,
            currentDisplays: [builtinOff],
            settings: settings
        )
        XCTAssertEqual(plan, .allowed(changes: [DisplayPowerChange(displayID: 1, enabled: true)]))
    }

    func testEnableAllReenablesDisabledPhysicalDisplays() {
        let builtinOff = DisplaySnapshot(displayID: 1, isBuiltin: true, isActive: false, isManuallyDisabled: true)
        let extOff = DisplaySnapshot(displayID: 2, isBuiltin: false, isActive: false, isManuallyDisabled: true)
        let plan = DisplayPowerPlanner.planEnableAll(displays: [builtinOff, extOff, ext2])
        XCTAssertEqual(plan, .allowed(changes: [
            DisplayPowerChange(displayID: 1, enabled: true),
            DisplayPowerChange(displayID: 2, enabled: true)
        ]))
    }
}
