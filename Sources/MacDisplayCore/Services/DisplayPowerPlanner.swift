import CoreGraphics
import Foundation

public struct DisplaySnapshot: Hashable, Sendable {
    public let displayID: CGDirectDisplayID
    public let isBuiltin: Bool
    public let isActive: Bool
    public let isManuallyDisabled: Bool
    public let isVirtual: Bool

    public init(
        displayID: CGDirectDisplayID,
        isBuiltin: Bool,
        isActive: Bool,
        isManuallyDisabled: Bool,
        isVirtual: Bool = false
    ) {
        self.displayID = displayID
        self.isBuiltin = isBuiltin
        self.isActive = isActive
        self.isManuallyDisabled = isManuallyDisabled
        self.isVirtual = isVirtual
    }

    public init(_ display: DisplayInfo) {
        self.displayID = display.displayID
        self.isBuiltin = display.isBuiltin
        self.isActive = display.isActive
        self.isManuallyDisabled = display.isManuallyDisabled
        self.isVirtual = display.isVirtual
    }

    public var isEffectivelyOn: Bool {
        isActive && !isManuallyDisabled
    }

    public var isPhysical: Bool {
        !isVirtual
    }
}

public struct DisplayPowerChange: Equatable, Sendable {
    public let displayID: CGDirectDisplayID
    public let enabled: Bool

    public init(displayID: CGDirectDisplayID, enabled: Bool) {
        self.displayID = displayID
        self.enabled = enabled
    }
}

public enum DisplayPowerPlan: Equatable, Sendable {
    case allowed(changes: [DisplayPowerChange])
    case blocked(reason: String)

    public var isAllowed: Bool {
        if case .allowed = self { return true }
        return false
    }
}

public enum DisplayPowerPlanner {
    /// Plans enabling or disabling a single display, enforcing that at least 1 physical display remains active.
    public static func planToggle(
        displayID: CGDirectDisplayID,
        targetEnabled: Bool,
        displays: [DisplaySnapshot]
    ) -> DisplayPowerPlan {
        guard let target = displays.first(where: { $0.displayID == displayID }) else {
            return .blocked(reason: "Display not found.")
        }

        if target.isEffectivelyOn == targetEnabled {
            return .allowed(changes: [])
        }

        if !targetEnabled {
            let activePhysicalAfter = displays.filter { snapshot in
                snapshot.isPhysical && (snapshot.displayID == displayID ? false : snapshot.isEffectivelyOn)
            }
            if activePhysicalAfter.isEmpty {
                return .blocked(reason: "Cannot turn off the last active physical display.")
            }
        }

        return .allowed(changes: [DisplayPowerChange(displayID: displayID, enabled: targetEnabled)])
    }

    public static func currentPowerMode(displays: [DisplaySnapshot]) -> DisplayPowerMode {
        let physical = displays.filter(\.isPhysical)
        let builtinOn = physical.contains { $0.isBuiltin && $0.isEffectivelyOn }
        let externalsOn = physical.contains { !$0.isBuiltin && $0.isEffectivelyOn }

        if externalsOn && !builtinOn {
            return .externalOnly
        } else if builtinOn && !externalsOn {
            return .builtinOnly
        }
        return .allOn
    }

    public static func planPowerMode(
        _ mode: DisplayPowerMode,
        displays: [DisplaySnapshot]
    ) -> DisplayPowerPlan {
        let physical = displays.filter(\.isPhysical)
        let builtins = physical.filter(\.isBuiltin)
        let externals = physical.filter { !$0.isBuiltin }

        guard !physical.isEmpty else {
            return .blocked(reason: "No physical displays detected.")
        }

        var changes: [DisplayPowerChange] = []
        switch mode {
        case .allOn:
            for d in physical where !d.isEffectivelyOn {
                changes.append(DisplayPowerChange(displayID: d.displayID, enabled: true))
            }

        case .externalOnly:
            guard !externals.isEmpty else {
                return .blocked(reason: "No external display is connected.")
            }
            for d in externals where !d.isEffectivelyOn {
                changes.append(DisplayPowerChange(displayID: d.displayID, enabled: true))
            }
            for d in builtins where d.isEffectivelyOn {
                changes.append(DisplayPowerChange(displayID: d.displayID, enabled: false))
            }

        case .builtinOnly:
            guard !builtins.isEmpty else {
                return .blocked(reason: "No built-in display is available.")
            }
            for d in builtins where !d.isEffectivelyOn {
                changes.append(DisplayPowerChange(displayID: d.displayID, enabled: true))
            }
            for d in externals where d.isEffectivelyOn {
                changes.append(DisplayPowerChange(displayID: d.displayID, enabled: false))
            }
        }

        return ensureAtLeastOneActivePhysical(changes: changes, displays: displays)
    }

    public static func planCyclePowerMode(
        displays: [DisplaySnapshot]
    ) -> (nextMode: DisplayPowerMode, plan: DisplayPowerPlan) {
        let physical = displays.filter(\.isPhysical)
        let hasBuiltin = physical.contains(where: \.isBuiltin)
        let hasExternal = physical.contains(where: { !$0.isBuiltin })

        guard hasBuiltin && hasExternal else {
            let plan = planEnableAll(displays: displays)
            return (.allOn, plan)
        }

        let current = currentPowerMode(displays: displays)
        let next: DisplayPowerMode
        switch current {
        case .allOn: next = .externalOnly
        case .externalOnly: next = .builtinOnly
        case .builtinOnly: next = .allOn
        }
        return (next, planPowerMode(next, displays: displays))
    }

    public static func planToggleBuiltin(displays: [DisplaySnapshot]) -> DisplayPowerPlan {
        let builtins = displays.filter { $0.isPhysical && $0.isBuiltin }
        guard let builtin = builtins.first else {
            return .blocked(reason: "No built-in display available.")
        }
        return planToggle(displayID: builtin.displayID, targetEnabled: !builtin.isEffectivelyOn, displays: displays)
    }

    public static func planToggleExternal(displays: [DisplaySnapshot]) -> DisplayPowerPlan {
        let externals = displays.filter { $0.isPhysical && !$0.isBuiltin }
        guard !externals.isEmpty else {
            return .blocked(reason: "No external display is connected.")
        }
        let anyOn = externals.contains(where: \.isEffectivelyOn)
        let targetEnabled = !anyOn
        let changes = externals
            .filter { $0.isEffectivelyOn != targetEnabled }
            .map { DisplayPowerChange(displayID: $0.displayID, enabled: targetEnabled) }
        return ensureAtLeastOneActivePhysical(changes: changes, displays: displays)
    }

    public static func planEnableAll(displays: [DisplaySnapshot]) -> DisplayPowerPlan {
        let changes = displays
            .filter { $0.isPhysical && !$0.isEffectivelyOn }
            .map { DisplayPowerChange(displayID: $0.displayID, enabled: true) }
        return .allowed(changes: changes)
    }

    /// Evaluates automation rules when the count of connected physical external displays changes.
    public static func planExternalChange(
        previousExternalCount: Int,
        currentDisplays: [DisplaySnapshot],
        settings: AppSettings
    ) -> DisplayPowerPlan? {
        let physical = currentDisplays.filter(\.isPhysical)
        let builtins = physical.filter(\.isBuiltin)
        let externals = physical.filter { !$0.isBuiltin }
        let currentExternalCount = externals.count

        // Safety net: if all external displays disconnected and built-in is disabled, re-enable built-in.
        if currentExternalCount == 0, settings.autoReenableBuiltinOnDisconnect {
            let disabledBuiltins = builtins.filter { !$0.isEffectivelyOn }
            if !disabledBuiltins.isEmpty {
                return .allowed(changes: disabledBuiltins.map { DisplayPowerChange(displayID: $0.displayID, enabled: true) })
            }
        }

        // Connect automation: first external display connected and setting says turn off built-in.
        if previousExternalCount == 0,
           currentExternalCount > 0,
           settings.externalConnectAction == .turnOffBuiltin,
           externals.contains(where: \.isEffectivelyOn) {
            let activeBuiltins = builtins.filter(\.isEffectivelyOn)
            if !activeBuiltins.isEmpty {
                let changes = activeBuiltins.map { DisplayPowerChange(displayID: $0.displayID, enabled: false) }
                return ensureAtLeastOneActivePhysical(changes: changes, displays: currentDisplays)
            }
        }

        return nil
    }

    private static func ensureAtLeastOneActivePhysical(
        changes: [DisplayPowerChange],
        displays: [DisplaySnapshot]
    ) -> DisplayPowerPlan {
        var state: [CGDirectDisplayID: Bool] = [:]
        for d in displays where d.isPhysical {
            state[d.displayID] = d.isEffectivelyOn
        }
        for change in changes {
            if state[change.displayID] != nil {
                state[change.displayID] = change.enabled
            }
        }
        guard state.values.contains(true) else {
            return .blocked(reason: "Cannot turn off the last active physical display.")
        }
        return .allowed(changes: changes)
    }
}
