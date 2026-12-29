import HojaConfigCore
import SwiftUI

/// Diagnostic view of the manufacturer's USB/BLE stick-processing report.
/// Gray is raw travel; orange is the value after configured dead zones.
public struct HojaStickTravelPlot: View {
    public let report: HojaLiveInputReport

    public init(report: HojaLiveInputReport) {
        self.report = report
    }

    public var body: some View {
        if report.mode == .joysticks,
           report.sticksBeforeDeadzone.count == 4,
           report.sticksAfterDeadzone.count == 4 {
            VStack(spacing: 9) {
                HStack(spacing: 22) {
                    plot("Left stick", offset: 0)
                    plot("C-stick", offset: 2)
                }
                HStack(spacing: 14) {
                    Label("Raw", systemImage: "circle.fill")
                        .foregroundStyle(.gray)
                    Label("After dead zone", systemImage: "circle.fill")
                        .foregroundStyle(.orange)
                }
                .font(.caption)
            }
            .accessibilityElement(children: .contain)
        }
    }

    private func plot(_ title: String, offset: Int) -> some View {
        VStack(spacing: 7) {
            Text(title).font(.caption.weight(.medium))
            GeometryReader { geometry in
                let size = min(geometry.size.width, geometry.size.height)
                let inset: CGFloat = 12
                let travel = max(0, size - 2 * inset)
                let rawX = position(report.sticksBeforeDeadzone[offset], inset, travel)
                let rawY = position(4095 - report.sticksBeforeDeadzone[offset + 1], inset, travel)
                let sentX = position(report.sticksAfterDeadzone[offset], inset, travel)
                let sentY = position(4095 - report.sticksAfterDeadzone[offset + 1], inset, travel)
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.primary.opacity(0.035))
                        .overlay(RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.primary.opacity(0.18), lineWidth: 1))
                    Path { path in
                        path.move(to: CGPoint(x: size / 2, y: inset))
                        path.addLine(to: CGPoint(x: size / 2, y: size - inset))
                        path.move(to: CGPoint(x: inset, y: size / 2))
                        path.addLine(to: CGPoint(x: size - inset, y: size / 2))
                    }.stroke(Color.primary.opacity(0.16), lineWidth: 1)
                    Circle().fill(.gray.opacity(0.72)).frame(width: 11, height: 11)
                        .position(x: rawX, y: rawY)
                    Circle().fill(.orange).frame(width: 10, height: 10)
                        .overlay(Circle().stroke(.white, lineWidth: 1))
                        .position(x: sentX, y: sentY)
                }
                .frame(width: size, height: size)
            }
            .frame(width: 146, height: 146)
            .accessibilityLabel("\(title): raw \(report.sticksBeforeDeadzone[offset]), \(report.sticksBeforeDeadzone[offset + 1]); sent \(report.sticksAfterDeadzone[offset]), \(report.sticksAfterDeadzone[offset + 1])")
        }
    }

    private func position(_ value: UInt16, _ inset: CGFloat, _ travel: CGFloat) -> CGFloat {
        inset + CGFloat(value) / 4095 * travel
    }
}
