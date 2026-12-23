import Foundation

public struct CustomResolution: Codable, Identifiable, Hashable, Sendable {
    public let logicalWidth: Int
    public let logicalHeight: Int
    public let isHiDPI: Bool

    public init(logicalWidth: Int, logicalHeight: Int, isHiDPI: Bool = true) {
        self.logicalWidth = logicalWidth
        self.logicalHeight = logicalHeight
        self.isHiDPI = isHiDPI
    }

    public var id: String {
        "\(logicalWidth)x\(logicalHeight)-\(isHiDPI ? "hidpi" : "lodpi")"
    }

    public var pixelWidth: Int {
        isHiDPI ? logicalWidth * 2 : logicalWidth
    }

    public var pixelHeight: Int {
        isHiDPI ? logicalHeight * 2 : logicalHeight
    }

    public var displayTitle: String {
        "\(logicalWidth) × \(logicalHeight)"
    }

    public var backingTitle: String {
        "\(pixelWidth) × \(pixelHeight)"
    }

    public var fullLabel: String {
        isHiDPI ? "\(displayTitle) HiDPI (\(backingTitle))" : "\(displayTitle) LoDPI"
    }

    public var isValid: Bool {
        logicalWidth >= 320 && logicalHeight >= 200 && logicalWidth <= 7680 && logicalHeight <= 4320
    }
}

public struct ResolutionPreset: Identifiable, Hashable, Sendable {
    public let aspectGroup: String
    public let resolution: CustomResolution
    public let note: String?
    public let isRecommended: Bool

    public var id: String { resolution.id }

    public init(
        aspectGroup: String,
        width: Int,
        height: Int,
        isHiDPI: Bool = true,
        note: String? = nil,
        isRecommended: Bool = false
    ) {
        self.aspectGroup = aspectGroup
        self.resolution = CustomResolution(logicalWidth: width, logicalHeight: height, isHiDPI: isHiDPI)
        self.note = note
        self.isRecommended = isRecommended
    }

    public static let allPresets: [ResolutionPreset] = [
        // 16:9
        ResolutionPreset(aspectGroup: "16:9", width: 2048, height: 1152, note: "Ideal for 27\" 1440p", isRecommended: true),
        ResolutionPreset(aspectGroup: "16:9", width: 1920, height: 1080, note: "Balanced crisp"),
        ResolutionPreset(aspectGroup: "16:9", width: 1792, height: 1008),
        ResolutionPreset(aspectGroup: "16:9", width: 1600, height: 900),
        ResolutionPreset(aspectGroup: "16:9", width: 2304, height: 1296),
        ResolutionPreset(aspectGroup: "16:9", width: 2560, height: 1440, note: "5K backing"),
        // 16:10
        ResolutionPreset(aspectGroup: "16:10", width: 1920, height: 1200),
        ResolutionPreset(aspectGroup: "16:10", width: 1680, height: 1050),
        ResolutionPreset(aspectGroup: "16:10", width: 2048, height: 1280),
        // 21:9
        ResolutionPreset(aspectGroup: "21:9", width: 2560, height: 1080),
        ResolutionPreset(aspectGroup: "21:9", width: 3008, height: 1260),
        ResolutionPreset(aspectGroup: "21:9", width: 3440, height: 1440)
    ]

    public static var aspectGroups: [String] {
        ["16:9", "16:10", "21:9"]
    }

    public static func presets(for group: String) -> [ResolutionPreset] {
        allPresets.filter { $0.aspectGroup == group }
    }
}

public enum AspectRatioHelper {
    /// Calculates a matching height for a given width using the provided aspect ratio, rounded to the nearest even integer.
    public static func matchingHeight(forWidth width: Int, aspectRatio: Double) -> Int {
        guard width > 0, aspectRatio > 0.1 else { return 0 }
        let raw = Double(width) / aspectRatio
        return max(2, Int((raw / 2.0).rounded()) * 2)
    }

    /// Calculates a matching width for a given height using the provided aspect ratio, rounded to the nearest even integer.
    public static func matchingWidth(forHeight height: Int, aspectRatio: Double) -> Int {
        guard height > 0, aspectRatio > 0.1 else { return 0 }
        let raw = Double(height) * aspectRatio
        return max(2, Int((raw / 2.0).rounded()) * 2)
    }
}
