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
    @State private var editWholeMap = false
    @State private var mapIndex = 0
    @State private var mapPoints: [HojaNotchOutputPoint]
    @State private var error: String?

    init(snapshot: HojaUSBReadSnapshot, preferRightStick: Bool = false,
         initialWholeMap: Bool = false, canPrepare: Bool,
         onTarget: @escaping (String, Data) -> Void) {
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
        _editWholeMap = State(initialValue: initialWholeMap)
        _mapPoints = State(initialValue: (try? HojaNotchOutputMap(
            archive: snapshot.privateBackup, rightStick: preferRightStick))?.points ?? [])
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

    private var currentMap: HojaNotchOutputMap? {
        try? HojaNotchOutputMap(archive: snapshot.privateBackup,
                                rightStick: rightStick)
    }

    private func loadCurrent() {
        guard let current else {
            error = "This angle map needs the official HHL editor"
            return
        }
        angleHundredths = Int((current.outputAngle * 100).rounded())
        distance = Int(current.outputDistance.rounded())
        snapTenths = current.snapTenths
        mapPoints = currentMap?.points ?? []
        mapIndex = 0
        error = nil
    }

    var body: some View {
        Section("Joystick notch tuning") {
            Picker("Stick", selection: $rightStick) {
                Text("Left").tag(false)
                Text("C-stick").tag(true)
            }
            Toggle("Edit complete output map", isOn: $editWholeMap)
            if editWholeMap, let map = currentMap,
               mapPoints.count == map.points.count, !mapPoints.isEmpty {
                let candidate = try? map.targetArchive(points: mapPoints)
                NotchOutputMapPreview(physicalAngles: map.physicalAngles,
                                      points: mapPoints, selected: mapIndex,
                                      onOutputDrag: { degrees in
                    mapPoints[mapIndex].angleHundredths = Int((degrees * 100).rounded())
                })
                .frame(height: 180)
                Picker("Notch", selection: $mapIndex) {
                    ForEach(mapPoints.indices, id: \.self) { slot in
                        Text("Notch \(slot + 1)").tag(slot)
                    }
                }
                let point = $mapPoints[mapIndex]
                Stepper("Output angle: \(Double(mapPoints[mapIndex].angleHundredths) / 100, specifier: "%.2f")°",
                        value: point.angleHundredths, in: 0...35999)
                Stepper("Output distance: \(mapPoints[mapIndex].distance)",
                        value: point.distance, in: 0...3072)
                Stepper("Snap zone: \(Double(mapPoints[mapIndex].snapTenths) / 10, specifier: "%.1f")°",
                        value: point.snapTenths, in: 0...450)
                if candidate == nil {
                    Text("Output angles must remain in order and all values must be valid.")
                        .font(.caption).foregroundStyle(.red)
                }
                Button("Prepare complete map change") {
                    guard let candidate, candidate != snapshot.privateBackup else { return }
                    onTarget("\(rightStick ? "C-stick" : "Left stick") output map", candidate)
                }
                .disabled(!canPrepare || candidate == nil || candidate == snapshot.privateBackup)
            } else if editWholeMap {
                Text("No compatible ordered notch map in this settings backup")
                    .foregroundStyle(.secondary)
            } else {
            Picker("Notch", selection: $index) {
                ForEach(availableIndices, id: \.self) { slot in
                    Text("Notch \(slot + 1)").tag(slot)
                }
            }
            if let current {
                let candidate = try? current.targetArchive(
                    snapTenths: snapTenths,
                    outputAngleHundredths: angleHundredths,
                    outputDistance: distance)
                NotchDirectionPreview(inputAngle: current.inputAngle,
                                      outputAngle: Double(angleHundredths) / 100,
                                      snapAngle: Double(snapTenths) / 10,
                                      onOutputDrag: { degrees in
                    let candidate = Int((degrees * 100).rounded())
                    angleHundredths = min(
                        max(candidate, current.outputAngleRangeHundredths.lowerBound),
                        current.outputAngleRangeHundredths.upperBound)
                })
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
                    guard let candidate, candidate != snapshot.privateBackup else { return }
                    onTarget("\(rightStick ? "C-stick" : "Left stick") notch \(index + 1)",
                             candidate)
                }
                .disabled(!canPrepare || candidate == nil || candidate == snapshot.privateBackup)
            } else {
                Text("No compatible ordered notch map in this settings backup")
                    .foregroundStyle(.secondary)
            }
            }
            if let error { Text(error).foregroundStyle(.red) }
            Text("Physical calibration points stay unchanged. The whole map is checked before the existing guarded USB save.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .onChange(of: rightStick) { _, _ in
            index = 0
            loadCurrent()
        }
        .onChange(of: index) { _, _ in loadCurrent() }
        .onChange(of: preferRightStick) { _, preferred in rightStick = preferred }
        .onChange(of: snapshot.privateBackup) { _, _ in loadCurrent() }
    }
}

private struct NotchOutputMapPreview: View {
    let physicalAngles: [Double]
    let points: [HojaNotchOutputPoint]
    let selected: Int
    let onOutputDrag: (Double) -> Void

    var body: some View {
        GeometryReader { geometry in
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = min(size.width, size.height) * 0.4
                let circle = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                                    width: radius * 2, height: radius * 2))
                context.stroke(circle, with: .color(.secondary.opacity(0.35)), lineWidth: 1)
                func ray(_ angle: Double, color: Color, width: CGFloat) {
                    let radians = angle * .pi / 180
                    var path = Path()
                    path.move(to: center)
                    path.addLine(to: CGPoint(x: center.x + radius * CGFloat(cos(radians)),
                                             y: center.y - radius * CGFloat(sin(radians))))
                    context.stroke(path, with: .color(color), lineWidth: width)
                }
                for angle in physicalAngles { ray(angle, color: .secondary.opacity(0.22), width: 1) }
                for point in points {
                    ray(Double(point.angleHundredths) / 100,
                        color: point.index == selected ? .orange : .blue.opacity(0.45),
                        width: point.index == selected ? 3 : 1.5)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                if let angle = NotchDirectionPreview.angle(at: value.location,
                                                           in: geometry.size) {
                    onOutputDrag(angle)
                }
            })
        }
        .accessibilityLabel("Complete output map, notch \(selected + 1) selected; gray rays show physical calibration, blue rays show output directions")
    }
}

struct NotchDirectionPreview: View {
    let inputAngle: Double
    let outputAngle: Double
    let snapAngle: Double
    let onOutputDrag: (Double) -> Void

    static func angle(at point: CGPoint, in size: CGSize) -> Double? {
        let dx = Double(point.x - size.width / 2)
        let dy = Double(size.height / 2 - point.y)
        guard hypot(dx, dy) >= 12 else { return nil }
        let degrees = atan2(dy, dx) * 180 / .pi
        return degrees < 0 ? degrees + 360 : degrees
    }

    var body: some View {
        GeometryReader { geometry in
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
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                if let degrees = Self.angle(at: value.location, in: geometry.size) {
                    onOutputDrag(degrees)
                }
            })
        }
        .accessibilityLabel("Physical notch \(inputAngle, specifier: "%.2f") degrees; output \(outputAngle, specifier: "%.2f") degrees; snap zone \(snapAngle, specifier: "%.1f") degrees")
    }
}
