import Foundation

public enum ScaleResolutionEncoder {
    /// Encodes a resolution into macOS Apple Silicon's 12-byte big-endian `scale-resolutions` format:
    /// bytes 0..3: pixelWidth (UInt32 BE)
    /// bytes 4..7: pixelHeight (UInt32 BE)
    /// bytes 8..11: flags (0x00000001 = HiDPI, 0x00000000 = LoDPI)
    public static func encode(_ resolution: CustomResolution) -> Data {
        var data = Data(capacity: 12)
        var widthBE = UInt32(max(0, resolution.pixelWidth)).bigEndian
        var heightBE = UInt32(max(0, resolution.pixelHeight)).bigEndian
        var flagsBE = UInt32(resolution.isHiDPI ? 0x00000001 : 0x00000000).bigEndian
        withUnsafeBytes(of: &widthBE) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: &heightBE) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: &flagsBE) { data.append(contentsOf: $0) }
        return data
    }

    /// Decodes a 12-byte or 8-byte `scale-resolutions` entry back into a `CustomResolution`.
    public static func decode(_ data: Data) -> CustomResolution? {
        guard data.count == 12 || data.count == 8 else { return nil }
        let bytes = [UInt8](data)
        let pixelWidth = Int(readUInt32BE(bytes, offset: 0))
        let pixelHeight = Int(readUInt32BE(bytes, offset: 4))
        guard pixelWidth > 0, pixelHeight > 0 else { return nil }

        if data.count == 12 {
            let flags = readUInt32BE(bytes, offset: 8)
            let isHiDPI = (flags & 0x1) != 0
            if isHiDPI {
                return CustomResolution(logicalWidth: pixelWidth / 2, logicalHeight: pixelHeight / 2, isHiDPI: true)
            } else {
                return CustomResolution(logicalWidth: pixelWidth, logicalHeight: pixelHeight, isHiDPI: false)
            }
        } else {
            // 8-byte format used in Apple's Retina built-in overrides encodes HiDPI backing dimensions.
            return CustomResolution(logicalWidth: pixelWidth / 2, logicalHeight: pixelHeight / 2, isHiDPI: true)
        }
    }

    public static func hexPreview(_ resolution: CustomResolution) -> String {
        let data = encode(resolution)
        return stride(from: 0, to: data.count, by: 4).map { start in
            let end = min(start + 4, data.count)
            return data[start..<end].map { String(format: "%02x", $0) }.joined()
        }.joined(separator: " ")
    }

    private static func readUInt32BE(_ bytes: [UInt8], offset: Int) -> UInt32 {
        (UInt32(bytes[offset]) << 24)
            | (UInt32(bytes[offset + 1]) << 16)
            | (UInt32(bytes[offset + 2]) << 8)
            | UInt32(bytes[offset + 3])
    }
}

public enum DisplayOverridePlistError: LocalizedError {
    case invalidHexIdentifier(String)
    case invalidPropertyListFormat
    case serializationFailed(Error)

    public var errorDescription: String? {
        switch self {
        case .invalidHexIdentifier(let value):
            return "Invalid display hex identifier: \(value)"
        case .invalidPropertyListFormat:
            return "The display override plist is not a valid dictionary."
        case .serializationFailed(let error):
            return "Failed to serialize display override plist: \(error.localizedDescription)"
        }
    }
}

public enum DisplayOverridePlist {
    public static func hexComponent(for id: UInt32) -> String {
        String(id, radix: 16, uppercase: false)
    }

    public static func isValidHex(_ value: String) -> Bool {
        guard !value.isEmpty else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 0x30 && scalar.value <= 0x39) // 0-9
                || (scalar.value >= 0x61 && scalar.value <= 0x66) // a-f
        }
    }

    public static func overrideRelativePath(vendorID: UInt32, productID: UInt32) throws -> String {
        let vHex = hexComponent(for: vendorID)
        let pHex = hexComponent(for: productID)
        guard isValidHex(vHex) else { throw DisplayOverridePlistError.invalidHexIdentifier(vHex) }
        guard isValidHex(pHex) else { throw DisplayOverridePlistError.invalidHexIdentifier(pHex) }
        return "DisplayVendorID-\(vHex)/DisplayProductID-\(pHex)"
    }

    public static func buildPlistData(
        vendorID: UInt32,
        productID: UInt32,
        productName: String,
        resolutions: [CustomResolution],
        existingData: Data? = nil
    ) throws -> Data {
        var root: [String: Any] = [:]
        if let existingData, !existingData.isEmpty {
            let parsed = try PropertyListSerialization.propertyList(from: existingData, options: [], format: nil)
            guard let dict = parsed as? [String: Any] else {
                throw DisplayOverridePlistError.invalidPropertyListFormat
            }
            root = dict
        }

        root["DisplayVendorID"] = Int(vendorID)
        root["DisplayProductID"] = Int(productID)
        if !productName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            root["DisplayProductName"] = productName
        }

        // Deduplicate by (pixelWidth, pixelHeight, isHiDPI) while preserving order.
        var seen = Set<String>()
        var encodedEntries: [Data] = []
        for resolution in resolutions where resolution.isValid {
            let key = "\(resolution.pixelWidth)x\(resolution.pixelHeight)_\(resolution.isHiDPI ? 1 : 0)"
            if seen.insert(key).inserted {
                encodedEntries.append(ScaleResolutionEncoder.encode(resolution))
            }
        }
        root["scale-resolutions"] = encodedEntries

        do {
            return try PropertyListSerialization.data(fromPropertyList: root, format: .xml, options: 0)
        } catch {
            throw DisplayOverridePlistError.serializationFailed(error)
        }
    }

    public static func parseResolutions(from data: Data) throws -> [CustomResolution] {
        let parsed = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        guard let dict = parsed as? [String: Any] else {
            throw DisplayOverridePlistError.invalidPropertyListFormat
        }
        guard let entries = dict["scale-resolutions"] as? [Data] else {
            return []
        }
        var seen = Set<String>()
        var result: [CustomResolution] = []
        for entry in entries {
            if let resolution = ScaleResolutionEncoder.decode(entry), seen.insert(resolution.id).inserted {
                result.append(resolution)
            }
        }
        return result
    }
}
