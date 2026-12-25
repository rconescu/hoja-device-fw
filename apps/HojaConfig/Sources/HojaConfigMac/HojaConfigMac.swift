import HojaConfigApple
import SwiftUI

@main
struct HojaConfigMac: App {
    var body: some Scene {
        WindowGroup("HOJA Configuration") {
            TabView {
                HojaConfigView().tabItem { Text("Controller") }
                HojaInstallerPlanView().tabItem { Text("Firmware plan") }
            }
        }
    }
}
