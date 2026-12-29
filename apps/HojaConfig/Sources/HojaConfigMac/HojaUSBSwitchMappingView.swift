import HojaConfigCore
import SwiftUI

// The editor only prepares a single manufacturer input-block change. The USB
// page then runs its fresh-backup, readback and explicit-confirmation workflow.
struct HojaUSBSwitchMappingView: View {
    let snapshot: HojaUSBReadSnapshot
    let canPrepare: Bool
    let onTarget: (String, Data) -> Void

    private let face: HojaSwitchFaceRemapSnapshot?
    private let digital: [HojaSwitchDigitalInput: HojaSwitchDigitalRemapSnapshot]
    @State private var faceA: HojaSwitchFaceOutput
    @State private var faceX: HojaSwitchFaceOutput
    @State private var faceB: HojaSwitchFaceOutput
    @State private var faceY: HojaSwitchFaceOutput
    @State private var selectedDigital: [HojaSwitchDigitalInput: HojaSwitchDigitalOutput]
    @State private var error: String?

    init(snapshot: HojaUSBReadSnapshot, canPrepare: Bool,
         onTarget: @escaping (String, Data) -> Void) {
        self.snapshot = snapshot
        self.canPrepare = canPrepare
        self.onTarget = onTarget
        let archive = snapshot.privateBackup
        let face = try? HojaSwitchFaceRemapSnapshot(archive: archive)
        self.face = face
        _faceA = State(initialValue: face?.assignments.physicalA ?? .a)
        _faceX = State(initialValue: face?.assignments.physicalX ?? .x)
        _faceB = State(initialValue: face?.assignments.physicalB ?? .b)
        _faceY = State(initialValue: face?.assignments.physicalY ?? .y)
        var available: [HojaSwitchDigitalInput: HojaSwitchDigitalRemapSnapshot] = [:]
        for input in HojaSwitchDigitalInput.allCases {
            available[input] = try? HojaSwitchDigitalRemapSnapshot(archive: archive, input: input)
        }
        digital = available
        _selectedDigital = State(initialValue: available.mapValues(\.output))
    }

    var body: some View {
        if let face {
            Section("Switch face mapping") {
                facePicker("Physical A", value: $faceA)
                facePicker("Physical X", value: $faceX)
                facePicker("Physical B", value: $faceB)
                facePicker("Physical Y", value: $faceY)
                Button("Prepare face mapping") {
                    prepare("Switch face mapping") {
                        try face.targetArchive(HojaSwitchFaceAssignments(
                            physicalA: faceA, physicalX: faceX,
                            physicalB: faceB, physicalY: faceY))
                    }
                }.disabled(!canPrepare)
            }
        }
        if !digital.isEmpty {
            Section("Switch digital mapping") {
                ForEach(HojaSwitchDigitalInput.allCases.filter { digital[$0] != nil }) { input in
                    Picker(input.title, selection: Binding(
                        get: { selectedDigital[input] ?? digital[input]!.output },
                        set: { selectedDigital[input] = $0 })) {
                        ForEach(HojaSwitchDigitalOutput.allCases) { output in
                            Text(output.title).tag(output)
                        }
                    }
                }
                Button("Prepare selected digital mapping") {
                    prepare("Switch digital mapping") {
                        let changed = HojaSwitchDigitalInput.allCases.filter {
                            guard let current = digital[$0], let selected = selectedDigital[$0]
                            else { return false }
                            return current.output != selected
                        }
                        guard changed.count == 1, let input = changed.first,
                              let editor = digital[input], let selected = selectedDigital[input]
                        else { throw HojaProtocolError.invalidState }
                        return try editor.targetArchive(selected)
                    }
                }.disabled(!canPrepare)
                Text("Apply one digital control at a time. Physical boot and recovery chords remain reserved.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        if let error { Text(error).foregroundStyle(.red) }
    }

    private func facePicker(_ title: String, value: Binding<HojaSwitchFaceOutput>) -> some View {
        Picker(title, selection: value) {
            ForEach(HojaSwitchFaceOutput.allCases) { output in
                Text(output.title).tag(output)
            }
        }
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
            self.error = "Select one supported mapping change and try again"
        }
    }
}
