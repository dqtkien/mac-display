import Foundation
import XCTest
@testable import MacDisplayCore

final class ScaleResolutionEncoderTests: XCTestCase {
    func testEncode2048x1152HiDPI() {
        let resolution = CustomResolution(logicalWidth: 2048, logicalHeight: 1152, isHiDPI: true)
        let encoded = ScaleResolutionEncoder.encode(resolution)
        let expected: [UInt8] = [
            0x00, 0x00, 0x10, 0x00, // 4096
            0x00, 0x00, 0x09, 0x00, // 2304
            0x00, 0x00, 0x00, 0x01  // HiDPI flag
        ]
        XCTAssertEqual(Array(encoded), expected)
        XCTAssertEqual(ScaleResolutionEncoder.hexPreview(resolution), "00001000 00000900 00000001")
    }

    func testEncode2560x1440LoDPI() {
        let resolution = CustomResolution(logicalWidth: 2560, logicalHeight: 1440, isHiDPI: false)
        let encoded = ScaleResolutionEncoder.encode(resolution)
        let expected: [UInt8] = [
            0x00, 0x00, 0x0a, 0x00, // 2560
            0x00, 0x00, 0x05, 0xa0, // 1440
            0x00, 0x00, 0x00, 0x00  // LoDPI flag
        ]
        XCTAssertEqual(Array(encoded), expected)
    }

    func testDecode12ByteAnd8ByteEntries() {
        let hiDPI = CustomResolution(logicalWidth: 2048, logicalHeight: 1152, isHiDPI: true)
        XCTAssertEqual(ScaleResolutionEncoder.decode(ScaleResolutionEncoder.encode(hiDPI)), hiDPI)

        let loDPI = CustomResolution(logicalWidth: 2560, logicalHeight: 1440, isHiDPI: false)
        XCTAssertEqual(ScaleResolutionEncoder.decode(ScaleResolutionEncoder.encode(loDPI)), loDPI)

        // 8-byte Retina entry (Apple built-in override style: 2560x1600 -> 1280x800 HiDPI)
        let eightByte = Data([0x00, 0x00, 0x0a, 0x00, 0x00, 0x00, 0x06, 0x40])
        XCTAssertEqual(
            ScaleResolutionEncoder.decode(eightByte),
            CustomResolution(logicalWidth: 1280, logicalHeight: 800, isHiDPI: true)
        )

        XCTAssertNil(ScaleResolutionEncoder.decode(Data([0x01, 0x02])))
    }

    func testOverrideRelativePathMatchesAppleHexFormat() throws {
        let path = try DisplayOverridePlist.overrideRelativePath(vendorID: 4268, productID: 16858)
        XCTAssertEqual(path, "DisplayVendorID-10ac/DisplayProductID-41da")

        let builtinPath = try DisplayOverridePlist.overrideRelativePath(vendorID: 1552, productID: 41039)
        XCTAssertEqual(builtinPath, "DisplayVendorID-610/DisplayProductID-a04f")
    }

    func testBuildMergeDeduplicateAndRoundTripWithTempDirectory() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("macdisplay-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let service = DisplayOverrideService(overridesBaseURL: tempRoot)
        let r1 = CustomResolution(logicalWidth: 2048, logicalHeight: 1152, isHiDPI: true)
        let r2 = CustomResolution(logicalWidth: 1920, logicalHeight: 1080, isHiDPI: true)

        // Seed existing plist with an unknown key to ensure merge preserves it.
        let initialPlist: [String: Any] = [
            "DisplayVendorID": 4268,
            "DisplayProductID": 16858,
            "CustomVendorKey": "preserve-me"
        ]
        let existingData = try PropertyListSerialization.data(fromPropertyList: initialPlist, format: .xml, options: 0)
        let mergedData = try DisplayOverridePlist.buildPlistData(
            vendorID: 4268,
            productID: 16858,
            productName: "DELL S2721DGF",
            resolutions: [r1, r2, r1], // duplicate r1 should be deduplicated
            existingData: existingData
        )
        let parsedDict = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: mergedData, options: [], format: nil) as? [String: Any]
        )
        XCTAssertEqual(parsedDict["CustomVendorKey"] as? String, "preserve-me")
        XCTAssertEqual(parsedDict["DisplayProductName"] as? String, "DELL S2721DGF")
        XCTAssertEqual(try DisplayOverridePlist.parseResolutions(from: mergedData), [r1, r2])

        // Write and remove via service using writable temp directory.
        let fileURL = try service.writeOverrideDirectly(
            vendorID: 4268,
            productID: 16858,
            productName: "DELL S2721DGF",
            resolutions: [r1, r2]
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))
        XCTAssertTrue(service.hasInstalledOverride(vendorID: 4268, productID: 16858))
        XCTAssertEqual(service.readInstalledResolutions(vendorID: 4268, productID: 16858), [r1, r2])

        try service.removeOverrideDirectly(vendorID: 4268, productID: 16858)
        XCTAssertFalse(service.hasInstalledOverride(vendorID: 4268, productID: 16858))
    }

    func testAspectRatioHelperRoundsToEven() {
        XCTAssertEqual(AspectRatioHelper.matchingHeight(forWidth: 2048, aspectRatio: 16.0 / 9.0), 1152)
        XCTAssertEqual(AspectRatioHelper.matchingHeight(forWidth: 1920, aspectRatio: 16.0 / 10.0), 1200)
    }

    func testValidateSafePathRejectsControlCharacters() {
        XCTAssertNoThrow(try DisplayOverrideService.validateSafePath("/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-10ac/DisplayProductID-41da"))
        XCTAssertThrowsError(try DisplayOverrideService.validateSafePath(""))
        XCTAssertThrowsError(try DisplayOverrideService.validateSafePath("/tmp/bad\npath"))
        XCTAssertThrowsError(try DisplayOverrideService.validateSafePath("/tmp/bad\rpath"))
        XCTAssertThrowsError(try DisplayOverrideService.validateSafePath("/tmp/bad\0path"))
    }

    func testSha256HexMatchesKnownDigest() {
        let digest = DisplayOverrideService.sha256Hex(of: Data("abc".utf8))
        XCTAssertEqual(digest, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }
}
