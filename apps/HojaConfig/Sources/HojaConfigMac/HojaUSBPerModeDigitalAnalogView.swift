import HojaConfigCore
import SwiftUI

struct HojaUSBPerModeDigitalAnalogView: View {
    let snapshot: HojaUSBReadSnapshot
    let hardware: HojaUSBHardwareDetails
    let mode: HojaRemapMode
    let canPrepare: Bool
    let onTarget: (String, Data) -> Void
    let preferredPhysicalCode: Int?
    @State private var physicalCode: Int
    @State private var outputCode: Int
    @State private var outputLevel: Int
    @State private var error: String?
    private let available: [HojaPhysicalInput]

    private var current: HojaPerModeDigitalAnalogRemapSnapshot? {
        try? HojaPerModeDigitalAnalogRemapSnapshot(
            archive: snapshot.privateBackup, device: snapshot.device,
            hardware: hardware, mode: mode, physicalCode: physicalCode)
    }

    init(snapshot: HojaUSBReadSnapshot, hardware: HojaUSBHardwareDetails,
         mode: HojaRemapMode, canPrepare: Bool,
         onTarget: @escaping (String, Data) -> Void,
         preferredPhysicalCode: Int? = nil) {
        self.snapshot = snapshot
        self.hardware = hardware
        self.mode = mode
        self.canPrepare = canPrepare
        self.onTarget = onTarget
        self.preferredPhysicalCode = preferredPhysicalCode
        let eligible = hardware.inputs.compactMap { input in
            try? HojaPerModeDigitalAnalogRemapSnapshot(
                archive: snapshot.privateBackup, device: snapshot.device,
                hardware: hardware, mode: mode, physicalCode: input.code)
        }
        available = eligible.map(\.physicalInput)
        let first = eligible.first(where: { $0.physicalInput.code == preferredPhysicalCode }) ?? eligible.first
        _physicalCode = State(initialValue: first?.physicalInput.code ?? -1)
        _outputCode = State(initialValue: Self.editableOutput(first))
        _outputLevel = State(initialValue: Self.safeLevel(first?.currentStaticOutput))
    }

    private static func editableOutput(_ value: HojaPerModeDigitalAnalogRemapSnapshot?) -> Int {
        guard let value else { return -2 }
        return value.availableOutputs.contains(where: { $0.code == value.currentOutput })
            ? value.currentOutput : -2
    }

    private static func safeLevel(_ value: Int?) -> Int {
        guard let value, (0...4096).contains(value) else { return 4096 }
        return value
    }

    private var minimumOutput: Int {
        mode == .gamecube && (outputCode == 12 || outputCode == 13) ? 784 : 0
    }

    var body: some View {
        if let current {
            Text("Button → analog output")
                .font(.subheadline.weight(.semibold))
            Picker("Physical button", selection: $physicalCode) {
                ForEach(available, id: \.code) { input in
                    Text(input.name.isEmpty ? "Input \(input.code)" : input.name)
                        .tag(input.code)
                }
            }
            .onChange(of: physicalCode) { _, code in
                let selected = try? HojaPerModeDigitalAnalogRemapSnapshot(
                    archive: snapshot.privateBackup, device: snapshot.device,
                    hardware: hardware, mode: mode, physicalCode: code)
                outputCode = Self.editableOutput(selected)
                outputLevel = Self.safeLevel(selected?.currentStaticOutput)
            }
            Text("Current: \(current.availableOutputs.first(where: { $0.code == current.currentOutput })?.title ?? "Button or disabled")")
                .font(.caption).foregroundStyle(.secondary)
            Picker("Analog destination", selection: $outputCode) {
                Text("Choose analog destination").tag(-2)
                ForEach(current.availableOutputs) { output in
                    Text(output.title).tag(output.code)
                }
            }
            .onChange(of: outputCode) { _, _ in
                outputLevel = max(outputLevel, minimumOutput)
            }
            HStack {
                Text("Output when pressed")
                Slider(value: Binding(
                    get: { Double(outputLevel) },
                    set: { outputLevel = Int($0) }),
                       in: Double(minimumOutput)...4096, step: 32)
                Text("\(Int((Double(outputLevel) / 4096 * 100).rounded()))%")
                    .monospacedDigit().frame(width: 44, alignment: .trailing)
            }
            Button("Prepare analog button mapping") {
                do {
                    let target = try current.targetArchive(
                        output: outputCode, staticOutput: outputLevel)
                    guard target != snapshot.privateBackup else {
                        error = "No mapping change to save"
                        return
                    }
                    error = nil
                    onTarget("\(mode.title) \(current.physicalInput.name) analog output", target)
                } catch { self.error = "This analog output is unavailable" }
            }.disabled(!canPrepare || outputCode == -2)
        } else if !mode.analogOutputChoices.isEmpty {
            Text("No compatible digital controls in this mode")
                .foregroundStyle(.secondary)
        }
        if let error { Text(error).foregroundStyle(.red) }
    }
}
