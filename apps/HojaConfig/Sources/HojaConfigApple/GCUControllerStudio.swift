#if os(macOS)
import AppKit
import HojaConfigCore
import SwiftUI

/// Layered product rendering. The original generated photographs remain
/// separate from input hit targets and the six supported light sources.
struct GCUControllerStudio: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding var selected: GCUVisualControl?
    @Binding var ledColors: [UInt32]
    @Binding var brightness: Int
    @Binding var speedMs: Int
    let loadedFromController: Bool
    var verifiedRules: [HojaRGBRule] = []
    var rulesLoaded = false
    let navigate: (HojaConfigPage) -> Void
    var snapshotView: StudioView? = nil
    var compactHeader = false
    var appearanceOnly = false
    var liveRaw: HojaLiveInputReport? = nil
    var liveSticks: HojaLiveInputReport? = nil
    var liveLEDFrame: HojaLEDFrame? = nil
    var usbFirmware: HojaFirmwarePair? = nil
    var usbSettingsAvailable = false

    private var canMapSelection: Bool {
        selected?.canMapInApp == true ||
        (usbSettingsAvailable && selected?.gcuConfigurationInputCode != nil)
    }

    @AppStorage("gcu.appearance.housing") private var housingName = GCUHousing.emeraldBlue.rawValue
    @AppStorage("gcu.appearance.customShell") private var customShell = "667386"
    @AppStorage("gcu.appearance.leftStick") private var leftStick = "EAE8E4"
    @AppStorage("gcu.appearance.cStick") private var cStick = "EAE8E4"
    @AppStorage("gcu.appearance.buttonA") private var buttonA = "F2F2F0"
    @AppStorage("gcu.appearance.buttonB") private var buttonB = "F2F2F0"
    @AppStorage("gcu.appearance.buttonX") private var buttonX = "F2F2F0"
    @AppStorage("gcu.appearance.buttonY") private var buttonY = "F2F2F0"
    @AppStorage("gcu.appearance.dPad") private var dPad = "F2F2F0"
    @AppStorage("gcu.appearance.centerButtons") private var centerButtons = "D7D7D5"
    @AppStorage("gcu.appearance.shoulderButtons") private var shoulderButtons = "B5B4B9"
    @AppStorage("gcu.preview.scene") private var sceneRaw = StudioScene.configured.rawValue
    @AppStorage("gcu.preview.profile") private var profile = 0
    @AppStorage("gcu.preview.breathing") private var breathing = false

    private var scene: StudioScene { StudioScene(rawValue: sceneRaw) ?? .configured }

    private var housing: GCUHousing { GCUHousing(rawValue: housingName) ?? .emeraldBlue }
    private var shell: Color {
        color(housing == .custom ? GCUAppearanceColor.parse(customShell) ?? 0x667386 : housing.approximateHex)
    }
    private var previewColors: [UInt32] {
        GCULightingPreview.colors(base: ledColors, rules: rulesLoaded ? verifiedRules : [],
                                  profile: profile, context: scene.context)
    }

    var body: some View {
        if let snapshotView {
            rendering(snapshotView, elapsed: 0)
                .frame(width: 640, height: 420)
        } else if appearanceOnly {
            appearanceControls.padding(18)
        } else if compactHeader {
            headerContent
        } else {
            studioContent
        }
    }

    private var headerContent: some View {
        VStack(spacing: 0) {
            HStack {
                if let emblem = LeviathanBrand.artwork(colorScheme == .dark ?
                    "Leviathan-Emblem-On-Dark" : "Leviathan-Emblem-On-Light") {
                    emblem.resizable().scaledToFit().frame(width: 19, height: 19)
                        .accessibilityHidden(true)
                }
                Text("Leviathan").font(LeviathanBrand.headingFont(size: 15))
                Text("GC Ultimate V1").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                if let usbFirmware {
                    Text("USB · \(String(usbFirmware.rp2040)) / 0x\(String(usbFirmware.esp32, radix: 16, uppercase: true))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text(liveLEDFrame != nil ? "Live inputs · requested LED frame" :
                     liveRaw == nil ? "Lighting preview" : "Live inputs · lighting preview")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Front view").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 22).padding(.top, 12)
            Group {
                if breathing {
                    TimelineView(.periodic(from: .now, by: 1.0 / 20)) { timeline in
                        rendering(.front, elapsed: timeline.date.timeIntervalSinceReferenceDate)
                    }
                } else {
                    rendering(.front, elapsed: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 12) {
                if let selected {
                    Text(selected.title).font(.subheadline.weight(.medium))
                    if canMapSelection { Button("Map") { navigate(.controls) } }
                    if selected.isAnalog { Button("Calibrate") { navigate(.sticks) } }
                    if selected.ledGroup != nil { Button("Lighting") { navigate(.lighting) } }
                } else {
                    Text("Select a control to configure it")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 22).padding(.bottom, 10)
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    private var studioContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Your controller").font(.title2.weight(.semibold))
                    Text(loadedFromController ? "RGB draft from verified settings" : "Appearance and lighting simulation")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text("Front view").font(.caption).foregroundStyle(.secondary)
            }

            Group {
                if breathing {
                    TimelineView(.periodic(from: .now, by: 1.0 / 20)) { timeline in
                        rendering(.front, elapsed: timeline.date.timeIntervalSinceReferenceDate)
                    }
                } else {
                    rendering(.front, elapsed: 0)
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(640.0 / 420.0, contentMode: .fit)
            .frame(minHeight: 250)
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 20))
            .accessibilityLabel("Leviathan controller front view, HandHeldLegend GC Ultimate V1")

            if let selected {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(selected.title).font(.headline)
                        Text(selected.ledGroup.map { "Physical LED group: \($0.title)" } ??
                             "No RGB light in this control")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Map") { navigate(.controls) }
                        .disabled(!canMapSelection)
                        .help(canMapSelection ? "Open the selected control mapping" :
                              "Use HHL Gamepad Config for this control's mapping")
                    if selected.isAnalog { Button("Calibrate") { navigate(.sticks) } }
                    if selected.ledGroup != nil { Button("Lighting") { navigate(.lighting) } }
                    if selected.canAutomate { Button("Automation") { navigate(.automation) } }
                }
                .buttonStyle(.bordered)
            } else {
                Text("Select a control to edit it.")
                    .font(.callout).foregroundStyle(.secondary)
            }

            Divider()
            appearanceControls
        }
        .padding(22)
        .frame(minWidth: 430, maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var appearanceControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Shell", selection: $housingName) {
                    ForEach(GCUHousing.allCases) { option in
                        Text(option.title).tag(option.rawValue)
                    }
                }
                Text(housing.isOfficial ? "Official shell · approximate color" : "Custom shell")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if housing == .custom {
                ColorPicker("Shell color", selection: hexBinding($customShell, fallback: 0x667386))
            }
            if let selected {
                if selected == .leftStick || selected == .cStick {
                    let stick = selected == .leftStick ? $leftStick : $cStick
                    Picker("Stick cap", selection: stick) {
                        Text("Light gray").tag("EAE8E4")
                        Text("Gray").tag("777777")
                        Text("Black").tag("303030")
                        if !["EAE8E4", "777777", "303030"].contains(stick.wrappedValue) {
                            Text("Custom").tag(stick.wrappedValue)
                        }
                    }
                }
                ColorPicker("\(selected.title) material color", selection: buttonBinding(for: selected))
                if let group = selected.ledGroup, ledColors.indices.contains(group.rawValue) {
                    ColorPicker("\(group.title) light", selection: Binding(
                        get: { color(ledColors[group.rawValue]) },
                        set: { ledColors[group.rawValue] = hexValue($0) }))
                }
            }
            HStack {
                Picker("Lighting preview", selection: Binding(
                    get: { scene }, set: { sceneRaw = $0.rawValue })) {
                    ForEach(StudioScene.allCases) { scene in Text(scene.title).tag(scene) }
                }
                Picker("Profile", selection: $profile) {
                    ForEach(0..<4, id: \.self) { index in Text("Profile \(index + 1)").tag(index) }
                }
                Toggle("Breathe", isOn: $breathing)
            }
            HStack {
                Slider(value: Binding(get: { Double(brightness) },
                                      set: { brightness = Int($0) }), in: 0...4096)
                Text("\(Int(Double(brightness) / 4096 * 100))%")
                    .monospacedDigit().frame(width: 40, alignment: .trailing)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Preview brightness")
            if breathing {
                HStack {
                    Text("Speed")
                    Slider(value: Binding(get: { Double(speedMs) },
                                          set: { speedMs = Int($0) }), in: 300...5000)
                    Text("\(speedMs) ms").monospacedDigit().frame(width: 72)
                }
            }
            Text(liveLEDFrame != nil ?
                 "Requested LED frame from controller · optical output not measured" :
                 loadedFromController ? "Configured-lighting simulation · live LED telemetry unavailable" :
                 "Appearance and lighting simulation · no live LED state")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func rendering(_ angle: StudioView, elapsed: Double) -> some View {
        photographicFront(elapsed: elapsed)
    }

    private func photo(_ name: String) -> Image {
        guard let url = Bundle.module.url(forResource: name, withExtension: "png",
                                          subdirectory: "ControllerFront"),
              let image = NSImage(contentsOf: url) else {
            return Image(systemName: "photo.badge.exclamationmark")
        }
        return Image(nsImage: image)
    }

    private func photographicFront(elapsed: Double) -> some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / 640, geometry.size.height / 420)
            let intensity = liveLEDFrame == nil ?
                GCULightingPreview.intensity(brightness: brightness,
                    speedMs: speedMs, breathing: breathing, elapsedSeconds: elapsed) : 1.0
            ZStack {
                photo(housing == .custom ? GCUHousing.emeraldBlue.rawValue : housing.rawValue)
                    .resizable().interpolation(.high).frame(width: 640, height: 420)
                    .hueRotation(housing == .custom ? .degrees(customHueRotation) : .zero)
                    .accessibilityHidden(true)
                // Only the board's six RGB groups are lit. The D-pad is milky
                // translucent plastic, but has no independently driven LED.
                Circle().stroke(light(.leftStick, intensity: intensity).opacity(0.24), lineWidth: 13)
                    .frame(width: 163, height: 163).blur(radius: 4)
                    .position(x: 145, y: 158).allowsHitTesting(false)
                photoControl(.y, x: 477, y: 99, width: 67, height: 40, intensity: intensity)
                photoControl(.a, x: 494, y: 160, width: 72, height: 72, intensity: intensity)
                photoControl(.b, x: 427, y: 190, width: 43, height: 43, intensity: intensity)
                photoControl(.x, x: 558, y: 146, width: 39, height: 65, intensity: intensity)
                photoControl(.power, x: 319, y: 237, width: 23, height: 23, intensity: intensity)
                Circle().fill(light(.power, intensity: intensity).opacity(0.7))
                    .blendMode(.screen).frame(width: 12, height: 12)
                    .position(x: 319, y: 264).allowsHitTesting(false)
                photoControl(.minus, x: 301, y: 165, width: 23, height: 23, intensity: intensity)
                photoControl(.plus, x: 338, y: 165, width: 23, height: 23, intensity: intensity)
                photoControl(.capture, x: 301, y: 200, width: 23, height: 23, intensity: intensity)
                photoControl(.home, x: 338, y: 200, width: 23, height: 23, intensity: intensity)
                photoControl(.leftTrigger, x: 119, y: 47, width: 86, height: 37, intensity: intensity)
                photoControl(.rightTrigger, x: 519, y: 47, width: 86, height: 37, intensity: intensity)
                photoStick(.leftStick, x: 145, y: 158, size: 72)
                photoStick(.cStick, x: 407, y: 281, size: 51)
                photoDPad()
            }
            .frame(width: 640, height: 420)
            .scaleEffect(scale)
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }

    private var customHueRotation: Double {
        let wanted = NSColor(color(GCUAppearanceColor.parse(customShell) ?? 0x079FA5))
        return Double(wanted.hueComponent - NSColor(color(0x079FA5)).hueComponent) * 360
    }

    private func photoControl(_ item: GCUVisualControl, x: CGFloat, y: CGFloat,
                              width: CGFloat, height: CGFloat, intensity: Double) -> some View {
        let shape = AnyShape(Ellipse())
        let pressed = item.isPressed(in: liveRaw)
        // The Power button itself is not the light; its separate window below is.
        let group = item == .power ? nil : item.ledGroup
        return Button { selected = item } label: {
            ZStack {
                if let tint = materialTint(item) {
                    shape.fill(color(tint).opacity(0.58)).blendMode(.multiply)
                }
                if let group {
                    shape.fill(light(group, intensity: intensity).opacity(0.34))
                        .blendMode(.multiply)
                    shape.fill(light(group, intensity: intensity).opacity(0.10))
                        .blur(radius: 2).clipShape(shape)
                }
                if let travel = item.triggerTravelFraction(in: liveRaw) {
                    GeometryReader { geometry in
                        Capsule().fill(.orange.opacity(0.68))
                            .frame(width: max(0, geometry.size.width - 12) * travel,
                                   height: 5)
                            .position(x: 6 + max(0, geometry.size.width - 12) * travel / 2,
                                      y: geometry.size.height - 8)
                    }
                    .accessibilityLabel("Analog travel \(Int((travel * 100).rounded())) percent")
                }
                if pressed { shape.fill(.orange.opacity(0.28)) }
                if selected == item { shape.stroke(.orange, lineWidth: 2) }
                if group == nil && !pressed && selected != item {
                    shape.fill(.clear)
                }
            }
            .frame(width: width, height: height)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(selected == item ? [.isSelected] : [])
        .position(x: x, y: y)
    }

    private func photoStick(_ item: GCUVisualControl, x: CGFloat, y: CGFloat,
                            size: CGFloat) -> some View {
        let move = stickOffset(item)
        let configured = item == .leftStick ? leftStick : cStick
        let replaceCap = liveSticks != nil || configured != "EAE8E4"
        return Button { selected = item } label: {
            ZStack {
                if replaceCap {
                    Circle().fill(Color.black.opacity(0.9))
                        .frame(width: size + 3, height: size + 3)
                    photo("stickCap").resizable().interpolation(.high)
                        .colorMultiply(color(GCUAppearanceColor.parse(configured) ?? 0xEAE8E4))
                        .frame(width: size, height: size)
                        .offset(move)
                }
                if item.isPressed(in: liveRaw) { Circle().fill(.orange.opacity(0.22)) }
                if selected == item { Circle().stroke(.orange, lineWidth: 2) }
            }
            .frame(width: size + 7, height: size + 7)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .position(x: x, y: y)
    }

    private func photoDPad() -> some View {
        ZStack {
            if let tint = materialTint(.dPadUp) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(color(tint).opacity(0.5)).blendMode(.multiply)
                    .frame(width: 29, height: 80)
                RoundedRectangle(cornerRadius: 4)
                    .fill(color(tint).opacity(0.5)).blendMode(.multiply)
                    .frame(width: 80, height: 29)
            }
            directionHit(.dPadUp, x: 0, y: -21)
            directionHit(.dPadDown, x: 0, y: 21)
            directionHit(.dPadLeft, x: -21, y: 0)
            directionHit(.dPadRight, x: 21, y: 0)
        }
        .frame(width: 88, height: 88)
        .position(x: 227, y: 281)
    }

    private func directionHit(_ item: GCUVisualControl, x: CGFloat, y: CGFloat) -> some View {
        let pressed = item.isPressed(in: liveRaw)
        return Button { selected = item } label: {
            RoundedRectangle(cornerRadius: 3)
                .fill(pressed ? .orange.opacity(0.78) : selected == item ? .white.opacity(0.34) : .clear)
                .frame(width: 23, height: 23)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(selected == item ? [.isSelected] : [])
        .offset(x: x, y: y)
    }

    private func stickOffset(_ item: GCUVisualControl) -> CGSize {
        guard let liveSticks, liveSticks.mode == .joysticks,
              liveSticks.sticksAfterDeadzone.count == 4 else { return .zero }
        let index: Int
        switch item {
        case .leftStick: index = 0
        case .cStick: index = 2
        default: return .zero
        }
        return CGSize(width: CGFloat(Int(liveSticks.sticksAfterDeadzone[index]) - 2048) / 2048 * 13,
                      height: CGFloat(Int(liveSticks.sticksAfterDeadzone[index + 1]) - 2048) / 2048 * 13)
    }

    private func light(_ group: GCULEDGroup, intensity: Double) -> Color {
        let base = liveLEDFrame?.color(for: group) ?? (previewColors.indices.contains(group.rawValue) ?
            previewColors[group.rawValue] : group.defaultHex)
        return color(base).opacity(intensity)
    }

    private func materialTint(_ item: GCUVisualControl) -> UInt32? {
        let hex: String
        switch item {
        case .a: hex = buttonA
        case .b: hex = buttonB
        case .x: hex = buttonX
        case .y: hex = buttonY
        case .dPadUp, .dPadDown, .dPadLeft, .dPadRight: hex = dPad
        default: return nil
        }
        guard hex != "F2F2F0", hex != "9AABAC" else { return nil }
        return GCUAppearanceColor.parse(hex)
    }

    private func buttonBinding(for control: GCUVisualControl) -> Binding<Color> {
        switch control {
        case .leftStick: hexBinding($leftStick, fallback: 0xEAE8E4)
        case .cStick: hexBinding($cStick, fallback: 0xEAE8E4)
        case .a: hexBinding($buttonA, fallback: 0xF2F2F0)
        case .b: hexBinding($buttonB, fallback: 0xF2F2F0)
        case .x: hexBinding($buttonX, fallback: 0xF2F2F0)
        case .y: hexBinding($buttonY, fallback: 0xF2F2F0)
        case .dPadUp, .dPadDown, .dPadLeft, .dPadRight:
            hexBinding($dPad, fallback: 0xF2F2F0)
        case .plus, .minus, .capture, .home, .power:
            hexBinding($centerButtons, fallback: 0xD7D7D5)
        case .zl, .zr, .leftTrigger, .rightTrigger:
            hexBinding($shoulderButtons, fallback: 0xB5B4B9)
        }
    }

    private func hexBinding(_ hex: Binding<String>, fallback: UInt32) -> Binding<Color> {
        Binding(get: { color(GCUAppearanceColor.parse(hex.wrappedValue) ?? fallback) },
                set: { hex.wrappedValue = GCUAppearanceColor.hex(hexValue($0)) })
    }

    private func color(_ value: UInt32) -> Color {
        Color(.sRGB, red: Double((value >> 16) & 255) / 255,
              green: Double((value >> 8) & 255) / 255,
              blue: Double(value & 255) / 255, opacity: 1)
    }

    private func hexValue(_ color: Color) -> UInt32 {
        guard let rgb = NSColor(color).usingColorSpace(.deviceRGB) else { return 0 }
        let red = UInt32((rgb.redComponent * 255).rounded())
        let green = UInt32((rgb.greenComponent * 255).rounded())
        let blue = UInt32((rgb.blueComponent * 255).rounded())
        return red << 16 | green << 8 | blue
    }
}

enum StudioView: String, CaseIterable, Identifiable {
    case front
    var id: Self { self }
    var title: String { rawValue.capitalized }
}

private enum StudioScene: String, CaseIterable, Identifiable {
    case configured, connected, pairing, charging, lowBattery, firmwareUpdate,
         radioFault, switch1, switch2
    var id: Self { self }
    var context: UInt32 {
        switch self {
        case .configured: 0
        case .connected: 1 | 2
        case .pairing: 2 | 32
        case .charging: 4 | 8
        case .lowBattery: 16
        case .firmwareUpdate: 128
        case .radioFault: 256
        case .switch1: 1 | 2 | 512
        case .switch2: 1 | 2 | 1024
        }
    }
    var title: String {
        switch self {
        case .configured: "Configured"
        case .connected: "Connected"
        case .pairing: "Pairing"
        case .charging: "Charging"
        case .lowBattery: "Low battery"
        case .firmwareUpdate: "Firmware update"
        case .radioFault: "Radio fault"
        case .switch1: "Switch 1"
        case .switch2: "Switch 2"
        }
    }
}
#endif
