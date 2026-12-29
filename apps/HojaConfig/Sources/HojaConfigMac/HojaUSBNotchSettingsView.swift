import HojaConfigCore
import SwiftUI

// One fitted notch at a time. The core snapshot validates the whole map and
// prepares a bound archive; the parent owns backup confirmation and USB save.
struct HojaUSBNotchSettingsView: View {
    let snapshot: HojaUSBReadSnapshot
    let preferRightStick: Bool
    let canPrepare: Bool
    let onTarget: (String, Data) -> Void
    @State private var rightStick: Bool
    @State private var index = 0
    @State private var angleHundredths: Int
    @State private var distance: Int
    @State private var snapTenths: Int
    @State private var error: String?

    init(snapshot: HojaUSBReadSnapshot, preferRightStick: Bool = false,
         canPrepare: Bool, onTarget: @escaping (String, Data) -> Void) {
        self.snapshot = snapshot
        self.preferRightStick = preferRightStick
        self.canPrepare = canPrepare
        self.onTarget = onTarget
        let initial = try? HojaNotchSnapSnapshot(
            archive: snapshot.privateBackup, rightStick: preferRightStick, index: 0)
        _rightStick = State(initialValue: preferRightStick)
        _angleHundredths = State(initialValue: Int(((initial?.outputAngle ?? 0) * 100).rounded()))
        _distance = State(initialValue: Int((initial?.outputDistance ?? 0).rounded()))
        _snapTenths = State(initialValue: initial?.snapTenths ?? 0)
    }

    private var current: HojaNotchSnapSnapshot? {
        try? HojaNotchSnapSnapshot(archive: snapshot.privateBackup,
                                   rightStick: rightStick, index: index)
    }

    private var availableIndices: [Int] {
        (0..<16).filter {
            (try? HojaNotchSnapSnapshot(archive: snapshot.privateBackup,
                                        rightStick: rightStick, index: $0)) != nil
        }
    }

    private var target: Data? {
        guard let current else { return nil }
        return try? current.targetArchive(snapTenths: snapTenths,
                                          outputAngleHundredths: angleHundredths,
                                          outputDistance: distance)
    }

    private func loadCurrent() {
        guard let current else {
            error = "This angle map needs the official HHL editor"
            return
        }
        angleHundredths = Int((current.outputAngle * 100).rounded())
        distance = Int(current.outputDistance.rounded())
        snapTenths = current.snapTenths
        error = nil
    }

    var body: some View {
        Section("Joystick notch tuning") {
            Picker("Stick", selection: $rightStick) {
                Text("Left").tag(false)
                Text("C-stick").tag(true)
            }
            Picker("Notch", selection: $index) {
                ForEach(availableIndices, id: \.self) { slot in
                    Text("Notch \(slot + 1)").tag(slot)
                }
            }
            if let current {
                NotchDirectionPreview(inputAngle: current.inputAngle,
                                      outputAngle: Double(angleHundredths) / 100,
                                      snapAngle: Double(snapTenths) / 10)
                    .frame(height: 156)
                HStack(spacing: 16) {
                    Label("Physical \(current.inputAngle, specifier: "%.2f")°",
                          systemImage: "circle.fill").foregroundStyle(.secondary)
                    Label("Output \(Double(angleHundredths) / 100, specifier: "%.2f")°",
                          systemImage: "circle.fill").foregroundStyle(.orange)
                }
                .font(.caption)
                Stepper("Output angle: \(Double(angleHundredths) / 100, specifier: "%.2f")°",
                        value: $angleHundredths, in: current.outputAngleRangeHundredths)
                Stepper("Output distance: \(distance)", value: $distance, in: 0...3072)
                Stepper("Snap zone: \(Double(snapTenths) / 10, specifier: "%.1f")°",
                        value: $snapTenths, in: 0...450)
                Button("Prepare notch change") {
                    guard let target, target != snapshot.privateBackup else { return }
                    onTarget("\(rightStick ? "C-stick" : "Left stick") notch \(index + 1)",
                             target)
                }
                .disabled(!canPrepare || target == nil || target == snapshot.privateBackup)
            } else {
                Text("No compatible ordered notch map in this settings backup")
                    .foregroundStyle(.secondary)
            }
            if let error { Text(error).foregroundStyle(.red) }
            Text("The physical calibration point stays unchanged. The complete angle map is checked before the existing guarded USB save.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .onChange(of: rightStick) { _, _ in
            index = 0
            loadCurrent()
        }
        .onChange(of: index) { _, _ in loadCurrent() }
        .onChange(of: preferRightStick) { _, preferred in rightStick = preferred }
    }
}

private struct NotchDirectionPreview: View {
    let inputAngle: Double
    let outputAngle: Double
    let snapAngle: Double

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) * 0.37
            let circle = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                                width: radius * 2, height: radius * 2))
            context.stroke(circle, with: .color(.secondary.opacity(0.4)), lineWidth: 1)
            func ray(_ angle: Double, color: Color, width: CGFloat) {
                let radians = angle * .pi / 180
                var path = Path()
                path.move(to: center)
                path.addLine(to: CGPoint(x: center.x + radius * CGFloat(cos(radians)),
                                         y: center.y - radius * CGFloat(sin(radians))))
                context.stroke(path, with: .color(color), lineWidth: width)
            }
            ray(inputAngle, color: .secondary, width: 2)
            ray(outputAngle - snapAngle, color: .orange.opacity(0.35), width: 1)
            ray(outputAngle + snapAngle, color: .orange.opacity(0.35), width: 1)
            ray(outputAngle, color: .orange, width: 3)
        }
        .accessibilityLabel("Physical notch \(inputAngle, specifier: "%.2f") degrees; output \(outputAngle, specifier: "%.2f") degrees; snap zone \(snapAngle, specifier: "%.1f") degrees")
    }
}
