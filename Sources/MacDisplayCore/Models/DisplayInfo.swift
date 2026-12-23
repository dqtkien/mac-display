import CoreGraphics
import Foundation

public struct DisplayIdentity: Codable, Hashable, Sendable {
    public let vendorID: UInt32
    public let productID: UInt32
    public let serialNumber: UInt32
    public let uuid: String?
    public let isBuiltin: Bool

    public init(
        vendorID: UInt32,
        productID: UInt32,
        serialNumber: UInt32,
        uuid: String?,
        isBuiltin: Bool
    ) {
        self.vendorID = vendorID
        self.productID = productID
        self.serialNumber = serialNumber
        self.uuid = uuid
        self.isBuiltin = isBuiltin
    }

    /// Lowercase hexadecimal vendor ID with no leading zeros (matches macOS display override paths).
    public var vendorHex: String {
        String(vendorID, radix: 16, uppercase: false)
    }

    /// Lowercase hexadecimal product ID with no leading zeros (matches macOS display override paths).
    public var productHex: String {
        String(productID, radix: 16, uppercase: false)
    }

    /// Stable identifier used to persist per-display preferences and shortcuts.
    public var stableKey: String {
        if let uuid, !uuid.isEmpty {
            return uuid
        }
        if isBuiltin {
            return "builtin-\(vendorHex)-\(productHex)"
        }
        return "\(vendorHex)-\(productHex)-\(serialNumber)"
    }
}

public struct DisplayModeInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let logicalWidth: Int
    public let logicalHeight: Int
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let refreshRate: Double
    public let isHiDPI: Bool
    public let isNative: Bool
    public let ioDisplayModeID: Int32

    public init(
        id: String? = nil,
        logicalWidth: Int,
        logicalHeight: Int,
        pixelWidth: Int,
        pixelHeight: Int,
        refreshRate: Double,
        isHiDPI: Bool,
        isNative: Bool = false,
        ioDisplayModeID: Int32 = 0
    ) {
        self.logicalWidth = logicalWidth
        self.logicalHeight = logicalHeight
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.refreshRate = refreshRate
        self.isHiDPI = isHiDPI
        self.isNative = isNative
        self.ioDisplayModeID = ioDisplayModeID
        self.id = id ?? "\(logicalWidth)x\(logicalHeight)_\(pixelWidth)x\(pixelHeight)_\(Int((refreshRate * 100).rounded()))_\(ioDisplayModeID)"
    }

    public var displayTitle: String {
        "\(logicalWidth) × \(logicalHeight)"
    }

    public var backingTitle: String {
        "\(pixelWidth) × \(pixelHeight)"
    }

    public var scaleFactor: Double {
        guard logicalWidth > 0 else { return 1.0 }
        return Double(pixelWidth) / Double(logicalWidth)
    }

    public var refreshRateTitle: String {
        guard refreshRate > 0 else { return "" }
        if abs(refreshRate - refreshRate.rounded()) < 0.05 {
            return "\(Int(refreshRate.rounded())) Hz"
        }
        return String(format: "%.2f Hz", refreshRate)
    }

    public var aspectRatio: Double {
        guard logicalHeight > 0 else { return 16.0 / 9.0 }
        return Double(logicalWidth) / Double(logicalHeight)
    }
}

public struct DisplayResolutionGroup: Identifiable, Hashable, Sendable {
    public let id: String
    public let logicalWidth: Int
    public let logicalHeight: Int
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let isHiDPI: Bool
    public let isNative: Bool
    public let modes: [DisplayModeInfo]

    public init(
        logicalWidth: Int,
        logicalHeight: Int,
        pixelWidth: Int,
        pixelHeight: Int,
        isHiDPI: Bool,
        isNative: Bool,
        modes: [DisplayModeInfo]
    ) {
        self.logicalWidth = logicalWidth
        self.logicalHeight = logicalHeight
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.isHiDPI = isHiDPI
        self.isNative = isNative
        self.modes = modes
        self.id = "\(logicalWidth)x\(logicalHeight)_\(pixelWidth)x\(pixelHeight)_\(isHiDPI ? "hidpi" : "lodpi")"
    }

    public var primaryMode: DisplayModeInfo? {
        modes.first
    }

    public var displayTitle: String {
        "\(logicalWidth) × \(logicalHeight)"
    }

    public var backingTitle: String {
        "\(pixelWidth) × \(pixelHeight)"
    }
}

public struct DisplayInfo: Identifiable, Hashable, Sendable {
    public let displayID: CGDirectDisplayID
    public let name: String
    public let identity: DisplayIdentity
    public let isActive: Bool
    public let isOnline: Bool
    public let isMain: Bool
    public let isBuiltin: Bool
    public let isVirtual: Bool
    public let isManuallyDisabled: Bool
    public let rotation: Double
    public let mirrorMasterID: CGDirectDisplayID?
    public let currentMode: DisplayModeInfo?
    public let availableModes: [DisplayModeInfo]

    public var id: CGDirectDisplayID { displayID }

    public var isEnabled: Bool {
        isActive && !isManuallyDisabled
    }

    public var isMirrored: Bool {
        guard let mirrorMasterID else { return false }
        return mirrorMasterID != kCGNullDirectDisplay && mirrorMasterID != displayID
    }

    public var nativeAspectRatio: Double {
        if let native = availableModes.first(where: { $0.isNative }), native.logicalHeight > 0 {
            return Double(native.logicalWidth) / Double(native.logicalHeight)
        }
        if let current = currentMode, current.logicalHeight > 0 {
            return Double(current.logicalWidth) / Double(current.logicalHeight)
        }
        return 16.0 / 9.0
    }

    public init(
        displayID: CGDirectDisplayID,
        name: String,
        identity: DisplayIdentity,
        isActive: Bool,
        isOnline: Bool,
        isMain: Bool,
        isBuiltin: Bool,
        isVirtual: Bool,
        isManuallyDisabled: Bool,
        rotation: Double,
        mirrorMasterID: CGDirectDisplayID?,
        currentMode: DisplayModeInfo?,
        availableModes: [DisplayModeInfo]
    ) {
        self.displayID = displayID
        self.name = name
        self.identity = identity
        self.isActive = isActive
        self.isOnline = isOnline
        self.isMain = isMain
        self.isBuiltin = isBuiltin
        self.isVirtual = isVirtual
        self.isManuallyDisabled = isManuallyDisabled
        self.rotation = rotation
        self.mirrorMasterID = mirrorMasterID
        self.currentMode = currentMode
        self.availableModes = availableModes
    }
}

public enum DisplayPowerMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case allOn
    case externalOnly
    case builtinOnly

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .allOn: return "All On"
        case .externalOnly: return "External Only"
        case .builtinOnly: return "Built-in Only"
        }
    }

    public var systemImage: String {
        switch self {
        case .allOn: return "display.2"
        case .externalOnly: return "display"
        case .builtinOnly: return "laptopcomputer"
        }
    }
}
