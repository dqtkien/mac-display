import Foundation

public enum DisplayModeCatalog {
    /// Groups display modes by (logicalWidth, logicalHeight, pixelWidth, pixelHeight, isHiDPI).
    /// Groups are sorted descending by logical width, then height, with HiDPI preferred over LoDPI on ties.
    /// Modes inside each group are sorted descending by refresh rate.
    public static func groupedModes(
        _ modes: [DisplayModeInfo],
        includeLoDPI: Bool
    ) -> [DisplayResolutionGroup] {
        let filtered = includeLoDPI ? modes : modes.filter(\.isHiDPI)
        let source = filtered.isEmpty ? modes : filtered

        struct GroupKey: Hashable {
            let logicalWidth: Int
            let logicalHeight: Int
            let pixelWidth: Int
            let pixelHeight: Int
            let isHiDPI: Bool
        }

        var buckets: [GroupKey: [DisplayModeInfo]] = [:]
        for mode in source {
            let key = GroupKey(
                logicalWidth: mode.logicalWidth,
                logicalHeight: mode.logicalHeight,
                pixelWidth: mode.pixelWidth,
                pixelHeight: mode.pixelHeight,
                isHiDPI: mode.isHiDPI
            )
            buckets[key, default: []].append(mode)
        }

        let groups = buckets.map { key, groupModes in
            // Sort highest refresh rate first, preferring native flag then lowest mode ID.
            let sorted = groupModes.sorted { lhs, rhs in
                if abs(lhs.refreshRate - rhs.refreshRate) > 0.05 {
                    return lhs.refreshRate > rhs.refreshRate
                }
                if lhs.isNative != rhs.isNative {
                    return lhs.isNative
                }
                return lhs.ioDisplayModeID < rhs.ioDisplayModeID
            }
            // Deduplicate near-identical refresh rates (e.g. duplicate 8bpc/10bpc/12bpc modes).
            var deduped: [DisplayModeInfo] = []
            deduped.reserveCapacity(sorted.count)
            for mode in sorted {
                if let last = deduped.last, abs(last.refreshRate - mode.refreshRate) <= 0.05 {
                    continue
                }
                deduped.append(mode)
            }
            return DisplayResolutionGroup(
                logicalWidth: key.logicalWidth,
                logicalHeight: key.logicalHeight,
                pixelWidth: key.pixelWidth,
                pixelHeight: key.pixelHeight,
                isHiDPI: key.isHiDPI,
                isNative: deduped.contains(where: \.isNative),
                modes: deduped
            )
        }

        return groups.sorted { lhs, rhs in
            if lhs.logicalWidth != rhs.logicalWidth { return lhs.logicalWidth > rhs.logicalWidth }
            if lhs.logicalHeight != rhs.logicalHeight { return lhs.logicalHeight > rhs.logicalHeight }
            if lhs.isHiDPI != rhs.isHiDPI { return lhs.isHiDPI }
            return lhs.pixelWidth > rhs.pixelWidth
        }
    }

    /// Finds the best mode matching a preferred display mode (exact resolution + HiDPI + closest or highest refresh rate).
    public static func bestMode(
        in modes: [DisplayModeInfo],
        matching preferred: PreferredDisplayMode
    ) -> DisplayModeInfo? {
        let exact = modes.filter {
            $0.logicalWidth == preferred.logicalWidth
                && $0.logicalHeight == preferred.logicalHeight
                && $0.isHiDPI == preferred.isHiDPI
        }
        guard !exact.isEmpty else { return nil }

        if let targetHz = preferred.preferredRefreshRate, targetHz > 0 {
            return exact.min { lhs, rhs in
                abs(lhs.refreshRate - targetHz) < abs(rhs.refreshRate - targetHz)
            }
        }
        return exact.max { lhs, rhs in
            lhs.refreshRate < rhs.refreshRate
        }
    }

    /// Returns true if a custom resolution is already exposed by macOS in the display's active mode list.
    public static func hasCustomResolution(
        _ resolution: CustomResolution,
        in modes: [DisplayModeInfo]
    ) -> Bool {
        modes.contains { mode in
            mode.logicalWidth == resolution.logicalWidth
                && mode.logicalHeight == resolution.logicalHeight
                && mode.isHiDPI == resolution.isHiDPI
                && mode.pixelWidth == resolution.pixelWidth
                && mode.pixelHeight == resolution.pixelHeight
        }
    }
}
