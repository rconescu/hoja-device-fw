import HojaConfigCore
import SwiftUI

private struct HojaV5StepDraft: Identifiable {
    let id = UUID()
    var digitalMask: UInt64
    var analogCode: Int
    var analogValue: Int
    var durationMs: Int

    init(_ value: HojaV5MacroStep) {
        digitalMask = value.digitalMask
        analogCode = value.analogCode == 0xFF ? -1 : Int(value.analogCode)
        analogValue = Int(value.analogValue)
        durationMs = Int(value.durationMs)
    }

    init() {
        digitalMask = 0
        analogCode = -1
        analogValue = 0
        durationMs = 100
    }

    func value() -> HojaV5MacroStep {
        .init(digitalMask: digitalMask,
              analogCode: analogCode < 0 ? 0xFF : UInt8(analogCode),
              analogValue: analogCode < 0 ? 0 : UInt16(analogValue),
              durationMs: UInt16(durationMs))
    }
}

/// A draft never writes by itself. The parent requires exported private
/// settings and macro archives, then presents the final mutation confirmation.
struct HojaV5MacroEditor: View {
    let current: HojaV5MacroRecord
    let modes: [HojaV5Mode]
    let canSave: Bool
    let onSave: (HojaV5MacroRecord) -> Void

    @State private var editingIndex: Int?
    @State private var profile = 1
    @State private var mode: HojaV5Mode = .switchPro
    @State private var trigger = 0
    @State private var steps = [HojaV5StepDraft()]
    @State private var error: String?

    private var allowedModes: [HojaV5Mode] {
        modes.isEmpty ? [.switchPro] : modes
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Mode-specific macros").font(.headline)
            ForEach(Array(current.assignments.enumerated()), id: \.offset) { index, item in
                HStack {
                    Text("Profile \(Int(item.profile) + 1) · \(item.mode.title) · \(label(item.triggerCode, in: item.mode))")
                    Spacer()
                    Text("\(item.steps.count) \(item.steps.count == 1 ? "step" : "steps")")
                        .foregroundStyle(.secondary)
                    Button("Edit") { load(index) }
                }
            }
            Button("New assignment") { resetDraft() }
                .disabled(current.assignments.count >= 8)
            HStack {
                Picker("Profile", selection: $profile) {
                    ForEach(1..<4, id: \.self) { slot in
                        Text("\(slot + 1)").tag(slot)
                    }
                }
                Picker("Console mode", selection: $mode) {
                    ForEach(allowedModes, id: \.rawValue) { option in
                        Text(option.title).tag(option)
                    }
                }
                .onChange(of: mode) { _, choice in
                    if !choice.digitalCodes.contains(trigger) {
                        trigger = choice.digitalOutputChoices.first?.code ?? 0
                    }
                    let allowed = choice.digitalCodes.reduce(UInt64(0)) {
                        $0 | (UInt64(1) << $1)
                    }
                    for index in steps.indices {
                        steps[index].digitalMask &= allowed
                        if !choice.analogCodes.contains(steps[index].analogCode) {
                            steps[index].analogCode = -1
                            steps[index].analogValue = 0
                        }
                    }
                }
                Picker("Hold output", selection: $trigger) {
                    ForEach(mode.digitalOutputChoices, id: \.code) { choice in
                        Text(choice.title).tag(choice.code)
                    }
                }
            }
            ForEach(steps.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("Step \(index + 1)").fontWeight(.semibold)
                        Spacer()
                        Button("Remove") { steps.remove(at: index) }
                            .disabled(steps.count <= 1)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 66))], spacing: 5) {
                        ForEach(mode.digitalOutputChoices, id: \.code) { choice in
                            let bit = UInt64(1) << choice.code
                            let selected = steps[index].digitalMask & bit != 0
                            Button {
                                steps[index].digitalMask ^= bit
                            } label: {
                                Text(choice.title)
                                    .font(.caption)
                                    .frame(minWidth: 48, minHeight: 25)
                                    .foregroundStyle(.primary)
                                    .background(selected ? Color.cyan.opacity(0.2) :
                                                Color.secondary.opacity(0.09),
                                                in: RoundedRectangle(cornerRadius: 7))
                                    .overlay(RoundedRectangle(cornerRadius: 7)
                                        .strokeBorder(selected ? Color.cyan :
                                                      Color.secondary.opacity(0.2)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    HStack {
                        Picker("Analog output", selection: Binding(
                            get: { steps[index].analogCode },
                            set: { steps[index].analogCode = $0 })) {
                            Text("None").tag(-1)
                            ForEach(mode.analogOutputChoices, id: \.code) { choice in
                                Text(choice.title).tag(choice.code)
                            }
                        }
                        if steps[index].analogCode >= 0 {
                            Slider(value: Binding(
                                get: { Double(steps[index].analogValue) },
                                set: { steps[index].analogValue = Int($0) }),
                                   in: 0...4095, step: 1)
                            Text("\(steps[index].analogValue)").monospacedDigit()
                        }
                    }
                    HStack {
                        Text("Duration")
                        Slider(value: Binding(
                            get: { Double(steps[index].durationMs) },
                            set: { steps[index].durationMs = Int($0) }),
                               in: 20...500, step: 10)
                        Text("\(steps[index].durationMs) ms").monospacedDigit()
                    }
                }
                .padding(10)
                .background(Color.secondary.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 12))
            }
            HStack {
                Button("Add step") { steps.append(HojaV5StepDraft()) }
                    .disabled(steps.count >= 8)
                Text("\(steps.reduce(0) { $0 + $1.durationMs }) / 2000 ms")
                    .foregroundStyle(.secondary)
                Spacer()
                if editingIndex != nil {
                    Button("Clear assignment") { removeAssignment() }
                        .disabled(!canSave)
                }
                Button("Review saved change") { saveDraft() }
                    .disabled(!canSave)
            }
            if let error { Text(error).foregroundStyle(.red).font(.caption) }
            Text("Only mapped logical outputs are shown. System, recovery and opposite D-pad outputs are rejected by the firmware. A saved change activates after restart.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func label(_ code: UInt8, in mode: HojaV5Mode) -> String {
        mode.digitalOutputChoices.first { $0.code == Int(code) }?.title ?? "Output \(code)"
    }

    private func load(_ index: Int) {
        let assignment = current.assignments[index]
        editingIndex = index
        profile = Int(assignment.profile)
        mode = assignment.mode
        trigger = Int(assignment.triggerCode)
        steps = assignment.steps.map(HojaV5StepDraft.init)
        error = nil
    }

    private func resetDraft() {
        editingIndex = nil
        profile = 1
        mode = allowedModes[0]
        trigger = mode.digitalOutputChoices.first?.code ?? 0
        steps = [HojaV5StepDraft()]
        error = nil
    }

    private func saveDraft() {
        do {
            let assignment = HojaV5MacroAssignment(profile: UInt8(profile), mode: mode,
                triggerCode: UInt8(trigger), steps: steps.map { $0.value() })
            let candidate = try current.replacingAssignment(at: editingIndex,
                                                             with: assignment)
            guard candidate != current else { throw HojaProtocolError.invalidState }
            error = nil
            onSave(candidate)
        } catch {
            self.error = "Choose valid outputs and a sequence of at most 2 seconds."
        }
    }

    private func removeAssignment() {
        guard let editingIndex else { return }
        do {
            onSave(try current.removingAssignment(at: editingIndex))
            error = nil
        } catch {
            self.error = "This assignment could not be removed."
        }
    }
}
