import SwiftUI

/// Editor for the existing opt-in face-only sequence format. Delays are steps
/// with no face output; system buttons cannot be added through this control.
public struct HojaFaceStepEditor: View {
    let number: Int
    @Binding var faceMask: Int
    @Binding var durationMs: Int
    let extended: Bool
    let canRemove: Bool
    let canMoveUp: Bool
    let canMoveDown: Bool
    let onRemove: () -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void

    public init(number: Int, faceMask: Binding<Int>, durationMs: Binding<Int>,
                extended: Bool = false,
                canRemove: Bool, canMoveUp: Bool, canMoveDown: Bool,
                onRemove: @escaping () -> Void, onMoveUp: @escaping () -> Void,
                onMoveDown: @escaping () -> Void) {
        self.number = number
        _faceMask = faceMask
        _durationMs = durationMs
        self.extended = extended
        self.canRemove = canRemove
        self.canMoveUp = canMoveUp
        self.canMoveDown = canMoveDown
        self.onRemove = onRemove
        self.onMoveUp = onMoveUp
        self.onMoveDown = onMoveDown
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Step \(number)").font(.subheadline.weight(.semibold))
                Spacer()
                Button("Move step earlier", systemImage: "arrow.up", action: onMoveUp)
                    .labelStyle(.iconOnly).disabled(!canMoveUp)
                Button("Move step later", systemImage: "arrow.down", action: onMoveDown)
                    .labelStyle(.iconOnly).disabled(!canMoveDown)
                if canRemove {
                    Button("Remove step", systemImage: "trash", action: onRemove)
                        .labelStyle(.iconOnly)
                        .help("Remove step \(number)")
                }
            }
            HStack(spacing: 7) {
                Text("Send").font(.caption).foregroundStyle(.secondary)
                ForEach(Array(["A", "B", "X", "Y"].enumerated()), id: \.offset) { index, title in
                    Button {
                        faceMask ^= 1 << index
                    } label: {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 30, height: 30)
                            .foregroundStyle(faceMask & (1 << index) != 0 ? .white : .primary)
                            .background(faceMask & (1 << index) != 0 ? Color.accentColor :
                                        Color.primary.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Step \(number) \(title)")
                    .accessibilityAddTraits(faceMask & (1 << index) != 0 ? [.isSelected] : [])
                }
                if faceMask == 0 {
                    Text("Pause").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            if extended {
                HStack(spacing: 5) {
                    Text("Also send").font(.caption).foregroundStyle(.secondary)
                    ForEach(Array(["↑", "↓", "←", "→", "L", "R", "ZL", "ZR"].enumerated()),
                            id: \.offset) { index, title in
                        let bit = 1 << (index + 4)
                        Button {
                            faceMask ^= bit
                            if index == 0 { faceMask &= ~(1 << 5) }
                            if index == 1 { faceMask &= ~(1 << 4) }
                            if index == 2 { faceMask &= ~(1 << 7) }
                            if index == 3 { faceMask &= ~(1 << 6) }
                        } label: {
                            Text(title).font(.caption.weight(.semibold))
                                .frame(minWidth: 24, minHeight: 28)
                                .foregroundStyle(faceMask & bit != 0 ? .white : .primary)
                                .background(faceMask & bit != 0 ? Color.accentColor :
                                            Color.primary.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Step \(number) \(title)")
                    }
                    Spacer()
                }
            }
            HStack {
                Text("Duration").font(.caption).foregroundStyle(.secondary)
                Slider(value: Binding(get: { Double(durationMs) },
                                      set: { durationMs = Int($0) }),
                       in: 20...500, step: 10)
                Text("\(durationMs) ms").monospacedDigit()
                    .frame(width: 64, alignment: .trailing)
            }
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .contain)
    }
}

public struct HojaFaceSequenceTimeline: View {
    let steps: [(mask: Int, durationMs: Int)]

    public init(steps: [(mask: Int, durationMs: Int)]) {
        self.steps = steps
    }

    public var body: some View {
        GeometryReader { geometry in
            let total = max(1, steps.reduce(0) { $0 + $1.durationMs })
            let gaps = CGFloat(max(0, steps.count - 1)) * 3
            HStack(spacing: 3) {
                ForEach(steps.indices, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 5)
                        .fill(steps[index].mask == 0 ? Color.gray.opacity(0.4) : Color.accentColor)
                        .frame(width: max(1, (geometry.size.width - gaps) *
                                         CGFloat(steps[index].durationMs) / CGFloat(total)))
                        .overlay(Text("\(index + 1)").font(.caption2.weight(.semibold))
                            .foregroundStyle(steps[index].mask == 0 ? Color.primary : .white))
                        .accessibilityLabel("Step \(index + 1): \(steps[index].durationMs) milliseconds")
                }
            }
        }
        .frame(height: 25)
    }
}
