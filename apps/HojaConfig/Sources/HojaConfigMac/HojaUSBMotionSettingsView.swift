import HojaConfigCore
import SwiftUI

struct HojaUSBMotionSettingsView: View {
    let snapshot: HojaUSBReadSnapshot
    let canPrepare: Bool
    let onTarget: (String, Data) -> Void

    private let sensitivity: HojaIMUSensitivitySnapshot?
    private let inversion: HojaAxisInversionSnapshot?
    @State private var gyro: [Int]
    @State private var accelerometer: [Int]
    @State private var inverted: [Bool]
    @State private var error: String?

    init(snapshot: HojaUSBReadSnapshot, canPrepare: Bool,
         onTarget: @escaping (String, Data) -> Void) {
        self.snapshot = snapshot
        self.canPrepare = canPrepare
        self.onTarget = onTarget
        let sensitivity = try? HojaIMUSensitivitySnapshot(archive: snapshot.privateBackup)
        let inversion = try? HojaAxisInversionSnapshot(
            archive: snapshot.privateBackup, capabilities: snapshot.analog)
        self.sensitivity = sensitivity
        self.inversion = inversion
        _gyro = State(initialValue: sensitivity?.settings.gyro ?? [100, 100, 100])
        _accelerometer = State(initialValue: sensitivity?.settings.accelerometer ?? [100, 100, 100])
        _inverted = State(initialValue: inversion?.inverted ?? [false, false, false, false])
    }

    var body: some View {
        if let sensitivity {
            Section("Motion sensitivity") {
                ForEach(0..<3, id: \.self) { axis in
                    Stepper("Gyro \(["X", "Y", "Z"][axis]): \(gyro[axis])%",
                            value: $gyro[axis], in: 50...200, step: 5)
                    Stepper("Accelerometer \(["X", "Y", "Z"][axis]): \(accelerometer[axis])%",
                            value: $accelerometer[axis], in: 50...200, step: 5)
                }
                Button("Prepare motion sensitivity change") {
                    prepare("Motion sensitivity") {
                        try sensitivity.targetArchive(HojaIMUSensitivities(
                            gyro: gyro, accelerometer: accelerometer))
                    }
                }.disabled(!canPrepare)
            }
        }
        if let inversion {
            Section("Stick axis directions") {
                ForEach(HojaStickAxis.allCases) { axis in
                    Toggle("Invert \(axis.title)", isOn: $inverted[axis.rawValue])
                        .disabled(!snapshot.analog.supports(axis))
                }
                Button("Prepare direction change") {
                    prepare("Stick direction") {
                        try inversion.targetArchive(inverted: inverted)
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
            self.error = "\(name) is not supported by the detected hardware or firmware"
        }
    }
}
