import Foundation

public enum DisplayOverrideError: LocalizedError {
    case adminCommandFailed(String)
    case userCancelled

    public var errorDescription: String? {
        switch self {
        case .adminCommandFailed(let message):
            return message
        case .userCancelled:
            return "Administrator authorization was cancelled."
        }
    }
}

public final class DisplayOverrideService: @unchecked Sendable {
    public let overridesBaseURL: URL

    public init(overridesBaseURL: URL = URL(fileURLWithPath: "/Library/Displays/Contents/Resources/Overrides", isDirectory: true)) {
        self.overridesBaseURL = overridesBaseURL
    }

    public func overrideFileURL(vendorID: UInt32, productID: UInt32) throws -> URL {
        let relative = try DisplayOverridePlist.overrideRelativePath(vendorID: vendorID, productID: productID)
        return overridesBaseURL.appendingPathComponent(relative)
    }

    public func hasInstalledOverride(vendorID: UInt32, productID: UInt32) -> Bool {
        guard let url = try? overrideFileURL(vendorID: vendorID, productID: productID) else {
            return false
        }
        return FileManager.default.fileExists(atPath: url.path)
    }

    public func readInstalledResolutions(vendorID: UInt32, productID: UInt32) -> [CustomResolution] {
        guard let url = try? overrideFileURL(vendorID: vendorID, productID: productID),
              let data = try? Data(contentsOf: url),
              let resolutions = try? DisplayOverridePlist.parseResolutions(from: data) else {
            return []
        }
        return resolutions
    }

    /// Writes override directly without elevation (used for writable directories and unit tests).
    public func writeOverrideDirectly(
        vendorID: UInt32,
        productID: UInt32,
        productName: String,
        resolutions: [CustomResolution]
    ) throws -> URL {
        let destination = try overrideFileURL(vendorID: vendorID, productID: productID)
        let existing = try? Data(contentsOf: destination)
        let plistData = try DisplayOverridePlist.buildPlistData(
            vendorID: vendorID,
            productID: productID,
            productName: productName,
            resolutions: resolutions,
            existingData: existing
        )
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try plistData.write(to: destination, options: .atomic)
        return destination
    }

    /// Removes override directly without elevation (used for writable directories and unit tests).
    public func removeOverrideDirectly(vendorID: UInt32, productID: UInt32) throws {
        let destination = try overrideFileURL(vendorID: vendorID, productID: productID)
        let fm = FileManager.default
        if fm.fileExists(atPath: destination.path) {
            try fm.removeItem(at: destination)
        }
        let vendorDir = destination.deletingLastPathComponent()
        if let contents = try? fm.contentsOfDirectory(atPath: vendorDir.path), contents.isEmpty {
            try? fm.removeItem(at: vendorDir)
        }
    }

    /// Installs or updates a display override plist under `/Library/Displays/Contents/Resources/Overrides/` using a native macOS admin prompt.
    public func installOverride(
        vendorID: UInt32,
        productID: UInt32,
        productName: String,
        resolutions: [CustomResolution]
    ) throws {
        let destination = try overrideFileURL(vendorID: vendorID, productID: productID)
        let existing = try? Data(contentsOf: destination)
        let plistData = try DisplayOverridePlist.buildPlistData(
            vendorID: vendorID,
            productID: productID,
            productName: productName,
            resolutions: resolutions,
            existingData: existing
        )

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("macdisplay-override-\(UUID().uuidString).plist")
        try plistData.write(to: tempURL, options: .atomic)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let dirPath = destination.deletingLastPathComponent().path
        let filePath = destination.path
        let command = "mkdir -p \(shellQuoted(dirPath)) && cp \(shellQuoted(tempURL.path)) \(shellQuoted(filePath)) && chown root:wheel \(shellQuoted(filePath)) && chmod 644 \(shellQuoted(filePath))"
        try runWithAdminPrivileges(shellCommand: command)
    }

    /// Removes an installed display override plist using a native macOS admin prompt.
    public func removeOverride(vendorID: UInt32, productID: UInt32) throws {
        let destination = try overrideFileURL(vendorID: vendorID, productID: productID)
        let dirPath = destination.deletingLastPathComponent().path
        let filePath = destination.path
        let command = "rm -f \(shellQuoted(filePath)) && rmdir \(shellQuoted(dirPath)) 2>/dev/null || true"
        try runWithAdminPrivileges(shellCommand: command)
    }

    private func shellQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func appleScriptStringLiteral(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    private func runWithAdminPrivileges(shellCommand: String) throws {
        let script = "do shell script \(appleScriptStringLiteral(shellCommand)) with administrator privileges"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]

        let stderrPipe = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = stderrPipe

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            let errMessage = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Unknown error"
            if errMessage.contains("-128") || errMessage.localizedCaseInsensitiveContains("cancel") {
                throw DisplayOverrideError.userCancelled
            }
            throw DisplayOverrideError.adminCommandFailed(errMessage.isEmpty ? "Administrator command failed." : errMessage)
        }
    }
}
