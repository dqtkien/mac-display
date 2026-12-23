import AppKit
import CoreGraphics
import Foundation
import IOKit.graphics

public enum DisplayManagerError: LocalizedError {
    case powerControlUnavailable
    case configurationFailed(String, CGError)
    case modeNotFound
    case cycleBlocked(String)

    public var errorDescription: String? {
        switch self {
        case .powerControlUnavailable:
            return "Display power control (SkyLight) is unavailable on this macOS version."
        case .configurationFailed(let step, let error):
            return "\(step) failed (CGError \(error.rawValue))."
        case .modeNotFound:
            return "The selected display mode is no longer available."
        case .cycleBlocked(let reason):
            return reason
        }
    }
}

public final class DisplayManager {
    private let skyLight: SkyLightBridge
    private var knownDisplays: [CGDirectDisplayID: DisplayInfo] = [:]
    private var manuallyDisabledIDs: Set<CGDirectDisplayID> = []
    private var onReconfiguration: (() -> Void)?
    private var debounceWorkItem: DispatchWorkItem?
    private var isObserving = false

    /// Suppresses hotplug automation briefly after our own software-initiated power changes.
    public private(set) var suppressAutomationUntil: Date = .distantPast

    public init(skyLight: SkyLightBridge = .shared) {
        self.skyLight = skyLight
    }

    deinit {
        stopObserving()
    }

    public var isPowerControlSupported: Bool {
        skyLight.isPowerControlSupported
    }

    public var isAutomationSuppressed: Bool {
        Date() < suppressAutomationUntil
    }

    public func refreshDisplays() -> [DisplayInfo] {
        let skyLightIDs = skyLight.allDisplayIDs()
        var onlineCount: UInt32 = 0
        CGGetOnlineDisplayList(32, nil, &onlineCount)
        var onlineIDs = [CGDirectDisplayID](repeating: 0, count: Int(max(onlineCount, 1)))
        if onlineCount > 0 {
            CGGetOnlineDisplayList(onlineCount, &onlineIDs, &onlineCount)
        }
        let onlineSet = Set(onlineIDs.prefix(Int(onlineCount)))

        var orderedIDs: [CGDirectDisplayID] = []
        var seen = Set<CGDirectDisplayID>()
        for id in skyLightIDs + Array(onlineIDs.prefix(Int(onlineCount))) + Array(manuallyDisabledIDs).sorted() {
            if id != kCGNullDirectDisplay, seen.insert(id).inserted {
                orderedIDs.append(id)
            }
        }

        // Remove entries that are neither reported by SkyLight/CoreGraphics nor manually disabled.
        let reportedSet = Set(skyLightIDs).union(onlineSet)
        for existingID in Array(knownDisplays.keys) where !reportedSet.contains(existingID) && !manuallyDisabledIDs.contains(existingID) {
            knownDisplays.removeValue(forKey: existingID)
        }

        var results: [DisplayInfo] = []
        for id in orderedIDs {
            let isOnline = onlineSet.contains(id)
            let isActive = CGDisplayIsActive(id) != 0
            let isReported = reportedSet.contains(id)

            // If display was turned off via SkyLight and is no longer reported or active, retain cached info.
            if manuallyDisabledIDs.contains(id), !isActive, let cached = knownDisplays[id] {
                if !isReported && !cached.isBuiltin {
                    // Display may have been physically unplugged while disabled; keep only if still in SkyLight list.
                    // Wait: some externals stay in CGSGetDisplayList, so if absent from reportedSet, assume unplugged.
                    manuallyDisabledIDs.remove(id)
                    knownDisplays.removeValue(forKey: id)
                    continue
                }
                let updated = DisplayInfo(
                    displayID: cached.displayID,
                    name: cached.name,
                    identity: cached.identity,
                    isActive: false,
                    isOnline: isOnline,
                    isMain: false,
                    isBuiltin: cached.isBuiltin,
                    isVirtual: cached.isVirtual,
                    isManuallyDisabled: true,
                    rotation: cached.rotation,
                    mirrorMasterID: nil,
                    currentMode: cached.currentMode,
                    availableModes: cached.availableModes
                )
                knownDisplays[id] = updated
                results.append(updated)
                continue
            }

            guard isReported else {
                manuallyDisabledIDs.remove(id)
                continue
            }

            if isActive {
                manuallyDisabledIDs.remove(id)
            }

            let info = inspectDisplay(id: id, isOnline: isOnline, isActive: isActive)
            knownDisplays[id] = info
            results.append(info)
        }

        // Sort: Main display first, then built-in, then external physical, then virtual.
        return results.sorted { lhs, rhs in
            if lhs.isMain != rhs.isMain { return lhs.isMain }
            if lhs.isVirtual != rhs.isVirtual { return !lhs.isVirtual }
            if lhs.isBuiltin != rhs.isBuiltin { return lhs.isBuiltin }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    public func applyPowerChanges(_ changes: [DisplayPowerChange]) throws {
        guard !changes.isEmpty else { return }
        guard skyLight.isPowerControlSupported else {
            throw DisplayManagerError.powerControlUnavailable
        }

        suppressAutomationUntil = Date().addingTimeInterval(2.5)

        var configRef: CGDisplayConfigRef?
        let beginErr = CGBeginDisplayConfiguration(&configRef)
        guard beginErr == .success, let config = configRef else {
            throw DisplayManagerError.configurationFailed("Begin display configuration", beginErr)
        }

        for change in changes {
            let err = skyLight.configureDisplayEnabled(config: config, displayID: change.displayID, enabled: change.enabled)
            guard err == .success else {
                CGCancelDisplayConfiguration(config)
                throw DisplayManagerError.configurationFailed("Configure display \(change.displayID) enabled=\(change.enabled)", err)
            }
        }

        let completeErr = CGCompleteDisplayConfiguration(config, .permanently)
        guard completeErr == .success else {
            throw DisplayManagerError.configurationFailed("Complete display configuration", completeErr)
        }

        for change in changes {
            if change.enabled {
                manuallyDisabledIDs.remove(change.displayID)
            } else {
                manuallyDisabledIDs.insert(change.displayID)
            }
        }
    }

    public func setDisplayMode(displayID: CGDirectDisplayID, mode target: DisplayModeInfo) throws {
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        guard let cgModes = CGDisplayCopyAllDisplayModes(displayID, options) as? [CGDisplayMode] else {
            throw DisplayManagerError.modeNotFound
        }

        let matched = cgModes.first(where: { $0.ioDisplayModeID == target.ioDisplayModeID && target.ioDisplayModeID != 0 })
            ?? cgModes.first(where: {
                $0.width == target.logicalWidth
                    && $0.height == target.logicalHeight
                    && $0.pixelWidth == target.pixelWidth
                    && $0.pixelHeight == target.pixelHeight
                    && abs($0.refreshRate - target.refreshRate) < 0.1
            })
            ?? cgModes.first(where: {
                $0.width == target.logicalWidth
                    && $0.height == target.logicalHeight
                    && $0.pixelWidth == target.pixelWidth
                    && $0.pixelHeight == target.pixelHeight
            })

        guard let modeToApply = matched else {
            throw DisplayManagerError.modeNotFound
        }

        var configRef: CGDisplayConfigRef?
        let beginErr = CGBeginDisplayConfiguration(&configRef)
        guard beginErr == .success, let config = configRef else {
            throw DisplayManagerError.configurationFailed("Begin mode configuration", beginErr)
        }

        let setErr = CGConfigureDisplayWithDisplayMode(config, displayID, modeToApply, nil)
        guard setErr == .success else {
            CGCancelDisplayConfiguration(config)
            throw DisplayManagerError.configurationFailed("Set display mode", setErr)
        }

        let completeErr = CGCompleteDisplayConfiguration(config, .permanently)
        guard completeErr == .success else {
            throw DisplayManagerError.configurationFailed("Complete mode configuration", completeErr)
        }
    }

    public func setMainDisplay(displayID: CGDirectDisplayID) throws {
        let activeIDs = skyLight.allDisplayIDs().filter { CGDisplayIsActive($0) != 0 }
        guard activeIDs.contains(displayID) else {
            throw DisplayManagerError.configurationFailed("Target display is not active", .illegalArgument)
        }
        let targetBounds = CGDisplayBounds(displayID)
        let offsetX = Int32(targetBounds.origin.x.rounded())
        let offsetY = Int32(targetBounds.origin.y.rounded())
        guard offsetX != 0 || offsetY != 0 else { return }

        var configRef: CGDisplayConfigRef?
        let beginErr = CGBeginDisplayConfiguration(&configRef)
        guard beginErr == .success, let config = configRef else {
            throw DisplayManagerError.configurationFailed("Begin main display change", beginErr)
        }

        for id in activeIDs {
            let bounds = CGDisplayBounds(id)
            let newX = Int32(bounds.origin.x.rounded()) - offsetX
            let newY = Int32(bounds.origin.y.rounded()) - offsetY
            let err = CGConfigureDisplayOrigin(config, id, newX, newY)
            guard err == .success else {
                CGCancelDisplayConfiguration(config)
                throw DisplayManagerError.configurationFailed("Move display origin", err)
            }
        }

        let completeErr = CGCompleteDisplayConfiguration(config, .permanently)
        guard completeErr == .success else {
            throw DisplayManagerError.configurationFailed("Complete main display change", completeErr)
        }
    }

    public func setMirroring(displayID: CGDirectDisplayID, masterID: CGDirectDisplayID) throws {
        var configRef: CGDisplayConfigRef?
        let beginErr = CGBeginDisplayConfiguration(&configRef)
        guard beginErr == .success, let config = configRef else {
            throw DisplayManagerError.configurationFailed("Begin mirror configuration", beginErr)
        }

        let err = CGConfigureDisplayMirrorOfDisplay(config, displayID, masterID)
        guard err == .success else {
            CGCancelDisplayConfiguration(config)
            throw DisplayManagerError.configurationFailed("Configure mirroring", err)
        }

        let completeErr = CGCompleteDisplayConfiguration(config, .permanently)
        guard completeErr == .success else {
            throw DisplayManagerError.configurationFailed("Complete mirror configuration", completeErr)
        }
    }

    public func cycleDisplayConnection(displayID: CGDirectDisplayID) async throws {
        let current = refreshDisplays()
        let snapshots = current.map(DisplaySnapshot.init)
        let disablePlan = DisplayPowerPlanner.planToggle(displayID: displayID, targetEnabled: false, displays: snapshots)
        guard case .allowed(let disableChanges) = disablePlan else {
            if case .blocked(let reason) = disablePlan {
                throw DisplayManagerError.cycleBlocked(reason)
            }
            return
        }
        try applyPowerChanges(disableChanges)
        try await Task.sleep(nanoseconds: 650_000_000)
        try applyPowerChanges([DisplayPowerChange(displayID: displayID, enabled: true)])
    }

    public func startObserving(onChange: @escaping () -> Void) {
        guard !isObserving else {
            self.onReconfiguration = onChange
            return
        }
        self.onReconfiguration = onChange
        let context = Unmanaged.passUnretained(self).toOpaque()
        CGDisplayRegisterReconfigurationCallback(displayReconfigurationCallback, context)
        isObserving = true
    }

    public func stopObserving() {
        debounceWorkItem?.cancel()
        debounceWorkItem = nil
        guard isObserving else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        CGDisplayRemoveReconfigurationCallback(displayReconfigurationCallback, context)
        isObserving = false
        onReconfiguration = nil
    }

    fileprivate func handleReconfiguration() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.debounceWorkItem?.cancel()
            let work = DispatchWorkItem { [weak self] in
                self?.onReconfiguration?()
            }
            self.debounceWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
        }
    }

    private func inspectDisplay(id: CGDirectDisplayID, isOnline: Bool, isActive: Bool) -> DisplayInfo {
        let infoDict = skyLight.displayInfoDictionary(for: id) ?? [:]
        let isBuiltin = CGDisplayIsBuiltin(id) != 0
        let isMain = CGDisplayIsMain(id) != 0
        let isVirtual = (infoDict["kCGDisplayIsVirtualDevice"] as? Int ?? 0) != 0
            || (infoDict["kCGDisplayIsVirtualDevice"] as? Bool ?? false)

        let vendorID = (infoDict["DisplayVendorID"] as? NSNumber)?.uint32Value ?? CGDisplayVendorNumber(id)
        let productID = (infoDict["DisplayProductID"] as? NSNumber)?.uint32Value ?? CGDisplayModelNumber(id)
        let serialNumber = (infoDict["DisplaySerialNumber"] as? NSNumber)?.uint32Value ?? CGDisplaySerialNumber(id)

        var uuidString = infoDict["kCGDisplayUUID"] as? String
        if uuidString == nil, let cfUUID = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() {
            uuidString = CFUUIDCreateString(nil, cfUUID) as String?
        }

        let name = resolveDisplayName(from: infoDict, isBuiltin: isBuiltin, displayID: id)
        let rotation = CGDisplayRotation(id)
        let rawMirror = CGDisplayMirrorsDisplay(id)
        let mirrorMasterID: CGDirectDisplayID? = (rawMirror != kCGNullDirectDisplay && rawMirror != id) ? rawMirror : nil

        let currentMode = CGDisplayCopyDisplayMode(id).map { makeModeInfo(from: $0) }
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        let rawModes = (CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode]) ?? []
        let availableModes = rawModes.map { makeModeInfo(from: $0) }

        let identity = DisplayIdentity(
            vendorID: vendorID,
            productID: productID,
            serialNumber: serialNumber,
            uuid: uuidString,
            isBuiltin: isBuiltin
        )

        return DisplayInfo(
            displayID: id,
            name: name,
            identity: identity,
            isActive: isActive,
            isOnline: isOnline,
            isMain: isMain,
            isBuiltin: isBuiltin,
            isVirtual: isVirtual,
            isManuallyDisabled: manuallyDisabledIDs.contains(id),
            rotation: rotation,
            mirrorMasterID: mirrorMasterID,
            currentMode: currentMode,
            availableModes: availableModes
        )
    }

    private func resolveDisplayName(from dict: [String: Any], isBuiltin: Bool, displayID: CGDirectDisplayID) -> String {
        let cacheKey = "com.macdisplay.cachedName.\(displayID)"
        var resolved: String?
        if let localized = dict["DisplayProductName"] as? [String: String] {
            if let preferred = localized["en_US"], !preferred.isEmpty { resolved = preferred }
            else if let preferred = localized["en_GB"], !preferred.isEmpty { resolved = preferred }
            else if let first = localized.values.first(where: { !$0.isEmpty }) { resolved = first }
        }
        if resolved == nil, let plain = dict["DisplayProductName"] as? String, !plain.isEmpty {
            resolved = plain
        }
        if resolved == nil, let screen = NSScreen.screens.first(where: {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == displayID
        }) {
            resolved = screen.localizedName
        }
        if let resolved {
            if UserDefaults.standard.string(forKey: cacheKey) != resolved {
                UserDefaults.standard.set(resolved, forKey: cacheKey)
            }
            return resolved
        }
        if let cached = UserDefaults.standard.string(forKey: cacheKey), !cached.isEmpty {
            return cached
        }
        return isBuiltin ? "Built-in Display" : "External Display \(displayID)"
    }

    private func makeModeInfo(from mode: CGDisplayMode) -> DisplayModeInfo {
        let isHiDPI = mode.pixelWidth > mode.width || mode.pixelHeight > mode.height
        let isNative = (mode.ioFlags & UInt32(kDisplayModeNativeFlag)) != 0
        return DisplayModeInfo(
            logicalWidth: mode.width,
            logicalHeight: mode.height,
            pixelWidth: mode.pixelWidth,
            pixelHeight: mode.pixelHeight,
            refreshRate: mode.refreshRate,
            isHiDPI: isHiDPI,
            isNative: isNative,
            ioDisplayModeID: mode.ioDisplayModeID
        )
    }
}

private func displayReconfigurationCallback(
    _ display: CGDirectDisplayID,
    _ flags: CGDisplayChangeSummaryFlags,
    _ userInfo: UnsafeMutableRawPointer?
) {
    _ = display
    if flags.contains(.beginConfigurationFlag) {
        return
    }
    guard let userInfo else { return }
    let manager = Unmanaged<DisplayManager>.fromOpaque(userInfo).takeUnretainedValue()
    manager.handleReconfiguration()
}
