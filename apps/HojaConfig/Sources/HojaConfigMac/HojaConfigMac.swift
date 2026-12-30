import HojaConfigApple
import HojaConfigCore
import SwiftUI

@main
struct HojaConfigMac: App {
    var body: some Scene {
        WindowGroup("GC Ultimate") {
            HojaMacWorkspace()
        }
    }
}

struct HojaMacWorkspace: View {
    private let autoDiscoverUSB: Bool
    @State private var selectedPage: HojaConfigPage
    @State private var selectedControl: GCUVisualControl?
    @State private var selectedControlAction: HojaConfigPage?
    @State private var pickingControl = false
    @State private var controlPicker = HojaLiveControlPicker()
    @State private var usbDiscovery = HojaUSBAutoDiscovery()
    @State private var usbDiscoveryBusy = false
    @StateObject private var usbClient: HojaUSBReadClient
    @AppStorage("appearance") private var appearance = "system"

    init(initialPage: HojaConfigPage = .overview,
         usbClient: HojaUSBReadClient? = nil,
         autoDiscoverUSB: Bool = true) {
        self.autoDiscoverUSB = autoDiscoverUSB
        _selectedPage = State(initialValue: initialPage)
        _usbClient = StateObject(wrappedValue: usbClient ?? HojaUSBReadClient())
    }

    private var colorScheme: ColorScheme? {
        switch appearance {
        case "light": .light
        case "dark": .dark
        default: nil
        }
    }

    var body: some View {
        HojaConfigView(page: selectedPage,
                       onNavigate: {
                           selectedPage = $0
                           selectedControlAction = nil
                       },
                       studioSelection: $selectedControl,
                       onControllerAction: { selectedControlAction = $0 },
                       usbPanel: AnyView(HojaUSBReadView(client: usbClient,
                                                         studioSelection: $selectedControl,
                                                         controllerAction: selectedControlAction)),
                       firmwarePanel: AnyView(HojaInstallerPlanView(client: usbClient)),
                       usbRawInput: usbClient.monitoring && usbClient.monitoredPreviewMode == nil ?
                           usbClient.liveRawInput : nil,
                       usbStickInput: usbClient.monitoring ? usbClient.liveStickInput : nil,
                       usbLEDFrame: usbClient.monitoring ? usbClient.liveLEDFrame : nil,
                       usbBackup: usbClient.snapshot?.privateBackup,
                       usbFirmware: usbClient.snapshot?.firmware,
                       readUSB: { usbClient.capture() },
                       usbReading: usbClient.busy,
                       usbTesting: usbClient.monitoring,
                       usbPicking: pickingControl,
                       usbTestAvailable: usbClient.canStartInputMonitor,
                       startUSBTest: { usbClient.monitorInputs() },
                       startUSBPick: {
                           guard usbClient.canStartInputMonitor else { return }
                           controlPicker = HojaLiveControlPicker()
                           pickingControl = true
                           usbClient.monitorInputs(for: 20,
                                                   publishEveryRawReport: true)
                       },
                       stopUSBTest: { usbClient.stopInputMonitor() })
        .onReceive(usbClient.$liveRawInput) { report in
            guard pickingControl, let report,
                  let control = controlPicker.observe(report) else { return }
            selectedControl = control
            pickingControl = false
            usbClient.stopInputMonitor()
        }
        .onReceive(usbClient.$monitoring) { active in
            if !active { pickingControl = false }
        }
        .onAppear { if autoDiscoverUSB { scanUSBForAttach() } }
        .onReceive(Timer.publish(every: 5, on: .main, in: .common).autoconnect()) { _ in
            if autoDiscoverUSB { scanUSBForAttach() }
        }
        .toolbar {
            Picker("Appearance", selection: $appearance) {
                Text("System").tag("system")
                Text("Light").tag("light")
                Text("Dark").tag("dark")
            }
            .pickerStyle(.menu)
        }
        .frame(minWidth: 1000, minHeight: 680)
        .preferredColorScheme(colorScheme)
    }

    private func scanUSBForAttach() {
        // Do not add descriptor traffic while the live tester or a guarded
        // configuration transaction owns the cable.
        guard !usbDiscoveryBusy && usbClient.canStartInputMonitor else { return }
        usbDiscoveryBusy = true
        DispatchQueue.global(qos: .utility).async {
            let presence = HojaUSBModePresence.scan() // Descriptors only; no interface claim.
            DispatchQueue.main.async {
                usbDiscoveryBusy = false
                let arrived = usbDiscovery.observe(presence)
                if presence != .normal && presence != .inconclusive &&
                    usbClient.snapshot != nil {
                    usbClient.noteUSBDetached()
                }
                if arrived && usbClient.canStartInputMonitor &&
                    usbClient.snapshot == nil {
                    usbClient.capture()
                }
            }
        }
    }
}
