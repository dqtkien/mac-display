import CDisplayBridge
import CoreGraphics
import Foundation

public enum VirtualDisplayError: LocalizedError {
    case unsupported
    case creationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unsupported:
            return "Virtual HiDPI displays (CGVirtualDisplay) are not supported on this macOS version."
        case .creationFailed(let message):
            return message
        }
    }
}

public final class VirtualDisplayService {
    private struct ActiveEntry {
        let handle: MDVirtualDisplayHandle
        let mirroredPhysicalID: CGDirectDisplayID?
    }

    private var active: [UUID: ActiveEntry] = [:]
    private let displayManager: DisplayManager

    public init(displayManager: DisplayManager) {
        self.displayManager = displayManager
    }

    public var isSupported: Bool {
        MDVirtualDisplayHandle.isSupported()
    }

    public func isActive(profileID: UUID) -> Bool {
        active[profileID]?.handle.isValid ?? false
    }

    public func displayID(for profileID: UUID) -> CGDirectDisplayID? {
        guard let handle = active[profileID]?.handle, handle.isValid else { return nil }
        return handle.displayID
    }

    public func activeDisplayIDs() -> Set<CGDirectDisplayID> {
        Set(active.values.compactMap { $0.handle.isValid ? $0.handle.displayID : nil })
    }

    @MainActor
    public func activate(
        profile: VirtualDisplayProfile,
        mirrorPhysicalID: CGDirectDisplayID?
    ) async throws -> CGDirectDisplayID {
        guard isSupported else {
            throw VirtualDisplayError.unsupported
        }

        if isActive(profileID: profile.id) {
            deactivate(profileID: profile.id)
        }

        let config = MDVirtualDisplayConfig()
        config.name = profile.name
        config.vendorID = 0x1E6D
        let hash = UInt32(truncatingIfNeeded: abs(profile.id.hashValue))
        config.productID = 0x5B00 | (hash & 0x00FF)
        config.serialNumber = max(1, (hash >> 8) & 0x00FFFFFF)
        config.logicalWidth = UInt32(min(max(640, profile.logicalWidth), 7680))
        config.logicalHeight = UInt32(min(max(480, profile.logicalHeight), 4320))
        config.hiDPI = profile.isHiDPI
        config.refreshRate = min(max(30.0, profile.refreshRate), 240.0)
        config.ppi = 110.0

        let handle: MDVirtualDisplayHandle
        do {
            handle = try MDVirtualDisplayHandle(config: config)
        } catch {
            throw VirtualDisplayError.creationFailed(error.localizedDescription)
        }

        let virtualID = handle.displayID
        // Allow WindowServer to register the virtual display before mirroring onto a physical panel.
        try? await Task.sleep(nanoseconds: 250_000_000)

        var mirroredID: CGDirectDisplayID? = nil
        if let physicalID = mirrorPhysicalID, physicalID != kCGNullDirectDisplay, physicalID != virtualID {
            try displayManager.setMirroring(displayID: physicalID, masterID: virtualID)
            mirroredID = physicalID
        }

        active[profile.id] = ActiveEntry(handle: handle, mirroredPhysicalID: mirroredID)
        return virtualID
    }

    public func deactivate(profileID: UUID) {
        guard let entry = active.removeValue(forKey: profileID) else { return }
        if let physicalID = entry.mirroredPhysicalID {
            try? displayManager.setMirroring(displayID: physicalID, masterID: kCGNullDirectDisplay)
        }
        entry.handle.invalidate()
    }

    public func deactivateAll() {
        for id in Array(active.keys) {
            deactivate(profileID: id)
        }
    }

    deinit {
        deactivateAll()
    }
}
