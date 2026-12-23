import XCTest
@testable import MacDisplayCore

final class DisplayModeCatalogTests: XCTestCase {
    private let sampleModes: [DisplayModeInfo] = [
        DisplayModeInfo(logicalWidth: 2048, logicalHeight: 1152, pixelWidth: 4096, pixelHeight: 2304, refreshRate: 60.0, isHiDPI: true, ioDisplayModeID: 1),
        DisplayModeInfo(logicalWidth: 2048, logicalHeight: 1152, pixelWidth: 4096, pixelHeight: 2304, refreshRate: 120.0, isHiDPI: true, ioDisplayModeID: 2),
        DisplayModeInfo(logicalWidth: 2560, logicalHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 144.0, isHiDPI: false, isNative: true, ioDisplayModeID: 3),
        DisplayModeInfo(logicalWidth: 1920, logicalHeight: 1080, pixelWidth: 3840, pixelHeight: 2160, refreshRate: 60.0, isHiDPI: true, ioDisplayModeID: 4)
    ]

    func testGroupedModesHiDPIOnlySortsRefreshRateDescending() {
        let groups = DisplayModeCatalog.groupedModes(sampleModes, includeLoDPI: false)
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(groups[0].logicalWidth, 2048)
        XCTAssertEqual(groups[0].logicalHeight, 1152)
        XCTAssertEqual(groups[0].primaryMode?.refreshRate, 120.0)
        XCTAssertEqual(groups[0].modes.map(\.refreshRate), [120.0, 60.0])
        XCTAssertEqual(groups[1].logicalWidth, 1920)
    }

    func testGroupedModesIncludeLoDPI() {
        let groups = DisplayModeCatalog.groupedModes(sampleModes, includeLoDPI: true)
        XCTAssertEqual(groups.count, 3)
        XCTAssertEqual(groups[0].logicalWidth, 2560)
        XCTAssertFalse(groups[0].isHiDPI)
    }

    func testBestModeMatchesPreferred() {
        let pref120 = PreferredDisplayMode(logicalWidth: 2048, logicalHeight: 1152, isHiDPI: true, preferredRefreshRate: 120.0)
        XCTAssertEqual(DisplayModeCatalog.bestMode(in: sampleModes, matching: pref120)?.ioDisplayModeID, 2)

        let prefHighest = PreferredDisplayMode(logicalWidth: 2048, logicalHeight: 1152, isHiDPI: true, preferredRefreshRate: nil)
        XCTAssertEqual(DisplayModeCatalog.bestMode(in: sampleModes, matching: prefHighest)?.refreshRate, 120.0)
    }

    func testHasCustomResolution() {
        let target = CustomResolution(logicalWidth: 2048, logicalHeight: 1152, isHiDPI: true)
        XCTAssertTrue(DisplayModeCatalog.hasCustomResolution(target, in: sampleModes))

        let missing = CustomResolution(logicalWidth: 1792, logicalHeight: 1008, isHiDPI: true)
        XCTAssertFalse(DisplayModeCatalog.hasCustomResolution(missing, in: sampleModes))
    }

    func testDeduplicatesNearIdenticalRefreshRatesPreferringNative() {
        let dupModes: [DisplayModeInfo] = [
            DisplayModeInfo(logicalWidth: 2560, logicalHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 60.0, isHiDPI: false, isNative: false, ioDisplayModeID: 1),
            DisplayModeInfo(logicalWidth: 2560, logicalHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 60.01, isHiDPI: false, isNative: true, ioDisplayModeID: 5),
            DisplayModeInfo(logicalWidth: 2560, logicalHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 120.0, isHiDPI: false, isNative: false, ioDisplayModeID: 2),
            DisplayModeInfo(logicalWidth: 2560, logicalHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 120.0, isHiDPI: false, isNative: false, ioDisplayModeID: 4)
        ]
        let groups = DisplayModeCatalog.groupedModes(dupModes, includeLoDPI: true)
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].modes.count, 2)
        XCTAssertEqual(groups[0].modes[0].ioDisplayModeID, 2) // lowest ID wins tie at 120Hz
        XCTAssertTrue(groups[0].modes[1].isNative)          // native wins tie at 60Hz
        XCTAssertEqual(groups[0].modes[1].ioDisplayModeID, 5)
    }
}
