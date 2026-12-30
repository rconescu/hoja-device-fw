import HojaConfigCore
import SwiftUI
import AppKit

private enum HojaUSBColorCodec {
    static func color(_ rgb: UInt32) -> Color {
        Color(red: Double((rgb >> 16) & 0xff) / 255,
              green: Double((rgb >> 8) & 0xff) / 255,
              blue: Double(rgb & 0xff) / 255)
    }

    static func rgb(_ color: Color) -> UInt32 {
        guard let value = NSColor(color).usingColorSpace(.deviceRGB) else { return 0 }
        func byte(_ component: CGFloat) -> UInt32 {
            UInt32((min(max(component, 0), 1) * 255).rounded())
        }
        return byte(value.redComponent) << 16 |
            byte(value.greenComponent) << 8 | byte(value.blueComponent)
    }
}

// Reuses the exact guarded HHL archive editors already used by the BLE pages.
// Each button only prepares a target; the parent requires explicit confirmation
// and runs the fresh-backup USB restore transaction before a settings write.
struct HojaUSBQuickSettings: View {
    let snapshot: HojaUSBReadSnapshot
    let hardware: HojaUSBHardwareDetails?
    let canPrepare: Bool
    let onTarget: (String, Data) -> Void

    private let trigger: HojaFittedTriggerSnapshot?
    private let deadzone: HojaAnalogDeadzoneSnapshot?
    private let curves: HojaAnalogCurveSnapshot?
    private let snapback: HojaSnapbackSnapshot?
    private let haptic: HojaHapticSnapshot?
    private let rgb: HojaBaseRGBSnapshot?
    private let outputReactive: HojaOutputReactiveRGBSnapshot?
    private let modes: HojaDefaultModeSnapshot?
    private let switchAppearance: HojaSwitchAppearanceSnapshot?
    private let lightingIdle: HojaLightingIdleSnapshot?
    private let webUSBPrompt: HojaWebUSBPromptSnapshot?
    private let autoUSBComputer: HojaAutoUSBComputerSnapshot?
    private let autoHostOrder: HojaAutoHostOrderSnapshot?

    @State private var triggerL: HojaFittedTriggerChoice
    @State private var triggerR: HojaFittedTriggerChoice
    @State private var zones: [Int]
    @State private var curveValues: [Int]
    @State private var snapModes: [HojaSnapbackMode]
    @State private var snapCutoffs: [Int]
    @State private var motorStrength: Int
    @State private var triggerRumble: Bool
    @State private var rgbMode: HojaBaseRGBMode
    @State private var rgbBrightness: Int
    @State private var rgbSpeed: Int
    @State private var rgbIdle: Bool
    @State private var rgbColors: [UInt32]
    @State private var outputEnabled: Bool
    @State private var outputBoost: Int
    @State private var outputRelease: Int
    @State private var wired: HojaDefaultMode
    @State private var wireless: HojaDefaultMode
    @State private var switchColors: [UInt32]
    @State private var idleMinutes: Int
    @State private var disconnectedShutdownMinutes: Int
    @State private var webUSBPromptEnabled: Bool
    @State private var autoUSBMode: HojaDefaultMode
    @State private var autoHostEntries: [HojaAutoHostEntry]
    @State private var error: String?

    init(snapshot: HojaUSBReadSnapshot, hardware: HojaUSBHardwareDetails?, canPrepare: Bool,
         onTarget: @escaping (String, Data) -> Void) {
        self.snapshot = snapshot
        self.hardware = hardware
        self.canPrepare = canPrepare
        self.onTarget = onTarget
        let archive = snapshot.privateBackup
        let trigger = try? HojaFittedTriggerSnapshot(archive: archive,
                                                     capabilities: snapshot.device)
        let deadzone = try? HojaAnalogDeadzoneSnapshot(archive: archive)
        let curves = try? HojaAnalogCurveSnapshot(archive: archive)
        let snapback = try? HojaSnapbackSnapshot(archive: archive)
        let haptic = try? HojaHapticSnapshot(archive: archive)
        let rgb = try? HojaBaseRGBSnapshot(archive: archive)
        let outputReactive = try? HojaOutputReactiveRGBSnapshot(
            archive: archive, capabilities: snapshot.device)
        let modes = try? HojaDefaultModeSnapshot(archive: archive)
        let switchAppearance = try? HojaSwitchAppearanceSnapshot(archive: archive)
        let lightingIdle = snapshot.device.lightingIdle
            ? try? HojaLightingIdleSnapshot(archive: archive) : nil
        let webUSBPrompt = try? HojaWebUSBPromptSnapshot(archive: archive)
        let autoUSBComputer = try? HojaAutoUSBComputerSnapshot(
            archive: archive, capabilities: snapshot.device)
        let autoHostOrder = try? HojaAutoHostOrderSnapshot(
            archive: archive, capabilities: snapshot.device)
        self.trigger = trigger
        self.deadzone = deadzone
        self.curves = curves
        self.snapback = snapback
        self.haptic = haptic
        self.rgb = rgb
        self.outputReactive = outputReactive
        self.modes = modes
        self.switchAppearance = switchAppearance
        self.lightingIdle = lightingIdle
        self.webUSBPrompt = webUSBPrompt
        self.autoUSBComputer = autoUSBComputer
        self.autoHostOrder = autoHostOrder
        _triggerL = State(initialValue: trigger?.left.choice ?? .automatic)
        _triggerR = State(initialValue: trigger?.right.choice ?? .automatic)
        _zones = State(initialValue: deadzone.map {
            [$0.tenths.leftCenter, $0.tenths.rightCenter,
             $0.tenths.leftEdge, $0.tenths.rightEdge]
        } ?? [0, 0, 0, 0])
        _curveValues = State(initialValue: curves.map {
            [$0.curves.leftHundredths, $0.curves.rightHundredths]
        } ?? [100, 100])
        _snapModes = State(initialValue: snapback.map {
            [$0.settings.left, $0.settings.right]
        } ?? [.lowPass, .lowPass])
        _snapCutoffs = State(initialValue: snapback.map {
            [$0.settings.leftCutoffTenthsHz, $0.settings.rightCutoffTenthsHz]
        } ?? [600, 600])
        _motorStrength = State(initialValue: Int(haptic?.settings.strength ?? 0))
        _triggerRumble = State(initialValue: haptic?.settings.triggerRumble ?? false)
        _rgbMode = State(initialValue: rgb?.settings.mode ?? .authentic)
        _rgbBrightness = State(initialValue: Int(rgb?.settings.brightness ?? 0))
        _rgbSpeed = State(initialValue: Int(rgb?.settings.speedMs ?? 300))
        _rgbIdle = State(initialValue: rgb?.settings.idleGlow ?? false)
        _rgbColors = State(initialValue: rgb?.groupColors ?? GCULEDGroup.allCases.map(\.defaultHex))
        _outputEnabled = State(initialValue: outputReactive?.enabled ?? false)
        _outputBoost = State(initialValue: outputReactive?.boostPercent ?? 12)
        _outputRelease = State(initialValue: outputReactive?.releaseMs ?? 180)
        _wired = State(initialValue: modes?.settings.wired ?? .automatic)
        _wireless = State(initialValue: modes?.settings.wireless ?? .automatic)
        _switchColors = State(initialValue: switchAppearance?.colors ??
            [0x2D2D2D, 0xE6E6E6, 0xFFFFFF, 0xFFFFFF])
        _idleMinutes = State(initialValue: lightingIdle?.minutes ?? 5)
        _disconnectedShutdownMinutes = State(initialValue:
            lightingIdle?.disconnectedShutdownMinutes ?? 0)
        _webUSBPromptEnabled = State(initialValue: webUSBPrompt?.enabled ?? false)
        _autoUSBMode = State(initialValue: autoUSBComputer?.mode ?? .steamInput)
        _autoHostEntries = State(initialValue: autoHostOrder?.entries ?? [])
    }

    var body: some View {
        if let trigger {
            Section("Fitted L/R triggers") {
                Picker("L trigger", selection: $triggerL) {
                    ForEach(HojaFittedTriggerChoice.allCases) { Text($0.title).tag($0) }
                }
                Picker("R trigger", selection: $triggerR) {
                    ForEach(HojaFittedTriggerChoice.allCases) { Text($0.title).tag($0) }
                }
                Button("Prepare trigger change") {
                    prepare("Fitted triggers") {
                        try trigger.targetArchive(left: triggerL, right: triggerR)
                    }
                }.disabled(!canPrepare)
            }
            if let hardware,
               let activation = try? HojaSwitchTriggerActivationSnapshot(
                   archive: snapshot.privateBackup, hardware: hardware, fitted: trigger) {
                HojaUSBTriggerActivationView(snapshot: snapshot, activation: activation,
                                             canPrepare: canPrepare, onTarget: onTarget)
            }
        }
        if let deadzone {
            Section("Stick dead zones") {
                Stepper("Left center: \(Double(zones[0]) / 10, specifier: "%.1f")%",
                        value: $zones[0], in: 0...480, step: 5)
                Stepper("C-stick center: \(Double(zones[1]) / 10, specifier: "%.1f")%",
                        value: $zones[1], in: 0...480, step: 5)
                Stepper("Left edge: \(Double(zones[2]) / 10, specifier: "%.1f")%",
                        value: $zones[2], in: 0...480, step: 5)
                Stepper("C-stick edge: \(Double(zones[3]) / 10, specifier: "%.1f")%",
                        value: $zones[3], in: 0...480, step: 5)
                Button("Prepare dead-zone change") {
                    prepare("Stick dead zones") {
                        try deadzone.targetArchive(HojaDeadzoneTenths(
                            leftCenter: zones[0], rightCenter: zones[1],
                            leftEdge: zones[2], rightEdge: zones[3]))
                    }
                }.disabled(!canPrepare)
            }
        }
        if let curves {
            Section("Stick response") {
                Stepper("Left response: \(Double(curveValues[0]) / 100, specifier: "%.2f")",
                        value: $curveValues[0], in: 50...300, step: 5)
                Stepper("C-stick response: \(Double(curveValues[1]) / 100, specifier: "%.2f")",
                        value: $curveValues[1], in: 50...300, step: 5)
                Button("Prepare response change") {
                    prepare("Stick response") {
                        try curves.targetArchive(HojaAnalogCurves(
                            leftHundredths: curveValues[0],
                            rightHundredths: curveValues[1]))
                    }
                }.disabled(!canPrepare)
            }
        }
        if let snapback {
            Section("Snapback") {
                Picker("Left stick", selection: $snapModes[0]) {
                    ForEach(HojaSnapbackMode.allCases) { Text($0.title).tag($0) }
                }
                Picker("C-stick", selection: $snapModes[1]) {
                    ForEach(HojaSnapbackMode.allCases) { Text($0.title).tag($0) }
                }
                Stepper("Left cutoff: \(Double(snapCutoffs[0]) / 10, specifier: "%.1f") Hz",
                        value: $snapCutoffs[0], in: 300...1500, step: 5)
                    .disabled(snapModes[0] != .lowPass)
                Stepper("C-stick cutoff: \(Double(snapCutoffs[1]) / 10, specifier: "%.1f") Hz",
                        value: $snapCutoffs[1], in: 300...1500, step: 5)
                    .disabled(snapModes[1] != .lowPass)
                Button("Prepare snapback change") {
                    prepare("Snapback") {
                        try snapback.targetArchive(HojaSnapbackSettings(
                            left: snapModes[0], right: snapModes[1],
                            leftCutoffTenthsHz: snapCutoffs[0],
                            rightCutoffTenthsHz: snapCutoffs[1]))
                    }
                }.disabled(!canPrepare)
            }
        }
        if let haptic {
            Section("Vibration") {
                Slider(value: Binding(get: { Double(motorStrength) },
                                      set: { motorStrength = Int($0) }), in: 0...255, step: 1) {
                    Text("Motor strength: \(motorStrength)")
                }
                Toggle("Trigger rumble", isOn: $triggerRumble)
                Button("Prepare vibration change") {
                    prepare("Vibration") {
                        try haptic.targetArchive(HojaHapticSettings(
                            strength: UInt8(motorStrength), triggerRumble: triggerRumble))
                    }
                }.disabled(!canPrepare)
            }
        }
        if let rgb {
            Section("Base lighting") {
                Picker("Effect", selection: $rgbMode) {
                    ForEach(HojaBaseRGBMode.allCases) { Text($0.title).tag($0) }
                }
                Slider(value: Binding(get: { Double(rgbBrightness) },
                                      set: { rgbBrightness = Int($0) }), in: 0...4096, step: 64) {
                    Text("Brightness: \(rgbBrightness)")
                }
                Stepper("Animation speed: \(rgbSpeed) ms", value: $rgbSpeed,
                        in: 300...5000, step: 100)
                Toggle("Idle glow", isOn: $rgbIdle)
                if hardware?.hasGCU1PaletteOrder == true {
                    HStack(spacing: 12) {
                        ForEach(GCULEDGroup.allCases) { group in
                            VStack(spacing: 4) {
                                ColorPicker(group.title, selection: Binding(
                                    get: { HojaUSBColorCodec.color(rgbColors[group.rawValue]) },
                                    set: { rgbColors[group.rawValue] = HojaUSBColorCodec.rgb($0) }))
                                    .labelsHidden()
                                    .accessibilityLabel("\(group.title) LED color")
                                Text(group.title).font(.caption2)
                                    .lineLimit(2).multilineTextAlignment(.center)
                            }.frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.vertical, 6)
                } else {
                    Text("Read the fitted hardware to edit colors on the GC Ultimate V1 six-group layout.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Button("Prepare lighting change") {
                    prepare("Base lighting") {
                        try rgb.targetArchive(HojaBaseRGBSettings(
                            mode: rgbMode, speedMs: UInt16(rgbSpeed),
                            brightness: UInt16(rgbBrightness), idleGlow: rgbIdle),
                            groupColors: rgbColors)
                    }
                }.disabled(!canPrepare)
            }
        }
        if let outputReactive {
            Section("Console output lighting") {
                Toggle("React to transmitted inputs", isOn: $outputEnabled)
                Slider(value: Binding(get: { Double(outputBoost) },
                                      set: { outputBoost = Int($0) }), in: 5...25, step: 1) {
                    Text("Press boost: \(outputBoost)%")
                }
                Slider(value: Binding(get: { Double(outputRelease) },
                                      set: { outputRelease = Int($0) }), in: 50...500, step: 10) {
                    Text("Release fade: \(outputRelease) ms")
                }
                Button("Prepare output lighting change") {
                    prepare("Console output lighting") {
                        try outputReactive.targetArchive(enabled: outputEnabled,
                                                         boostPercent: outputBoost,
                                                         releaseMs: outputRelease)
                    }
                }.disabled(!canPrepare ||
                           (outputEnabled == outputReactive.enabled &&
                            outputBoost == outputReactive.boostPercent &&
                            outputRelease == outputReactive.releaseMs))
                Text("Available only on firmware that advertises GOR1. The preview is configured lighting, not measured live LED output.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        if let lightingIdle {
            Section("Lighting inactivity") {
                Slider(value: Binding(get: { Double(idleMinutes) },
                                      set: { idleMinutes = Int($0) }),
                       in: 1...10, step: 1) {
                    Text("Dim idle lighting after \(idleMinutes) min")
                }
                Button("Prepare lighting timer change") {
                    prepare("Lighting inactivity") {
                        try lightingIdle.targetArchive(minutes: idleMinutes)
                    }
                }.disabled(!canPrepare || idleMinutes == lightingIdle.minutes)
                Text("Lighting dimming is independent of battery protection and powered standby.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if snapshot.device.disconnectedShutdown {
                Section("Disconnected battery timeout") {
                    Picker("Shut off after no connection or input", selection: $disconnectedShutdownMinutes) {
                        Text("Off").tag(0)
                        ForEach([5, 10, 20, 30], id: \.self) { minutes in
                            Text("\(minutes) min").tag(minutes)
                        }
                    }
                    Button("Prepare disconnected timeout change") {
                        prepare("Disconnected battery timeout") {
                            try lightingIdle.targetArchive(
                                minutes: idleMinutes,
                                disconnectedShutdownMinutes: disconnectedShutdownMinutes)
                        }
                    }.disabled(!canPrepare || disconnectedShutdownMinutes ==
                               (lightingIdle.disconnectedShutdownMinutes ?? 0))
                    Text("Applies only when the controller is disconnected and on battery. Console sleep, manual Power shutdown and critical battery protection stay independent.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        if let webUSBPrompt {
            Section("Browser configuration prompt") {
                Toggle("Show configuration invitation when USB connects",
                       isOn: $webUSBPromptEnabled)
                Button("Prepare browser prompt change") {
                    prepare("Browser prompt") {
                        try webUSBPrompt.targetArchive(enabled: webUSBPromptEnabled)
                    }
                }.disabled(!canPrepare || webUSBPromptEnabled == webUSBPrompt.enabled)
                Text("This is the manufacturer's WebUSB notification setting. USB configuration access remains available when the prompt is off.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        if let autoUSBComputer {
            Section("Auto mode on a computer") {
                Picker("USB format", selection: $autoUSBMode) {
                    ForEach(HojaAutoUSBComputerSnapshot.choices) { choice in
                        Text(choice.title).tag(choice)
                    }
                }.pickerStyle(.segmented)
                Button("Prepare computer mode change") {
                    prepare("USB computer mode") {
                        try autoUSBComputer.targetArchive(mode: autoUSBMode)
                    }
                }.disabled(!canPrepare || autoUSBMode == autoUSBComputer.mode)
                Text("Used only when the wired default is Auto and USB is connected to a computer. Choosing Switch Pro can change how a Mac recognizes the controller; hold A while reconnecting to reach configuration mode.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        if let autoHostOrder {
            Section("Automatic wireless search") {
                ForEach(autoHostEntries.indices, id: \.self) { index in
                    HStack {
                        Toggle(autoHostEntries[index].host.title,
                               isOn: Binding(
                                get: { autoHostEntries[index].enabled },
                                set: { value in
                                    autoHostEntries[index] = .init(
                                        host: autoHostEntries[index].host,
                                        enabled: value)
                                }))
                        Spacer()
                        Button("Earlier", systemImage: "arrow.up") {
                            autoHostEntries.swapAt(index, index - 1)
                        }.disabled(index == 0)
                        Button("Later", systemImage: "arrow.down") {
                            autoHostEntries.swapAt(index, index + 1)
                        }.disabled(index == autoHostEntries.count - 1)
                    }
                }
                Button("Prepare wireless search change") {
                    prepare("Automatic wireless search") {
                        try autoHostOrder.targetArchive(entries: autoHostEntries)
                    }
                }.disabled(!canPrepare || autoHostEntries == autoHostOrder.entries ||
                           !autoHostEntries.contains(where: \.enabled))
                Text("Auto mode tries enabled saved hosts in this order. It does not change pairing records. Keep at least one destination enabled; a host without a saved pairing is skipped.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        if let modes {
            Section("Startup mode") {
                Picker("Wired", selection: $wired) {
                    ForEach(HojaDefaultMode.wiredChoices) { Text($0.title).tag($0) }
                }
                Picker("Wireless", selection: $wireless) {
                    ForEach(HojaDefaultMode.wirelessChoices) { Text($0.title).tag($0) }
                }
                Button("Prepare startup-mode change") {
                    prepare("Startup mode") {
                        try modes.targetArchive(HojaDefaultModeSettings(
                            wired: wired, wireless: wireless))
                    }
                }.disabled(!canPrepare)
            }
        }
        if let switchAppearance {
            Section("Switch menu appearance") {
                HStack(spacing: 12) {
                    ForEach(0..<4, id: \.self) { index in
                        VStack(spacing: 4) {
                            ColorPicker(["Body", "Buttons", "Left grip", "Right grip"][index],
                                        selection: Binding(
                                            get: { HojaUSBColorCodec.color(switchColors[index]) },
                                            set: { switchColors[index] = HojaUSBColorCodec.rgb($0) }))
                                .labelsHidden()
                                .accessibilityLabel("Switch menu \(["body", "buttons", "left grip", "right grip"][index]) color")
                            Text(["Body", "Buttons", "Left grip", "Right grip"][index])
                                .font(.caption2)
                        }.frame(maxWidth: .infinity)
                    }
                }
                Text("Colors shown by the Switch. This does not recolor the shell or controller LEDs.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Prepare Switch menu color change") {
                    prepare("Switch menu colors") {
                        try switchAppearance.targetArchive(colors: switchColors)
                    }
                }.disabled(!canPrepare)
            }
        }
        if let error { Text(error).foregroundStyle(.red) }
    }

    private func prepare(_ name: String, make: () throws -> Data) {
        guard canPrepare else { return }
        do {
            let target = try make()
            guard target != snapshot.privateBackup else {
                error = "No \(name.lowercased()) change to save"
                return
            }
            error = nil
            onTarget(name, target)
        } catch {
            self.error = "\(name) value is outside this controller's supported range"
        }
    }
}

private struct HojaUSBTriggerActivationView: View {
    let snapshot: HojaUSBReadSnapshot
    let activation: HojaSwitchTriggerActivationSnapshot
    let canPrepare: Bool
    let onTarget: (String, Data) -> Void

    @State private var leftMode: HojaTriggerActivationMode
    @State private var rightMode: HojaTriggerActivationMode
    @State private var leftValue: Int
    @State private var rightValue: Int
    @State private var error: String?

    init(snapshot: HojaUSBReadSnapshot, activation: HojaSwitchTriggerActivationSnapshot,
         canPrepare: Bool, onTarget: @escaping (String, Data) -> Void) {
        self.snapshot = snapshot
        self.activation = activation
        self.canPrepare = canPrepare
        self.onTarget = onTarget
        _leftMode = State(initialValue: activation.left.mode)
        _rightMode = State(initialValue: activation.right.mode)
        _leftValue = State(initialValue: activation.left.parameter)
        _rightValue = State(initialValue: activation.right.parameter)
    }

    var body: some View {
        Section("Switch analog trigger activation") {
            Picker("L behavior", selection: $leftMode) {
                ForEach(HojaTriggerActivationMode.allCases) { Text($0.title).tag($0) }
            }
            Stepper("L \(leftMode == .rapid ? "release delta" : "threshold"): \(leftValue)",
                    value: $leftValue, in: 0...4095, step: 16)
            Picker("R behavior", selection: $rightMode) {
                ForEach(HojaTriggerActivationMode.allCases) { Text($0.title).tag($0) }
            }
            Stepper("R \(rightMode == .rapid ? "release delta" : "threshold"): \(rightValue)",
                    value: $rightValue, in: 0...4095, step: 16)
            Button("Prepare trigger activation change") {
                do {
                    let left = try HojaTriggerActivation(mode: leftMode, parameter: leftValue)
                    let right = try HojaTriggerActivation(mode: rightMode, parameter: rightValue)
                    let target = try activation.targetArchive(left: left, right: right)
                    guard target != snapshot.privateBackup else {
                        error = "No trigger activation change to save"
                        return
                    }
                    error = nil
                    onTarget("Switch trigger activation", target)
                } catch {
                    self.error = "Trigger value is outside this controller's supported range"
                }
            }.disabled(!canPrepare)
            if let error { Text(error).foregroundStyle(.red) }
        }
    }
}
