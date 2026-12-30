import HojaConfigApple
import SwiftUI

@main
struct HojaConfigIOS: App {
    init() { LeviathanBrand.registerFonts() }

    var body: some Scene {
        WindowGroup("Leviathan") {
            HojaConfigView()
        }
    }
}
