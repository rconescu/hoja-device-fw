import CoreText
import HojaConfigCore
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Brand resources live in one source folder shared by the existing Mac and
/// future iPhone targets. Device discovery and firmware identifiers stay GCU.
public enum LeviathanBrand {
    public static let productName = "Leviathan"
    public static let hardwareName = "HandHeldLegend GC Ultimate V1 (GCU-R4K)"
    public static let electricCyan = Color(red: 0, green: 234.0 / 255, blue: 242.0 / 255)

    public static func resource(_ name: String, extension ext: String,
                                subdirectory: String) -> URL? {
        Bundle.module.url(forResource: name, withExtension: ext,
                          subdirectory: "Leviathan/\(subdirectory)")
    }

    @discardableResult public static func registerFonts() -> Bool {
        fontsRegistered
    }

    private static let fontsRegistered: Bool = {
        [("Jost_700Bold", "Jost-Bold"),
         ("Jost_400Regular", "Jost-Regular")].allSatisfy { name, postscript in
            guard let url = resource(name, extension: "ttf", subdirectory: "Type") else {
                return false
            }
            var error: Unmanaged<CFError>?
            let registered = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
            _ = error?.takeRetainedValue()
            // A second window can encounter an already registered font.
            let actual = CTFontCopyPostScriptName(CTFontCreateWithName(
                postscript as CFString, 12, nil)) as String
            return registered || actual == postscript
        }
    }()

    public static func headingFont(size: CGFloat) -> Font {
        registerFonts() ? .custom("Jost-Bold", size: size) : .system(size: size, weight: .bold)
    }

    public static func artwork(_ name: String) -> Image? {
        guard let url = resource(name, extension: "png", subdirectory: "Color/PNG") else {
            return nil
        }
        #if os(macOS)
        guard let image = NSImage(contentsOf: url) else { return nil }
        return Image(nsImage: image)
        #else
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        return Image(uiImage: image)
        #endif
    }
}

public struct LeviathanAboutView: View {
    @Environment(\.colorScheme) private var colorScheme
    public let firmware: HojaFirmwarePair?
    public let applicationVersion: String

    public init(firmware: HojaFirmwarePair?, applicationVersion: String) {
        self.firmware = firmware
        self.applicationVersion = applicationVersion
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let logo = LeviathanBrand.artwork(colorScheme == .dark ?
                                                  "Leviathan-Horizontal-On-Dark" :
                                                  "Leviathan-Horizontal-On-Light") {
                logo.resizable().scaledToFit().frame(width: 300, height: 70)
                    .accessibilityLabel("LEVIATHAN")
            } else {
                Text("LEVIATHAN").font(LeviathanBrand.headingFont(size: 28))
            }
            Text("Controller configuration · Version \(applicationVersion)")
                .font(.subheadline).foregroundStyle(.secondary)
            Divider()
            if let firmware {
                LabeledContent("Hardware", value: LeviathanBrand.hardwareName)
                LabeledContent("Leviathan Core", value: "\(firmware.rp2040)")
                LabeledContent("Leviathan Wireless", value:
                    "0x\(String(firmware.esp32, radix: 16, uppercase: true))")
            } else {
                Text("Connect the controller to read its hardware and firmware versions.")
                    .foregroundStyle(.secondary)
            }
            Divider()
            Text("Independent custom software for the HandHeldLegend GC Ultimate V1. Not an official HandHeldLegend or Nintendo product.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Jost typeface © its authors · SIL Open Font License. Controller firmware and third-party components retain their own licenses.")
                .font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(28)
        .frame(width: 500, height: 380, alignment: .topLeading)
        .background(colorScheme == .light ? Color.white :
                    Color(red: 0.09, green: 0.09, blue: 0.10))
    }
}
