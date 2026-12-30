import HojaConfigCore
import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#endif

#if os(macOS)
private enum HojaUIRGB {
    static func color(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xff) / 255,
              green: Double((hex >> 8) & 0xff) / 255,
              blue: Double(hex & 0xff) / 255)
    }

    static func hex(_ color: Color) -> UInt32 {
        guard let value = NSColor(color).usingColorSpace(.deviceRGB) else { return 0 }
        func byte(_ component: CGFloat) -> UInt32 {
            UInt32((min(max(component, 0), 1) * 255).rounded())
        }
        return byte(value.redComponent) << 16 | byte(value.greenComponent) << 8 |
            byte(value.blueComponent)
    }
}

struct HojaRGBPalette: View {
    @Binding var colors: [UInt32]

    var body: some View {
        HStack(spacing: 14) {
            ForEach(GCULEDGroup.allCases) { group in
                VStack(spacing: 5) {
                    ColorPicker(group.title, selection: Binding(
                        get: { HojaUIRGB.color(colors[group.rawValue]) },
                        set: { colors[group.rawValue] = HojaUIRGB.hex($0) }))
                        .labelsHidden()
                        .accessibilityLabel("\(group.title) RGB color")
                    Text(group.title).font(.caption2)
                        .lineLimit(2).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 8)
    }
}
#endif

private struct HojaSequenceDraftStep: Identifiable {
    let id = UUID()
    var faceMask: Int
    var durationMs: Int
}

public enum HojaConfigPage: String, CaseIterable, Identifiable {
    case overview, usb, controls, sticks, lighting, vibration, automation
    case profiles, hardware, consoles, data, firmware, diagnostics

    func forSelectedControllerControl(hasUSBSettings: Bool) -> Self {
        hasUSBSettings && (self == .controls || self == .sticks) ? .usb : self
    }

    public var id: Self { self }
    public var title: String {
        switch self {
        case .controls: "Mapping"
        case .sticks: "Calibration"
        case .lighting: "RGB"
        case .vibration: "Vibration"
        case .automation: "Macros"
        case .data: "Backups"
        default: rawValue.capitalized
        }
    }
    public var symbol: String {
        switch self {
        case .overview: "gamecontroller"
        case .usb: "cable.connector"
        case .controls: "button.programmable"
        case .hardware: "cpu"
        case .sticks: "circle.grid.2x2"
        case .lighting: "lightbulb"
        case .vibration: "waveform"
        case .consoles: "tv"
        case .profiles: "square.stack"
        case .automation: "bolt.circle"
        case .data: "externaldrive"
        case .diagnostics: "waveform.path.ecg"
        case .firmware: "square.and.arrow.down"
        }
    }
}

private struct HojaCurvePreview: View {
    let left: Int
    let right: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Response preview")
                .font(.headline)
            Canvas { context, size in
                let inset = 12.0
                let width = max(1, size.width - inset * 2)
                let height = max(1, size.height - inset * 2)
                var guide = Path()
                guide.move(to: CGPoint(x: inset, y: inset + height))
                guide.addLine(to: CGPoint(x: inset + width, y: inset))
                context.stroke(guide, with: .color(.secondary.opacity(0.5)),
                               style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                for (index, exponent, color) in [(0, left, Color.blue), (1, right, Color.orange)] {
                    var curve = Path()
                    for step in 0...40 {
                        let input = Double(step) / 40
                        let output = pow(input, Double(exponent) / 100)
                        let point = CGPoint(x: inset + width * input,
                                            y: inset + height * (1 - output))
                        if step == 0 { curve.move(to: point) }
                        else { curve.addLine(to: point) }
                    }
                    context.stroke(curve, with: .color(color),
                                   style: StrokeStyle(lineWidth: 2,
                                                      dash: index == 1 ? [6, 4] : []))
                }
            }
            .frame(height: 140)
            .accessibilityLabel("Stick response curves. Left exponent \(Double(left) / 100, specifier: "%.2f"); right exponent \(Double(right) / 100, specifier: "%.2f").")
            HStack(spacing: 16) {
                Label("Left", systemImage: "circle.fill").foregroundStyle(.blue)
                Label("Right", systemImage: "circle.fill").foregroundStyle(.orange)
            }
            .font(.caption)
        }
        .padding(.vertical, 8)
    }
}

private struct HojaDeadzonePreview: View {
    let leftCenter: Int
    let leftEdge: Int
    let rightCenter: Int
    let rightEdge: Int

    var body: some View {
        HStack(spacing: 36) {
            ring("Left stick", center: leftCenter, edge: leftEdge, color: .blue)
            ring("C-stick", center: rightCenter, edge: rightEdge, color: .orange)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
    }

    private func ring(_ title: String, center: Int, edge: Int, color: Color) -> some View {
        VStack(spacing: 7) {
            ZStack {
                Circle().strokeBorder(.secondary.opacity(0.3), lineWidth: 2)
                Circle().strokeBorder(color.opacity(0.55), lineWidth:
                    max(2, CGFloat(edge) / 1000 * 70))
                Circle().fill(color.opacity(0.35))
                    .frame(width: max(3, CGFloat(center) / 1000 * 140),
                           height: max(3, CGFloat(center) / 1000 * 140))
                Circle().fill(color).frame(width: 5, height: 5)
            }
            .frame(width: 140, height: 140)
            Text(title).font(.caption.weight(.medium))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) center dead zone \(Double(center) / 10, specifier: "%.1f") percent, edge dead zone \(Double(edge) / 10, specifier: "%.1f") percent")
    }
}

private struct HojaFaceMapPreview: View {
    let assignments: [(String, HojaSwitchFaceOutput)]

    var body: some View {
        HStack(spacing: 12) {
            ForEach(assignments, id: \.0) { assignment in
                let physical = assignment.0
                let output = assignment.1
                VStack(spacing: 5) {
                    Text(physical)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(output.title)
                        .font(.headline)
                        .frame(width: 40, height: 40)
                        .background(.quaternary, in: Circle())
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Physical \(physical) sends \(output.title)")
            }
        }
        .padding(.vertical, 6)
    }
}

// Shared interface. Optional turbo editing requires an exported private backup,
// explicit confirmation and two controller readbacks. No firmware write path.
public struct HojaConfigView: View {
    static func diagnosticExportAvailable(bleReady: Bool,
                                          bleFirmware: HojaFirmwarePair?,
                                          bleHardware: HojaDeviceCapabilities?,
                                          usbFirmware: HojaFirmwarePair?,
                                          usbHardware: HojaDeviceCapabilities?) -> Bool {
        (bleReady && bleFirmware != nil && bleHardware != nil) ||
        (usbFirmware != nil && usbHardware != nil)
    }
    @Environment(\.colorScheme) private var colorScheme
    private let page: HojaConfigPage?
    private let showGuidance: Bool
    private let onNavigate: ((HojaConfigPage) -> Void)?
    private let onControllerAction: ((HojaConfigPage) -> Void)?
    private let usbPanel: AnyView?
    private let firmwarePanel: AnyView?
    private let usbRawInput: HojaLiveInputReport?
    private let usbStickInput: HojaLiveInputReport?
    private let usbLEDFrame: HojaLEDFrame?
    private let usbBackup: Data?
    private let usbFirmware: HojaFirmwarePair?
    private let usbHardware: HojaDeviceCapabilities?
    private let usbAnalog: HojaAnalogHardwareCapabilities?
    private let readUSB: (() -> Void)?
    private let usbReading: Bool
    private let startUSBTest: (() -> Void)?
    private let startUSBPick: (() -> Void)?
    private let stopUSBTest: (() -> Void)?
    private let usbTesting: Bool
    private let usbPicking: Bool
    private let usbTestAvailable: Bool
    @Binding private var studioSelected: GCUVisualControl?
    @State private var baseRGBColors = GCULEDGroup.allCases.map(\.defaultHex)
    @StateObject private var client = HojaBluetoothClient()
    @StateObject private var secureProbe = HojaSecureEnrollmentProbe()
    @State private var showSecureEditors = false
    @State private var secureAllSettings = false
    @State private var secureSettingsBackupDocument: HojaBackupDocument?
    @State private var exportingSecureSettingsBackup = false
    @State private var exportedSecureSettingsBackup: Data?
    @State private var secureRGBRules = false
    @State private var secureTurbo = false
    @State private var secureFaceSequences = false
    @State private var secureHosts = false
    @State private var secureSavedProfiles = false
    @State private var secureProfileBackupDocument: HojaProfileBackupDocument?
    @State private var exportingSecureProfileBackup = false
    @State private var exportedSecureProfileBackup: Data?
    @State private var importingSecureProfileRestore = false
    @State private var importedSecureProfileRestore: Data?
    @State private var secureProfileRestoreChanged: [UInt8] = []
    @State private var secureProfileRestoreChoice = 0
    @State private var confirmingSecureProfileRestore = false
    @State private var secureHostChoice = -1
    @State private var confirmingSecureHostSelection = false
    @State private var secureRGBBackupDocument: HojaRGBBackupDocument?
    @State private var exportingSecureRGBBackup = false
    @State private var exportedSecureRGBBackup: Data?
    @State private var confirmingSecureRGBThresholdEdit = false
    @State private var secureExportError: String?
    @State private var secureTurboBackupDocument: HojaTurboBackupDocument?
    @State private var exportingSecureTurboBackup = false
    @State private var exportedSecureTurboBackup: Data?
    @State private var confirmingSecureTurboEdit = false
    @State private var secureFaceBackupDocument: HojaFaceSequenceBackupDocument?
    @State private var exportingSecureFaceBackup = false
    @State private var exportedSecureFaceBackup: Data?
    @State private var confirmingSecureFaceEdit = false
    @State private var selectedBlock: HojaConfigBlock = .gamepad
    @State private var readError: String?
    @State private var diagnosticDocument: HojaDiagnosticDocument?
    @State private var exportingDiagnosticReport = false
    @State private var diagnosticExportError: String?
    @State private var backupDocument: HojaBackupDocument?
    @State private var exportingBackup = false
    @State private var exportedBackup: Data?
    @State private var importingRestore = false
    @State private var importedRestore: Data?
    @State private var restoreSummary: String?
    @State private var confirmingRestore = false
    @State private var deadzoneSnapshot: HojaAnalogDeadzoneSnapshot?
    @State private var deadzoneSourceArchive: Data?
    @State private var deadzoneLeftCenter = 0
    @State private var deadzoneRightCenter = 0
    @State private var deadzoneLeftEdge = 0
    @State private var deadzoneRightEdge = 0
    @State private var confirmingDeadzoneEdit = false
    @State private var deadzoneError: String?
    @State private var snapbackSnapshot: HojaSnapbackSnapshot?
    @State private var snapbackSourceArchive: Data?
    @State private var snapbackLeft: HojaSnapbackMode = .lowPass
    @State private var snapbackRight: HojaSnapbackMode = .lowPass
    @State private var snapbackLeftCutoff = 600
    @State private var snapbackRightCutoff = 600
    @State private var confirmingSnapbackEdit = false
    @State private var snapbackError: String?
    @State private var inversionSnapshot: HojaAxisInversionSnapshot?
    @State private var inversionSourceArchive: Data?
    @State private var inversionDraft = [false, false, false, false]
    @State private var confirmingInversionEdit = false
    @State private var inversionError: String?
    @State private var curveSnapshot: HojaAnalogCurveSnapshot?
    @State private var curveSourceArchive: Data?
    @State private var curveLeft = 100
    @State private var curveRight = 100
    @State private var confirmingCurveEdit = false
    @State private var curveError: String?
    @State private var notchRightStick = false
    @State private var notchIndex = 0
    @State private var notchSnapshot: HojaNotchSnapSnapshot?
    @State private var notchSourceArchive: Data?
    @State private var notchSnapTenths = 20
    @State private var notchOutputAngleHundredths = 0
    @State private var notchOutputDistance = 2048
    @State private var confirmingNotchEdit = false
    @State private var notchError: String?
    @State private var hapticSnapshot: HojaHapticSnapshot?
    @State private var hapticSourceArchive: Data?
    @State private var hapticStrength = 255
    @State private var hapticTriggers = true
    @State private var confirmingHapticEdit = false
    @State private var hapticError: String?
    @State private var imuSensitivitySnapshot: HojaIMUSensitivitySnapshot?
    @State private var imuSensitivitySourceArchive: Data?
    @State private var imuGyro = [100, 100, 100]
    @State private var imuAccelerometer = [100, 100, 100]
    @State private var confirmingIMUSensitivityEdit = false
    @State private var confirmingIMUCalibration = false
    @State private var confirmingTriggerCalibration = false
    @State private var confirmingStickCalibration = false
    @State private var imuSensitivityError: String?
    @State private var defaultModeSnapshot: HojaDefaultModeSnapshot?
    @State private var defaultModeSourceArchive: Data?
    @State private var defaultModeWired: HojaDefaultMode = .automatic
    @State private var defaultModeWireless: HojaDefaultMode = .automatic
    @State private var confirmingDefaultModeEdit = false
    @State private var defaultModeError: String?
    @State private var fittedTriggerSnapshot: HojaFittedTriggerSnapshot?
    @State private var fittedTriggerSourceArchive: Data?
    @State private var fittedTriggerLeft: HojaFittedTriggerChoice = .automatic
    @State private var fittedTriggerRight: HojaFittedTriggerChoice = .automatic
    @State private var confirmingFittedTriggerEdit = false
    @State private var fittedTriggerError: String?
    @State private var faceRemapSnapshot: HojaSwitchFaceRemapSnapshot?
    @State private var faceRemapSourceArchive: Data?
    @State private var faceA: HojaSwitchFaceOutput = .a
    @State private var faceX: HojaSwitchFaceOutput = .x
    @State private var faceB: HojaSwitchFaceOutput = .b
    @State private var faceY: HojaSwitchFaceOutput = .y
    @State private var confirmingFaceRemap = false
    @State private var faceRemapError: String?
    @State private var digitalRemapInput: HojaSwitchDigitalInput = .up
    @State private var digitalRemapSnapshot: HojaSwitchDigitalRemapSnapshot?
    @State private var digitalRemapSourceArchive: Data?
    @State private var digitalRemapOutput: HojaSwitchDigitalOutput = .up
    @State private var confirmingDigitalRemap = false
    @State private var digitalRemapError: String?
    @State private var baseRGBSnapshot: HojaBaseRGBSnapshot?
    @State private var baseRGBSourceArchive: Data?
    @State private var baseRGBMode: HojaBaseRGBMode = .authentic
    @State private var baseRGBSpeed = 650
    @State private var baseRGBBrightness = 2048
    @State private var baseRGBIdleGlow = false
    @State private var confirmingBaseRGBEdit = false
    @State private var baseRGBError: String?
    @State private var rgbBackupDocument: HojaRGBBackupDocument?
    @State private var exportingRGBBackup = false
    @State private var exportedRGBBackup: Data?
    @State private var rgbProfile = 0
    @State private var rgbCondition = 0
    @State private var rgbHex = "0080FF"
    @State private var confirmingRGBEdit = false
    @State private var rgbSelectedRule: UInt8 = 0
    @State private var confirmingRGBReplace = false
    @State private var confirmingRGBConditionReplace = false
    @State private var rgbPriority = 0
    @State private var rgbLowBatteryThreshold = 20
    @State private var confirmingRGBThreshold = false
    @State private var confirmingRGBPriorityReplace = false
    @State private var confirmingRGBDelete = false
    @State private var selectedHostChoice = -1
    @State private var confirmingHostSelection = false
    @State private var classificationSlot = 0
    @State private var classificationType = 0
    @State private var classificationWake = 0
    @State private var confirmingHostClassification = false
    @State private var hostProfileSlot = 0
    @State private var hostProfileChoice = 0
    @State private var confirmingHostProfile = false
    @State private var hostPrioritySlot = 0
    @State private var hostPriorityChoice = 0
    @State private var confirmingHostPriority = false
    @State private var selectedProfile = 0
    @State private var confirmingProfileSwitch = false
    @State private var startupChordTargets = [-1, -1, -1, -1]
    @State private var startupCaptureTarget = -1
    @State private var confirmingStartupChords = false
    @State private var startupBackupDocument: HojaStartupProfilesBackupDocument?
    @State private var exportingStartupBackup = false
    @State private var exportedStartupBackup: Data?
    @State private var importingStartupBackup = false
    @State private var importedStartupBackup: Data?
    private var startupChordDraft: HojaStartupProfiles? {
        guard var value = client.startupProfiles,
              startupChordTargets.count == 4 else { return nil }
        for direction in 0..<4 {
            value = (try? value.replacing(direction: direction,
                target: startupChordTargets[direction] < 0 ? nil : startupChordTargets[direction])) ?? value
        }
        if value.wireVersion == 2 {
            value = (try? value.replacingCaptureOnly(
                target: startupCaptureTarget < 0 ? nil : startupCaptureTarget)) ?? value
        }
        return value
    }
    @State private var profileNewName = ""
    @State private var profileRenameChoice = 0
    @State private var confirmingProfileRename = false
    @State private var profileCopySource = 0
    @State private var profileCopyTarget = 1
    @State private var confirmingProfileCopy = false
    @State private var profileBackupDocument: HojaProfileBackupDocument?
    @State private var exportingProfileBackup = false
    @State private var importingProfileCompare = false
    @State private var profileComparison: String?
    @State private var exportedProfileBackup: Data?
    @State private var importedProfileRestore: Data?
    @State private var profileImportSource = 0
    @State private var profileRestoreChoice = 0
    @State private var confirmingProfileRestore = false

    private var selectedProfileImportTarget: Data? {
        guard let imported = importedProfileRestore,
              let current = client.profileSnapshotData,
              exportedProfileBackup == current,
              client.profiles.contains(where: { Int($0.index) == profileRestoreChoice &&
                                                $0.activeIndex != $0.index }) else { return nil }
        return try? HojaPrivateProfilesBackup.importTarget(
            imported: imported, current: current,
            source: UInt8(profileImportSource), destination: UInt8(profileRestoreChoice))
    }
    @State private var turboBackupDocument: HojaTurboBackupDocument?
    @State private var exportingTurboBackup = false
    @State private var exportedTurboBackup: Data?
    @State private var turboProfile = 1
    @State private var turboMask = 0
    @State private var turboToggle = false
    @State private var turboDuty = 50
    @State private var turboPeriod = 100
    @State private var confirmingTurboEdit = false
    @State private var faceSequenceBackupDocument: HojaFaceSequenceBackupDocument?
    @State private var exportingFaceSequenceBackup = false
    @State private var exportedFaceSequenceBackup: Data?
    @State private var sequenceProfile = 1
    @State private var loadedSequenceProfile: Int?
    @State private var sequenceEnabled = false
    @State private var sequenceTrigger = 3
    @State private var sequenceSteps = [HojaSequenceDraftStep(faceMask: 1, durationMs: 100)]
    @State private var confirmingSequenceEdit = false

    public init(page: HojaConfigPage? = nil, showGuidance: Bool = false,
                onNavigate: ((HojaConfigPage) -> Void)? = nil,
                studioSelection: Binding<GCUVisualControl?> = .constant(nil),
                onControllerAction: ((HojaConfigPage) -> Void)? = nil,
                usbPanel: AnyView? = nil, firmwarePanel: AnyView? = nil,
                usbRawInput: HojaLiveInputReport? = nil,
                usbStickInput: HojaLiveInputReport? = nil,
                usbLEDFrame: HojaLEDFrame? = nil,
                usbBackup: Data? = nil, usbFirmware: HojaFirmwarePair? = nil,
                usbHardware: HojaDeviceCapabilities? = nil,
                usbAnalog: HojaAnalogHardwareCapabilities? = nil,
                readUSB: (() -> Void)? = nil, usbReading: Bool = false,
                usbTesting: Bool = false,
                usbPicking: Bool = false, usbTestAvailable: Bool = true,
                startUSBTest: (() -> Void)? = nil,
                startUSBPick: (() -> Void)? = nil,
                stopUSBTest: (() -> Void)? = nil) {
        self.page = page
        self.showGuidance = showGuidance
        self.onNavigate = onNavigate
        self._studioSelected = studioSelection
        self.onControllerAction = onControllerAction
        self.usbPanel = usbPanel
        self.firmwarePanel = firmwarePanel
        self.usbRawInput = usbRawInput
        self.usbStickInput = usbStickInput
        self.usbLEDFrame = usbLEDFrame
        self.usbBackup = usbBackup
        self.usbFirmware = usbFirmware
        self.usbHardware = usbHardware
        self.usbAnalog = usbAnalog
        self.readUSB = readUSB
        self.usbReading = usbReading
        self.usbTesting = usbTesting
        self.usbPicking = usbPicking
        self.usbTestAvailable = usbTestAvailable
        self.startUSBTest = startUSBTest
        self.startUSBPick = startUSBPick
        self.stopUSBTest = stopUSBTest
    }

    private var showFaceEditor: Bool {
        studioSelected?.canMapInApp != true || studioSelected?.isFaceButton == true
    }

    private var showDigitalEditor: Bool {
        studioSelected?.canMapInApp != true || studioSelected?.digitalInput != nil
    }

    private func showFacePicker(_ control: GCUVisualControl) -> Bool {
        studioSelected?.isFaceButton != true || studioSelected == control
    }

    private func onStudioNavigate(_ destination: HojaConfigPage) {
        if destination == .controls, let input = studioSelected?.digitalInput {
            digitalRemapInput = input
            digitalRemapSnapshot = nil
        }
        if destination == .sticks {
            notchRightStick = studioSelected == .cStick
        }
        onNavigate?(destination.forSelectedControllerControl(
            hasUSBSettings: usbBackup != nil))
        onControllerAction?(destination)
    }

    private let rgbConditions: [(String, UInt32)] = [
        ("Always", 0), ("Connected", 1), ("Wireless", 2),
        ("Charging", 4), ("External power", 8), ("Low battery", 16),
        ("Pairing", 32), ("Firmware update", 128), ("Radio fault", 256),
        ("Confirmed Switch 1", 512), ("Confirmed Switch 2", 1024),
    ]

    private var rgbConditionReplaceAvailable: Bool {
        guard rgbConditions.indices.contains(rgbCondition),
              let selected = client.rgbRules.first(where: { $0.index == rgbSelectedRule }) else {
            return false
        }
        return selected.rule.whenNone & rgbConditions[rgbCondition].1 == 0
    }

    private func faceNames(_ mask: Int) -> String {
        let names = ["South", "East", "West", "North"]
        let selected = names.indices.filter { mask & (1 << $0) != 0 }.map { names[$0] }
        return selected.isEmpty ? "None" : selected.joined(separator: " + ")
    }

    private func deadzoneSlider(_ label: String, value: Binding<Int>) -> some View {
        HStack {
            Text(label).frame(width: 110, alignment: .leading)
            Slider(value: Binding(get: { Double(value.wrappedValue) },
                                  set: { value.wrappedValue = Int($0) }), in: 0...480)
                .accessibilityLabel(label)
            Text("\(Double(value.wrappedValue) / 10, specifier: "%.1f")%")
                .monospacedDigit().frame(width: 55, alignment: .trailing)
        }
    }


    private var secureProbeBusy: Bool {
        switch secureProbe.state {
        case .unavailable, .idle, .passed, .failed: return false
        default: return true
        }
    }

    private var secureHostSelectedIndex: UInt8? {
        secureHostChoice == -1 ? UInt8.max : UInt8(exactly: secureHostChoice)
    }

    private func visible(_ panel: HojaConfigPage) -> Bool {
        #if os(macOS)
        page == nil || page == panel
        #else
        true
        #endif
    }

    private var guidanceVisible: Bool {
        #if os(macOS)
        page == .diagnostics || showGuidance
        #else
        true
        #endif
    }

    @ViewBuilder private func guidance(_ message: String) -> some View {
        if guidanceVisible {
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    public var body: some View {
        #if os(macOS)
        if let page {
            GeometryReader { geometry in
                VStack(spacing: 0) {
                GCUControllerStudio(selected: $studioSelected,
                                    ledColors: $baseRGBColors,
                                    brightness: $baseRGBBrightness,
                                    speedMs: $baseRGBSpeed,
                                    loadedFromController: usbBackup != nil ||
                                        (client.state == .ready && baseRGBSnapshot != nil &&
                                         baseRGBSourceArchive == exportedBackup &&
                                         exportedBackup == client.backupData),
                                    verifiedRules: client.rgbRules.map(\.rule),
                                    rulesLoaded: client.state == .ready &&
                                        client.rgbBackupData != nil,
                                    navigate: onStudioNavigate,
                                    compactHeader: true,
                                    liveRaw: usbRawInput ?? (client.liveInput?.mode == .raw ? client.liveInput : nil),
                                    liveSticks: usbStickInput ?? (client.liveInput?.mode == .joysticks ? client.liveInput : nil),
                                    liveLEDFrame: usbLEDFrame,
                                    usbFirmware: usbFirmware,
                                    usbSettingsAvailable: usbBackup != nil)
                    .frame(height: max(270, geometry.size.height * 0.46))
                HStack(spacing: 12) {
                    if let readUSB {
                        Button("Read USB", action: readUSB)
                            .disabled(!usbTestAvailable)
                            .buttonStyle(.bordered)
                    }
                    if usbReading {
                        ProgressView().controlSize(.small)
                    }
                    Text(usbPicking ? "Release, then press one control" :
                         usbTesting ? "USB input test running" :
                         usbRawInput != nil ? "USB input test ready" : "Input test")
                        .font(.caption).foregroundStyle(.secondary)
                    if let startUSBTest {
                        Button("Start input test", action: startUSBTest)
                            .disabled(!usbTestAvailable)
                            .buttonStyle(.borderless)
                    }
                    if let startUSBPick {
                        Button(action: startUSBPick) {
                            Label("Pick by pressing", systemImage: "hand.tap")
                        }
                            .disabled(!usbTestAvailable)
                            .buttonStyle(.bordered)
                    }
                    if usbTesting, let stopUSBTest {
                        Button("Stop", action: stopUSBTest)
                            .buttonStyle(.borderless)
                    }
                    Spacer()
                }
                .padding(.horizontal, 20).padding(.vertical, 5)
                .background(colorScheme == .light ? Color.white : Color(nsColor: .windowBackgroundColor))
                GeometryReader { navGeometry in
                    let tabWidth = min(82, (navGeometry.size.width - 88) / CGFloat(HojaConfigPage.allCases.count))
                    HStack(spacing: 4) {
                        ForEach(HojaConfigPage.allCases) { destination in
                            Button { onStudioNavigate(destination) } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: destination.symbol).font(.system(size: 17))
                                    Text(destination.title).font(.caption2)
                                }
                                .frame(width: tabWidth, height: 47)
                                .foregroundStyle(page == destination ? Color.white : Color.primary)
                                .background(page == destination ? Color.accentColor : Color.clear,
                                            in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(page == destination ? [.isSelected] : [])
                        }
                    }
                    .frame(width: navGeometry.size.width, alignment: .center)
                }
                .frame(height: 59)
                .background(colorScheme == .light ? Color.white : Color(nsColor: .windowBackgroundColor))
                Divider()
                Group {
                    if page == .usb, let usbPanel { usbPanel }
                    else if page == .firmware, let firmwarePanel { firmwarePanel }
                    else { content }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .onAppear {
                if let input = studioSelected?.digitalInput { digitalRemapInput = input }
                if studioSelected == .cStick { notchRightStick = true }
            }
            .onChange(of: usbBackup) { _, archive in
                guard let archive, let rgb = try? HojaBaseRGBSnapshot(archive: archive) else { return }
                baseRGBColors = rgb.groupColors
                baseRGBBrightness = Int(rgb.settings.brightness)
                baseRGBSpeed = Int(rgb.settings.speedMs)
            }
        } else {
            content
        }
        #else
        content
        #endif
    }

    @ViewBuilder private var snapbackContent: some View {
        if visible(.sticks) {
            Section("Stick snapback filtering") {
                Button("Load snapback settings from verified backup") {
                    guard let data = exportedBackup, data == client.backupData else { return }
                    do {
                        let snapshot = try HojaSnapbackSnapshot(archive: data)
                        snapbackSnapshot = snapshot
                        snapbackSourceArchive = data
                        snapbackLeft = snapshot.settings.left
                        snapbackRight = snapshot.settings.right
                        snapbackLeftCutoff = snapshot.settings.leftCutoffTenthsHz
                        snapbackRightCutoff = snapshot.settings.rightCutoffTenthsHz
                        snapbackError = nil
                    } catch {
                        snapbackSnapshot = nil
                        snapbackSourceArchive = nil
                        snapbackError = "This analog settings layout needs the official HHL editor"
                    }
                }
                .disabled(client.state != .ready || exportedBackup == nil ||
                          exportedBackup != client.backupData)
                if let snapshot = snapbackSnapshot,
                   snapbackSourceArchive == exportedBackup,
                   exportedBackup == client.backupData {
                    Picker("Left stick filter", selection: $snapbackLeft) {
                        ForEach(HojaSnapbackMode.allCases) { mode in Text(mode.title).tag(mode) }
                    }
                    Picker("C-stick filter", selection: $snapbackRight) {
                        ForEach(HojaSnapbackMode.allCases) { mode in Text(mode.title).tag(mode) }
                    }
                    Stepper("Left low-pass cutoff: \(Double(snapbackLeftCutoff) / 10, specifier: "%.1f") Hz",
                            value: $snapbackLeftCutoff, in: 300...1500, step: 5)
                        .disabled(snapbackLeft != .lowPass)
                    Stepper("C-stick low-pass cutoff: \(Double(snapbackRightCutoff) / 10, specifier: "%.1f") Hz",
                            value: $snapbackRightCutoff, in: 300...1500, step: 5)
                        .disabled(snapbackRight != .lowPass)
                    Button("Apply and verify snapback") { confirmingSnapbackEdit = true }
                        .disabled(client.state != .ready ||
                                  (snapbackLeft == snapshot.settings.left &&
                                   snapbackRight == snapshot.settings.right &&
                                   snapbackLeftCutoff == snapshot.settings.leftCutoffTenthsHz &&
                                   snapbackRightCutoff == snapshot.settings.rightCutoffTenthsHz))
                }
                if let snapbackError { Text(snapbackError).foregroundStyle(.red) }
                if let status = client.restoreStatus { Text(status) }
                guidance("Low-pass cutoff affects stick responsiveness. Auto detects rebound; Off leaves it unfiltered. The app preserves spring tuning and all unchanged raw settings.")
            }
        }
    }

    @ViewBuilder private var axisInversionContent: some View {
        if visible(.sticks) {
            Section("Stick axis direction") {
                Button("Load axis direction from verified backup") {
                    guard let data = exportedBackup, data == client.backupData,
                          let capabilities = client.analogCapabilities else { return }
                    do {
                        let snapshot = try HojaAxisInversionSnapshot(
                            archive: data, capabilities: capabilities)
                        inversionSnapshot = snapshot
                        inversionSourceArchive = data
                        inversionDraft = snapshot.inverted
                        inversionError = nil
                    } catch {
                        inversionSnapshot = nil
                        inversionSourceArchive = nil
                        inversionError = "This controller firmware does not allow stick-axis inversion"
                    }
                }
                .disabled(client.state != .ready ||
                          client.analogCapabilities?.invertAllowed != true ||
                          exportedBackup == nil || exportedBackup != client.backupData)
                if let snapshot = inversionSnapshot,
                   let capabilities = client.analogCapabilities,
                   inversionSourceArchive == exportedBackup,
                   exportedBackup == client.backupData {
                    ForEach(HojaStickAxis.allCases) { axis in
                        Toggle("Invert \(axis.title)", isOn: $inversionDraft[axis.rawValue])
                            .disabled(!capabilities.supports(axis))
                    }
                    Button("Apply and verify axis direction") { confirmingInversionEdit = true }
                        .disabled(client.state != .ready || inversionDraft == snapshot.inverted)
                }
                if let inversionError { Text(inversionError).foregroundStyle(.red) }
                if let status = client.restoreStatus { Text(status) }
                guidance("Availability comes from the firmware's analog hardware report. Calibration center and all other bits remain unchanged.")
            }
        }
    }

    @ViewBuilder private var hardwareContent: some View {
            if visible(.hardware) {
            Section("Controller hardware") {
                if let pair = client.firmwarePair, let capabilities = client.deviceCapabilities {
                    LabeledContent("Controller", value: "Leviathan · GC Ultimate V1 · RP2040 + ESP32")
                    LabeledContent("RP2040 firmware", value: String(pair.rp2040))
                    LabeledContent("ESP32 firmware", value: "0x\(String(pair.esp32, radix: 16, uppercase: true))")
                    LabeledContent("Fitted L/R trigger modes", value: capabilities.mechanicalTriggers ? "Supported" : "Unavailable")
                    LabeledContent("Joybus", value: capabilities.joybus ? "Reported" : "Not reported")
                    LabeledContent("SNES", value: capabilities.snes ? "Reported" : "Not reported")
                    LabeledContent("Axis inversion", value: client.analogCapabilities?.invertAllowed == true ? "Supported" : "Not reported")
                } else {
                    Text("Connect and read firmware identity to inspect hardware capabilities.")
                        .foregroundStyle(.secondary)
                }
                guidance("ZL and ZR are digital shoulder controls. The fitted analog or mechanical setting applies to the separate L and R triggers.")
            }
            Section("Fitted L/R triggers") {
                Button("Load trigger modes from verified backup") {
                    guard let data = exportedBackup, data == client.backupData,
                          let capabilities = client.deviceCapabilities else { return }
                    do {
                        let snapshot = try HojaFittedTriggerSnapshot(archive: data,
                                                                    capabilities: capabilities)
                        fittedTriggerSnapshot = snapshot
                        fittedTriggerSourceArchive = data
                        fittedTriggerLeft = snapshot.left.choice
                        fittedTriggerRight = snapshot.right.choice
                        fittedTriggerError = nil
                    } catch {
                        fittedTriggerSnapshot = nil
                        fittedTriggerSourceArchive = nil
                        fittedTriggerError = "This hardware or firmware does not expose the fitted-trigger setting"
                    }
                }
                .disabled(client.state != .ready ||
                          client.deviceCapabilities?.mechanicalTriggers != true ||
                          exportedBackup == nil || exportedBackup != client.backupData)
                if let snapshot = fittedTriggerSnapshot,
                   fittedTriggerSourceArchive == exportedBackup,
                   exportedBackup == client.backupData,
                   client.deviceCapabilities?.mechanicalTriggers == true {
                    Picker("Left trigger", selection: $fittedTriggerLeft) {
                        ForEach(HojaFittedTriggerChoice.allCases) { choice in
                            Text(choice.title).tag(choice)
                        }
                    }
                    Picker("Right trigger", selection: $fittedTriggerRight) {
                        ForEach(HojaFittedTriggerChoice.allCases) { choice in
                            Text(choice.title).tag(choice)
                        }
                    }
                    LabeledContent("Left detected", value: snapshot.left.detectedMechanical ? "Mechanical" : "Analog")
                    LabeledContent("Right detected", value: snapshot.right.detectedMechanical ? "Mechanical" : "Analog")
                    Button("Apply and verify trigger modes") { confirmingFittedTriggerEdit = true }
                        .disabled(client.state != .ready ||
                                  (fittedTriggerLeft == snapshot.left.choice &&
                                   fittedTriggerRight == snapshot.right.choice))
                }
                if let fittedTriggerError { Text(fittedTriggerError).foregroundStyle(.red) }
                if let status = client.restoreStatus { Text(status) }
                guidance("The app edits only the two owner-choice bits. Firmware detection and every other setting stay intact. Export a current private backup before editing.")
            }
            }
    }

    @ViewBuilder private var liveInputContent: some View {
            if visible(.diagnostics) {
            Section("Live controller input") {
                HStack {
                    Button("Show buttons and triggers") {
                        do { try client.setLiveInputMode(.raw); readError = nil }
                        catch { readError = "Could not request live button reports" }
                    }
                    Button("Show stick processing") {
                        do { try client.setLiveInputMode(.joysticks); readError = nil }
                        catch { readError = "Could not request live stick reports" }
                    }
                }
                .disabled(client.state != .ready)
                if let status = client.liveInputStatus { Text(status) }
                if let rate = client.liveReportRate {
                    LabeledContent("Configuration stream", value: String(format: "%.1f reports/s", rate))
                }
                if let input = client.liveInput {
                    LabeledContent("Battery", value: input.batteryPercent.map { "\($0)%" } ?? "Unavailable")
                    LabeledContent("Charging", value: input.charging ? "Yes" : "No")
                    LabeledContent("Charge complete", value: input.chargeComplete ? "Yes" : "No")
                    if input.mode == .raw {
                        Text(input.pressedInputs.isEmpty ? "No buttons pressed" :
                             "Pressed: \(input.pressedInputs.joined(separator: ", "))")
                        ForEach(0..<input.triggerTravel.count, id: \.self) { index in
                            LabeledContent(index == 0 ? "L travel" : "R travel") {
                                ProgressView(value: Double(input.triggerTravel[index]), total: 127)
                                    .frame(width: 160)
                            }
                        }
                    } else {
                        HojaStickTravelPlot(report: input)
                        let names = ["Left X", "Left Y", "C-stick X", "C-stick Y"]
                        ForEach(0..<input.sticksBeforeDeadzone.count, id: \.self) { index in
                            LabeledContent(names[index], value:
                                "\(input.sticksBeforeDeadzone[index]) → \(input.sticksAfterDeadzone[index])")
                        }
                    }
                    LabeledContent("Accelerometer raw", value: input.acceleration.map(String.init).joined(separator: ", "))
                    LabeledContent("Gyroscope raw", value: input.gyro.map(String.init).joined(separator: ", "))
                }
                Button("Export non-private diagnostic summary") {
                    let usingBLE = client.state == .ready &&
                        client.firmwarePair != nil && client.deviceCapabilities != nil
                    guard let firmware = usingBLE ? client.firmwarePair : usbFirmware,
                          let hardware = usingBLE ? client.deviceCapabilities : usbHardware else { return }
                    do {
                        let report = try HojaDiagnosticReport(
                            captured: Date(), firmware: firmware, hardware: hardware,
                            analog: usingBLE ? client.analogCapabilities : usbAnalog,
                            input: usingBLE ? client.liveInput : (usbRawInput ?? usbStickInput),
                            link: usingBLE ? client.linkInfo : nil,
                            reportsPerSecond: usingBLE ? client.liveReportRate : nil)
                        diagnosticDocument = HojaDiagnosticDocument(contents: try report.encode())
                        diagnosticExportError = nil
                        exportingDiagnosticReport = true
                    } catch {
                        diagnosticExportError = "Could not create diagnostic report"
                    }
                }
                .disabled(!Self.diagnosticExportAvailable(
                    bleReady: client.state == .ready,
                    bleFirmware: client.firmwarePair,
                    bleHardware: client.deviceCapabilities,
                    usbFirmware: usbFirmware, usbHardware: usbHardware))
                .fileExporter(isPresented: $exportingDiagnosticReport,
                              document: diagnosticDocument, contentType: .json,
                              defaultFilename: "gcu-diagnostics.json") { result in
                    if case .failure = result { diagnosticExportError = "Diagnostic export failed" }
                }
                if let diagnosticExportError {
                    Text(diagnosticExportError).foregroundStyle(.red)
                }
                guidance("Live reports appear only with a connected compatible configuration service. This rate measures configuration reports, not gameplay latency. Sensor units are raw firmware values.")
            }
            }
    }

    private var content: some View {
        Form {
            #if os(macOS)
            if visible(.overview) || visible(.lighting) {
                Section(visible(.lighting) ? "Controller lighting preview" : "Controller appearance") {
                    GCUControllerStudio(selected: $studioSelected,
                                        ledColors: $baseRGBColors,
                                        brightness: $baseRGBBrightness,
                                        speedMs: $baseRGBSpeed,
                                        loadedFromController: usbBackup != nil,
                                        navigate: onStudioNavigate,
                                        appearanceOnly: true)
                }
            }
            #endif
            if visible(.overview) {
            Section("Connection") {
                if client.state == .unavailable {
                    Text(client.availabilityMessage ?? "Bluetooth is unavailable. USB configuration remains available.")
                        .foregroundStyle(.secondary)
                    Button("Check Bluetooth access") { client.checkBluetoothAccess() }
                        .disabled(client.isCheckingBluetooth)
                } else {
                    Text("Press Plus + Minus on the controller, then select Find controller.")
                        .foregroundStyle(.secondary)
                }
                Text("Status: \(client.state.rawValue)")
                if let error = client.lastError { Text(error).foregroundStyle(.red) }
                HStack {
                    Button("Find controller") { client.scan() }
                        .disabled(client.state != .idle || secureProbeBusy)
                    Button("Stop scan") { client.stopScan() }
                        .disabled(client.state != .scanning)
                    Button("Disconnect") { client.disconnect() }
                        .disabled(client.state == .idle || client.state == .unavailable ||
                                  client.state == .disconnecting)
                }
                ForEach(client.discovered) { item in
                    Button("Connect to \(item.name)") {
                        client.connect(to: item.id)
                    }.disabled((client.state != .idle && client.state != .scanning) ||
                               secureProbeBusy)
                    .help("Bluetooth signal \(item.rssi) dBm · \(item.id.uuidString.prefix(8))")
                }
            }
            }
            if visible(.diagnostics) {
            Section("Experimental secure BLE check") {
                guidance("Only for an authorized opt-in firmware candidate. Hold HOME, Plus and Minus for two seconds, then scan. Ordinary checks are read-only; separately confirmed optional edits change settings.")
                if secureProbe.state == .unavailable {
                    Button("Check secure BLE access") { secureProbe.checkBluetoothAccess() }
                        .disabled(secureProbe.isCheckingBluetooth)
                }
                guidance("For a six-digit Bluetooth code, enter 0=A, 1=B, 2=X, 3=Y, 4=Up, 5=Down, 6=Left, 7=Right, 8=L, 9=R. Release each button before the next digit. HOME cancels; entry expires after 25 seconds.")
                guidance("Connecting may create a persistent Bluetooth bond. The protected installed firmware has no secure service.")
                Text("Status: \(secureProbe.state.rawValue)")
                if let error = secureProbe.closingError { Text(error).foregroundStyle(.red) }
                if let message = secureProbe.message { Text(message) }
                if let pair = secureProbe.firmwarePair {
                    Text("Firmware: RP2040 \(pair.rp2040) · ESP32 0x\(String(pair.esp32, radix: 16, uppercase: true))")
                }
                Toggle("Show experimental settings editors", isOn: $showSecureEditors)
                    .disabled(secureProbeBusy)
                if showSecureEditors {
                    Toggle("Also read all manufacturer settings twice", isOn: $secureAllSettings)
                        .disabled(secureProbeBusy)
                    Text("The settings backup contains private calibration and device identity. Save it in a private location.")
                    if (secureAllSettings || secureSavedProfiles) && secureProbe.state != .idle {
                        Text("Settings blocks verified: \(secureProbe.settingsBlocksVerified) of \(HojaSecureConfigurationRead.totalBlocks)")
                    }
                    Button("Export verified secure settings backup") {
                        guard let data = secureProbe.settingsBackupData else { return }
                        do {
                            secureExportError = nil
                            secureSettingsBackupDocument = try HojaBackupDocument(contents: data)
                            exportingSecureSettingsBackup = true
                        } catch { secureExportError = "Secure settings backup is invalid: \(error)" }
                    }
                    .disabled(secureProbe.state != .passed || secureProbe.settingsBackupData == nil)
                    .fileExporter(isPresented: $exportingSecureSettingsBackup,
                                  document: secureSettingsBackupDocument,
                                  contentType: .data,
                                  defaultFilename: "gcu-secure-settings.hjb2") { result in
                        switch result {
                        case .success: exportedSecureSettingsBackup = secureSettingsBackupDocument?.contents
                        case .failure(let error):
                            exportedSecureSettingsBackup = nil
                            secureExportError = "Secure settings export failed: \(error)"
                        }
                    }
                    Toggle("Also read optional RGB rules", isOn: $secureRGBRules)
                        .disabled(secureProbeBusy)
                    Toggle("Also read optional turbo profiles", isOn: $secureTurbo)
                        .disabled(secureProbeBusy)
                    Toggle("Also read optional face sequences", isOn: $secureFaceSequences)
                        .disabled(secureProbeBusy)
                    Toggle("Also verify console-host metadata twice", isOn: $secureHosts)
                        .disabled(secureProbeBusy)
                    Toggle("Also read four saved profiles twice", isOn: $secureSavedProfiles)
                        .disabled(secureProbeBusy)
                    if let active = secureProbe.verifiedActiveProfile {
                        Text("Active saved profile verified twice: \(Int(active) + 1)")
                    }
                    Button("Export verified secure saved-profile backup") {
                        guard let data = secureProbe.profileBackupData else { return }
                        do {
                            secureExportError = nil
                            secureProfileBackupDocument = try HojaProfileBackupDocument(contents: data)
                            exportingSecureProfileBackup = true
                        } catch { secureExportError = "Secure saved-profile backup is invalid: \(error)" }
                    }
                    .disabled(secureProbe.state != .passed || secureProbe.profileBackupData == nil)
                    .fileExporter(isPresented: $exportingSecureProfileBackup,
                                  document: secureProfileBackupDocument,
                                  contentType: .data,
                                  defaultFilename: "gcu-secure-profiles.hjpf") { result in
                        switch result {
                        case .success:
                            exportedSecureProfileBackup = secureProfileBackupDocument?.contents
                        case .failure(let error):
                            exportedSecureProfileBackup = nil
                            secureExportError = "Secure saved-profile export failed: \(error)"
                        }
                    }
                    Text("This private backup contains saved profile settings. Keep it with your calibration backup.")
                    Button("Import saved-profile archive to compare") {
                        importingSecureProfileRestore = true
                    }
                    .disabled(secureProbe.state != .passed ||
                              exportedSecureProfileBackup == nil ||
                              exportedSecureProfileBackup != secureProbe.profileBackupData)
                    .fileImporter(isPresented: $importingSecureProfileRestore,
                                  allowedContentTypes: [.data],
                                  allowsMultipleSelection: false) { result in
                        do {
                            guard let url = try result.get().first,
                                  let current = secureProbe.profileBackupData,
                                  current == exportedSecureProfileBackup else {
                                throw HojaProtocolError.invalidState
                            }
                            let scoped = url.startAccessingSecurityScopedResource()
                            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                            guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                                  size >= 161, size <= 16_445 else {
                                throw HojaProtocolError.invalidLength
                            }
                            let imported = try Data(contentsOf: url)
                            secureProfileRestoreChanged = try HojaPrivateProfilesBackup.changedProfiles(
                                imported: imported, current: current)
                            importedSecureProfileRestore = secureProfileRestoreChanged.isEmpty ? nil : imported
                            secureExportError = secureProfileRestoreChanged.isEmpty ?
                                "All saved profiles already match" :
                                "Different saved profiles: \(secureProfileRestoreChanged.map { String(Int($0) + 1) }.joined(separator: ", "))"
                        } catch {
                            importedSecureProfileRestore = nil
                            secureProfileRestoreChanged = []
                            secureExportError = "Saved-profile comparison failed: invalid archive, controller or firmware pair"
                        }
                    }
                    if let active = secureProbe.verifiedActiveProfile,
                       !secureProfileRestoreChanged.isEmpty {
                        Picker("Inactive profile to restore", selection: $secureProfileRestoreChoice) {
                            ForEach(0..<HojaProfiles.count, id: \.self) { index in
                                if index != Int(active) {
                                    Text("Profile \(index + 1)").tag(index)
                                }
                            }
                        }
                        Button("Restore one saved profile through authenticated BLE") {
                            confirmingSecureProfileRestore = true
                        }
                        .disabled(client.state != .idle || secureProbe.state != .passed ||
                                  exportedSecureProfileBackup == nil ||
                                  exportedSecureProfileBackup != secureProbe.profileBackupData ||
                                  importedSecureProfileRestore == nil ||
                                  secureProfileRestoreChoice == Int(active) ||
                                  !secureProfileRestoreChanged.contains(UInt8(secureProfileRestoreChoice)))
                        .confirmationDialog("Restore inactive profile \(secureProfileRestoreChoice + 1)?",
                                            isPresented: $confirmingSecureProfileRestore) {
                            Button("Scan, restore once and verify twice") {
                                guard let target = importedSecureProfileRestore,
                                      let current = exportedSecureProfileBackup else { return }
                                do {
                                    try secureProbe.scanForProfileRestore(
                                        targetArchive: target,
                                        exportedCurrentArchive: current,
                                        profile: UInt8(secureProfileRestoreChoice))
                                    secureExportError = nil
                                } catch {
                                    secureExportError = "Secure saved-profile restore could not start; read and export a fresh backup"
                                }
                            }
                        } message: {
                            Text("This writes one inactive saved profile on an experimental firmware candidate. The app reconnects, checks the exact exported current backup, active profile and firmware pair, then stages and verifies the record twice. A lost reply has an unknown outcome; read all profiles again before retrying. Keep both private archives and the independent recovery kit.")
                        }
                    }
                    if let hosts = secureProbe.verifiedHosts {
                        Text("Verified console hosts: \(hosts.count). Addresses are hidden in this view.")
                        Picker("Host for next connection", selection: $secureHostChoice) {
                            Text("Automatic").tag(-1)
                            ForEach(hosts, id: \.index) { host in
                                Text("Saved host \(host.index + 1)").tag(Int(host.index))
                            }
                        }
                        Button("Select host through authenticated BLE") {
                            confirmingSecureHostSelection = true
                        }
                        .disabled(client.state != .idle || secureProbe.state != .passed ||
                                  hosts.isEmpty ||
                                  secureHostSelectedIndex == nil ||
                                  (secureHostChoice != -1 &&
                                   !hosts.contains(where: { Int($0.index) == secureHostChoice })) ||
                                  hosts.first?.selected == secureHostSelectedIndex)
                        .confirmationDialog("Select host for the next connection?",
                                            isPresented: $confirmingSecureHostSelection) {
                            Button("Scan, select once and verify") {
                                do {
                                    guard let target = secureHostSelectedIndex else {
                                        throw HojaProtocolError.invalidState
                                    }
                                    try secureProbe.scanForHostSelection(target)
                                    secureExportError = nil
                                } catch {
                                    secureExportError = "Host selection could not start; read hosts again"
                                }
                            }
                        } message: {
                            Text("The app reconnects to the authenticated service, compares firmware and every saved host against this read, then sends one guarded selection and requires two readbacks. It does not change pairing keys. A disconnect after the write has an unknown result; read hosts again before retrying.")
                        }
                    }
                    if let secureExportError { Text(secureExportError).foregroundStyle(.red) }
                    Button("Export verified secure RGB backup") {
                        guard let data = secureProbe.rgbBackupData else { return }
                        do {
                            secureExportError = nil
                            secureRGBBackupDocument = try HojaRGBBackupDocument(contents: data)
                            exportingSecureRGBBackup = true
                        } catch { secureExportError = "Secure RGB backup is invalid: \(error)" }
                    }
                    .disabled(secureProbe.state != .passed || secureProbe.rgbBackupData == nil)
                    .fileExporter(isPresented: $exportingSecureRGBBackup,
                                  document: secureRGBBackupDocument,
                                  contentType: .data,
                                  defaultFilename: "gcu-secure-rgb.gcrb") { result in
                        switch result {
                        case .success:
                            exportedSecureRGBBackup = secureRGBBackupDocument?.contents
                        case .failure(let error):
                            exportedSecureRGBBackup = nil
                            secureExportError = "Secure RGB export failed: \(error)"
                        }
                    }
                    if let rgbData = secureProbe.rgbBackupData,
                       let snapshot = try? HojaRGBBackup.decode(rgbData) {
                        Stepper("Secure low-battery lighting: \(rgbLowBatteryThreshold)%",
                                value: $rgbLowBatteryThreshold, in: 5...50)
                        Button("Edit RGB threshold through authenticated BLE") {
                            confirmingSecureRGBThresholdEdit = true
                        }
                        .disabled(client.state != .idle || secureProbe.state != .passed ||
                                  exportedSecureSettingsBackup == nil ||
                                  exportedSecureSettingsBackup != secureProbe.settingsBackupData ||
                                  exportedSecureRGBBackup == nil ||
                                  exportedSecureRGBBackup != rgbData ||
                                  rgbLowBatteryThreshold == Int(snapshot.threshold))
                        .confirmationDialog("Start authenticated RGB threshold edit?",
                                            isPresented: $confirmingSecureRGBThresholdEdit) {
                            Button("Scan, write and verify") {
                                guard let settings = exportedSecureSettingsBackup,
                                      let rgb = exportedSecureRGBBackup,
                                      let percent = UInt8(exactly: rgbLowBatteryThreshold) else { return }
                                do {
                                    try secureProbe.scanForRGBThresholdEdit(percent,
                                        exportedSettings: settings, exportedRGB: rgb)
                                    secureExportError = nil
                                } catch {
                                    secureExportError = "Secure RGB threshold edit could not start; verify both private backups"
                                }
                            }
                        } message: {
                            Text("This changes the persistent low-battery lighting threshold. The app reconnects, verifies both backups, writes once and reads all RGB rules and the threshold twice. Reopen secure mode and choose the controller from the scan. After a timeout, read and export fresh backups before retrying.")
                        }
                    }
                    Button("Export verified secure turbo backup") {
                        guard let data = secureProbe.turboBackupData else { return }
                        do {
                            secureExportError = nil
                            secureTurboBackupDocument = try HojaTurboBackupDocument(contents: data)
                            exportingSecureTurboBackup = true
                        } catch { secureExportError = "Secure turbo backup is invalid: \(error)" }
                    }
                    .disabled(secureProbe.state != .passed || secureProbe.turboBackupData == nil)
                    .fileExporter(isPresented: $exportingSecureTurboBackup,
                                  document: secureTurboBackupDocument,
                                  contentType: .data,
                                  defaultFilename: "gcu-secure-turbo.gctb") { result in
                        switch result {
                        case .success: exportedSecureTurboBackup = secureTurboBackupDocument?.contents
                        case .failure(let error):
                            exportedSecureTurboBackup = nil
                            secureExportError = "Secure turbo export failed: \(error)"
                        }
                    }
                    Button("Edit turbo through authenticated BLE") {
                        confirmingSecureTurboEdit = true
                    }
                    .disabled(client.state != .idle || secureProbe.state != .passed ||
                              exportedSecureSettingsBackup == nil ||
                              exportedSecureSettingsBackup != secureProbe.settingsBackupData ||
                              exportedSecureTurboBackup == nil ||
                              exportedSecureTurboBackup != secureProbe.turboBackupData ||
                              turboProfile < 1 || turboProfile > 3 || turboToggle)
                    .confirmationDialog("Start authenticated turbo edit?",
                                        isPresented: $confirmingSecureTurboEdit) {
                        Button("Scan, write and verify") {
                            guard let settings = exportedSecureSettingsBackup,
                                  let turbo = exportedSecureTurboBackup else { return }
                            let value = HojaTurboSetting(faceMask: UInt8(turboMask),
                                dutyPercent: turboMask == 0 ? 0 : UInt8(turboDuty),
                                periodMs: turboMask == 0 ? 0 : UInt16(turboPeriod))
                            do {
                                try secureProbe.scanForTurboEdit(profile: UInt8(turboProfile),
                                    setting: value, exportedSettings: settings,
                                    exportedTurbo: turbo)
                                secureExportError = nil
                            } catch {
                                secureExportError = "Secure edit could not start; verify both private backups"
                            }
                        }
                    } message: {
                        Text("This changes persistent turbo settings. The app reconnects, verifies the same controller and both backups, writes once, then requires two matching readbacks. Reopen secure mode on the controller and choose it from the scan. A timeout requires a fresh read before retrying.")
                    }
                    Button("Export verified secure face-sequence backup") {
                        guard let data = secureProbe.faceBackupData else { return }
                        do {
                            secureExportError = nil
                            secureFaceBackupDocument = try HojaFaceSequenceBackupDocument(contents: data)
                            exportingSecureFaceBackup = true
                        } catch { secureExportError = "Secure face-sequence backup is invalid: \(error)" }
                    }
                    .disabled(secureProbe.state != .passed || secureProbe.faceBackupData == nil)
                    .fileExporter(isPresented: $exportingSecureFaceBackup,
                                  document: secureFaceBackupDocument,
                                  contentType: .data,
                                  defaultFilename: "gcu-secure-face.gcsq") { result in
                        switch result {
                        case .success: exportedSecureFaceBackup = secureFaceBackupDocument?.contents
                        case .failure(let error):
                            exportedSecureFaceBackup = nil
                            secureExportError = "Secure face-sequence export failed: \(error)"
                        }
                    }
                    Button("Load secure face profile into editor") {
                        guard let data = secureProbe.faceBackupData else { return }
                        do {
                            let saved = try HojaFaceSequenceBackup.decode(data)
                            let value = saved.replies[sequenceProfile].value
                            loadedSequenceProfile = sequenceProfile
                            sequenceEnabled = !value.steps.isEmpty
                            sequenceTrigger = value.steps.isEmpty ? 3 : Int(value.triggerMask)
                            sequenceSteps = value.steps.isEmpty ?
                                [HojaSequenceDraftStep(faceMask: 1, durationMs: 100)] :
                                value.steps.map { HojaSequenceDraftStep(faceMask: Int($0.faceMask),
                                                                         durationMs: Int($0.durationMs)) }
                            secureExportError = nil
                        } catch { secureExportError = "Secure face profile could not be loaded" }
                    }
                    .disabled(secureProbe.state != .passed || secureProbe.faceBackupData == nil)
                    Button("Edit face sequence through authenticated BLE") {
                        confirmingSecureFaceEdit = true
                    }
                    .disabled(client.state != .idle || secureProbe.state != .passed ||
                              exportedSecureSettingsBackup == nil ||
                              exportedSecureSettingsBackup != secureProbe.settingsBackupData ||
                              exportedSecureFaceBackup == nil ||
                              exportedSecureFaceBackup != secureProbe.faceBackupData ||
                              sequenceProfile < 1 || sequenceProfile > 3 ||
                              loadedSequenceProfile != sequenceProfile ||
                              (sequenceEnabled && (sequenceSteps.isEmpty ||
                               sequenceSteps.count > HojaFaceSequence.maximumSteps ||
                               sequenceSteps.reduce(0) { $0 + $1.durationMs } > 2000)))
                    .confirmationDialog("Start authenticated face-sequence edit?",
                                        isPresented: $confirmingSecureFaceEdit) {
                        Button("Scan, write and verify") {
                            guard let settings = exportedSecureSettingsBackup,
                                  let face = exportedSecureFaceBackup else { return }
                            let steps = sequenceEnabled ? sequenceSteps.map {
                                HojaFaceSequenceStep(faceMask: UInt8($0.faceMask),
                                                     durationMs: UInt16($0.durationMs))
                            } : []
                            let value = HojaFaceSequenceValue(
                                triggerMask: sequenceEnabled ? UInt8(sequenceTrigger) : 0,
                                steps: steps)
                            do {
                                try secureProbe.scanForFaceEdit(profile: UInt8(sequenceProfile),
                                    value: value, exportedSettings: settings,
                                    exportedFace: face)
                                secureExportError = nil
                            } catch {
                                secureExportError = "Secure face edit could not start; verify both private backups"
                            }
                        }
                    } message: {
                        Text("This changes persistent face-sequence settings. The app reconnects, verifies the same controller and both backups, writes once, then reads all four profiles twice. Reopen secure mode and choose the controller from the scan. A timeout requires a fresh read before retrying.")
                    }
                }
                if let status = secureProbe.status {
                    Text("Battery: \(status.displayPercent.map { "\($0)%" } ?? "unavailable") · " +
                         "external power: \(status.externalPower ? "yes" : "no") · " +
                         "charging: \(status.charging ? "yes" : "no")")
                }
                HStack {
                    Button("Find secure service") {
                        secureExportError = nil
                        if showSecureEditors {
                            secureProbe.scan(includeAllSettings: secureAllSettings,
                                             includeRGBRules: secureRGBRules,
                                             includeTurbo: secureTurbo,
                                             includeFaceSequences: secureFaceSequences,
                                             includeHosts: secureHosts,
                                             includeProfiles: secureSavedProfiles)
                        } else {
                            secureProbe.scan()
                        }
                    }
                        .disabled(client.state != .idle ||
                                  (secureProbe.state != .idle && secureProbe.state != .failed &&
                                   secureProbe.state != .passed))
                    Button("Stop secure check") { secureProbe.disconnect() }
                        .disabled(secureProbe.state == .idle || secureProbe.state == .unavailable ||
                                  secureProbe.state == .disconnecting)
                }
                ForEach(secureProbe.discovered.keys.sorted(by: { $0.uuidString < $1.uuidString }), id: \.self) { id in
                    Button("Check \(secureProbe.discovered[id] ?? "GCU")") {
                        secureProbe.connect(id)
                    }.disabled(secureProbe.state != .scanning)
                }
            }
            }
            if let code = client.pairingCode {
                Section("Confirm on controller") {
                    Text("Press the displayed six-button code on the controller: \(code)")
                    if let progress = client.pairingProgress { Text(progress) }
                }
            }
            if visible(.data) {
            Section("Read settings") {
                Picker("Block", selection: $selectedBlock) {
                    ForEach(HojaConfigBlock.allCases, id: \.rawValue) { block in
                        Text(String(describing: block)).tag(block)
                    }
                }
                Button("Read selected block") {
                    do { try client.read(selectedBlock); readError = nil }
                    catch { readError = "Read request could not be sent" }
                }.disabled(client.state != .ready)
                if let readError { Text(readError).foregroundStyle(.red) }
                if let lastRead = client.lastRead { Text(lastRead) }
            }
            }
            if visible(.overview) {
            Section("Firmware identity") {
                Button("Read both firmware versions") {
                    do { try client.readFirmwarePair(); readError = nil }
                    catch { readError = "Firmware version request could not be sent" }
                }.disabled(client.state != .ready)
                if let status = client.identityStatus { Text(status) }
                if let pair = client.firmwarePair {
                    Text("RP2040: \(pair.rp2040), ESP32: 0x\(String(format: "%04X", pair.esp32))")
                }
            }
            }
            if visible(.data) {
            Section("Private backup") {
                guidance("Read both firmware versions first. The app reads the nine active HHL blocks twice and binds the private backup to this controller's MAC and firmware pair. Saved profiles and recovery records need separate backups.")
                Button("Read active HHL blocks") {
                    do { try client.readBackup(); readError = nil }
                    catch { readError = "Backup read could not start" }
                }.disabled(client.state != .ready || client.firmwarePair == nil)
                if let status = client.backupStatus { Text(status) }
                Button("Save private active-settings backup") {
                    guard let data = client.backupData else { return }
                    do {
                        backupDocument = try HojaBackupDocument(contents: data)
                        exportingBackup = true
                    } catch { readError = "Backup integrity check failed" }
                }.disabled(client.backupData == nil)
                Button("Choose a bound settings backup to restore") {
                    importingRestore = true
                }.disabled(client.backupData == nil ||
                           exportedBackup != client.backupData)
                if let summary = restoreSummary { Text(summary) }
                Button("Restore changed active settings") { confirmingRestore = true }
                    .disabled(client.state != .ready || importedRestore == nil ||
                              exportedBackup == nil || exportedBackup != client.backupData)
                if let status = client.restoreStatus { Text(status) }
                guidance("A restore writes only changed HHL blocks, checks them before saving, then reads all nine blocks twice. Keep the exported current backup. A failed or interrupted restore needs current-settings inspection before another write.")
            }
            }
            snapbackContent
            axisInversionContent
            if visible(.sticks), usbBackup != nil {
                Section("Installed controller calibration") {
                    Button("Open USB calibration and backup") {
                        onStudioNavigate(.sticks)
                    }
                }
            }
            if visible(.sticks) {
            Section("Joystick deadzones") {
                guidance("Export a current private active-settings backup first. Values are percentages of full stick travel, with 0.1% steps and the manufacturer range of 0–48% per field.")
                Button("Load deadzones from verified backup") {
                    guard let data = exportedBackup, data == client.backupData else { return }
                    do {
                        let snapshot = try HojaAnalogDeadzoneSnapshot(archive: data)
                        deadzoneSnapshot = snapshot
                        deadzoneSourceArchive = data
                        deadzoneLeftCenter = snapshot.tenths.leftCenter
                        deadzoneRightCenter = snapshot.tenths.rightCenter
                        deadzoneLeftEdge = snapshot.tenths.leftEdge
                        deadzoneRightEdge = snapshot.tenths.rightEdge
                        deadzoneError = nil
                    } catch {
                        deadzoneSnapshot = nil
                        deadzoneSourceArchive = nil
                        deadzoneError = "Analog block layout or deadzone values need the official HHL editor"
                    }
                }.disabled(client.state != .ready || exportedBackup == nil ||
                           exportedBackup != client.backupData)
                if deadzoneSnapshot != nil, deadzoneSourceArchive == exportedBackup,
                   exportedBackup == client.backupData {
                    HojaDeadzonePreview(leftCenter: deadzoneLeftCenter, leftEdge: deadzoneLeftEdge,
                                        rightCenter: deadzoneRightCenter, rightEdge: deadzoneRightEdge)
                    deadzoneSlider("Left center", value: $deadzoneLeftCenter)
                    deadzoneSlider("Left edge", value: $deadzoneLeftEdge)
                    deadzoneSlider("C-stick center", value: $deadzoneRightCenter)
                    deadzoneSlider("C-stick edge", value: $deadzoneRightEdge)
                    Button("Apply and verify deadzones") { confirmingDeadzoneEdit = true }
                        .disabled(client.state != .ready || exportedBackup == nil ||
                                  exportedBackup != client.backupData ||
                                  deadzoneSourceArchive != exportedBackup)
                }
                if let deadzoneError { Text(deadzoneError).foregroundStyle(.red) }
                guidance("Only fields you change are rewritten; calibration and the other analog settings keep their exact bytes. The existing guarded restore checks the analog block before save and all nine blocks after save.")
            }
            }
            if visible(.sticks) {
            Section("Joystick response curves") {
                guidance("Export a current private active-settings backup first. 1.00 is linear; the manufacturer range is 0.50–3.00 per stick.")
                HojaCurvePreview(left: curveLeft, right: curveRight)
                Button("Load curves from verified backup") {
                    guard let data = exportedBackup, data == client.backupData else { return }
                    do {
                        let snapshot = try HojaAnalogCurveSnapshot(archive: data)
                        curveSnapshot = snapshot
                        curveSourceArchive = data
                        curveLeft = snapshot.curves.leftHundredths
                        curveRight = snapshot.curves.rightHundredths
                        curveError = nil
                    } catch {
                        curveSnapshot = nil
                        curveSourceArchive = nil
                        curveError = "Analog block layout or curve values need the official HHL editor"
                    }
                }.disabled(client.state != .ready || exportedBackup == nil ||
                           exportedBackup != client.backupData)
                if curveSnapshot != nil, curveSourceArchive == exportedBackup,
                   exportedBackup == client.backupData {
                    HStack {
                        Text("Left")
                        Slider(value: Binding(get: { Double(curveLeft) },
                                              set: { curveLeft = Int($0) }), in: 50...300)
                        Text("\(Double(curveLeft) / 100, specifier: "%.2f")")
                            .monospacedDigit().frame(width: 45)
                    }
                    HStack {
                        Text("C-stick")
                        Slider(value: Binding(get: { Double(curveRight) },
                                              set: { curveRight = Int($0) }), in: 50...300)
                        Text("\(Double(curveRight) / 100, specifier: "%.2f")")
                            .monospacedDigit().frame(width: 45)
                    }
                    Button("Apply and verify curves") { confirmingCurveEdit = true }
                        .disabled(client.state != .ready || exportedBackup == nil ||
                                  exportedBackup != client.backupData ||
                                  curveSourceArchive != exportedBackup)
                }
                if let curveError { Text(curveError).foregroundStyle(.red) }
                guidance("Only the changed curve bytes are written. The existing guarded restore verifies the analog block before save and all nine settings blocks after save.")
            }
            }
            if visible(.sticks) {
            Section("Joystick notch tuning") {
                guidance("Set one enabled notch's output angle, output distance and angular snap zone. Its physical calibration point stays unchanged. Export a current private settings backup first.")
                Picker("Stick", selection: $notchRightStick) {
                    Text("Left").tag(false)
                    Text("Right").tag(true)
                }
                Picker("Notch slot", selection: $notchIndex) {
                    ForEach(0..<16, id: \.self) { slot in
                        Text("Slot \(slot + 1)").tag(slot)
                    }
                }
                Button("Load notch from verified backup") {
                    guard let data = exportedBackup, data == client.backupData else { return }
                    do {
                        let snapshot = try HojaNotchSnapSnapshot(
                            archive: data, rightStick: notchRightStick, index: notchIndex)
                        notchSnapshot = snapshot
                        notchSourceArchive = data
                        notchSnapTenths = snapshot.snapTenths
                        notchOutputAngleHundredths = Int((snapshot.outputAngle * 100).rounded())
                        notchOutputDistance = Int(snapshot.outputDistance.rounded())
                        notchError = nil
                    } catch {
                        notchSnapshot = nil
                        notchSourceArchive = nil
                        notchError = "This notch or angle-map layout needs the official HHL editor"
                    }
                }.disabled(client.state != .ready || exportedBackup == nil ||
                           exportedBackup != client.backupData)
                if let snapshot = notchSnapshot,
                   snapshot.rightStick == notchRightStick, snapshot.index == notchIndex,
                   notchSourceArchive == exportedBackup,
                   exportedBackup == client.backupData {
                    Text("Physical input \(snapshot.inputAngle, specifier: "%.2f")°; output \(snapshot.outputAngle, specifier: "%.2f")°")
                    Stepper("Output angle: \(Double(notchOutputAngleHundredths) / 100, specifier: "%.2f")°",
                            value: $notchOutputAngleHundredths,
                            in: snapshot.outputAngleRangeHundredths)
                    Stepper("Output distance: \(notchOutputDistance)",
                            value: $notchOutputDistance, in: 0...3072)
                    Stepper("Snap zone: \(Double(notchSnapTenths) / 10, specifier: "%.1f")°",
                            value: $notchSnapTenths, in: 0...450)
                    Button("Apply and verify notch tuning") { confirmingNotchEdit = true }
                        .disabled(client.state != .ready ||
                                  notchSourceArchive != exportedBackup)
                }
                if let notchError { Text(notchError).foregroundStyle(.red) }
                guidance("The app refuses disabled or reordered notch maps. The existing guarded restore checks the analog block before save and all nine settings blocks after save.")
            }
            }
            if visible(.controls), usbBackup != nil {
                Section("Installed controller mapping") {
                    Button("Open USB mapping and backup") {
                        onStudioNavigate(.controls)
                    }
                }
            }
            if visible(.controls) {
            Section("Default operating modes") {
                guidance("Export a current private active-settings backup first. These are the manufacturer's separate wired and battery defaults.")
                Button("Load defaults from verified backup") {
                    guard let data = exportedBackup, data == client.backupData else { return }
                    do {
                        let snapshot = try HojaDefaultModeSnapshot(archive: data)
                        defaultModeSnapshot = snapshot
                        defaultModeSourceArchive = data
                        defaultModeWired = snapshot.settings.wired
                        defaultModeWireless = snapshot.settings.wireless
                        defaultModeError = nil
                    } catch {
                        defaultModeSnapshot = nil
                        defaultModeSourceArchive = nil
                        defaultModeError = "Default-mode layout or values need the official HHL editor"
                    }
                }.disabled(client.state != .ready || exportedBackup == nil ||
                           exportedBackup != client.backupData)
                if let defaultModeSnapshot, defaultModeSourceArchive == exportedBackup,
                   exportedBackup == client.backupData {
                    Picker("Wired default", selection: $defaultModeWired) {
                        ForEach(HojaDefaultMode.wiredChoices) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    Picker("Battery default", selection: $defaultModeWireless) {
                        ForEach(HojaDefaultMode.wirelessChoices) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    Button("Apply and verify defaults") { confirmingDefaultModeEdit = true }
                        .disabled(client.state != .ready || exportedBackup == nil ||
                                  exportedBackup != client.backupData ||
                                  defaultModeSourceArchive != exportedBackup ||
                                  (defaultModeWired == defaultModeSnapshot.settings.wired &&
                                   defaultModeWireless == defaultModeSnapshot.settings.wireless))
                }
                if let defaultModeError { Text(defaultModeError).foregroundStyle(.red) }
                guidance("Changing the battery default can change Switch 2 wake behavior. New defaults apply at the next controller startup; the official HHL app remains available.")
            }
            }
            hardwareContent
            if visible(.controls) && showFaceEditor {
            Section("Switch face buttons") {
                guidance("Export a current private active-settings backup first. This editor changes only A, X, B and Y outputs in the manufacturer's Switch profile. Other mappings remain available in HHL Gamepad Config.")
                Button("Load Switch mapping from verified backup") {
                    guard let data = exportedBackup, data == client.backupData else { return }
                    do {
                        let snapshot = try HojaSwitchFaceRemapSnapshot(archive: data)
                        faceRemapSnapshot = snapshot
                        faceRemapSourceArchive = data
                        faceA = snapshot.assignments.physicalA
                        faceX = snapshot.assignments.physicalX
                        faceB = snapshot.assignments.physicalB
                        faceY = snapshot.assignments.physicalY
                        faceRemapError = nil
                    } catch {
                        faceRemapSnapshot = nil
                        faceRemapSourceArchive = nil
                        faceRemapError = "Switch mapping layout or existing outputs need the official HHL editor"
                    }
                }.disabled(client.state != .ready || exportedBackup == nil ||
                           exportedBackup != client.backupData)
                if let faceRemapSnapshot, faceRemapSourceArchive == exportedBackup,
                   exportedBackup == client.backupData {
                    HojaFaceMapPreview(assignments: [
                        ("A", faceA), ("X", faceX), ("B", faceB), ("Y", faceY),
                    ])
                    if showFacePicker(.a) {
                        Picker("Physical A", selection: $faceA) {
                            ForEach(HojaSwitchFaceOutput.allCases) { output in
                                Text(output.title).tag(output)
                            }
                        }
                    }
                    if showFacePicker(.x) {
                        Picker("Physical X", selection: $faceX) {
                            ForEach(HojaSwitchFaceOutput.allCases) { output in
                                Text(output.title).tag(output)
                            }
                        }
                    }
                    if showFacePicker(.b) {
                        Picker("Physical B", selection: $faceB) {
                            ForEach(HojaSwitchFaceOutput.allCases) { output in
                                Text(output.title).tag(output)
                            }
                        }
                    }
                    if showFacePicker(.y) {
                        Picker("Physical Y", selection: $faceY) {
                            ForEach(HojaSwitchFaceOutput.allCases) { output in
                                Text(output.title).tag(output)
                            }
                        }
                    }
                    Button("Apply and verify Switch mapping") { confirmingFaceRemap = true }
                        .disabled(client.state != .ready || exportedBackup == nil ||
                                  exportedBackup != client.backupData ||
                                  faceRemapSourceArchive != exportedBackup ||
                                  (faceA == faceRemapSnapshot.assignments.physicalA &&
                                   faceX == faceRemapSnapshot.assignments.physicalX &&
                                   faceB == faceRemapSnapshot.assignments.physicalB &&
                                   faceY == faceRemapSnapshot.assignments.physicalY))
                }
                if let faceRemapError { Text(faceRemapError).foregroundStyle(.red) }
                guidance("Only changed output-code bytes are written. The guarded restore checks the input block before save and all nine settings blocks after save. Recheck A + Power startup and HOME wake after a physical mapping change.")
            }
            }
            if visible(.controls) && showDigitalEditor {
            Section("Other Switch buttons") {
                guidance("Choose one D-pad, shoulder or menu button. Export a current private settings backup first. The HOME and trigger input slots are not edited here.")
                Picker("Physical button", selection: $digitalRemapInput) {
                    ForEach(HojaSwitchDigitalInput.allCases) { input in
                        Text(input.title).tag(input)
                    }
                }
                Button("Load selected mapping from verified backup") {
                    guard let data = exportedBackup, data == client.backupData else { return }
                    do {
                        let snapshot = try HojaSwitchDigitalRemapSnapshot(
                            archive: data, input: digitalRemapInput)
                        digitalRemapSnapshot = snapshot
                        digitalRemapSourceArchive = data
                        digitalRemapOutput = snapshot.output
                        digitalRemapError = nil
                    } catch {
                        digitalRemapSnapshot = nil
                        digitalRemapSourceArchive = nil
                        digitalRemapError = "This mapping layout or output needs the official HHL editor"
                    }
                }.disabled(client.state != .ready || exportedBackup == nil ||
                           exportedBackup != client.backupData)
                if let snapshot = digitalRemapSnapshot,
                   snapshot.input == digitalRemapInput,
                   digitalRemapSourceArchive == exportedBackup,
                   exportedBackup == client.backupData {
                    Picker("Switch output", selection: $digitalRemapOutput) {
                        ForEach(HojaSwitchDigitalOutput.allCases) { output in
                            Text(output.title).tag(output)
                        }
                    }
                    Button("Apply and verify selected mapping") {
                        confirmingDigitalRemap = true
                    }.disabled(client.state != .ready || digitalRemapOutput == snapshot.output)
                }
                if let digitalRemapError { Text(digitalRemapError).foregroundStyle(.red) }
                guidance("The app changes one output code, checks the manufacturer save acknowledgement, then reads all settings twice. The official HHL remapper remains available for other inputs.")
            }
            }
            if visible(.vibration) {
            Section("Haptics") {
                guidance("Export a current private active-settings backup first. The manufacturer stores motor strength as 0–255 and trigger rumble as on or off.")
                Button("Load haptics from verified backup") {
                    guard let data = exportedBackup, data == client.backupData else { return }
                    do {
                        let snapshot = try HojaHapticSnapshot(archive: data)
                        hapticSnapshot = snapshot
                        hapticSourceArchive = data
                        hapticStrength = Int(snapshot.settings.strength)
                        hapticTriggers = snapshot.settings.triggerRumble
                        hapticError = nil
                    } catch {
                        hapticSnapshot = nil
                        hapticSourceArchive = nil
                        hapticError = "Haptic block layout or values need the official HHL editor"
                    }
                }.disabled(client.state != .ready || exportedBackup == nil ||
                           exportedBackup != client.backupData)
                if hapticSnapshot != nil, hapticSourceArchive == exportedBackup,
                   exportedBackup == client.backupData {
                    HStack {
                        Image(systemName: "speaker.wave.1").foregroundStyle(.secondary)
                        Slider(value: Binding(get: { Double(hapticStrength) },
                                              set: { hapticStrength = Int($0) }), in: 0...255)
                            .accessibilityLabel("Motor strength")
                        Image(systemName: "speaker.wave.3").foregroundStyle(.secondary)
                        Text("\(Int(Double(hapticStrength) / 255 * 100))%")
                            .monospacedDigit().frame(width: 46)
                    }
                    Toggle("Trigger rumble", isOn: $hapticTriggers)
                    Button("Apply and verify haptics") { confirmingHapticEdit = true }
                        .disabled(client.state != .ready || exportedBackup == nil ||
                                  exportedBackup != client.backupData ||
                                  hapticSourceArchive != exportedBackup)
                }
                if let hapticError { Text(hapticError).foregroundStyle(.red) }
                Button("Test motor briefly") {
                    do { try client.testHaptics(); hapticError = nil }
                    catch { hapticError = "Motor test could not start; finish other configuration work first" }
                }.disabled(client.state != .ready)
                if let status = client.hapticTestStatus { Text(status) }
                guidance("Only the changed haptic bytes are written. Motor strength is initialized at controller startup, so restart after a verified save to apply it. The official HHL app remains available.")
            }
            }
            if visible(.sticks) {
            Section("Motion sensitivity") {
                guidance("Export a current private active-settings backup first. These are the manufacturer's 50–200% per-axis gyro and accelerometer values.")
                Button("Load motion sensitivity from verified backup") {
                    guard let data = exportedBackup, data == client.backupData else { return }
                    do {
                        let snapshot = try HojaIMUSensitivitySnapshot(archive: data)
                        imuSensitivitySnapshot = snapshot
                        imuSensitivitySourceArchive = data
                        imuGyro = snapshot.settings.gyro
                        imuAccelerometer = snapshot.settings.accelerometer
                        imuSensitivityError = nil
                    } catch {
                        imuSensitivitySnapshot = nil
                        imuSensitivitySourceArchive = nil
                        imuSensitivityError = "IMU block layout or values need the official HHL editor"
                    }
                }.disabled(client.state != .ready || exportedBackup == nil ||
                           exportedBackup != client.backupData)
                if let imuSensitivitySnapshot,
                   imuSensitivitySourceArchive == exportedBackup,
                   exportedBackup == client.backupData {
                    ForEach(0..<3, id: \.self) { axis in
                        Stepper("Gyro \(["X", "Y", "Z"][axis]): \(imuGyro[axis])%",
                                value: $imuGyro[axis], in: 50...200)
                        Stepper("Accelerometer \(["X", "Y", "Z"][axis]): \(imuAccelerometer[axis])%",
                                value: $imuAccelerometer[axis], in: 50...200)
                    }
                    Button("Apply and verify motion sensitivity") {
                        confirmingIMUSensitivityEdit = true
                    }.disabled(client.state != .ready || exportedBackup == nil ||
                               exportedBackup != client.backupData ||
                               imuSensitivitySourceArchive != exportedBackup ||
                               (imuGyro == imuSensitivitySnapshot.settings.gyro &&
                                imuAccelerometer == imuSensitivitySnapshot.settings.accelerometer))
                }
                if let imuSensitivityError { Text(imuSensitivityError).foregroundStyle(.red) }
                guidance("Only changed sensitivity bytes are written. Calibration and the motion-disable mask keep their exact bytes. The official HHL editor remains available.")
            }
            }
            if visible(.sticks) {
            Section("IMU calibration") {
                guidance("Place the controller still on a table. Export a current private active-settings backup first. Calibration takes about six seconds and may wait up to 100 seconds for confirmation.")
                Button("Calibrate and verify IMU") { confirmingIMUCalibration = true }
                    .disabled(client.state != .ready || exportedBackup == nil ||
                              exportedBackup != client.backupData)
                if let status = client.imuCalibrationStatus { Text(status) }
                guidance("The app checks all nine settings blocks before calibration, reads the IMU offsets twice, saves with the manufacturer command and verifies all blocks twice. If interrupted, reconnect and compare settings with your private backup. Re-export the new backup after success.")
            }
            }
            if visible(.sticks) {
            Section("Trigger calibration") {
                guidance("Export a current private active-settings backup first. Start sampling, press each trigger to the membrane and release 3–4 times without clicking the digital stage, then select Finish. Keep the controller connected throughout.")
                Button("Start trigger calibration") { confirmingTriggerCalibration = true }
                    .disabled(client.state != .ready || exportedBackup == nil ||
                              exportedBackup != client.backupData)
                Button("Finish, save and verify triggers") {
                    do {
                        try client.finishTriggerCalibration()
                        readError = nil
                    } catch {
                        readError = "Trigger calibration could not finish; power cycle and compare settings with the private backup"
                    }
                }.disabled(!client.triggerCalibrationCanFinish)
                if let status = client.triggerCalibrationStatus { Text(status) }
                guidance("The app checks all nine settings blocks before sampling, checks both trigger ranges twice, then saves and verifies all blocks twice. If interrupted, power cycle before gameplay and compare settings with your private backup. Re-export after success.")
            }
            }
            if visible(.sticks) {
            Section("Stick calibration") {
                guidance("Export a current private active-settings backup first. Rest both sticks at center, start calibration, then roll each stick slowly around its outer edge about three times. Select Finish afterward.")
                Button("Start stick calibration") { confirmingStickCalibration = true }
                    .disabled(client.state != .ready || exportedBackup == nil ||
                              exportedBackup != client.backupData)
                Button("Finish, save and verify sticks") {
                    do {
                        try client.finishStickCalibration()
                        readError = nil
                    } catch {
                        readError = "Stick calibration could not finish; power cycle and compare settings with the private backup"
                    }
                }.disabled(!client.stickCalibrationCanFinish)
                if let status = client.stickCalibrationStatus { Text(status) }
                guidance("The app checks both sticks' travel and restores your previous response curves before saving. If interrupted, power cycle before gameplay and compare with your backup. Re-export after success.")
            }
            }
            if visible(.lighting) {
            Section("Manufacturer RGB") {
                guidance("Export a current private active-settings backup first. These are the existing HHL animation, speed, brightness and idle-glow settings.")
                #if os(macOS)
                HojaRGBPalette(colors: $baseRGBColors)
                Text(baseRGBSnapshot == nil ?
                     "Color preview only · load verified settings before saving" :
                     "Draft colors from verified settings · save to apply")
                    .font(.caption).foregroundStyle(.secondary)
                #endif
                Button("Load RGB settings from verified backup") {
                    guard let data = exportedBackup, data == client.backupData else { return }
                    do {
                        let snapshot = try HojaBaseRGBSnapshot(archive: data)
                        baseRGBSnapshot = snapshot
                        baseRGBSourceArchive = data
                        baseRGBMode = snapshot.settings.mode
                        baseRGBSpeed = Int(snapshot.settings.speedMs)
                        baseRGBBrightness = Int(snapshot.settings.brightness)
                        baseRGBIdleGlow = snapshot.settings.idleGlow
                        baseRGBColors = snapshot.groupColors
                        baseRGBError = nil
                    } catch {
                        baseRGBSnapshot = nil
                        baseRGBSourceArchive = nil
                        baseRGBError = "Manufacturer RGB layout or values need the official HHL editor"
                    }
                }.disabled(client.state != .ready || exportedBackup == nil ||
                           exportedBackup != client.backupData)
                if let baseRGBSnapshot, baseRGBSourceArchive == exportedBackup,
                   exportedBackup == client.backupData {
                    Picker("Animation", selection: $baseRGBMode) {
                        ForEach(HojaBaseRGBMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    HStack {
                        Text("Speed")
                        Slider(value: Binding(get: { Double(baseRGBSpeed) },
                                              set: { baseRGBSpeed = Int($0) }), in: 300...5000)
                        Text("\(baseRGBSpeed) ms").monospacedDigit().frame(width: 75)
                    }
                    HStack {
                        Text("Brightness")
                        Slider(value: Binding(get: { Double(baseRGBBrightness) },
                                              set: { baseRGBBrightness = Int($0) }), in: 0...4096)
                        Text("\(Int(Double(baseRGBBrightness) / 4096 * 100))%")
                            .monospacedDigit().frame(width: 46)
                    }
                    Toggle("Idle glow", isOn: $baseRGBIdleGlow)
                    Button("Apply and verify RGB") { confirmingBaseRGBEdit = true }
                        .disabled(client.state != .ready || exportedBackup == nil ||
                                  exportedBackup != client.backupData ||
                                  baseRGBSourceArchive != exportedBackup ||
                                  !(300...5000).contains(baseRGBSpeed) ||
                                  !(0...4096).contains(baseRGBBrightness) ||
                                  (baseRGBMode == baseRGBSnapshot.settings.mode &&
                                   baseRGBSpeed == Int(baseRGBSnapshot.settings.speedMs) &&
                                   baseRGBBrightness == Int(baseRGBSnapshot.settings.brightness) &&
                                   baseRGBIdleGlow == baseRGBSnapshot.settings.idleGlow &&
                                   baseRGBColors == baseRGBSnapshot.groupColors))
                }
                if let baseRGBError { Text(baseRGBError).foregroundStyle(.red) }
                guidance("Only the manufacturer's selected RGB fields change. The reserved Breathe mode is excluded. Optional advanced RGB rules are separate. The official HHL editor remains available.")
            }
            }
            if visible(.consoles) {
            Section("Saved consoles") {
                Button("Read host metadata") {
                    do { try client.readHosts(); readError = nil }
                    catch { readError = "Host request could not be sent" }
                }.disabled(client.state != .ready)
                Button("Check pairing backup status") {
                    do { try client.readHostCaptureStatus(); readError = nil }
                    catch { readError = "Pairing status request could not be sent" }
                }.disabled(client.state != .ready)
                if let status = client.hostReadStatus { Text(status) }
                if let selected = client.hostSelected {
                    Text(selected == .max ? "Next connection: automatic" :
                         "Next connection: slot \(selected + 1)")
                }
                ForEach(client.hosts, id: \.index) { host in
                    Text("Slot \(host.index + 1): \(host.consoleType == 2 ? "Switch 2" : host.consoleType == 1 ? "Switch 1" : "Unconfirmed"), profile \((host.profile ?? 0) + 1), priority \(host.priority ?? 0), wake \(host.wake == 2 ? "Switch 2" : host.wake == 1 ? "Switch 1 setting (unavailable)" : "off")")
                }
                guidance("Selection applies on the next connection. It does not classify a console or enable a wake protocol.")
                Picker("Next connection", selection: $selectedHostChoice) {
                    Text("Automatic").tag(-1)
                    ForEach(client.hosts, id: \.index) { host in
                        Text("Slot \(host.index + 1): \(host.consoleType == 2 ? "Switch 2" : host.consoleType == 1 ? "Switch 1" : "Unconfirmed")")
                            .tag(Int(host.index))
                    }
                }
                Button("Save next-connection choice") { confirmingHostSelection = true }
                    .disabled(client.state != .ready || client.hostSelected == nil ||
                              client.hosts.isEmpty ||
                              (selectedHostChoice >= 0 &&
                               !client.hosts.contains(where: { Int($0.index) == selectedHostChoice })))
                Picker("Console to identify", selection: $classificationSlot) {
                    ForEach(client.hosts, id: \.index) { host in
                        Text("Slot \(host.index + 1)").tag(Int(host.index))
                    }
                }
                Picker("Confirmed console type", selection: $classificationType) {
                    Text("Unconfirmed").tag(0)
                    Text("Switch 1").tag(1)
                    Text("Switch 2").tag(2)
                }
                .onChange(of: classificationType) { _, value in
                    if value != 2 { classificationWake = 0 }
                }
                Picker("Wake strategy", selection: $classificationWake) {
                    Text("Disabled").tag(0)
                    if classificationType == 2 {
                        Text("Switch 2 native wake").tag(2)
                    }
                }
                Button("Save console and wake choice") { confirmingHostClassification = true }
                    .disabled(client.state != .ready || client.firmwarePair == nil ||
                              client.hostSelected == nil ||
                              !client.hosts.contains(where: { Int($0.index) == classificationSlot }))
                guidance("Identify the saved console yourself. Switch 2 wake requires this controller's matching native enrollment and current HHL host. Switch 1 wake is not yet implemented. The address and saved record are checked before the change is accepted. To correct a conflicting USB or protocol classification, clear it to Unconfirmed first, then assign the new type.")
                Picker("Console profile slot", selection: $hostProfileSlot) {
                    ForEach(client.hosts, id: \.index) { host in
                        Text("Slot \(host.index + 1)").tag(Int(host.index))
                    }
                }
                Picker("Profile for this console", selection: $hostProfileChoice) {
                    ForEach(client.profiles, id: \.index) { profile in
                        Text(profile.name).tag(Int(profile.index))
                    }
                }
                Button("Associate profile with console") { confirmingHostProfile = true }
                    .disabled(client.state != .ready || client.hostSelected == nil ||
                              client.profiles.count != HojaProfiles.count ||
                              !client.hosts.contains(where: { Int($0.index) == hostProfileSlot &&
                                                               $0.profile != UInt8(hostProfileChoice) }))
                guidance("Read both the saved host list and HHL profiles first. Association changes which existing profile is selected after a confirmed host connects; it does not switch the current profile. The firmware checks the saved host address before writing.")
                Picker("Automatic-order slot", selection: $hostPrioritySlot) {
                    ForEach(client.hosts, id: \.index) { host in
                        Text("Slot \(host.index + 1)").tag(Int(host.index))
                    }
                }
                Picker("Automatic-order priority", selection: $hostPriorityChoice) {
                    ForEach(0..<4, id: \.self) { priority in
                        Text("\(priority)\(priority == 0 ? " (earliest)" : "")").tag(priority)
                    }
                }
                Button("Save automatic-order priority") { confirmingHostPriority = true }
                    .disabled(client.state != .ready || client.firmwarePair == nil ||
                              client.hostSelected == nil ||
                              !client.hosts.contains(where: { Int($0.index) == hostPrioritySlot &&
                                                               $0.priority != UInt8(hostPriorityChoice) }))
                guidance("Automatic selection still tries the HHL legacy host first. These priorities order the other saved hosts; equal values use slot order. The choice applies on the next connection.")
            }
            }
            if visible(.overview) {
            Section("Live diagnostics") {
                Button("Read battery and updater status") {
                    do { try client.readDiagnostics(); readError = nil }
                    catch { readError = "Diagnostics request could not be sent" }
                }.disabled(client.state != .ready)
                if let status = client.diagnosticStatus { Text(status) }
                if let info = client.updateInfo {
                    if let percent = info.batteryPercent {
                        Text("Controller battery: \(percent)%")
                    } else {
                        Text("Controller battery: unavailable")
                    }
                    Text("Firmware updater: \(info.supported ? "available" : "unavailable")")
                    Text("Updater battery gate: \(info.batteryEligible ? "ready" : "not ready")")
                }
                if let link = client.linkInfo {
                    Text("Configuration BLE interval: \(Double(link.intervalUnits) * 1.25) ms")
                    Text("Configuration BLE latency: \(link.latency), MTU: \(link.mtu)")
                }
            }
            }
            liveInputContent
            if visible(.profiles) {
            Section("Profiles") {
                Button("Read profiles") {
                    do { try client.readProfiles(); readError = nil }
                    catch { readError = "Profile request could not be sent" }
                }.disabled(client.state != .ready)
                if let status = client.profileReadStatus { Text(status) }
                ForEach(client.profiles, id: \.index) { profile in
                    Text("\(profile.name)\(profile.index == profile.activeIndex ? " (active)" : "")")
                }
                Picker("Activate profile", selection: $selectedProfile) {
                    ForEach(client.profiles, id: \.index) { profile in
                        Text(profile.name).tag(Int(profile.index))
                    }
                }
                Button("Switch profile") { confirmingProfileSwitch = true }
                    .disabled(client.state != .ready || client.profiles.count != HojaProfiles.count ||
                              !client.profiles.contains(where: { Int($0.index) == selectedProfile &&
                                                               $0.activeIndex != $0.index }))
                guidance("Uses the manufacturer's profile command. The app verifies the active profile with two complete reads after the controller saves the change.")
                DisclosureGroup("Startup profile shortcuts") {
                    guidance("On supported firmware, hold Capture alone or with one D-pad direction while powering on. The selected profile becomes the saved startup choice after a durable save. L/R + Plus recovery and Plus pairing take priority; A alone remains normal Switch startup.")
                    Button("Read startup shortcuts") {
                        do { try client.readStartupProfiles(); readError = nil }
                        catch { readError = "Startup shortcut request could not start" }
                    }.disabled(client.state != .ready)
                    if let status = client.startupProfilesStatus { Text(status) }
                    if client.startupProfiles != nil {
                        Button("Export current shortcut backup") {
                            guard let data = client.startupProfilesBackupData else { return }
                            do {
                                startupBackupDocument = try HojaStartupProfilesBackupDocument(contents: data)
                                exportingStartupBackup = true
                            } catch { readError = "Shortcut backup could not be prepared" }
                        }.disabled(client.startupProfilesBackupData == nil)
                        Button("Import shortcut backup") { importingStartupBackup = true }
                            .disabled(client.startupProfilesBackupData == nil)
                        if importedStartupBackup != nil {
                            Text("Imported shortcut choices are shown below; save to apply them")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(0..<4, id: \.self) { direction in
                            Picker(["Capture + Up", "Capture + Right", "Capture + Down", "Capture + Left"][direction],
                                   selection: Binding(get: { startupChordTargets[direction] },
                                                      set: { startupChordTargets[direction] = $0 })) {
                                Text("Use normal startup").tag(-1)
                                ForEach(0..<4, id: \.self) { profile in
                                    Text("Profile \(profile + 1)").tag(profile)
                                }
                            }
                        }
                        if client.startupProfiles?.wireVersion == 2 {
                            Picker("Capture + Power", selection: $startupCaptureTarget) {
                                Text("Use last saved profile").tag(-1)
                                ForEach(0..<4, id: \.self) { profile in
                                    Text("Profile \(profile + 1)").tag(profile)
                                }
                            }
                        }
                        Button("Save startup shortcuts") { confirmingStartupChords = true }
                            .disabled(client.state != .ready || startupChordDraft == nil ||
                                      startupChordDraft == client.startupProfiles ||
                                      exportedBackup == nil || exportedBackup != client.backupData ||
                                      exportedStartupBackup == nil ||
                                      exportedStartupBackup != client.startupProfilesBackupData)
                        guidance("Export both the private settings backup and current shortcut backup first. Edit while the saved profile is active; a temporary host profile or pending save rejects writes. The controller confirms a durable write and the app reads the table twice. Test each shortcut and the retained startup choice after a power cycle; installed diagnostic firmware does not support this option yet.")
                    }
                }
                DisclosureGroup("Saved profile tools") {
                Button("Read four saved profile records") {
                    profileComparison = nil
                    do { try client.readSavedProfileBackup(); readError = nil }
                    catch { readError = "Saved-profile read could not start; read firmware and active settings first" }
                }.disabled(client.state != .ready || client.backupData == nil)
                if let status = client.profileSnapshotStatus { Text(status) }
                Button("Save private profile backup") {
                    guard let data = client.profileSnapshotData else { return }
                    do {
                        profileBackupDocument = try HojaProfileBackupDocument(contents: data)
                        exportingProfileBackup = true
                    } catch { readError = "Saved-profile backup failed integrity check" }
                }.disabled(client.profileSnapshotData == nil)
                Picker("Profile to rename", selection: $profileRenameChoice) {
                    ForEach(client.profiles, id: \.index) { profile in
                        Text(profile.name).tag(Int(profile.index))
                    }
                }
                TextField("New profile name", text: $profileNewName)
                Button("Rename selected profile") { confirmingProfileRename = true }
                    .disabled(client.state != .ready || client.profiles.count != HojaProfiles.count ||
                              exportedBackup == nil || exportedBackup != client.backupData ||
                              exportedProfileBackup == nil ||
                              exportedProfileBackup != client.profileSnapshotData ||
                              profileNewName.isEmpty || profileNewName.utf8.count > 23 ||
                              profileNewName != profileNewName.trimmingCharacters(in: .whitespacesAndNewlines) ||
                              !client.profiles.contains(where: { Int($0.index) == profileRenameChoice &&
                                                                 $0.name != profileNewName }))
                guidance("Renaming requires exported active-settings and saved-profile backups. The app reads the complete profile list twice before writing, then requires the manufacturer's acknowledgement and two matching reads. It keeps the active profile unchanged. The installed firmware lacks saved-profile backup support.")
                Picker("Copy settings from", selection: $profileCopySource) {
                    ForEach(client.profiles, id: \.index) { profile in
                        Text(profile.name).tag(Int(profile.index))
                    }
                }
                Picker("Into inactive profile", selection: $profileCopyTarget) {
                    ForEach(client.profiles, id: \.index) { profile in
                        Text(profile.name).tag(Int(profile.index))
                    }
                }
                Button("Copy saved settings") { confirmingProfileCopy = true }
                    .disabled(client.state != .ready || client.profiles.count != HojaProfiles.count ||
                              exportedBackup == nil || exportedBackup != client.backupData ||
                              exportedProfileBackup == nil ||
                              exportedProfileBackup != client.profileSnapshotData ||
                              profileCopySource == profileCopyTarget ||
                              !client.profiles.contains(where: {
                                  Int($0.index) == profileCopySource && $0.index != $0.activeIndex
                              }) ||
                              !client.profiles.contains(where: {
                                  Int($0.index) == profileCopyTarget && $0.index != $0.activeIndex
                              }))
                if let status = client.profileCopyStatus { Text(status) }
                guidance("Copies the source's saved settings into another inactive profile, retaining the destination name. Requires exported private backups and exact record readback. The active profile cannot be a source or destination. This source-only editor is unavailable on the installed firmware.")
                Button("Compare or import saved profile backup") { importingProfileCompare = true }
                    .disabled(client.profileSnapshotData == nil)
                if client.profileSnapshotData != nil, let profileComparison {
                    Text(profileComparison)
                }
                Picker("Import archived profile", selection: $profileImportSource) {
                    ForEach(0..<HojaProfiles.count, id: \.self) { index in
                        Text("Archive slot \(index + 1)").tag(index)
                    }
                }
                Picker("Inactive profile to restore", selection: $profileRestoreChoice) {
                    ForEach(client.profiles, id: \.index) { profile in
                        Text(profile.name).tag(Int(profile.index))
                    }
                }
                Button("Restore one inactive saved profile") { confirmingProfileRestore = true }
                    .disabled(client.state != .ready || selectedProfileImportTarget == nil)
                if let status = client.profileRestoreStatus { Text(status) }
                guidance("Choose any archived slot from this same controller and firmware pair. Cross-slot import keeps the destination name; same-slot restore also restores its old name. Requires a fresh private backup and the optional profile commands, which the installed firmware does not expose. Only one inactive slot changes.")
                }
            }
            }
            if visible(.automation) {
            Section("Optional automation") {
                guidance("Read both firmware versions first. The app verifies turbo settings twice before offering a private backup.")
                Button("Read turbo settings") {
                    do { try client.readTurboSettings(); readError = nil }
                    catch { readError = "Turbo settings request could not be sent" }
                }.disabled(client.state != .ready)
                if let status = client.turboReadStatus { Text(status) }
                Button("Check toggle repeat support") {
                    do { try client.readTurboCapabilities(); readError = nil }
                    catch { readError = "Toggle support check could not be sent" }
                }.disabled(client.state != .ready)
                if let status = client.turboCapabilityStatus { Text(status) }
                ForEach(client.turboSettings.indices, id: \.self) { index in
                    let setting = client.turboSettings[index]
                    Text("Profile \(index + 1): \(setting.faceMask == 0 ? "off" : "face mask \(setting.selectedFaces), \(setting.toggle ? "toggle" : "hold"), \(setting.periodMs) ms")")
                }
                Button("Save private turbo settings backup") {
                    guard let data = client.turboBackupData else { return }
                    do {
                        turboBackupDocument = try HojaTurboBackupDocument(contents: data)
                        exportingTurboBackup = true
                    } catch { readError = "Turbo backup integrity check failed" }
                }.disabled(client.turboBackupData == nil)
                Picker("Edit profile", selection: $turboProfile) {
                    ForEach(1..<4, id: \.self) { index in
                        Text("Profile \(index + 1)").tag(index)
                    }
                }
                Button("Load this profile into the editor") {
                    guard client.turboSettings.count == 4 else { return }
                    let value = client.turboSettings[turboProfile]
                    turboMask = Int(value.selectedFaces)
                    turboToggle = value.toggle
                    turboDuty = value.faceMask == 0 ? 50 : Int(value.dutyPercent)
                    turboPeriod = value.faceMask == 0 ? 100 : Int(value.periodMs)
                }.disabled(client.turboSettings.count != 4)
                guidance("Turbo acts on mapped face positions: south, east, west and north. Profile 1 always disables automation.")
                ForEach(0..<4, id: \.self) { bit in
                    Toggle(["South", "East", "West", "North"][bit],
                           isOn: Binding(get: { turboMask & (1 << bit) != 0 },
                                         set: { enabled in
                                             if enabled { turboMask |= 1 << bit }
                                             else { turboMask &= ~(1 << bit) }
                                         }))
                }
                .onChange(of: turboMask) { _, value in
                    if value == 0 { turboToggle = false }
                }
                Picker("Repeat style", selection: $turboToggle) {
                    Text("Hold").tag(false)
                    if client.turboToggleSupported { Text("Toggle").tag(true) }
                }.pickerStyle(.segmented)
                .disabled(!client.turboToggleSupported)
                if turboToggle && !client.turboToggleSupported {
                    guidance("Read toggle repeat support before editing this profile's current toggle setting.")
                }
                if turboMask != 0 {
                    Stepper("Period: \(turboPeriod) ms", value: $turboPeriod, in: 40...250)
                    Stepper("On time: \(turboDuty)%", value: $turboDuty, in: 25...75)
                }
                Button("Save turbo setting to controller") {
                    confirmingTurboEdit = true
                }.disabled(client.state != .ready || client.turboSettings.count != 4 ||
                           (turboToggle && !client.turboToggleSupported) ||
                           exportedTurboBackup == nil ||
                           exportedTurboBackup != client.turboBackupData)
            }
            }
            if visible(.automation) {
            Section("Optional face sequences") {
                guidance("Read both firmware versions first. The app reads every profile twice. Profile 1 always disables sequences.")
                Button("Read face sequences") {
                    do { try client.readFaceSequences(); readError = nil }
                    catch { readError = "Face sequence request could not be sent" }
                }.disabled(client.state != .ready)
                if let status = client.faceSequenceStatus { Text(status) }
                ForEach(client.faceSequences, id: \.profile) { reply in
                    Text("Profile \(reply.profile + 1): \(reply.value.steps.isEmpty ? "off" : "trigger \(reply.value.triggerMask), \(reply.value.steps.count) steps")")
                }
                Button("Save private face sequence backup") {
                    guard let data = client.faceSequenceBackupData else { return }
                    do {
                        faceSequenceBackupDocument = try HojaFaceSequenceBackupDocument(contents: data)
                        exportingFaceSequenceBackup = true
                    } catch { readError = "Face sequence backup integrity check failed" }
                }.disabled(client.faceSequenceBackupData == nil)
                Picker("Edit profile", selection: $sequenceProfile) {
                    ForEach(1..<4, id: \.self) { index in
                        Text("Profile \(index + 1)").tag(index)
                    }
                }
                Button("Load this profile into the editor") {
                    guard client.faceSequences.count == 4 else { return }
                    let value = client.faceSequences[sequenceProfile].value
                    loadedSequenceProfile = sequenceProfile
                    sequenceEnabled = !value.steps.isEmpty
                    sequenceTrigger = value.steps.isEmpty ? 3 : Int(value.triggerMask)
                    sequenceSteps = value.steps.isEmpty ?
                        [HojaSequenceDraftStep(faceMask: 1, durationMs: 100)] :
                        value.steps.map { HojaSequenceDraftStep(faceMask: Int($0.faceMask),
                                                                 durationMs: Int($0.durationMs)) }
                }.disabled(client.faceSequences.count != 4)
                Toggle("Enable sequence", isOn: $sequenceEnabled)
                if sequenceEnabled {
                    Picker("Hold two face positions", selection: $sequenceTrigger) {
                        ForEach([3, 5, 6, 9, 10, 12], id: \.self) { mask in
                            Text(faceNames(mask)).tag(mask)
                        }
                    }
                    ForEach($sequenceSteps) { $step in
                        let number = (sequenceSteps.firstIndex { $0.id == step.id } ?? 0) + 1
                        HojaFaceStepEditor(number: number,
                                           faceMask: $step.faceMask,
                                           durationMs: $step.durationMs,
                                           canRemove: sequenceSteps.count > 1,
                                           canMoveUp: number > 1,
                                           canMoveDown: number < sequenceSteps.count,
                                           onRemove: {
                                               sequenceSteps.removeAll { $0.id == step.id }
                                           }, onMoveUp: {
                                               guard let index = sequenceSteps.firstIndex(where: { $0.id == step.id }),
                                                     index > 0 else { return }
                                               sequenceSteps.swapAt(index, index - 1)
                                           }, onMoveDown: {
                                               guard let index = sequenceSteps.firstIndex(where: { $0.id == step.id }),
                                                     index + 1 < sequenceSteps.count else { return }
                                               sequenceSteps.swapAt(index, index + 1)
                                           })
                    }
                    HojaFaceSequenceTimeline(steps: sequenceSteps.map {
                        (mask: $0.faceMask, durationMs: $0.durationMs)
                    })
                    Button("Add step") {
                        sequenceSteps.append(HojaSequenceDraftStep(faceMask: 0, durationMs: 100))
                    }
                    .disabled(sequenceSteps.count >= HojaFaceSequence.maximumSteps)
                    Text("Total: \(sequenceSteps.reduce(0) { $0 + $1.durationMs }) / 2000 ms")
                }
                Button("Save face sequence to controller") {
                    confirmingSequenceEdit = true
                }.disabled(client.state != .ready || client.faceSequences.count != 4 ||
                           loadedSequenceProfile != sequenceProfile ||
                           exportedFaceSequenceBackup == nil ||
                           exportedFaceSequenceBackup != client.faceSequenceBackupData ||
                           (sequenceEnabled && (sequenceSteps.isEmpty ||
                            sequenceSteps.count > HojaFaceSequence.maximumSteps ||
                            sequenceSteps.reduce(0) { $0 + $1.durationMs } > 2000)))
                guidance("Profile 1 remains free of automation. A saved edit requires an exported private backup, acknowledgement and two matching readbacks.")
            }
            }
            if visible(.lighting) {
            Section("Custom RGB") {
                guidance("Read both firmware versions first. The app verifies the rules twice before offering a private backup.")
                Button("Read RGB rules") {
                    do { try client.readRGBRules(); readError = nil }
                    catch { readError = "RGB rule request could not be sent" }
                }.disabled(client.state != .ready)
                if let status = client.rgbReadStatus { Text(status) }
                if let threshold = client.rgbThreshold {
                    Text("Low-battery lighting starts at \(threshold)%")
                    Stepper("Draft low-battery lighting: \(rgbLowBatteryThreshold)%",
                            value: $rgbLowBatteryThreshold, in: 5...50)
                    Button("Change lighting threshold") { confirmingRGBThreshold = true }
                        .disabled(exportedRGBBackup == nil ||
                                  exportedRGBBackup != client.rgbBackupData ||
                                  rgbLowBatteryThreshold == Int(threshold))
                    Text("This controls RGB rules only; battery shutdown and protection are unchanged.")
                }
                ForEach(client.rgbRules, id: \.index) { item in
                    Text("Rule \(item.index + 1): #\(String(format: "%06X", item.rule.rgb)), priority \(item.rule.priority), profiles \(item.rule.profileMask)")
                }
                Button("Save private RGB rules backup") {
                    guard let data = client.rgbBackupData else { return }
                    do {
                        rgbBackupDocument = try HojaRGBBackupDocument(contents: data)
                        exportingRGBBackup = true
                    } catch { readError = "RGB backup integrity check failed" }
                }.disabled(client.rgbBackupData == nil)
                guidance("Player and notification LEDs keep manufacturer priority. Export a fresh private backup before each change.")
                Text("Draft condition and profile for a new rule or selected-rule change")
                Picker("Profile", selection: $rgbProfile) {
                    ForEach(0..<4, id: \.self) { index in
                        Text("Profile \(index + 1)").tag(index)
                    }
                }
                Picker("When", selection: $rgbCondition) {
                    ForEach(rgbConditions.indices, id: \.self) { index in
                        Text(rgbConditions[index].0).tag(index)
                    }
                }
                #if os(macOS)
                ColorPicker("Rule color", selection: Binding(
                    get: { HojaUIRGB.color(UInt32(rgbHex, radix: 16) ?? 0x0080FF) },
                    set: { rgbHex = GCUAppearanceColor.hex(HojaUIRGB.hex($0)) }))
                #endif
                TextField("RGB hex", text: $rgbHex)
                if let value = UInt32(rgbHex, radix: 16), rgbHex.count == 6 {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(Color(red: Double((value >> 16) & 0xff) / 255,
                                        green: Double((value >> 8) & 0xff) / 255,
                                        blue: Double(value & 0xff) / 255))
                            .frame(width: 28, height: 28)
                            .overlay(Circle().strokeBorder(.secondary, lineWidth: 1))
                        Text("Color preview")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("RGB color preview, \(rgbHex)")
                }
                Button("Add background rule") { confirmingRGBEdit = true }
                    .disabled(client.state != .ready || client.rgbRules.count >= HojaRGBRules.maximum ||
                              rgbHex.count != 6 || UInt32(rgbHex, radix: 16) == nil ||
                              exportedRGBBackup == nil || exportedRGBBackup != client.rgbBackupData)
                if !client.rgbRules.isEmpty {
                    Picker("Existing rule", selection: $rgbSelectedRule) {
                        ForEach(client.rgbRules, id: \.index) { item in
                            Text("Rule \(item.index + 1)").tag(item.index)
                        }
                    }
                    Button("Change selected rule color") { confirmingRGBReplace = true }
                        .disabled(client.state != .ready ||
                                  !client.rgbRules.contains(where: { $0.index == rgbSelectedRule }) ||
                                  rgbHex.count != 6 || UInt32(rgbHex, radix: 16) == nil ||
                                  exportedRGBBackup == nil || exportedRGBBackup != client.rgbBackupData)
                    Button("Change selected rule condition and profile") {
                        confirmingRGBConditionReplace = true
                    }
                    .disabled(client.state != .ready || !rgbConditionReplaceAvailable ||
                              exportedRGBBackup == nil || exportedRGBBackup != client.rgbBackupData)
                    Stepper("Draft priority: \(rgbPriority)", value: $rgbPriority, in: 0...255)
                    Button("Change selected rule priority") {
                        confirmingRGBPriorityReplace = true
                    }
                    .disabled(client.state != .ready ||
                              !client.rgbRules.contains(where: { $0.index == rgbSelectedRule }) ||
                              exportedRGBBackup == nil || exportedRGBBackup != client.rgbBackupData)
                    Button("Delete selected rule", role: .destructive) { confirmingRGBDelete = true }
                        .disabled(client.state != .ready ||
                                  !client.rgbRules.contains(where: { $0.index == rgbSelectedRule }) ||
                                  exportedRGBBackup == nil || exportedRGBBackup != client.rgbBackupData)
                }
            }
            }
        }
        .id(page)
        .formStyle(.grouped)
        .frame(minWidth: 360, minHeight: 280)
        .fileExporter(isPresented: $exportingBackup, document: backupDocument,
                      contentType: .data, defaultFilename: "gcu-private-settings.hjb2") { result in
            switch result {
            case .success: exportedBackup = backupDocument?.contents
            case .failure: readError = "Backup was not saved"
            }
        }
        .fileExporter(isPresented: $exportingProfileBackup, document: profileBackupDocument,
                      contentType: .data, defaultFilename: "gcu-private-profiles.hjpf") { result in
            switch result {
            case .success: exportedProfileBackup = profileBackupDocument?.contents
            case .failure: readError = "Profile backup was not saved"
            }
        }
        .fileExporter(isPresented: $exportingStartupBackup, document: startupBackupDocument,
                      contentType: .data, defaultFilename: "gcu-private-shortcuts.gcsc") { result in
            switch result {
            case .success: exportedStartupBackup = startupBackupDocument?.contents
            case .failure: readError = "Shortcut backup was not saved"
            }
        }
        .fileImporter(isPresented: $importingStartupBackup, allowedContentTypes: [.data],
                      allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first,
                      let boundData = client.backupData,
                      let current = client.startupProfiles else { throw HojaProtocolError.invalidState }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                guard try url.resourceValues(forKeys: [.fileSizeKey]).fileSize == 51 else {
                    throw HojaProtocolError.invalidLength
                }
                let data = try Data(contentsOf: url)
                let bound = try HojaBoundConfigurationBackup.decode(boundData)
                let saved = try HojaStartupProfilesBackup.decode(data, bound: bound,
                                                                 active: current.active,
                                                                 wireVersion: current.wireVersion)
                importedStartupBackup = data
                startupChordTargets = (0..<4).map { saved.target(for: $0) ?? -1 }
                startupCaptureTarget = saved.captureOnlyTarget ?? -1
            } catch {
                importedStartupBackup = nil
                readError = "Shortcut backup does not match this controller and firmware"
            }
        }
        .fileImporter(isPresented: $importingProfileCompare, allowedContentTypes: [.data],
                      allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first,
                      let current = client.profileSnapshotData else {
                    throw HojaProtocolError.invalidState
                }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                      size >= 161, size <= 16_445 else {
                    throw HojaProtocolError.invalidLength
                }
                let imported = try Data(contentsOf: url)
                let changed = try HojaPrivateProfilesBackup.changedProfiles(
                    imported: imported, current: current)
                importedProfileRestore = imported
                profileComparison = changed.isEmpty ?
                    "Each archived slot matches its current slot; cross-slot copy is still available" :
                    "Different saved profiles: \(changed.map { String(Int($0) + 1) }.joined(separator: ", "))"
            } catch {
                importedProfileRestore = nil
                profileComparison = "Comparison failed: invalid archive, controller or firmware pair"
            }
        }
        .fileImporter(isPresented: $importingRestore, allowedContentTypes: [.data],
                      allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else {
                    throw HojaProtocolError.invalidState
                }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                guard try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ==
                        HojaBoundConfigurationBackup.archiveLength else {
                    throw HojaProtocolError.invalidLength
                }
                let data = try Data(contentsOf: url)
                guard let current = client.backupData else {
                    throw HojaProtocolError.invalidState
                }
                let plan = try HojaConfigurationRestore(targetArchive: data,
                                                        currentArchive: current)
                importedRestore = data
                restoreSummary = plan.changedBlocks.isEmpty ?
                    "Imported backup matches the exported snapshot; no write is needed" :
                    "Imported backup matches this controller and firmware. Changed blocks: \(plan.changedBlocks.map { String(describing: $0) }.joined(separator: ", "))"
                readError = nil
            } catch {
                importedRestore = nil
                restoreSummary = nil
                readError = "Backup could not be opened or does not match this controller and firmware"
            }
        }
        .fileExporter(isPresented: $exportingRGBBackup, document: rgbBackupDocument,
                      contentType: .data, defaultFilename: "gcu-private-rgb.gcrb") { result in
            switch result {
            case .success: exportedRGBBackup = rgbBackupDocument?.contents
            case .failure: readError = "RGB backup was not saved"
            }
        }
        .fileExporter(isPresented: $exportingTurboBackup, document: turboBackupDocument,
                      contentType: .data, defaultFilename: "gcu-private-turbo.gctb") { result in
            switch result {
            case .success: exportedTurboBackup = turboBackupDocument?.contents
            case .failure: readError = "Turbo backup was not saved"
            }
        }
        .fileExporter(isPresented: $exportingFaceSequenceBackup,
                      document: faceSequenceBackupDocument, contentType: .data,
                      defaultFilename: "gcu-private-sequences.gcsq") { result in
            switch result {
            case .success: exportedFaceSequenceBackup = faceSequenceBackupDocument?.contents
            case .failure: readError = "Face sequence backup was not saved"
            }
        }
        .confirmationDialog("Write profile \(sequenceProfile + 1) face sequence?",
                            isPresented: $confirmingSequenceEdit) {
            Button("Write and verify face sequence") {
                guard let backup = exportedFaceSequenceBackup else { return }
                let steps = sequenceEnabled ? sequenceSteps.map {
                    HojaFaceSequenceStep(faceMask: UInt8($0.faceMask),
                                         durationMs: UInt16($0.durationMs))
                } : []
                let value = HojaFaceSequenceValue(
                    triggerMask: sequenceEnabled ? UInt8(sequenceTrigger) : 0,
                    steps: steps)
                do {
                    try client.updateFaceSequence(profile: UInt8(sequenceProfile),
                                                  value: value, exportedBackup: backup)
                    readError = nil
                } catch { readError = "Face sequence edit could not start; read again and check the private backup" }
            }
        } message: {
            Text("This changes persistent settings. Keep the exported private backup. Success requires two matching readbacks; a timeout needs a fresh read before retrying.")
        }
        .confirmationDialog("Write profile \(turboProfile + 1) turbo settings?",
                            isPresented: $confirmingTurboEdit) {
            Button("Write and verify turbo setting") {
                guard let backup = exportedTurboBackup else { return }
                let value = HojaTurboSetting(faceMask: UInt8(
                    turboMask | (turboToggle ? Int(HojaTurbo.toggleMode) : 0)),
                    dutyPercent: turboMask == 0 ? 0 : UInt8(turboDuty),
                    periodMs: turboMask == 0 ? 0 : UInt16(turboPeriod))
                do {
                    try client.updateTurboSetting(profile: UInt8(turboProfile),
                                                  setting: value, exportedBackup: backup)
                    readError = nil
                } catch { readError = "Turbo edit could not start; read settings and check the private backup" }
            }
        } message: {
            Text("This changes controller settings. Keep the exported private backup. Success requires two matching readbacks; a timeout needs a fresh read before retrying.")
        }
        .confirmationDialog("Change low-battery RGB lighting threshold?",
                            isPresented: $confirmingRGBThreshold) {
            Button("Save and verify lighting threshold") {
                guard let backup = exportedRGBBackup else { return }
                do {
                    try client.setRGBThreshold(UInt8(rgbLowBatteryThreshold),
                                               exportedBackup: backup)
                    readError = nil
                } catch { readError = "RGB threshold edit could not start; read again and export a fresh backup" }
            }
        } message: {
            Text("This writes the optional RGB setting only. Keep the exported private backup. Two matching readbacks are required.")
        }
        .confirmationDialog("Append a background RGB rule?",
                            isPresented: $confirmingRGBEdit) {
            Button("Write and verify RGB rule") {
                guard let backup = exportedRGBBackup,
                      let color = UInt32(rgbHex, radix: 16), rgbHex.count == 6 else { return }
                let rule = HojaRGBRule(whenAll: rgbConditions[rgbCondition].1,
                    whenNone: 0, rgb: color, group: 0xff, priority: 0,
                    profileMask: UInt8(1 << rgbProfile))
                do {
                    try client.appendRGBRule(rule, exportedBackup: backup)
                    readError = nil
                } catch { readError = "RGB edit could not start; read rules and check the private backup" }
            }
        } message: {
            Text("This adds one persistent background rule for profile \(rgbProfile + 1). The app requires an acknowledgement and two full readbacks. Keep the exported private backup.")
        }
        .confirmationDialog("Change the selected RGB rule's color?",
                            isPresented: $confirmingRGBReplace) {
            Button("Write and verify color") {
                guard let backup = exportedRGBBackup,
                      let item = client.rgbRules.first(where: { $0.index == rgbSelectedRule }),
                      let color = UInt32(rgbHex, radix: 16), rgbHex.count == 6 else { return }
                let old = item.rule
                let changed = HojaRGBRule(whenAll: old.whenAll, whenNone: old.whenNone,
                    rgb: color, group: old.group, priority: old.priority,
                    profileMask: old.profileMask)
                do {
                    try client.replaceRGBRule(index: item.index, with: changed,
                                              exportedBackup: backup)
                    readError = nil
                } catch { readError = "RGB color change could not start; read rules and check the private backup" }
            }
        } message: {
            Text("Only the color changes. The rule's conditions, priority, LED group and profiles stay the same. The app checks the acknowledgement and two full readbacks.")
        }
        .confirmationDialog("Change the selected RGB rule's condition and profile?",
                            isPresented: $confirmingRGBConditionReplace) {
            Button("Write and verify condition and profile") {
                guard let backup = exportedRGBBackup,
                      rgbConditionReplaceAvailable,
                      let item = client.rgbRules.first(where: { $0.index == rgbSelectedRule }) else {
                    return
                }
                let old = item.rule
                let changed = HojaRGBRule(whenAll: rgbConditions[rgbCondition].1,
                    whenNone: old.whenNone, rgb: old.rgb, group: old.group,
                    priority: old.priority, profileMask: UInt8(1 << rgbProfile))
                do {
                    try client.replaceRGBRule(index: item.index, with: changed,
                                              exportedBackup: backup)
                    readError = nil
                } catch { readError = "RGB condition change could not start; read rules and check the private backup" }
            }
        } message: {
            Text("This replaces the rule's required condition and profile choice. Its exclusion conditions, color, priority and LED group remain intact. The app checks the acknowledgement and two full readbacks.")
        }
        .confirmationDialog("Change the selected RGB rule's priority?",
                            isPresented: $confirmingRGBPriorityReplace) {
            Button("Write and verify priority \(rgbPriority)") {
                guard let backup = exportedRGBBackup,
                      let item = client.rgbRules.first(where: { $0.index == rgbSelectedRule }) else {
                    return
                }
                let old = item.rule
                let changed = HojaRGBRule(whenAll: old.whenAll, whenNone: old.whenNone,
                    rgb: old.rgb, group: old.group, priority: UInt8(rgbPriority),
                    profileMask: old.profileMask)
                do {
                    try client.replaceRGBRule(index: item.index, with: changed,
                                              exportedBackup: backup)
                    readError = nil
                } catch { readError = "RGB priority change could not start; read rules and check the private backup" }
            }
        } message: {
            Text("The selected rule keeps its conditions, color, LED group and profiles. Higher priority wins between matching background rules; manufacturer status LEDs remain protected. The app checks the acknowledgement and two full readbacks.")
        }
        .confirmationDialog("Delete the selected RGB rule?",
                            isPresented: $confirmingRGBDelete) {
            Button("Delete and verify rule", role: .destructive) {
                guard let backup = exportedRGBBackup,
                      client.rgbRules.contains(where: { $0.index == rgbSelectedRule }) else { return }
                do {
                    try client.deleteRGBRule(index: rgbSelectedRule, exportedBackup: backup)
                    readError = nil
                } catch { readError = "RGB deletion could not start; read rules and check the private backup" }
            }
        } message: {
            Text("Later rules shift up one position. The app checks the acknowledgement and two full readbacks. Keep the exported private backup.")
        }
        .confirmationDialog("Change the next console connection?",
                            isPresented: $confirmingHostSelection) {
            Button("Save and verify host choice") {
                do {
                    try client.selectHost(selectedHostChoice < 0 ? .max : UInt8(selectedHostChoice))
                    readError = nil
                } catch { readError = "Host choice could not be saved; read the host list again" }
            }
        } message: {
            Text("This saves only the selected host slot. Pairing keys, confirmed console type, wake strategy and profile stay unchanged. The choice takes effect on the next connection.")
        }
        .confirmationDialog("Restore active HHL settings?",
                            isPresented: $confirmingRestore) {
            Button("Write, save and verify changed blocks") {
                guard let target = importedRestore, let current = exportedBackup else { return }
                do {
                    try client.restoreActiveSettings(targetArchive: target,
                                                     exportedCurrentBackup: current)
                    readError = nil
                } catch { readError = "Restore could not start; read and export current settings again" }
            }
        } message: {
            Text("This can change calibration, mappings and saved pairing settings. Use only a backup from this controller and firmware. The app checks staged blocks before SAVE_ALL and verifies the result twice. Keep the current private backup for recovery.")
        }
        .confirmationDialog("Change stick axis direction?",
                            isPresented: $confirmingInversionEdit) {
            Button("Write, save and verify axis direction") {
                guard let current = exportedBackup, current == client.backupData,
                      current == inversionSourceArchive,
                      let inversionSnapshot else { return }
                do {
                    let target = try inversionSnapshot.targetArchive(inverted: inversionDraft)
                    try client.restoreActiveSettings(targetArchive: target,
                                                     exportedCurrentBackup: current)
                    self.inversionSnapshot = nil
                    inversionSourceArchive = nil
                    inversionError = nil
                } catch {
                    inversionError = "Axis edit could not start; read and export current settings again"
                }
            }
        } message: {
            Text("The app verifies all settings twice before changing only allowed axis-direction bits, saves, and verifies all blocks twice. Keep your private backup.")
        }
        .confirmationDialog("Change stick snapback filters?",
                            isPresented: $confirmingSnapbackEdit) {
            Button("Write, save and verify snapback") {
                guard let current = exportedBackup, current == client.backupData,
                      current == snapbackSourceArchive,
                      let snapbackSnapshot else { return }
                do {
                    let desired = try HojaSnapbackSettings(
                        left: snapbackLeft, right: snapbackRight,
                        leftCutoffTenthsHz: snapbackLeftCutoff,
                        rightCutoffTenthsHz: snapbackRightCutoff)
                    let target = try snapbackSnapshot.targetArchive(desired)
                    try client.restoreActiveSettings(targetArchive: target,
                                                     exportedCurrentBackup: current)
                    self.snapbackSnapshot = nil
                    snapbackSourceArchive = nil
                    snapbackError = nil
                } catch {
                    snapbackError = "Snapback edit could not start; read and export current settings again"
                }
            }
        } message: {
            Text("The app reads every setting twice before editing the analog block, saves, then verifies all blocks twice. Preserve your private backup and check stick feel afterward.")
        }
        .confirmationDialog("Change joystick deadzones?",
                            isPresented: $confirmingDeadzoneEdit) {
            Button("Write, save and verify analog settings") {
                guard let current = exportedBackup, current == client.backupData,
                      current == deadzoneSourceArchive,
                      let deadzoneSnapshot else { return }
                do {
                    let desired = try HojaDeadzoneTenths(
                        leftCenter: deadzoneLeftCenter, rightCenter: deadzoneRightCenter,
                        leftEdge: deadzoneLeftEdge, rightEdge: deadzoneRightEdge)
                    let target = try deadzoneSnapshot.targetArchive(desired)
                    try client.restoreActiveSettings(targetArchive: target,
                                                     exportedCurrentBackup: current)
                    self.deadzoneSnapshot = nil
                    deadzoneSourceArchive = nil
                    deadzoneError = nil
                } catch { deadzoneError = "Deadzone edit could not start; read and export current settings again" }
            }
        } message: {
            Text("The app will re-read current settings twice before writing the analog block. Keep your exported backup. If saving or verification fails, inspect current settings before another edit.")
        }
        .confirmationDialog("Change joystick response curves?",
                            isPresented: $confirmingCurveEdit) {
            Button("Write, save and verify curves") {
                guard let current = exportedBackup, current == client.backupData,
                      current == curveSourceArchive,
                      let curveSnapshot else { return }
                do {
                    let desired = try HojaAnalogCurves(leftHundredths: curveLeft,
                                                       rightHundredths: curveRight)
                    let target = try curveSnapshot.targetArchive(desired)
                    try client.restoreActiveSettings(targetArchive: target,
                                                     exportedCurrentBackup: current)
                    self.curveSnapshot = nil
                    curveSourceArchive = nil
                    curveError = nil
                } catch { curveError = "Curve edit could not start; read and export current settings again" }
            }
        } message: {
            Text("The app will re-read current settings twice before writing the analog block. Keep your exported backup. If saving or verification fails, inspect current settings before another edit.")
        }
        .confirmationDialog("Change joystick notch tuning?",
                            isPresented: $confirmingNotchEdit) {
            Button("Write, save and verify notch") {
                guard let current = exportedBackup, current == client.backupData,
                      current == notchSourceArchive, let notchSnapshot,
                      notchSnapshot.rightStick == notchRightStick,
                      notchSnapshot.index == notchIndex else { return }
                do {
                    let target = try notchSnapshot.targetArchive(
                        snapTenths: notchSnapTenths,
                        outputAngleHundredths: notchOutputAngleHundredths,
                        outputDistance: notchOutputDistance)
                    try client.restoreActiveSettings(targetArchive: target,
                                                     exportedCurrentBackup: current)
                    self.notchSnapshot = nil
                    notchSourceArchive = nil
                    notchError = nil
                } catch { notchError = "Notch edit could not start; read and export current settings again" }
            }
        } message: {
            Text("Only the selected enabled notch's chosen output fields and snap zone change. Its physical calibration point stays intact. The app re-reads current settings twice before writing, then checks the save acknowledgement and all nine blocks twice. Keep your exported backup; inspect current settings before retrying an uncertain edit.")
        }
        .confirmationDialog("Change Switch face-button mapping?",
                            isPresented: $confirmingFaceRemap) {
            Button("Write, save and verify mapping") {
                guard let current = exportedBackup, current == client.backupData,
                      current == faceRemapSourceArchive,
                      let faceRemapSnapshot else { return }
                do {
                    let desired = HojaSwitchFaceAssignments(
                        physicalA: faceA, physicalX: faceX,
                        physicalB: faceB, physicalY: faceY)
                    let target = try faceRemapSnapshot.targetArchive(desired)
                    try client.restoreActiveSettings(targetArchive: target,
                                                     exportedCurrentBackup: current)
                    self.faceRemapSnapshot = nil
                    faceRemapSourceArchive = nil
                    faceRemapError = nil
                } catch {
                    faceRemapError = "Switch mapping edit could not start; read and export current settings again"
                }
            }
        } message: {
            Text("The app will re-read current settings twice before changing only selected Switch face-button outputs, then verify all nine blocks after save. Keep your exported backup.")
        }
        .confirmationDialog("Change selected Switch button mapping?",
                            isPresented: $confirmingDigitalRemap) {
            Button("Write, save and verify mapping") {
                guard let current = exportedBackup, current == client.backupData,
                      current == digitalRemapSourceArchive,
                      let snapshot = digitalRemapSnapshot,
                      snapshot.input == digitalRemapInput else { return }
                do {
                    let target = try snapshot.targetArchive(digitalRemapOutput)
                    try client.restoreActiveSettings(targetArchive: target,
                                                     exportedCurrentBackup: current)
                    digitalRemapSnapshot = nil
                    digitalRemapSourceArchive = nil
                    digitalRemapError = nil
                } catch {
                    digitalRemapError = "Switch mapping edit could not start; read and export current settings again"
                }
            }
        } message: {
            Text("The app will re-read current settings twice before changing one Switch output code, then verify all nine blocks after save. Keep your exported backup.")
        }
        .confirmationDialog("Change haptic settings?",
                            isPresented: $confirmingHapticEdit) {
            Button("Write, save and verify haptics") {
                guard let current = exportedBackup, current == client.backupData,
                      current == hapticSourceArchive,
                      let hapticSnapshot,
                      let strength = UInt8(exactly: hapticStrength) else { return }
                do {
                    let desired = HojaHapticSettings(strength: strength,
                                                     triggerRumble: hapticTriggers)
                    let target = try hapticSnapshot.targetArchive(desired)
                    try client.restoreActiveSettings(targetArchive: target,
                                                     exportedCurrentBackup: current)
                    self.hapticSnapshot = nil
                    hapticSourceArchive = nil
                    hapticError = nil
                } catch { hapticError = "Haptic edit could not start; read and export current settings again" }
            }
        } message: {
            Text("The app will re-read current settings twice before changing only the haptic block, then verify all nine blocks after save. Keep your exported backup. Restart the controller for a motor-strength change.")
        }
        .confirmationDialog("Change motion sensitivity?",
                            isPresented: $confirmingIMUSensitivityEdit) {
            Button("Write, save and verify motion settings") {
                guard let current = exportedBackup, current == client.backupData,
                      current == imuSensitivitySourceArchive,
                      let imuSensitivitySnapshot else { return }
                do {
                    let desired = try HojaIMUSensitivities(
                        gyro: imuGyro, accelerometer: imuAccelerometer)
                    let target = try imuSensitivitySnapshot.targetArchive(desired)
                    try client.restoreActiveSettings(targetArchive: target,
                                                     exportedCurrentBackup: current)
                    self.imuSensitivitySnapshot = nil
                    imuSensitivitySourceArchive = nil
                    imuSensitivityError = nil
                } catch {
                    imuSensitivityError = "Motion edit could not start; read and export current settings again"
                }
            }
        } message: {
            Text("The app will re-read current settings twice before changing the IMU block and verify all nine blocks after save. Keep your exported backup. Recheck motion controls after a physical change.")
        }
        .confirmationDialog("Calibrate the IMU while the controller is still?",
                            isPresented: $confirmingIMUCalibration) {
            Button("Start calibration, save and verify") {
                guard let current = exportedBackup, current == client.backupData else { return }
                do {
                    try client.calibrateIMU(exportedCurrentBackup: current)
                    readError = nil
                } catch {
                    readError = "IMU calibration could not start; read and export current settings again"
                }
            }
        } message: {
            Text("Keep the exported private backup. Do not move or disconnect the controller until the app confirms the save and both final reads. Physical motion quality still needs checking afterward.")
        }
        .confirmationDialog("Start trigger calibration?",
                            isPresented: $confirmingTriggerCalibration) {
            Button("Start sampling") {
                guard let current = exportedBackup, current == client.backupData else { return }
                do {
                    try client.startTriggerCalibration(exportedCurrentBackup: current)
                    readError = nil
                } catch {
                    readError = "Trigger calibration could not start; read and export current settings again"
                }
            }
        } message: {
            Text("Keep the exported private backup. Press each trigger to the membrane and release 3–4 times without clicking its digital stage, then select Finish. If the link fails, power cycle before gameplay and compare settings. The app will save only after both ranges are checked.")
        }
        .confirmationDialog("Start stick calibration?",
                            isPresented: $confirmingStickCalibration) {
            Button("Start sampling") {
                guard let current = exportedBackup, current == client.backupData else { return }
                do {
                    try client.startStickCalibration(exportedCurrentBackup: current)
                    readError = nil
                } catch {
                    readError = "Stick calibration could not start; read and export current settings again"
                }
            }
        } message: {
            Text("Leave both sticks centered while Start is sent. Roll both sticks along their outer edges, then select Finish. The app preserves your current response curves and checks both sticks before saving. On interruption, power cycle and compare with your exported private backup.")
        }
        .confirmationDialog("Change fitted L/R trigger modes?",
                            isPresented: $confirmingFittedTriggerEdit) {
            Button("Write, save and verify trigger modes") {
                guard let current = exportedBackup, current == client.backupData,
                      current == fittedTriggerSourceArchive,
                      client.deviceCapabilities?.mechanicalTriggers == true,
                      let fittedTriggerSnapshot else { return }
                do {
                    let target = try fittedTriggerSnapshot.targetArchive(
                        left: fittedTriggerLeft, right: fittedTriggerRight)
                    try client.restoreActiveSettings(targetArchive: target,
                                                     exportedCurrentBackup: current)
                    self.fittedTriggerSnapshot = nil
                    fittedTriggerSourceArchive = nil
                    fittedTriggerError = nil
                } catch {
                    fittedTriggerError = "Trigger-mode edit could not start; read and export current settings again"
                }
            }
        } message: {
            Text("The app checks all settings twice before editing the manufacturer hover block, saves it, then verifies all blocks twice. Keep the exported private backup and check both fitted triggers afterward.")
        }
        .confirmationDialog("Change default operating modes?",
                            isPresented: $confirmingDefaultModeEdit) {
            Button("Write, save and verify defaults") {
                guard let current = exportedBackup, current == client.backupData,
                      current == defaultModeSourceArchive,
                      let defaultModeSnapshot else { return }
                do {
                    let desired = try HojaDefaultModeSettings(wired: defaultModeWired,
                                                               wireless: defaultModeWireless)
                    let target = try defaultModeSnapshot.targetArchive(desired)
                    try client.restoreActiveSettings(targetArchive: target,
                                                     exportedCurrentBackup: current)
                    self.defaultModeSnapshot = nil
                    defaultModeSourceArchive = nil
                    defaultModeError = nil
                } catch {
                    defaultModeError = "Default-mode edit could not start; read and export current settings again"
                }
            }
        } message: {
            Text("The app will re-read current settings twice before changing only the two default-mode bytes, then verify all nine blocks after save. Keep your exported backup. Restart for the new defaults. A non-Switch battery default may stop Switch 2 wake.")
        }
        .confirmationDialog("Change manufacturer RGB settings?",
                            isPresented: $confirmingBaseRGBEdit) {
            Button("Write, save and verify RGB") {
                guard let current = exportedBackup, current == client.backupData,
                      current == baseRGBSourceArchive,
                      let baseRGBSnapshot,
                      let speedMs = UInt16(exactly: baseRGBSpeed),
                      let brightness = UInt16(exactly: baseRGBBrightness) else { return }
                do {
                    let desired = try HojaBaseRGBSettings(mode: baseRGBMode,
                                                           speedMs: speedMs,
                                                           brightness: brightness,
                                                           idleGlow: baseRGBIdleGlow)
                    let target = try baseRGBSnapshot.targetArchive(desired,
                                                                   groupColors: baseRGBColors)
                    try client.restoreActiveSettings(targetArchive: target,
                                                     exportedCurrentBackup: current)
                    self.baseRGBSnapshot = nil
                    baseRGBSourceArchive = nil
                    baseRGBError = nil
                } catch {
                    baseRGBError = "RGB edit could not start; read and export current settings again"
                }
            }
        } message: {
            Text("The app will re-read current settings twice before changing only the selected manufacturer RGB fields, then verify all nine blocks after save. Keep your exported backup.")
        }
        .confirmationDialog("Activate profile \(selectedProfile + 1)?",
                            isPresented: $confirmingProfileSwitch) {
            Button("Switch and verify profile") {
                do { try client.switchProfile(to: UInt8(selectedProfile)); readError = nil }
                catch { readError = "Profile switch could not start; read profiles again" }
            }
        } message: {
            Text("The manufacturer firmware saves the current profile before switching. This app requires a successful controller acknowledgement and two matching complete profile reads.")
        }
        .confirmationDialog("Save startup profile shortcuts?",
                            isPresented: $confirmingStartupChords) {
            Button("Write and verify shortcuts") {
                guard let draft = startupChordDraft, let backup = exportedBackup,
                      let shortcuts = exportedStartupBackup else { return }
                do { try client.updateStartupProfiles(draft, exportedSettingsBackup: backup,
                                                      exportedShortcutBackup: shortcuts); readError = nil }
                catch { readError = "Startup shortcut edit could not start; read and export current settings again" }
            }
        } message: {
            Text("Capture alone or with one D-pad direction can select a saved profile at the next boot on supported firmware. Keep the exported private backup. A timeout is an unknown outcome; read again before retrying.")
        }
        .confirmationDialog("Rename the selected profile?",
                            isPresented: $confirmingProfileRename) {
            Button("Rename and verify") {
                guard let settings = exportedBackup,
                      let profiles = exportedProfileBackup,
                      let index = UInt8(exactly: profileRenameChoice) else { return }
                do {
                    try client.renameProfile(index, to: profileNewName,
                                             exportedSettingsBackup: settings,
                                             exportedProfileBackup: profiles)
                    readError = nil
                } catch { readError = "Rename could not start; read and export current settings and profiles again" }
            }
        } message: {
            Text("This changes one saved profile name without switching profiles. Keep both private backups. If the acknowledgement or verification fails, inspect current profiles before another edit.")
        }
        .confirmationDialog("Replace inactive profile \(profileCopyTarget + 1) settings?",
                            isPresented: $confirmingProfileCopy) {
            Button("Copy and verify saved settings") {
                guard let settings = exportedBackup,
                      let profiles = exportedProfileBackup,
                      let source = UInt8(exactly: profileCopySource),
                      let target = UInt8(exactly: profileCopyTarget) else { return }
                do {
                    try client.copyInactiveProfile(from: source, to: target,
                                                   exportedSettingsBackup: settings,
                                                   exportedProfileBackup: profiles)
                    readError = nil
                } catch { readError = "Profile copy could not start; export current settings and profiles again" }
            }
        } message: {
            Text("The destination's saved settings will be replaced while its name and the active profile stay unchanged. Keep both private backups. A lost acknowledgement is an unknown outcome; read the saved profiles again before any retry.")
        }
        .confirmationDialog("Restore inactive profile \(profileRestoreChoice + 1)?",
                            isPresented: $confirmingProfileRestore) {
            Button("Stage, commit and verify saved profile") {
                guard let target = selectedProfileImportTarget,
                      let current = exportedProfileBackup else { return }
                do {
                    try client.restoreSavedProfile(targetArchive: target,
                                                   exportedCurrentArchive: current,
                                                   profile: UInt8(profileRestoreChoice))
                    readError = nil
                } catch { readError = "Saved-profile restore could not start; read and export current profiles again" }
            }
        } message: {
            Text("This writes one inactive HHL profile through an experimental firmware command. A changed record or incomplete transfer is rejected. If the commit result is uncertain, reconnect and read the saved profiles before taking another action. Keep both private archives and the independent recovery kit.")
        }
        .confirmationDialog("Confirm this saved console?",
                            isPresented: $confirmingHostClassification) {
            Button("Save and verify console type") {
                do {
                    try client.classifyHost(UInt8(classificationSlot),
                                            consoleType: UInt8(classificationType),
                                            wake: UInt8(classificationWake))
                    readError = nil
                } catch { readError = "Console type could not be saved; read the host list again. Clear a conflicting verified type before reassigning it." }
            }
        } message: {
            Text("Only choose a type after identifying this saved console. Clearing returns it to unconfirmed without deleting its bond. Switch 2 wake transmits only if the native enrollment and current HHL host match. The app requires an acknowledgement and two matching controller readbacks.")
        }
        .confirmationDialog("Associate an HHL profile with this console?",
                            isPresented: $confirmingHostProfile) {
            Button("Save and verify profile association") {
                do {
                    try client.associateHostProfile(UInt8(hostProfileSlot),
                                                    profile: UInt8(hostProfileChoice))
                    readError = nil
                } catch { readError = "Profile association could not start; read hosts and profiles again" }
            }
        } message: {
            Text("This changes one saved host's profile choice for future automatic handoff. It preserves the bond, console type and wake strategy. Success requires an acknowledgement and two matching host readbacks.")
        }
        .confirmationDialog("Change automatic host order?",
                            isPresented: $confirmingHostPriority) {
            Button("Save and verify host priority") {
                do {
                    try client.setHostPriority(UInt8(hostPrioritySlot),
                                               priority: UInt8(hostPriorityChoice))
                    readError = nil
                } catch { readError = "Host priority could not be saved; read hosts again" }
            }
        } message: {
            Text("This changes only the selected host's automatic retry order. The pairing key, console type, wake strategy and HHL legacy host remain unchanged. The app checks the address, acknowledgement and two readbacks.")
        }
        .onChange(of: client.turboBackupData) { _, current in
            if exportedTurboBackup != current { exportedTurboBackup = nil }
        }
        .onChange(of: client.rgbBackupData) { _, current in
            if exportedRGBBackup != current { exportedRGBBackup = nil }
        }
        .onChange(of: client.rgbThreshold) { _, current in
            if let current { rgbLowBatteryThreshold = Int(current) }
        }
        .onChange(of: client.faceSequenceBackupData) { _, current in
            if exportedFaceSequenceBackup != current {
                exportedFaceSequenceBackup = nil
                loadedSequenceProfile = nil
            }
        }
        .onChange(of: client.profileSnapshotData) { _, current in
            if exportedProfileBackup != current {
                exportedProfileBackup = nil
                importedProfileRestore = nil
            }
        }
        .onChange(of: client.startupProfiles) { _, current in
            importedStartupBackup = nil
            if exportedStartupBackup != client.startupProfilesBackupData {
                exportedStartupBackup = nil
            }
            if let current {
                startupChordTargets = (0..<4).map { current.target(for: $0) ?? -1 }
                startupCaptureTarget = current.captureOnlyTarget ?? -1
            } else {
                startupChordTargets = [-1, -1, -1, -1]
                startupCaptureTarget = -1
            }
        }
        .onChange(of: client.backupData) { _, current in
            if exportedBackup != current {
                exportedBackup = nil
                importedRestore = nil
                restoreSummary = nil
            }
            if exportedStartupBackup != client.startupProfilesBackupData {
                exportedStartupBackup = nil
                importedStartupBackup = nil
            }
        }
        .onChange(of: client.hostSelected) { _, selected in
            if let selected {
                selectedHostChoice = selected == .max ? -1 : Int(selected)
            }
        }
    }
}
