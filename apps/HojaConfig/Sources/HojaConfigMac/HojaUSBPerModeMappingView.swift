import HojaConfigCore
import SwiftUI

struct HojaUSBPerModeMappingView: View {
    let snapshot: HojaUSBReadSnapshot
    let hardware: HojaUSBHardwareDetails
    let preferredPhysicalCode: Int?
    let canPrepare: Bool
    let onTarget: (String, Data) -> Void
    let onReset: (HojaRemapMode) -> Void
    @State private var mode: HojaRemapMode = .switchPro
    @State private var route = 0
    @State private var copiedAnalogSettings: HojaAnalogSettingsPreset?

    init(snapshot: HojaUSBReadSnapshot, hardware: HojaUSBHardwareDetails,
         preferredPhysicalCode: Int? = nil, canPrepare: Bool,
         onTarget: @escaping (String, Data) -> Void,
         onReset: @escaping (HojaRemapMode) -> Void) {
        self.snapshot = snapshot
        self.hardware = hardware
        self.preferredPhysicalCode = preferredPhysicalCode
        self.canPrepare = canPrepare
        self.onTarget = onTarget
        self.onReset = onReset
        _route = State(initialValue: hardware.inputs.first(where: {
            $0.code == preferredPhysicalCode
        }).map { $0.type == 1 ? 0 : 3 } ?? 0)
    }

    private var modes: [HojaRemapMode] {
        HojaRemapMode.allCases.filter {
            $0.isSupported(device: snapshot.device, hardware: hardware)
        }
    }

    var body: some View {
        Section("Per-mode input remapping") {
            Picker("Controller mode", selection: $mode) {
                ForEach(modes) { item in Text(item.title).tag(item) }
            }
            Button("Reset \(mode.title) mapping to controller defaults") {
                onReset(mode)
            }.disabled(!canPrepare)
            Picker("Input route", selection: $route) {
                Text("Button").tag(0)
                Text("Button → analog").tag(1)
                Text("Analog → button").tag(2)
                Text("Analog → analog").tag(3)
            }
            .pickerStyle(.segmented)
            Group {
                switch route {
                case 1:
                    HojaUSBPerModeDigitalAnalogView(snapshot: snapshot, hardware: hardware,
                                                    mode: mode, canPrepare: canPrepare,
                                                    onTarget: onTarget,
                                                    preferredPhysicalCode: preferredPhysicalCode)
                case 2:
                    HojaUSBPerModeAnalogInputView(snapshot: snapshot, hardware: hardware,
                                                  mode: mode, canPrepare: canPrepare,
                                                  onTarget: onTarget,
                                                  copiedSettings: $copiedAnalogSettings,
                                                  preferredPhysicalCode: preferredPhysicalCode)
                case 3:
                    HojaUSBPerModeAnalogOutputView(snapshot: snapshot, hardware: hardware,
                                                   mode: mode, canPrepare: canPrepare,
                                                   onTarget: onTarget,
                                                   copiedSettings: $copiedAnalogSettings,
                                                   preferredPhysicalCode: preferredPhysicalCode)
                default:
                    HojaUSBPerModeInputView(snapshot: snapshot, hardware: hardware,
                                            mode: mode, canPrepare: canPrepare,
                                            onTarget: onTarget,
                                            preferredPhysicalCode: preferredPhysicalCode)
                }
            }
            .id("\(mode.id)-\(route)-\(preferredPhysicalCode ?? -1)")
            Text("Activation is limited to 3–97% travel. HOME, Power and controls not fitted to this controller remain outside this editor. Settings already on the device are preserved until you save a reviewed change.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .onChange(of: preferredPhysicalCode) { _, code in
            guard let input = hardware.inputs.first(where: { $0.code == code }) else { return }
            route = input.type == 1 ? 0 : 3
        }
    }
}

private struct HojaUSBPerModeInputView: View {
    let snapshot: HojaUSBReadSnapshot
    let hardware: HojaUSBHardwareDetails
    let mode: HojaRemapMode
    let canPrepare: Bool
    let onTarget: (String, Data) -> Void
    let preferredPhysicalCode: Int?
    @State private var physicalCode: Int
    @State private var outputCode: Int
    @State private var error: String?

    private let available: [HojaPhysicalInput]
    private let outputOwners: [Int: [HojaPhysicalInput]]

    private static func editableOutput(_ output: Int,
                                       choices: [HojaRemapOutput]) -> Int {
        output == -1 || choices.contains(where: { $0.code == output })
            ? output : -2
    }

    private var current: HojaPerModeDigitalRemapSnapshot? {
        try? HojaPerModeDigitalRemapSnapshot(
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
         preferredPhysicalCode: Int? = nil) {
        self.snapshot = snapshot
        self.hardware = hardware
        self.mode = mode
        self.canPrepare = canPrepare
        self.onTarget = onTarget
        self.preferredPhysicalCode = preferredPhysicalCode
        let eligible = hardware.inputs.compactMap { input in
            try? HojaPerModeDigitalRemapSnapshot(
                archive: snapshot.privateBackup, device: snapshot.device,
                hardware: hardware, mode: mode, physicalCode: input.code)
        }
        available = eligible.map(\.physicalInput)
        outputOwners = Dictionary(grouping: eligible.filter { $0.currentOutput >= 0 },
                                  by: \.currentOutput)
            .mapValues { $0.map(\.physicalInput) }
        let first = eligible.first(where: { $0.physicalInput.code == preferredPhysicalCode }) ?? eligible.first
        _physicalCode = State(initialValue: first?.physicalInput.code ?? -1)
        _outputCode = State(initialValue: Self.editableOutput(
            first?.currentOutput ?? -2, choices: first?.availableOutputs ?? []))
    }

    var body: some View {
        if let current {
            Picker("Physical control", selection: $physicalCode) {
                ForEach(available, id: \.code) { input in
                    Text(input.name.isEmpty ? "Input \(input.code)" : input.name)
                        .tag(input.code)
                }
            }
            .onChange(of: physicalCode) { _, newCode in
                let selected = try? HojaPerModeDigitalRemapSnapshot(
                    archive: snapshot.privateBackup, device: snapshot.device,
                    hardware: hardware, mode: mode,
                    physicalCode: newCode)
                outputCode = Self.editableOutput(selected?.currentOutput ?? -2,
                                                 choices: selected?.availableOutputs ?? [])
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
            let otherOwners = (outputOwners[outputCode] ?? []).filter {
                $0.code != physicalCode
            }
            if !otherOwners.isEmpty {
                Text("Also sent by \(otherOwners.map { $0.name.isEmpty ? "Input \($0.code)" : $0.name }.joined(separator: ", "))")
                    .font(.caption).foregroundStyle(.orange)
            }
            Button("Prepare mapping change") {
                do {
                    let target = try current.targetArchive(output: outputCode)
                    guard target != snapshot.privateBackup else {
                        error = "No mapping change to save"
                        return
                    }
                    error = nil
                    onTarget("\(mode.title) \(current.physicalInput.name) mapping", target)
                } catch {
                    self.error = "This output is unavailable for this mode"
                }
            }.disabled(!canPrepare || outputCode == -2)
        } else {
            Text("No compatible digital controls in this mode")
                .foregroundStyle(.secondary)
        }
        if let error { Text(error).foregroundStyle(.red) }
    }
}
