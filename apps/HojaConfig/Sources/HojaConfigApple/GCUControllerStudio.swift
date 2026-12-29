#if os(macOS)
import AppKit
import HojaConfigCore
import SwiftUI

/// An original, schematic rendering of the GCU-R4K footprint. The board's
/// six physical RGB groups are the only parts drawn as illuminated.
struct GCUControllerStudio: View {
    @Binding var selected: GCUVisualControl?
    @Binding var ledColors: [UInt32]
    @Binding var brightness: Int
    @Binding var speedMs: Int
    let loadedFromController: Bool
    var verifiedRules: [HojaRGBRule] = []
    var rulesLoaded = false
    let navigate: (HojaConfigPage) -> Void
    var snapshotView: StudioView? = nil

    @AppStorage("gcu.appearance.housing") private var housingName = GCUHousing.emeraldBlue.rawValue
    @AppStorage("gcu.appearance.customShell") private var customShell = "667386"
    @AppStorage("gcu.appearance.translucent") private var translucent = false
    @AppStorage("gcu.appearance.leftStick") private var leftStick = "EAE8E4"
    @AppStorage("gcu.appearance.cStick") private var cStick = "EAE8E4"
    @AppStorage("gcu.appearance.buttonA") private var buttonA = "9AABAC"
    @AppStorage("gcu.appearance.buttonB") private var buttonB = "9AABAC"
    @AppStorage("gcu.appearance.buttonX") private var buttonX = "9AABAC"
    @AppStorage("gcu.appearance.buttonY") private var buttonY = "9AABAC"
    @AppStorage("gcu.appearance.dPad") private var dPad = "9AABAC"
    @AppStorage("gcu.appearance.centerButtons") private var centerButtons = "D7D7D5"
    @AppStorage("gcu.appearance.shoulderButtons") private var shoulderButtons = "B5B4B9"
    @State private var view = StudioView.front
    @State private var scene = StudioScene.configured
    @State private var profile = 0
    @State private var breathing = false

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
            drawing(snapshotView, elapsed: 0)
                .frame(width: 640, height: 420)
        } else {
            studioContent
        }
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
                Picker("View", selection: $view) {
                    ForEach(StudioView.allCases) { view in Text(view.title).tag(view) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 205)
            }

            Group {
                if breathing {
                    TimelineView(.periodic(from: .now, by: 1.0 / 20)) { timeline in
                        drawing(view, elapsed: timeline.date.timeIntervalSinceReferenceDate)
                    }
                } else {
                    drawing(view, elapsed: 0)
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(640.0 / 420.0, contentMode: .fit)
            .frame(minHeight: 250)
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 20))
            .accessibilityLabel("GC Ultimate V1 \(view.title.lowercased()) view")

            if view != .front {
                Text("\(view.title) layout is schematic; the front uses the owner's reference photo.")
                    .font(.caption2).foregroundStyle(.secondary)
            }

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
                        .disabled(!selected.canMapInApp)
                        .help(selected.canMapInApp ? "Open the selected Switch control" :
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
            HStack {
                Picker("Shell", selection: $housingName) {
                    ForEach(GCUHousing.allCases) { option in
                        Text(option.title).tag(option.rawValue)
                    }
                }
                .frame(maxWidth: .infinity)
                Text(housing.isOfficial ? "Official shell · color approximate" : "My custom shell")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            if housing == .custom {
                HStack {
                    ColorPicker("Shell color", selection: hexBinding($customShell, fallback: 0x667386))
                    Toggle("Translucent preview", isOn: $translucent)
                }
            }
            if let selected {
                ColorPicker("\(selected.title) material color",
                            selection: buttonBinding(for: selected))
                if let group = selected.ledGroup, ledColors.indices.contains(group.rawValue) {
                    ColorPicker("\(group.title) light", selection: Binding(
                        get: { color(ledColors[group.rawValue]) },
                        set: { ledColors[group.rawValue] = hexValue($0) }))
                }
            }
            HStack {
                Picker("Lighting preview", selection: $scene) {
                    ForEach(StudioScene.allCases) { scene in Text(scene.title).tag(scene) }
                }
                Picker("Profile", selection: $profile) {
                    ForEach(0..<4, id: \.self) { index in
                        Text("Profile \(index + 1)").tag(index)
                    }
                }
                Toggle("Breathe", isOn: $breathing)
                    .toggleStyle(.switch)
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
            Text(loadedFromController ?
                 (rulesLoaded ? "Simulated state using verified RGB settings and rules · status LEDs may override" :
                  "Draft from verified RGB settings · status rules not loaded") :
                 "Appearance and lighting simulation · no live device state")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(22)
        .frame(minWidth: 430, maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder private func drawing(_ view: StudioView, elapsed: Double) -> some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / 640, geometry.size.height / 420)
            ZStack {
                Color.clear
                Canvas { context, _ in
                    let path = view == .front ? frontShell() : view == .shoulders ? shoulderShell() : rearShell()
                    context.fill(path, with: .color(shell.opacity(housing == .custom && translucent ? 0.63 : 1)))
                    context.stroke(path, with: .color(.primary.opacity(0.26)), lineWidth: 3)
                    context.clip(to: path)
                    if view == .front {
                        for bounds in [CGRect(x: 65, y: 90, width: 184, height: 184),
                                       CGRect(x: 385, y: 90, width: 194, height: 194),
                                       CGRect(x: 155, y: 229, width: 150, height: 143),
                                       CGRect(x: 346, y: 230, width: 146, height: 142)] {
                            let panel = Path(ellipseIn: bounds)
                            context.fill(panel, with: .color(.white.opacity(0.06)))
                            context.stroke(panel, with: .color(.black.opacity(0.13)), lineWidth: 2)
                        }
                        for point in [CGPoint(x: 157, y: 105), CGPoint(x: 88, y: 218),
                                      CGPoint(x: 225, y: 218)] {
                            let screw = Path(ellipseIn: CGRect(x: point.x - 6, y: point.y - 6,
                                                               width: 12, height: 12))
                            context.fill(screw, with: .color(.gray.opacity(0.8)))
                            context.stroke(screw, with: .color(.black.opacity(0.55)), lineWidth: 1)
                            var slot = Path()
                            slot.move(to: CGPoint(x: point.x - 2.5, y: point.y))
                            slot.addLine(to: CGPoint(x: point.x + 2.5, y: point.y))
                            context.stroke(slot, with: .color(.black.opacity(0.65)), lineWidth: 1)
                        }
                    }
                    if housing == .custom && translucent {
                        for x in stride(from: 115.0, through: 525.0, by: 38) {
                            var trace = Path()
                            trace.move(to: CGPoint(x: x, y: 95))
                            trace.addLine(to: CGPoint(x: x + 14, y: 274))
                            context.stroke(trace, with: .color(.white.opacity(0.1)), lineWidth: 1)
                        }
                    }
                }
                if view == .front { frontControls(elapsed: elapsed) }
                if view == .shoulders { shoulderControls() }
                if view == .rear { rearDetails() }
            }
            .frame(width: 640, height: 420)
            .scaleEffect(scale)
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }

    private func frontShell() -> Path {
        Path { p in
            p.move(to: CGPoint(x: 320, y: 43))
            p.addCurve(to: CGPoint(x: 72, y: 129), control1: CGPoint(x: 200, y: 40), control2: CGPoint(x: 101, y: 72))
            p.addCurve(to: CGPoint(x: 52, y: 331), control1: CGPoint(x: 53, y: 163), control2: CGPoint(x: 48, y: 282))
            p.addCurve(to: CGPoint(x: 110, y: 405), control1: CGPoint(x: 54, y: 386), control2: CGPoint(x: 76, y: 414))
            p.addCurve(to: CGPoint(x: 155, y: 282), control1: CGPoint(x: 145, y: 400), control2: CGPoint(x: 139, y: 326))
            p.addCurve(to: CGPoint(x: 226, y: 344), control1: CGPoint(x: 174, y: 256), control2: CGPoint(x: 179, y: 345))
            p.addCurve(to: CGPoint(x: 304, y: 303), control1: CGPoint(x: 267, y: 352), control2: CGPoint(x: 285, y: 331))
            p.addQuadCurve(to: CGPoint(x: 336, y: 303), control: CGPoint(x: 320, y: 281))
            p.addCurve(to: CGPoint(x: 414, y: 344), control1: CGPoint(x: 355, y: 331), control2: CGPoint(x: 373, y: 352))
            p.addCurve(to: CGPoint(x: 485, y: 282), control1: CGPoint(x: 461, y: 345), control2: CGPoint(x: 466, y: 256))
            p.addCurve(to: CGPoint(x: 530, y: 405), control1: CGPoint(x: 501, y: 326), control2: CGPoint(x: 495, y: 400))
            p.addCurve(to: CGPoint(x: 588, y: 331), control1: CGPoint(x: 564, y: 414), control2: CGPoint(x: 586, y: 386))
            p.addCurve(to: CGPoint(x: 568, y: 129), control1: CGPoint(x: 592, y: 282), control2: CGPoint(x: 587, y: 163))
            p.addCurve(to: CGPoint(x: 320, y: 43), control1: CGPoint(x: 539, y: 72), control2: CGPoint(x: 440, y: 40))
            p.closeSubpath()
        }
    }

    private func shoulderShell() -> Path {
        Path { p in
            p.move(to: CGPoint(x: 99, y: 113))
            p.addQuadCurve(to: CGPoint(x: 252, y: 90), control: CGPoint(x: 170, y: 82))
            p.addQuadCurve(to: CGPoint(x: 388, y: 90), control: CGPoint(x: 320, y: 105))
            p.addQuadCurve(to: CGPoint(x: 541, y: 113), control: CGPoint(x: 470, y: 82))
            p.addQuadCurve(to: CGPoint(x: 591, y: 178), control: CGPoint(x: 590, y: 112))
            p.addLine(to: CGPoint(x: 565, y: 267))
            p.addQuadCurve(to: CGPoint(x: 493, y: 297), control: CGPoint(x: 550, y: 308))
            p.addLine(to: CGPoint(x: 147, y: 297))
            p.addQuadCurve(to: CGPoint(x: 75, y: 267), control: CGPoint(x: 90, y: 308))
            p.addLine(to: CGPoint(x: 49, y: 178))
            p.addQuadCurve(to: CGPoint(x: 99, y: 113), control: CGPoint(x: 50, y: 112))
            p.closeSubpath()
        }
    }

    private func rearShell() -> Path {
        frontShell()
    }

    @ViewBuilder private func frontControls(elapsed: Double) -> some View {
        let intensity = GCULightingPreview.intensity(brightness: brightness, speedMs: speedMs,
                                                      breathing: breathing, elapsedSeconds: elapsed)
        Circle().strokeBorder(light(.leftStick, intensity: intensity), lineWidth: 7)
            .frame(width: 143, height: 143).position(x: 157, y: 177)
        control(.leftStick, x: 157, y: 177, size: 73,
                fill: color(GCUAppearanceColor.parse(leftStick) ?? 0xEAE8E4))
        dPadControl(x: 231, y: 302)
        control(.a, x: 489, y: 184, size: 66,
                fill: color(GCUAppearanceColor.parse(buttonA) ?? 0x9AABAC),
                light: light(.a, intensity: intensity))
        control(.b, x: 427, y: 215, size: 41,
                fill: color(GCUAppearanceColor.parse(buttonB) ?? 0x9AABAC),
                light: light(.b, intensity: intensity))
        control(.x, x: 550, y: 168, size: 51,
                fill: color(GCUAppearanceColor.parse(buttonX) ?? 0x9AABAC),
                light: light(.x, intensity: intensity))
        control(.y, x: 477, y: 120, size: 50,
                fill: color(GCUAppearanceColor.parse(buttonY) ?? 0x9AABAC),
                light: light(.y, intensity: intensity))
        control(.cStick, x: 409, y: 303, size: 51,
                fill: color(GCUAppearanceColor.parse(cStick) ?? 0xEAE8E4))
        let centerColor = color(GCUAppearanceColor.parse(centerButtons) ?? 0xD7D7D5)
        control(.minus, x: 302, y: 189, size: 20, fill: centerColor)
        control(.plus, x: 338, y: 189, size: 20, fill: centerColor)
        control(.capture, x: 302, y: 224, size: 20, fill: centerColor)
        control(.home, x: 338, y: 224, size: 20, fill: centerColor)
        control(.power, x: 320, y: 260, size: 20, fill: centerColor)
        Circle().fill(light(.power, intensity: intensity))
            .frame(width: 13, height: 13).position(x: 320, y: 288)
    }

    @ViewBuilder private func shoulderControls() -> some View {
        shoulderControl(.leftTrigger, x: 166, y: 144, width: 154, label: "L trigger")
        shoulderControl(.rightTrigger, x: 474, y: 144, width: 154, label: "R trigger")
        shoulderControl(.zl, x: 193, y: 228, width: 112, label: "ZL")
        shoulderControl(.zr, x: 447, y: 228, width: 112, label: "ZR")
        Capsule().fill(.black.opacity(0.6)).frame(width: 50, height: 12).position(x: 320, y: 142)
        Text("USB-C").font(.caption2).foregroundStyle(.white.opacity(0.7)).position(x: 320, y: 167)
    }

    private func rearDetails() -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 29).fill(.black.opacity(0.18))
                .frame(width: 216, height: 126).position(x: 320, y: 190)
            RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.22), lineWidth: 2)
                .frame(width: 208, height: 118).position(x: 320, y: 190)
            Text("GCU-R4K").font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.72)).position(x: 320, y: 190)
            ForEach(0..<4) { index in
                Circle().fill(.black.opacity(0.32)).frame(width: 12, height: 12)
                    .position(x: index.isMultiple(of: 2) ? 236 : 404,
                              y: index < 2 ? 146 : 234)
            }
            Ellipse().fill(.black.opacity(0.12)).frame(width: 110, height: 180)
                .rotationEffect(.degrees(22)).position(x: 117, y: 235)
            Ellipse().fill(.black.opacity(0.12)).frame(width: 110, height: 180)
                .rotationEffect(.degrees(-22)).position(x: 523, y: 235)
        }
    }

    private func shoulderControl(_ item: GCUVisualControl, x: CGFloat, y: CGFloat,
                                 width: CGFloat, label: String) -> some View {
        Button { selected = item } label: {
            RoundedRectangle(cornerRadius: 18)
                .fill(color(GCUAppearanceColor.parse(shoulderButtons) ?? 0xB5B4B9).gradient)
                .frame(width: width, height: item.isAnalog ? 58 : 43)
                .overlay(RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(selected == item ? .white : .white.opacity(0.3),
                                  lineWidth: selected == item ? 3 : 1))
                .overlay(Text(label).font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .position(x: x, y: y)
    }

    private func dPadControl(x: CGFloat, y: CGFloat) -> some View {
        ZStack {
            Circle().fill(.black.opacity(0.38)).frame(width: 77, height: 77)
            GCUDPadShape()
                .fill(color(GCUAppearanceColor.parse(dPad) ?? 0x9AABAC).gradient)
                .frame(width: 67, height: 67)
                .overlay(GCUDPadShape().strokeBorder(.white.opacity(0.3), lineWidth: 1))
            directionHit(.dPadUp, x: 0, y: -23)
            directionHit(.dPadDown, x: 0, y: 23)
            directionHit(.dPadLeft, x: -23, y: 0)
            directionHit(.dPadRight, x: 23, y: 0)
        }
        .frame(width: 95, height: 95)
        .position(x: x, y: y)
    }

    private func directionHit(_ item: GCUVisualControl, x: CGFloat, y: CGFloat) -> some View {
        Button { selected = item } label: {
            RoundedRectangle(cornerRadius: 3)
                .fill(selected == item ? .white.opacity(0.34) : .clear)
                .frame(width: 23, height: 23)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(selected == item ? [.isSelected] : [])
        .offset(x: x, y: y)
    }

    private func control(_ item: GCUVisualControl, x: CGFloat, y: CGFloat,
                         size: CGFloat, fill: Color, light: Color = .clear,
                         ring: Bool = false, label: String = "") -> some View {
        Button { selected = item } label: {
            ZStack {
                Circle().fill(light.opacity(0.48)).blur(radius: 13)
                    .frame(width: size + 24, height: size + 24)
                Circle().fill(.black.opacity(0.38))
                    .frame(width: size + 10, height: size + 10)
                if ring {
                    Circle().strokeBorder(light, lineWidth: 8)
                        .frame(width: size + 4, height: size + 4)
                }
                if item == .x || item == .y {
                    Capsule().fill(fill.gradient)
                        .frame(width: item == .x ? size * 0.77 : size * 1.2,
                               height: item == .x ? size * 1.2 : size * 0.77)
                        .overlay(Capsule().strokeBorder(.white.opacity(0.34), lineWidth: 1)
                            .frame(width: item == .x ? size * 0.77 : size * 1.2,
                                   height: item == .x ? size * 1.2 : size * 0.77))
                } else {
                    Circle().fill(fill.gradient).frame(width: size, height: size)
                        .overlay(Circle().strokeBorder(.white.opacity(0.34), lineWidth: 1))
                }
                if item == .leftStick || item == .cStick {
                    Circle().strokeBorder(.black.opacity(0.3), lineWidth: 3)
                        .frame(width: size * 0.71, height: size * 0.71)
                    Circle().fill(.white.opacity(0.05))
                        .frame(width: size * 0.56, height: size * 0.56)
                }
                if !label.isEmpty {
                    Text(label).font(.system(size: max(12, size * 0.28), weight: .bold,
                                             design: .rounded))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.55), radius: 2)
                }
                if selected == item {
                    Circle().strokeBorder(.white, lineWidth: 3)
                        .frame(width: size + 16, height: size + 16)
                        .shadow(color: .black.opacity(0.65), radius: 3)
                }
            }
            .frame(width: size + 28, height: size + 28)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(selected == item ? [.isSelected] : [])
        .position(x: x, y: y)
    }

    private func light(_ group: GCULEDGroup, intensity: Double) -> Color {
        let base = previewColors.indices.contains(group.rawValue) ?
            previewColors[group.rawValue] : group.defaultHex
        return color(base).opacity(intensity)
    }

    private func buttonBinding(for control: GCUVisualControl) -> Binding<Color> {
        switch control {
        case .leftStick: hexBinding($leftStick, fallback: 0xEAE8E4)
        case .cStick: hexBinding($cStick, fallback: 0xEAE8E4)
        case .a: hexBinding($buttonA, fallback: 0x9AABAC)
        case .b: hexBinding($buttonB, fallback: 0x9AABAC)
        case .x: hexBinding($buttonX, fallback: 0x9AABAC)
        case .y: hexBinding($buttonY, fallback: 0x9AABAC)
        case .dPadUp, .dPadDown, .dPadLeft, .dPadRight:
            hexBinding($dPad, fallback: 0x9AABAC)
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
    case front, shoulders, rear
    var id: Self { self }
    var title: String { rawValue.capitalized }
}

private struct GCUDPadShape: InsettableShape {
    var insetAmount: CGFloat = 0
    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let a = r.width * 0.34
        let b = r.width * 0.66
        var path = Path()
        path.move(to: CGPoint(x: r.midX - a / 2, y: r.minY))
        path.addLine(to: CGPoint(x: r.midX + a / 2, y: r.minY))
        path.addLine(to: CGPoint(x: r.midX + a / 2, y: r.minY + a))
        path.addLine(to: CGPoint(x: r.maxX, y: r.minY + a))
        path.addLine(to: CGPoint(x: r.maxX, y: r.minY + b))
        path.addLine(to: CGPoint(x: r.midX + a / 2, y: r.minY + b))
        path.addLine(to: CGPoint(x: r.midX + a / 2, y: r.maxY))
        path.addLine(to: CGPoint(x: r.midX - a / 2, y: r.maxY))
        path.addLine(to: CGPoint(x: r.midX - a / 2, y: r.minY + b))
        path.addLine(to: CGPoint(x: r.minX, y: r.minY + b))
        path.addLine(to: CGPoint(x: r.minX, y: r.minY + a))
        path.addLine(to: CGPoint(x: r.midX - a / 2, y: r.minY + a))
        path.closeSubpath()
        return path
    }
    func inset(by amount: CGFloat) -> GCUDPadShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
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
