import HojaConfigCore
import SwiftUI

struct HojaUSBPerModeAnalogOutputView: View {
    let snapshot: HojaUSBReadSnapshot
    let hardware: HojaUSBHardwareDetails
    let mode: HojaRemapMode
    let canPrepare: Bool
    let onTarget: (String, Data) -> Void
    let preferredPhysicalCode: Int?
    @Binding var copiedSettings: HojaAnalogSettingsPreset?
    @State private var physicalCode: Int
    @State private var outputCode: Int
    @State private var behavior: HojaAnalogOutputBehavior
    @State private var threshold: Int
    @State private var staticOutput: Int
    @State private var error: String?
    private let available: [HojaPhysicalInput]

    private var current: HojaPerModeAnalogOutputRemapSnapshot? {
        try? HojaPerModeAnalogOutputRemapSnapshot(
            archive: snapshot.privateBackup, device: snapshot.device,
            hardware: hardware, mode: mode, physicalCode: physicalCode)
    }

    init(snapshot: HojaUSBReadSnapshot, hardware: HojaUSBHardwareDetails,
         mode: HojaRemapMode, canPrepare: Bool,
         onTarget: @escaping (String, Data) -> Void,
         copiedSettings: Binding<HojaAnalogSettingsPreset?> = .constant(nil),
         preferredPhysicalCode: Int? = nil) {
        self.snapshot = snapshot
        self.hardware = hardware
        self.mode = mode
        self.canPrepare = canPrepare
        self.onTarget = onTarget
        self.preferredPhysicalCode = preferredPhysicalCode
        _copiedSettings = copiedSettings
        let eligible = hardware.inputs.compactMap { input in
            try? HojaPerModeAnalogOutputRemapSnapshot(
                archive: snapshot.privateBackup, device: snapshot.device,
                hardware: hardware, mode: mode, physicalCode: input.code)
        }
        available = eligible.map(\.physicalInput)
        let first = eligible.first(where: { $0.physicalInput.code == preferredPhysicalCode }) ?? eligible.first
        _physicalCode = State(initialValue: first?.physicalInput.code ?? -1)
        _outputCode = State(initialValue: Self.editableOutput(first))
        _behavior = State(initialValue: first?.currentBehavior ?? .passthrough)
        _threshold = State(initialValue: Self.safeThreshold(first?.currentThreshold))
        _staticOutput = State(initialValue: Self.safeStaticOutput(first?.currentStaticOutput))
    }

    private static func editableOutput(_ value: HojaPerModeAnalogOutputRemapSnapshot?) -> Int {
        guard let value else { return -2 }
        return value.availableOutputs.contains(where: { $0.code == value.currentOutput })
            ? value.currentOutput : -2
    }

    private static func safeThreshold(_ value: Int?) -> Int {
        guard let value, (128...3968).contains(value) else { return 2048 }
        return value
    }

    private static func safeStaticOutput(_ value: Int?) -> Int {
        guard let value, (0...4096).contains(value) else { return 4096 }
        return value
    }

    private var minimumOutput: Int {
        mode == .gamecube && (outputCode == 12 || outputCode == 13)
            && behavior != .passthrough ? 784 : 0
    }

    var body: some View {
        if let current {
            Text("Analog control → analog output")
                .font(.subheadline.weight(.semibold))
            Picker("Physical analog control", selection: $physicalCode) {
                ForEach(available, id: \.code) { input in
                    Text(input.name.isEmpty ? "Input \(input.code)" : input.name)
                        .tag(input.code)
                }
            }
            .onChange(of: physicalCode) { _, code in
                let selected = try? HojaPerModeAnalogOutputRemapSnapshot(
                    archive: snapshot.privateBackup, device: snapshot.device,
                    hardware: hardware, mode: mode, physicalCode: code)
                outputCode = Self.editableOutput(selected)
                behavior = selected?.currentBehavior ?? .passthrough
                threshold = Self.safeThreshold(selected?.currentThreshold)
                staticOutput = Self.safeStaticOutput(selected?.currentStaticOutput)
            }
            Text("Current: \(current.availableOutputs.first(where: { $0.code == current.currentOutput })?.title ?? "Button, disabled, or advanced")")
                .font(.caption).foregroundStyle(.secondary)
            Picker("Analog destination", selection: $outputCode) {
                Text("Choose analog destination").tag(-2)
                ForEach(current.availableOutputs) { output in
                    Text(output.title).tag(output.code)
                }
            }
            .onChange(of: outputCode) { _, _ in
                staticOutput = max(staticOutput, minimumOutput)
            }
            Picker("Output behavior", selection: $behavior) {
                ForEach(HojaAnalogOutputBehavior.allCases) { option in
                    Text(option.title).tag(option)
                }
            }.pickerStyle(.segmented)
                .onChange(of: behavior) { _, _ in
                    staticOutput = max(staticOutput, minimumOutput)
                }
            if behavior != .passthrough {
                HStack {
                    Text(behavior == .rapid ? "Travel change" : "Press point")
                    Slider(value: Binding(
                        get: { Double(threshold) },
                        set: { threshold = Int($0) }), in: 128...3968, step: 32)
                    Text("\(Int((Double(threshold) / 4095 * 100).rounded()))%")
                        .monospacedDigit().frame(width: 44, alignment: .trailing)
                }
                HStack {
                    Text("Output when active")
                    Slider(value: Binding(
                        get: { Double(staticOutput) },
                        set: { staticOutput = Int($0) }),
                           in: Double(minimumOutput)...4096, step: 32)
                    Text("\(Int((Double(staticOutput) / 4096 * 100).rounded()))%")
                        .monospacedDigit().frame(width: 44, alignment: .trailing)
                }
            }
            HStack {
                Button("Copy analog settings") {
                    do {
                        copiedSettings = try HojaAnalogSettingsPreset(
                            mode: behavior.rawValue, threshold: threshold,
                            staticOutput: staticOutput)
                        error = nil
                    } catch { self.error = "These analog settings cannot be copied" }
                }
                Button("Paste analog settings") {
                    do {
                        guard let copiedSettings else { return }
                        let pasted = try copiedSettings.analogBehavior(
                            minimumOutput: mode == .gamecube &&
                                (outputCode == 12 || outputCode == 13) &&
                                copiedSettings.mode != HojaAnalogOutputBehavior.passthrough.rawValue
                                ? 784 : 0)
                        behavior = pasted
                        threshold = copiedSettings.threshold
                        staticOutput = copiedSettings.staticOutput
                        error = nil
                    } catch { self.error = "Copied output level is unavailable for this destination" }
                }.disabled(copiedSettings == nil || outputCode == -2)
            }
            Text("Copies behavior, activation and output level; the destination mapping stays selected.")
                .font(.caption).foregroundStyle(.secondary)
            Button("Prepare analog routing") {
                do {
                    let target = try current.targetArchive(
                        output: outputCode, behavior: behavior,
                        threshold: threshold, staticOutput: staticOutput)
                    guard target != snapshot.privateBackup else {
                        error = "No mapping change to save"
                        return
                    }
                    error = nil
                    onTarget("\(mode.title) \(current.physicalInput.name) analog routing", target)
                } catch { self.error = "This analog routing is unavailable" }
            }.disabled(!canPrepare || outputCode == -2)
        } else if !mode.analogOutputChoices.isEmpty {
            Text("No compatible analog controls in this mode")
                .foregroundStyle(.secondary)
        }
        if let error { Text(error).foregroundStyle(.red) }
    }
}
