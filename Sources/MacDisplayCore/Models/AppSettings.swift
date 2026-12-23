import Foundation

public enum ExternalConnectAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case doNothing
    case turnOffBuiltin

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .doNothing: return "Do Nothing"
        case .turnOffBuiltin: return "Turn Off Built-in Display"
        }
    }
}

public struct VirtualDisplayProfile: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var logicalWidth: Int
    public var logicalHeight: Int
    public var refreshRate: Double
    public var isHiDPI: Bool
    public var mirrorTargetStableKey: String?
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        logicalWidth: Int,
        logicalHeight: Int,
        refreshRate: Double = 60.0,
        isHiDPI: Bool = true,
        mirrorTargetStableKey: String? = nil,
        isEnabled: Bool = false
    ) {
        self.id = id
        self.name = name
        self.logicalWidth = logicalWidth
        self.logicalHeight = logicalHeight
        self.refreshRate = refreshRate
        self.isHiDPI = isHiDPI
        self.mirrorTargetStableKey = mirrorTargetStableKey
        self.isEnabled = isEnabled
    }

    public var pixelWidth: Int {
        isHiDPI ? logicalWidth * 2 : logicalWidth
    }

    public var pixelHeight: Int {
        isHiDPI ? logicalHeight * 2 : logicalHeight
    }

    public static func defaultSample() -> VirtualDisplayProfile {
        VirtualDisplayProfile(
            name: "2048 × 1152 HiDPI Virtual",
            logicalWidth: 2048,
            logicalHeight: 1152,
            refreshRate: 120.0,
            isHiDPI: true,
            mirrorTargetStableKey: nil,
            isEnabled: false
        )
    }
}

public struct PreferredDisplayMode: Codable, Hashable, Sendable {
    public var logicalWidth: Int
    public var logicalHeight: Int
    public var isHiDPI: Bool
    public var preferredRefreshRate: Double?

    public init(
        logicalWidth: Int,
        logicalHeight: Int,
        isHiDPI: Bool,
        preferredRefreshRate: Double? = nil
    ) {
        self.logicalWidth = logicalWidth
        self.logicalHeight = logicalHeight
        self.isHiDPI = isHiDPI
        self.preferredRefreshRate = preferredRefreshRate
    }

    public var title: String {
        let base = "\(logicalWidth) × \(logicalHeight) \(isHiDPI ? "HiDPI" : "LoDPI")"
        if let hz = preferredRefreshRate, hz > 0 {
            return "\(base) @ \(Int(hz.rounded())) Hz"
        }
        return base
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public static let defaultsKey = "com.macdisplay.settings.v1"

    public var hotKeys: [String: HotKeyCombo]
    public var externalConnectAction: ExternalConnectAction
    public var autoReenableBuiltinOnDisconnect: Bool
    public var autoApplyPreferredModes: Bool
    public var preferredModes: [String: PreferredDisplayMode]
    public var showHUDOverlay: Bool
    public var showLoDPIModesInMenu: Bool
    public var confirmResolutionChanges: Bool
    public var virtualProfiles: [VirtualDisplayProfile]

    public init(
        hotKeys: [String: HotKeyCombo] = AppSettings.defaultHotKeys,
        externalConnectAction: ExternalConnectAction = .doNothing,
        autoReenableBuiltinOnDisconnect: Bool = true,
        autoApplyPreferredModes: Bool = false,
        preferredModes: [String: PreferredDisplayMode] = [:],
        showHUDOverlay: Bool = true,
        showLoDPIModesInMenu: Bool = false,
        confirmResolutionChanges: Bool = false,
        virtualProfiles: [VirtualDisplayProfile] = [.defaultSample()]
    ) {
        self.hotKeys = hotKeys
        self.externalConnectAction = externalConnectAction
        self.autoReenableBuiltinOnDisconnect = autoReenableBuiltinOnDisconnect
        self.autoApplyPreferredModes = autoApplyPreferredModes
        self.preferredModes = preferredModes
        self.showHUDOverlay = showHUDOverlay
        self.showLoDPIModesInMenu = showLoDPIModesInMenu
        self.confirmResolutionChanges = confirmResolutionChanges
        self.virtualProfiles = virtualProfiles
    }

    public static let defaultHotKeys: [String: HotKeyCombo] = [
        HotKeyAction.toggleBuiltin.storageKey: .defaultToggleBuiltin,
        HotKeyAction.toggleExternal.storageKey: .defaultToggleExternal,
        HotKeyAction.cyclePowerMode.storageKey: .defaultCyclePowerMode,
        HotKeyAction.enableAllDisplays.storageKey: .defaultEnableAllDisplays
    ]

    public func hotKey(for action: HotKeyAction) -> HotKeyCombo? {
        hotKeys[action.storageKey]
    }

    public mutating func setHotKey(_ combo: HotKeyCombo?, for action: HotKeyAction) {
        if let combo {
            hotKeys[action.storageKey] = combo
        } else {
            hotKeys.removeValue(forKey: action.storageKey)
        }
    }

    public mutating func resetHotKeysToDefaults() {
        hotKeys = Self.defaultHotKeys
    }

    public static func load(from userDefaults: UserDefaults = .standard) -> AppSettings {
        guard let data = userDefaults.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return decoded
    }

    public func save(to userDefaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) {
            userDefaults.set(data, forKey: Self.defaultsKey)
        }
    }
}
