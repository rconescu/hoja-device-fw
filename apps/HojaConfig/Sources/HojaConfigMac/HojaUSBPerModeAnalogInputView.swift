import HojaConfigCore
import SwiftUI

struct HojaUSBPerModeAnalogInputView: View {
    let snapshot: HojaUSBReadSnapshot
    let hardware: HojaUSBHardwareDetails
    let mode: HojaRemapMode
    let canPrepare: Bool
    let onTarget: (String, Data) -> Void
    let preferredPhysicalCode: Int?
    @Binding var copiedSettings: HojaAnalogSettingsPreset?
    @State private var physicalCode: Int
    @State private var outputCode: Int
    @State private var behavior: HojaAnalogButtonBehavior
    @State private var threshold: Int
    @State private var error: String?
    private let available: [HojaPhysicalInput]

    private var current: HojaPerModeAnalogButtonRemapSnapshot? {
        try? HojaPerModeAnalogButtonRemapSnapshot(
            archive: snapshot.privateBackup, device: snapshot.device,
            hardware: hardware, mode: mode, physicalCode: physicalCode)
    }

    private var currentTitle: String {
        guard let current else { return "Unavailable" }
        if current.currentOutput == -1 { return "Disabled" }
        return current.availableOutputs.first(where: { $0.code == current.currentOutput })?.title ??
            "Unavailable on this firmware or analog output"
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
            try? HojaPerModeAnalogButtonRemapSnapshot(
                archive: snapshot.privateBackup, device: snapshot.device,
                hardware: hardware, mode: mode, physicalCode: input.code)
        }
        available = eligible.map(\.physicalInput)
        let first = eligible.first(where: { $0.physicalInput.code == preferredPhysicalCode }) ?? eligible.first
        _physicalCode = State(initialValue: first?.physicalInput.code ?? -1)
        _outputCode = State(initialValue: Self.editableOutput(first))
        _behavior = State(initialValue: first?.currentBehavior ?? .threshold)
        _threshold = State(initialValue: Self.safeThreshold(first?.currentThreshold))
    }

    private static func editableOutput(_ value: HojaPerModeAnalogButtonRemapSnapshot?) -> Int {
        guard let value else { return -2 }
        return value.currentOutput == -1 || value.availableOutputs.contains(where: {
            $0.code == value.currentOutput
        }) ? value.currentOutput : -2
    }

    private static func safeThreshold(_ value: Int?) -> Int {
        guard let value, (128...3968).contains(value) else { return 2048 }
        return value
    }

    var body: some View {
        if let current {
            Text("Analog control → button or D-pad")
                .font(.subheadline.weight(.semibold))
            Picker("Physical analog control", selection: $physicalCode) {
                ForEach(available, id: \.code) { input in
                    Text(input.name.isEmpty ? "Input \(input.code)" : input.name)
                        .tag(input.code)
                }
            }
            .onChange(of: physicalCode) { _, newCode in
                let selected = try? HojaPerModeAnalogButtonRemapSnapshot(
                    archive: snapshot.privateBackup, device: snapshot.device,
                    hardware: hardware, mode: mode, physicalCode: newCode)
                outputCode = Self.editableOutput(selected)
                behavior = selected?.currentBehavior ?? .threshold
                threshold = Self.safeThreshold(selected?.currentThreshold)
            }
            Text("Current: \(currentTitle)")
                .font(.caption).foregroundStyle(.secondary)
            Picker("Sends", selection: $outputCode) {
                Text("Choose button").tag(-2)
                Text("Disabled").tag(-1)
                ForEach(current.availableOutputs) { output in
                    Text(output.title).tag(output.code)
                }
            }
            Picker("Activation", selection: $behavior) {
                ForEach(HojaAnalogButtonBehavior.allCases) { option in
                    Text(option.title).tag(option)
                }
            }.pickerStyle(.segmented)
            HStack {
                Text(behavior == .rapid ? "Travel change" : "Press point")
                Slider(value: Binding(
                    get: { Double(threshold) },
                    set: { threshold = Int($0) }), in: 128...3968, step: 32)
                Text("\(Int((Double(threshold) / 4095 * 100).rounded()))%")
                    .monospacedDigit().frame(width: 44, alignment: .trailing)
            }
            HStack {
                Button("Copy analog settings") {
                    do {
                        copiedSettings = try HojaAnalogSettingsPreset(
                            mode: behavior.rawValue, threshold: threshold,
                            staticOutput: current.currentStaticOutput)
                        error = nil
                    } catch { self.error = "These analog settings cannot be copied" }
                }
                Button("Paste analog settings") {
                    do {
                        guard let copiedSettings else { return }
                        behavior = try copiedSettings.buttonBehavior()
                        threshold = copiedSettings.threshold
                        error = nil
                    } catch { self.error = "Copied full-analog behavior cannot drive a button" }
                }.disabled(copiedSettings == nil)
            }
            Text("Copies behavior and activation only; the destination mapping stays selected.")
                .font(.caption).foregroundStyle(.secondary)
            Button("Prepare analog mapping") {
                do {
                    let target = try current.targetArchive(
                        output: outputCode, behavior: behavior, threshold: threshold)
                    guard target != snapshot.privateBackup else {
                        error = "No mapping change to save"
                        return
                    }
                    error = nil
                    onTarget("\(mode.title) \(current.physicalInput.name) analog mapping", target)
                } catch { self.error = "This analog mapping is unavailable" }
            }.disabled(!canPrepare || outputCode == -2)
        } else {
            Text("No compatible analog controls in this mode")
                .foregroundStyle(.secondary)
        }
        if let error { Text(error).foregroundStyle(.red) }
    }
}
