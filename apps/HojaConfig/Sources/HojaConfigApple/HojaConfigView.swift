import HojaConfigCore
import SwiftUI

// Initial read-only interface shared by macOS and iOS app bundles. It never
// displays token bytes, pairing keys or raw HHL configuration blocks.
public struct HojaConfigView: View {
    @StateObject private var client = HojaBluetoothClient()
    @State private var selectedBlock: HojaConfigBlock = .gamepad
    @State private var readError: String?

    public init() {}

    public var body: some View {
        Form {
            Section("Connection") {
                Text("On the controller, press Plus and Minus to open configuration mode.")
                Text("Status: \(client.state.rawValue)")
                if let error = client.lastError { Text(error).foregroundStyle(.red) }
                HStack {
                    Button("Find controller") { client.scan() }
                        .disabled(client.state != .idle)
                    Button("Stop scan") { client.stopScan() }
                        .disabled(client.state != .scanning)
                    Button("Disconnect") { client.disconnect() }
                        .disabled(client.state == .idle || client.state == .unavailable)
                }
                ForEach(client.discovered) { item in
                    Button("Connect \(item.name) (\(item.id.uuidString.prefix(8)), RSSI \(item.rssi))") {
                        client.connect(to: item.id)
                    }.disabled(client.state != .idle && client.state != .scanning)
                }
            }
            if let code = client.pairingCode {
                Section("Confirm on controller") {
                    Text("Press the displayed six-button code on the controller: \(code)")
                    if let progress = client.pairingProgress { Text(progress) }
                }
            }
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
        .frame(minWidth: 360, minHeight: 280)
    }
}
