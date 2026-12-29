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

private struct HojaMacWorkspace: View {
    @State private var selectedPage: HojaConfigPage? = .overview
    @State private var selectedControl: GCUVisualControl?
    @State private var showGuidance = false
    @AppStorage("appearance") private var appearance = "system"

    private var colorScheme: ColorScheme? {
        switch appearance {
        case "light": .light
        case "dark": .dark
        default: nil
        }
    }

    var body: some View {
        NavigationSplitView {
            List(HojaConfigPage.allCases, selection: $selectedPage) { page in
                Label(page.title, systemImage: page.symbol).tag(page)
            }
            .navigationTitle("GC Ultimate")
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 230)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Show guidance", isOn: $showGuidance)
                    Picker("Appearance", selection: $appearance) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                    .pickerStyle(.menu)
                }
                .font(.caption)
                .padding(12)
            }
        } detail: {
            if selectedPage == .usb {
                HojaUSBReadView()
                    .navigationTitle("USB device")
            } else if selectedPage == .firmware {
                HojaInstallerPlanView()
                    .navigationTitle("Firmware")
            } else {
                HojaConfigView(page: selectedPage ?? .overview,
                               showGuidance: showGuidance,
                               onNavigate: { selectedPage = $0 },
                               studioSelection: $selectedControl)
                    .navigationTitle((selectedPage ?? .overview).title)
            }
        }
        .frame(minWidth: 1080, minHeight: 640)
        .preferredColorScheme(colorScheme)
    }
}
