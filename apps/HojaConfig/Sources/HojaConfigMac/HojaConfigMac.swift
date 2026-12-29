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
    @State private var selectedPage: HojaConfigPage
    @State private var selectedControl: GCUVisualControl?
    @StateObject private var usbClient = HojaUSBReadClient()
    @AppStorage("appearance") private var appearance = "system"

    init(initialPage: HojaConfigPage = .overview) {
        _selectedPage = State(initialValue: initialPage)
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
                       onNavigate: { selectedPage = $0 },
                       studioSelection: $selectedControl,
                       usbPanel: AnyView(HojaUSBReadView(client: usbClient,
                                                         studioSelection: $selectedControl)),
                       firmwarePanel: AnyView(HojaInstallerPlanView()),
                       usbRawInput: usbClient.monitoring ? usbClient.liveRawInput : nil,
                       usbStickInput: usbClient.monitoring ? usbClient.liveStickInput : nil,
                       usbLEDFrame: usbClient.monitoring ? usbClient.liveLEDFrame : nil,
                       usbBackup: usbClient.snapshot?.privateBackup,
                       usbTesting: usbClient.monitoring,
                       startUSBTest: { usbClient.monitorInputs() },
                       stopUSBTest: { usbClient.stopInputMonitor() })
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
}
