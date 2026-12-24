import MacDisplayCore
import SwiftUI

struct CustomHiDPITab: View {
    @Bindable var controller: AppController

    @State private var stagedResolutions: [CustomResolution] = []
    @State private var widthText = "2048"
    @State private var heightText = "1152"
    @State private var newIsHiDPI = true
    @State private var loadedDisplayID: CGDirectDisplayID?

    @State private var newVirtualName = "2048 × 1152 HiDPI Virtual"
    @State private var newVirtualWidth = "2048"
    @State private var newVirtualHeight = "1152"
    @State private var newVirtualHz = "120"
    @State private var newVirtualHiDPI = true

    private var physicalDisplays: [DisplayInfo] {
        controller.displays.filter { !$0.isVirtual }
    }

    private var targetDisplay: DisplayInfo? {
        if let id = controller.selectedDisplayIDForSettings,
           let match = physicalDisplays.first(where: { $0.displayID == id }) {
            return match
        }
        return physicalDisplays.first(where: { !$0.isBuiltin }) ?? physicalDisplays.first
    }

    var body: some View {
        Form {
            nativeOverridesSection
            virtualDisplaysSection
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .onAppear {
            syncStagedResolutions()
        }
        .onChange(of: controller.selectedDisplayIDForSettings) { _, _ in
            syncStagedResolutions()
        }
    }

    private var nativeOverridesSection: some View {
        Section {
            if let display = targetDisplay {
                LabeledContent("Target Display") {
                    HStack(spacing: 8) {
                        Picker("Target Display", selection: Binding(
                            get: { display.displayID },
                            set: { controller.selectedDisplayIDForSettings = $0 }
                        )) {
                            ForEach(physicalDisplays) { d in
                                Text("\(d.name) (\(d.identity.vendorHex)/\(d.identity.productHex))")
                                    .tag(d.displayID)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 280)

                        SubtleTag(
                            text: controller.hasInstalledOverride(for: display) ? "Installed" : "None",
                            tint: controller.hasInstalledOverride(for: display) ? .green : .secondary
                        )
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Quick HiDPI Presets")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)

                    ForEach(ResolutionPreset.aspectGroups, id: \.self) { group in
                        HStack(alignment: .top, spacing: 8) {
                            Text(group)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(width: 36, alignment: .leading)
                                .padding(.top, 4)

                            FlowRow(spacing: 6) {
                                ForEach(ResolutionPreset.presets(for: group)) { preset in
                                    let alreadyAdded = stagedResolutions.contains(preset.resolution)
                                    let label = HStack(spacing: 4) {
                                        if preset.isRecommended {
                                            Image(systemName: "star.fill")
                                                .font(.system(size: 8.5))
                                        }
                                        Text(preset.resolution.displayTitle)
                                            .font(.system(size: 11, weight: preset.isRecommended ? .semibold : .regular))
                                            .monospacedDigit()
                                        if alreadyAdded {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 9, weight: .bold))
                                        }
                                    }

                                    if preset.isRecommended && !alreadyAdded {
                                        Button {
                                            addResolution(preset.resolution)
                                        } label: {
                                            label
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .controlSize(.small)
                                        .help(preset.note ?? preset.resolution.fullLabel)
                                    } else {
                                        Button {
                                            addResolution(preset.resolution)
                                        } label: {
                                            label
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)
                                        .disabled(alreadyAdded)
                                        .help(preset.note ?? preset.resolution.fullLabel)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 2)

                HStack(spacing: 8) {
                    Text("Custom")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    TextField("W", text: $widthText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 68)
                        .font(.system(.body, design: .monospaced))
                    Text("×")
                        .foregroundStyle(.secondary)
                    TextField("H", text: $heightText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 68)
                        .font(.system(.body, design: .monospaced))
                    Button("Match Ratio") {
                        if let w = Int(widthText), w > 0 {
                            heightText = String(AspectRatioHelper.matchingHeight(forWidth: w, aspectRatio: display.nativeAspectRatio))
                        }
                    }
                    .controlSize(.small)
                    Toggle("HiDPI", isOn: $newIsHiDPI)
                        .toggleStyle(.checkbox)
                        .font(.caption)
                    Button("Add") {
                        if let w = Int(widthText), let h = Int(heightText) {
                            addResolution(CustomResolution(logicalWidth: w, logicalHeight: h, isHiDPI: newIsHiDPI))
                        }
                    }
                    .controlSize(.small)
                }

                if stagedResolutions.isEmpty {
                    Text("No custom resolutions staged yet. Select a preset above or enter custom dimensions.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(stagedResolutions) { res in
                        let activeInMacOS = DisplayModeCatalog.hasCustomResolution(res, in: display.availableModes)
                        HStack(spacing: 10) {
                            Text(res.displayTitle)
                                .font(.system(size: 12, weight: .medium))
                                .monospacedDigit()
                                .frame(width: 88, alignment: .leading)
                            Text(res.backingTitle)
                                .font(.system(size: 11))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 86, alignment: .leading)
                            SubtleTag(text: res.isHiDPI ? "HiDPI" : "LoDPI", tint: res.isHiDPI ? .green : .secondary)
                            Text(ScaleResolutionEncoder.hexPreview(res))
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                            Spacer()
                            SubtleTag(
                                text: activeInMacOS ? "Active" : "Reconnect Required",
                                tint: activeInMacOS ? .green : .orange
                            )
                            Button {
                                stagedResolutions.removeAll { $0.id == res.id }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                HStack(spacing: 10) {
                    Button("Install Override (Admin)…") {
                        controller.installOverride(for: display, resolutions: stagedResolutions)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(stagedResolutions.isEmpty || controller.isApplyingOverride)

                    if controller.isApplyingOverride {
                        ProgressView()
                            .controlSize(.small)
                    }

                    Button("Cycle Display") {
                        controller.cycleDisplay(display)
                    }
                    .disabled(!controller.canTogglePower || controller.isTurningOffBlocked(for: display) || controller.isApplyingOverride)
                    .help("Briefly disables and re-enables this external display to refresh macOS modes")

                    Spacer()

                    if controller.hasInstalledOverride(for: display) {
                        Button("Remove Override", role: .destructive) {
                            controller.removeOverride(for: display)
                            stagedResolutions = []
                        }
                        .disabled(controller.isApplyingOverride)
                    }
                }
            } else {
                Text("No physical displays detected.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Native Display Overrides (Apple Silicon)")
        } footer: {
            Text("Writes 12-byte scale-resolutions plists to /Library/Displays/Contents/Resources/Overrides for full refresh rate & HDR. Reconnect the cable, cycle the display, or reboot to activate changes.")
        }
    }

    private var virtualDisplaysSection: some View {
        Section {
            if !controller.virtualDisplayService.isSupported {
                Label("CGVirtualDisplay is unavailable on this macOS version.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .font(.caption)
            }

            ForEach(controller.settings.virtualProfiles) { profile in
                let isActive = controller.isVirtualProfileActive(profile)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(profile.name)
                                .font(.system(size: 12.5, weight: .medium))
                            if isActive {
                                SubtleTag(text: "Running", tint: .purple)
                            }
                        }
                        Text("\(profile.logicalWidth) × \(profile.logicalHeight) \(profile.isHiDPI ? "HiDPI (\(profile.pixelWidth)×\(profile.pixelHeight))" : "LoDPI") · \(Int(profile.refreshRate.rounded())) Hz")
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Picker("Mirror", selection: Binding(
                        get: { profile.mirrorTargetStableKey ?? "" },
                        set: { newKey in
                            var updated = profile
                            updated.mirrorTargetStableKey = newKey.isEmpty ? nil : newKey
                            controller.updateVirtualProfile(updated)
                        }
                    )) {
                        Text("Extend").tag("")
                        ForEach(physicalDisplays) { d in
                            Text("Mirror → \(d.name)").tag(d.identity.stableKey)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 156)

                    Toggle("", isOn: Binding(
                        get: { isActive },
                        set: { _ in controller.toggleVirtualProfile(profile) }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.small)

                    Button {
                        controller.deleteVirtualProfile(profile)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 8) {
                TextField("Profile name", text: $newVirtualName)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 130)
                TextField("W", text: $newVirtualWidth)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 56)
                    .font(.system(.caption, design: .monospaced))
                Text("×")
                    .foregroundStyle(.secondary)
                TextField("H", text: $newVirtualHeight)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 56)
                    .font(.system(.caption, design: .monospaced))
                TextField("Hz", text: $newVirtualHz)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 46)
                    .font(.system(.caption, design: .monospaced))
                Toggle("HiDPI", isOn: $newVirtualHiDPI)
                    .toggleStyle(.checkbox)
                    .font(.caption)
                Button("Add") {
                    guard let w = Int(newVirtualWidth), let h = Int(newVirtualHeight),
                          w >= 640, w <= 7680, h >= 480, h <= 4320 else { return }
                    let hz = min(max(Double(newVirtualHz) ?? 60.0, 30.0), 240.0)
                    let name = newVirtualName.trimmingCharacters(in: .whitespacesAndNewlines)
                    let profile = VirtualDisplayProfile(
                        name: name.isEmpty ? "\(w) × \(h) Virtual" : name,
                        logicalWidth: w,
                        logicalHeight: h,
                        refreshRate: hz,
                        isHiDPI: newVirtualHiDPI
                    )
                    controller.addVirtualProfile(profile)
                }
                .controlSize(.small)
            }
        } header: {
            Text("Instant Virtual HiDPI Screens (No Admin / No Reboot)")
        } footer: {
            Text("Creates a CGVirtualDisplay HiDPI framebuffer and optionally mirrors it onto a physical display. Automatically removed on quit.")
        }
    }

    private func syncStagedResolutions() {
        guard let display = targetDisplay else {
            stagedResolutions = []
            loadedDisplayID = nil
            return
        }
        guard loadedDisplayID != display.displayID else { return }
        loadedDisplayID = display.displayID
        stagedResolutions = controller.installedOverrideResolutions(for: display)
    }

    private func addResolution(_ res: CustomResolution) {
        guard res.isValid else { return }
        if !stagedResolutions.contains(res) {
            stagedResolutions.append(res)
        }
    }
}

private struct FlowRow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth.isFinite ? maxWidth : x, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
