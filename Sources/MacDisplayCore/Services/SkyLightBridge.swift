import CoreGraphics
import Foundation

public final class SkyLightBridge: @unchecked Sendable {
    public static let shared = SkyLightBridge()

    private typealias ConfigureDisplayEnabledFn = @convention(c) (CGDisplayConfigRef?, CGDirectDisplayID, Bool) -> CGError
    private typealias GetDisplayListFn = @convention(c) (UInt32, UnsafeMutablePointer<CGDirectDisplayID>?, UnsafeMutablePointer<UInt32>?) -> CGError
    private typealias CopyDisplayInfoDictFn = @convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?

    private let handle: UnsafeMutableRawPointer?
    private let configureEnabledFn: ConfigureDisplayEnabledFn?
    private let getDisplayListFn: GetDisplayListFn?
    private let copyDisplayInfoFn: CopyDisplayInfoDictFn?

    public init() {
        let dlHandle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
        self.handle = dlHandle

        if let dlHandle {
            if let sym = dlsym(dlHandle, "SLSConfigureDisplayEnabled") ?? dlsym(dlHandle, "CGSConfigureDisplayEnabled") {
                self.configureEnabledFn = unsafeBitCast(sym, to: ConfigureDisplayEnabledFn.self)
            } else {
                self.configureEnabledFn = nil
            }

            if let sym = dlsym(dlHandle, "CGSGetDisplayList") ?? dlsym(dlHandle, "SLSGetDisplayList") {
                self.getDisplayListFn = unsafeBitCast(sym, to: GetDisplayListFn.self)
            } else {
                self.getDisplayListFn = nil
            }

            if let sym = dlsym(dlHandle, "SLSCopyDisplayInfoDictionary") {
                self.copyDisplayInfoFn = unsafeBitCast(sym, to: CopyDisplayInfoDictFn.self)
            } else {
                self.copyDisplayInfoFn = nil
            }
        } else {
            self.configureEnabledFn = nil
            self.getDisplayListFn = nil
            self.copyDisplayInfoFn = nil
        }
    }

    public var isPowerControlSupported: Bool {
        configureEnabledFn != nil
    }

    public func allDisplayIDs(maxDisplays: UInt32 = 32) -> [CGDirectDisplayID] {
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(maxDisplays))
        var count: UInt32 = 0

        if let getDisplayListFn {
            let err = getDisplayListFn(maxDisplays, &ids, &count)
            if err == .success, count > 0 {
                return Array(ids.prefix(Int(count)))
            }
        }

        let onlineErr = CGGetOnlineDisplayList(maxDisplays, &ids, &count)
        if onlineErr == .success, count > 0 {
            return Array(ids.prefix(Int(count)))
        }
        return []
    }

    public func configureDisplayEnabled(
        config: CGDisplayConfigRef?,
        displayID: CGDirectDisplayID,
        enabled: Bool
    ) -> CGError {
        guard let configureEnabledFn else {
            return .failure
        }
        return configureEnabledFn(config, displayID, enabled)
    }

    public func displayInfoDictionary(for displayID: CGDirectDisplayID) -> [String: Any]? {
        guard let copyDisplayInfoFn, let unmanaged = copyDisplayInfoFn(displayID) else {
            return nil
        }
        return unmanaged.takeRetainedValue() as? [String: Any]
    }
}
