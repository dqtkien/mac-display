import AppKit
import Foundation
import MacDisplayCore
import Observation
import ServiceManagement

public enum SettingsTab: Hashable {
    case displays
    case customHiDPI
    case shortcuts
}

public struct PendingModeRevert: Equatable {
    public let displayID: CGDirectDisplayID
    public let displayName: String
    public let previousMode: DisplayModeInfo
    public let newMode: DisplayModeInfo
    public var secondsRemaining: Int
}

@MainActor
@Observable
public final class AppController {
    public let displayManager: DisplayManager
    public let overrideService: DisplayOverrideService
    public let virtualDisplayService: VirtualDisplayService
    public let hotKeyService: HotKeyService
    public let hudController: HUDWindowController

    public var displays: [DisplayInfo] = []
    public var settings: AppSettings
    public var lastStatusMessage: String?
    public var lastErrorMessage: String?
    public var pendingRevert: PendingModeRevert?
    public var launchAtLoginEnabled: Bool = false
    public var launchAtLoginRequiresApproval: Bool = false
    public var isApplyingOverride: Bool = false

    public private(set) var currentPowerMode: DisplayPowerMode = .allOn
    public private(set) var hasBuiltinAndExternal: Bool = false
    public private(set) var activePhysicalDisplayCount: Int = 0
    public private(set) var installedOverrideKeys: Set<String> = []

    public var selectedSettingsTab: SettingsTab = .displays
    public var selectedDisplayIDForSettings: CGDirectDisplayID?

    private var cachedHiDPIGroups: [CGDirectDisplayID: [DisplayResolutionGroup]] = [:]
    private var cachedAllGroups: [CGDirectDisplayID: [DisplayResolutionGroup]] = [:]
    private var statusDismissTask: Task<Void, Never>?
    private var previousExternalCount: Int = 0
    private var revertTimer: Timer?
    private var hasStarted = false

    public init() {
        let manager = DisplayManager()
        self.displayManager = manager
        self.overrideService = DisplayOverrideService()
        self.virtualDisplayService = VirtualDisplayService(displayManager: manager)
        self.hotKeyService = HotKeyService()
        self.hudController = HUDWindowController()
        self.settings = AppSettings.load()
    }

    public func start() {
        guard !hasStarted else { return }
        hasStarted = true

        // Reset runtime-only enabled flag on startup (virtual screens do not persist across launches).
        for index in settings.virtualProfiles.indices {
            settings.virtualProfiles[index].isEnabled = false
        }

        let refreshed = displayManager.refreshDisplays()
        applyRefreshedDisplays(refreshed, force: true)
        self.previousExternalCount = physicalExternalCount(in: refreshed)
        if selectedDisplayIDForSettings == nil {
            selectedDisplayIDForSettings = refreshed.first(where: { !$0.isBuiltin && !$0.isVirtual })?.displayID
                ?? refreshed.first?.displayID
        }

        displayManager.startObserving { [weak self] in
            Task { @MainActor in
                self?.handleDisplayReconfiguration()
            }
        }

        reregisterHotKeys()
        refreshLaunchAtLoginStatus()
    }

    public func shutdown() {
        statusDismissTask?.cancel()
        statusDismissTask = nil
        revertTimer?.invalidate()
        revertTimer = nil
        displayManager.stopObserving()
        hotKeyService.unregisterAll()
        virtualDisplayService.deactivateAll()
    }

    public var canTogglePower: Bool {
        displayManager.isPowerControlSupported
    }

    public func groupedModes(for displayID: CGDirectDisplayID, includeLoDPI: Bool) -> [DisplayResolutionGroup] {
        (includeLoDPI ? cachedAllGroups[displayID] : cachedHiDPIGroups[displayID]) ?? []
    }

    public func refreshDisplays() {
        let updated = displayManager.refreshDisplays()
        applyRefreshedDisplays(updated)
        if let selected = selectedDisplayIDForSettings, !updated.contains(where: { $0.displayID == selected }) {
            selectedDisplayIDForSettings = updated.first?.displayID
        }
    }

    // MARK: - Settings Persistence

    public func updateSettings(_ mutate: (inout AppSettings) -> Void) {
        let oldHotKeys = settings.hotKeys
        mutate(&settings)
        settings.save()
        if oldHotKeys != settings.hotKeys {
            reregisterHotKeys()
        }
    }

    public func resetHotKeysToDefaults() {
        updateSettings { $0.resetHotKeysToDefaults() }
        showStatus("Shortcuts reset to defaults", icon: "keyboard")
    }

    public func reregisterHotKeys() {
        var bindings: [(HotKeyAction, HotKeyCombo)] = []
        for (key, combo) in settings.hotKeys {
            if let action = HotKeyAction.fromStorageKey(key) {
                bindings.append((action, combo))
            }
        }
        hotKeyService.register(bindings: bindings) { [weak self] action in
            self?.performHotKeyAction(action)
        }
    }

    // MARK: - Display Power Actions

    public func setDisplayEnabled(_ display: DisplayInfo, enabled: Bool) {
        let snapshots = displays.map(DisplaySnapshot.init)
        let plan = DisplayPowerPlanner.planToggle(displayID: display.displayID, targetEnabled: enabled, displays: snapshots)
        executePowerPlan(
            plan,
            successTitle: "\(display.name) \(enabled ? "On" : "Off")",
            successSubtitle: enabled ? "Display reconnected" : "Display disabled",
            icon: enabled ? "display" : "display"
        )
    }

    public func isTurningOffBlocked(for display: DisplayInfo) -> Bool {
        display.isEnabled && !display.isVirtual && activePhysicalDisplayCount <= 1
    }

    public func setPowerMode(_ mode: DisplayPowerMode) {
        let snapshots = displays.map(DisplaySnapshot.init)
        let plan = DisplayPowerPlanner.planPowerMode(mode, displays: snapshots)
        executePowerPlan(plan, successTitle: mode.title, successSubtitle: "Display power mode", icon: mode.systemImage)
    }

    public func cyclePowerMode() {
        let snapshots = displays.map(DisplaySnapshot.init)
        let (nextMode, plan) = DisplayPowerPlanner.planCyclePowerMode(displays: snapshots)
        executePowerPlan(plan, successTitle: nextMode.title, successSubtitle: "Switched display mode", icon: nextMode.systemImage)
    }

    public func toggleBuiltinDisplay() {
        let snapshots = displays.map(DisplaySnapshot.init)
        let plan = DisplayPowerPlanner.planToggleBuiltin(displays: snapshots)
        let builtinName = displays.first(where: { $0.isBuiltin && !$0.isVirtual })?.name ?? "Built-in Display"
        let turningOn = (try? extractFirstChange(plan)?.enabled) ?? true
        executePowerPlan(
            plan,
            successTitle: "\(builtinName) \(turningOn ? "On" : "Off")",
            successSubtitle: turningOn ? "Built-in screen active" : "External display active",
            icon: turningOn ? "laptopcomputer" : "display"
        )
    }

    public func toggleExternalDisplays() {
        let snapshots = displays.map(DisplaySnapshot.init)
        let plan = DisplayPowerPlanner.planToggleExternal(displays: snapshots)
        let turningOn = (try? extractFirstChange(plan)?.enabled) ?? true
        executePowerPlan(
            plan,
            successTitle: "External Displays \(turningOn ? "On" : "Off")",
            successSubtitle: nil,
            icon: turningOn ? "display.2" : "display"
        )
    }

    public func enableAllDisplays() {
        let snapshots = displays.map(DisplaySnapshot.init)
        let plan = DisplayPowerPlanner.planEnableAll(displays: snapshots)
        executePowerPlan(plan, successTitle: "All Displays On", successSubtitle: "Recovery complete", icon: "display.2")
    }

    public func performHotKeyAction(_ action: HotKeyAction) {
        switch action {
        case .toggleBuiltin:
            toggleBuiltinDisplay()
        case .toggleExternal:
            toggleExternalDisplays()
        case .cyclePowerMode:
            cyclePowerMode()
        case .enableAllDisplays:
            enableAllDisplays()
        case .toggleSpecificDisplay(let stableKey):
            guard let target = displays.first(where: { $0.identity.stableKey == stableKey }) else {
                showError("Display for shortcut is not connected")
                return
            }
            setDisplayEnabled(target, enabled: !target.isEnabled)
        }
    }

    // MARK: - Resolution, Main Display & Mirroring

    public func applyMode(_ mode: DisplayModeInfo, to display: DisplayInfo) {
        let previous = display.currentMode
        do {
            try displayManager.setDisplayMode(displayID: display.displayID, mode: mode)
            lastErrorMessage = nil
            lastStatusMessage = "\(display.name): \(mode.displayTitle)\(mode.isHiDPI ? " HiDPI" : "") @ \(mode.refreshRateTitle)"
            refreshDisplays()

            if settings.confirmResolutionChanges, let previous, previous.id != mode.id {
                startRevertCountdown(display: display, previousMode: previous, newMode: mode)
            } else {
                showHUDIfEnabled(
                    title: mode.displayTitle + (mode.isHiDPI ? " HiDPI" : ""),
                    subtitle: "\(display.name) · \(mode.refreshRateTitle)",
                    icon: "viewfinder"
                )
            }
        } catch {
            showError(error.localizedDescription)
        }
    }

    public func confirmPendingModeChange() {
        revertTimer?.invalidate()
        revertTimer = nil
        pendingRevert = nil
        showStatus("Resolution change kept", icon: "checkmark.circle.fill")
    }

    public func revertPendingModeChange() {
        revertTimer?.invalidate()
        revertTimer = nil
        guard let pending = pendingRevert else { return }
        pendingRevert = nil
        do {
            try displayManager.setDisplayMode(displayID: pending.displayID, mode: pending.previousMode)
            refreshDisplays()
            showStatus("Reverted to \(pending.previousMode.displayTitle)", icon: "arrow.uturn.backward")
        } catch {
            showError("Failed to revert mode: \(error.localizedDescription)")
        }
    }

    public func setMainDisplay(_ display: DisplayInfo) {
        do {
            try displayManager.setMainDisplay(displayID: display.displayID)
            refreshDisplays()
            showStatus("\(display.name) is now Main", icon: "star.fill")
        } catch {
            showError(error.localizedDescription)
        }
    }

    public func unmirrorDisplay(_ display: DisplayInfo) {
        do {
            try displayManager.setMirroring(displayID: display.displayID, masterID: kCGNullDirectDisplay)
            refreshDisplays()
            showStatus("Stopped mirroring \(display.name)", icon: "rectangle.split.2x1")
        } catch {
            showError(error.localizedDescription)
        }
    }

    public func setPreferredMode(_ mode: DisplayModeInfo?, for display: DisplayInfo) {
        updateSettings { s in
            if let mode {
                s.preferredModes[display.identity.stableKey] = PreferredDisplayMode(
                    logicalWidth: mode.logicalWidth,
                    logicalHeight: mode.logicalHeight,
                    isHiDPI: mode.isHiDPI,
                    preferredRefreshRate: mode.refreshRate
                )
            } else {
                s.preferredModes.removeValue(forKey: display.identity.stableKey)
            }
        }
    }

    // MARK: - Display Overrides (Custom HiDPI)

    public func installedOverrideResolutions(for display: DisplayInfo) -> [CustomResolution] {
        overrideService.readInstalledResolutions(vendorID: display.identity.vendorID, productID: display.identity.productID)
    }

    public func hasInstalledOverride(for display: DisplayInfo) -> Bool {
        installedOverrideKeys.contains(overrideKey(for: display))
    }

    public func installOverride(for display: DisplayInfo, resolutions: [CustomResolution]) {
        guard !isApplyingOverride else { return }
        isApplyingOverride = true
        let service = overrideService
        let vendorID = display.identity.vendorID
        let productID = display.identity.productID
        let displayName = display.name
        let key = overrideKey(for: display)

        Task { [weak self] in
            let outcome: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
                do {
                    try service.installOverride(
                        vendorID: vendorID,
                        productID: productID,
                        productName: displayName,
                        resolutions: resolutions
                    )
                    return .success(())
                } catch {
                    return .failure(error)
                }
            }.value
            guard let self else { return }
            self.isApplyingOverride = false
            switch outcome {
            case .success:
                self.installedOverrideKeys.insert(key)
                self.setTransientStatus("Override installed for \(displayName). Cycle display, reconnect cable, or reboot to activate.")
                self.showHUDIfEnabled(title: "Override Installed", subtitle: "Reconnect or cycle \(displayName)", icon: "checkmark.seal.fill")
            case .failure(let error):
                self.showError(error.localizedDescription)
            }
        }
    }

    public func removeOverride(for display: DisplayInfo) {
        guard !isApplyingOverride else { return }
        isApplyingOverride = true
        let service = overrideService
        let vendorID = display.identity.vendorID
        let productID = display.identity.productID
        let displayName = display.name
        let key = overrideKey(for: display)

        Task { [weak self] in
            let outcome: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
                do {
                    try service.removeOverride(vendorID: vendorID, productID: productID)
                    return .success(())
                } catch {
                    return .failure(error)
                }
            }.value
            guard let self else { return }
            self.isApplyingOverride = false
            switch outcome {
            case .success:
                self.installedOverrideKeys.remove(key)
                self.setTransientStatus("Removed override for \(displayName). Reconnect or reboot to refresh modes.")
                self.showHUDIfEnabled(title: "Override Removed", subtitle: displayName, icon: "trash")
            case .failure(let error):
                self.showError(error.localizedDescription)
            }
        }
    }

    public func cycleDisplay(_ display: DisplayInfo) {
        Task {
            do {
                try await displayManager.cycleDisplayConnection(displayID: display.displayID)
                refreshDisplays()
                showStatus("Cycled \(display.name)", icon: "arrow.triangle.2.circlepath")
            } catch {
                showError(error.localizedDescription)
            }
        }
    }

    // MARK: - Virtual HiDPI Displays

    public func isVirtualProfileActive(_ profile: VirtualDisplayProfile) -> Bool {
        virtualDisplayService.isActive(profileID: profile.id)
    }

    public func toggleVirtualProfile(_ profile: VirtualDisplayProfile) {
        if virtualDisplayService.isActive(profileID: profile.id) {
            virtualDisplayService.deactivate(profileID: profile.id)
            updateProfileEnabled(profile.id, enabled: false)
            refreshDisplays()
            showStatus("Virtual screen stopped", icon: "rectangle.dashed")
        } else {
            Task {
                let mirrorID = profile.mirrorTargetStableKey.flatMap { key in
                    displays.first(where: { $0.identity.stableKey == key && !$0.isVirtual })?.displayID
                }
                do {
                    _ = try await virtualDisplayService.activate(profile: profile, mirrorPhysicalID: mirrorID)
                    updateProfileEnabled(profile.id, enabled: true)
                    refreshDisplays()
                    showStatus("Started \(profile.name)", icon: "sparkles.rectangle.stack")
                } catch {
                    showError(error.localizedDescription)
                }
            }
        }
    }

    public func deleteVirtualProfile(_ profile: VirtualDisplayProfile) {
        if virtualDisplayService.isActive(profileID: profile.id) {
            virtualDisplayService.deactivate(profileID: profile.id)
        }
        updateSettings { s in
            s.virtualProfiles.removeAll { $0.id == profile.id }
        }
        refreshDisplays()
    }

    public func addVirtualProfile(_ profile: VirtualDisplayProfile) {
        updateSettings { s in
            s.virtualProfiles.append(profile)
        }
    }

    public func updateVirtualProfile(_ profile: VirtualDisplayProfile) {
        updateSettings { s in
            if let idx = s.virtualProfiles.firstIndex(where: { $0.id == profile.id }) {
                s.virtualProfiles[idx] = profile
            }
        }
    }

    // MARK: - Launch at Login

    public var isRunningFromAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    public func refreshLaunchAtLoginStatus() {
        guard isRunningFromAppBundle else {
            launchAtLoginEnabled = false
            launchAtLoginRequiresApproval = false
            return
        }
        let status = SMAppService.mainApp.status
        launchAtLoginEnabled = (status == .enabled)
        launchAtLoginRequiresApproval = (status == .requiresApproval)
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        guard isRunningFromAppBundle else {
            showError("Launch at Login requires running MacDisplay.app bundle.")
            return
        }
        defer { refreshLaunchAtLoginStatus() }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            let status = SMAppService.mainApp.status
            lastErrorMessage = nil
            if status == .requiresApproval {
                lastStatusMessage = "Approve MacDisplay in System Settings → Login Items."
            } else {
                lastStatusMessage = (status == .enabled) ? "Launch at Login enabled." : "Launch at Login disabled."
            }
        } catch {
            showError("Launch at Login failed: \(error.localizedDescription)")
        }
    }

    public func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    // MARK: - Reconfiguration & Automation

    private func handleDisplayReconfiguration() {
        let updated = displayManager.refreshDisplays()
        let currentExternalCount = physicalExternalCount(in: updated)
        let prevCount = previousExternalCount
        applyRefreshedDisplays(updated)
        self.previousExternalCount = currentExternalCount

        if !displayManager.isAutomationSuppressed,
           let plan = DisplayPowerPlanner.planExternalChange(
               previousExternalCount: prevCount,
               currentDisplays: updated.map(DisplaySnapshot.init),
               settings: settings
           ) {
            let title = currentExternalCount == 0 ? "Built-in Restored" : "External Connected"
            let subtitle = currentExternalCount == 0 ? "Safety net re-enabled built-in screen" : "Turned off built-in screen"
            executePowerPlan(plan, successTitle: title, successSubtitle: subtitle, icon: currentExternalCount == 0 ? "laptopcomputer" : "display")
        }

        if settings.autoApplyPreferredModes {
            applyPreferredModesIfNeeded(on: updated)
        }
    }

    private func applyPreferredModesIfNeeded(on currentDisplays: [DisplayInfo]) {
        for display in currentDisplays where display.isEnabled && !display.isVirtual {
            guard let preferred = settings.preferredModes[display.identity.stableKey],
                  let targetMode = DisplayModeCatalog.bestMode(in: display.availableModes, matching: preferred) else {
                continue
            }
            if let current = display.currentMode,
               current.logicalWidth == targetMode.logicalWidth,
               current.logicalHeight == targetMode.logicalHeight,
               current.isHiDPI == targetMode.isHiDPI,
               abs(current.refreshRate - targetMode.refreshRate) < 0.2 {
                continue
            }
            try? displayManager.setDisplayMode(displayID: display.displayID, mode: targetMode)
        }
    }

    private func executePowerPlan(
        _ plan: DisplayPowerPlan,
        successTitle: String,
        successSubtitle: String?,
        icon: String
    ) {
        switch plan {
        case .blocked(let reason):
            showError(reason)
            showHUDIfEnabled(title: "Action Blocked", subtitle: reason, icon: "exclamationmark.triangle.fill")
        case .allowed(let changes):
            guard !changes.isEmpty else {
                showHUDIfEnabled(title: successTitle, subtitle: "Already in this state", icon: icon)
                return
            }
            do {
                try displayManager.applyPowerChanges(changes)
                lastErrorMessage = nil
                lastStatusMessage = successTitle
                refreshDisplays()
                previousExternalCount = physicalExternalCount(in: displays)
                showHUDIfEnabled(title: successTitle, subtitle: successSubtitle, icon: icon)
            } catch {
                showError(error.localizedDescription)
            }
        }
    }

    private func startRevertCountdown(display: DisplayInfo, previousMode: DisplayModeInfo, newMode: DisplayModeInfo) {
        revertTimer?.invalidate()
        pendingRevert = PendingModeRevert(
            displayID: display.displayID,
            displayName: display.name,
            previousMode: previousMode,
            newMode: newMode,
            secondsRemaining: 15
        )
        revertTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, var pending = self.pendingRevert else { return }
                pending.secondsRemaining -= 1
                if pending.secondsRemaining <= 0 {
                    self.revertPendingModeChange()
                } else {
                    self.pendingRevert = pending
                }
            }
        }
    }

    private func updateProfileEnabled(_ id: UUID, enabled: Bool) {
        if let idx = settings.virtualProfiles.firstIndex(where: { $0.id == id }) {
            settings.virtualProfiles[idx].isEnabled = enabled
        }
    }

    private func physicalExternalCount(in list: [DisplayInfo]) -> Int {
        list.filter { !$0.isBuiltin && !$0.isVirtual }.count
    }

    private func extractFirstChange(_ plan: DisplayPowerPlan) throws -> DisplayPowerChange? {
        if case .allowed(let changes) = plan {
            return changes.first
        }
        return nil
    }

    private func applyRefreshedDisplays(_ updated: [DisplayInfo], force: Bool = false) {
        if !force && updated == displays {
            return
        }

        var hiDPIMap: [CGDirectDisplayID: [DisplayResolutionGroup]] = [:]
        var allMap: [CGDirectDisplayID: [DisplayResolutionGroup]] = [:]
        var overrideKeys = Set<String>()
        var hasBuiltin = false
        var hasExternal = false
        var activePhysical = 0

        for display in updated {
            hiDPIMap[display.displayID] = DisplayModeCatalog.groupedModes(display.availableModes, includeLoDPI: false)
            allMap[display.displayID] = DisplayModeCatalog.groupedModes(display.availableModes, includeLoDPI: true)
            if !display.isVirtual {
                if display.isBuiltin {
                    hasBuiltin = true
                } else {
                    hasExternal = true
                }
                if display.isEnabled {
                    activePhysical += 1
                }
                if overrideService.hasInstalledOverride(vendorID: display.identity.vendorID, productID: display.identity.productID) {
                    overrideKeys.insert(overrideKey(for: display))
                }
            }
        }

        self.cachedHiDPIGroups = hiDPIMap
        self.cachedAllGroups = allMap
        self.installedOverrideKeys = overrideKeys
        self.hasBuiltinAndExternal = hasBuiltin && hasExternal
        self.activePhysicalDisplayCount = activePhysical
        self.currentPowerMode = DisplayPowerPlanner.currentPowerMode(displays: updated.map(DisplaySnapshot.init))
        self.displays = updated
    }

    private func overrideKey(for display: DisplayInfo) -> String {
        "\(display.identity.vendorHex)-\(display.identity.productHex)"
    }

    private func setTransientStatus(_ message: String) {
        lastErrorMessage = nil
        lastStatusMessage = message
        statusDismissTask?.cancel()
        statusDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            if self?.lastStatusMessage == message {
                self?.lastStatusMessage = nil
            }
        }
    }

    private func showStatus(_ message: String, icon: String) {
        setTransientStatus(message)
        showHUDIfEnabled(title: message, subtitle: nil, icon: icon)
    }

    private func showError(_ message: String) {
        statusDismissTask?.cancel()
        statusDismissTask = nil
        lastErrorMessage = message
        lastStatusMessage = nil
    }

    private func showHUDIfEnabled(title: String, subtitle: String?, icon: String) {
        guard settings.showHUDOverlay else { return }
        hudController.show(title: title, subtitle: subtitle, systemImage: icon)
    }
}
