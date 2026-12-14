import SwiftUI
import RoomPlan
import UIKit

// Add to an iOS 17+ SwiftUI app target on a LiDAR-equipped device.
struct AKRoomScan: View {
    @StateObject private var scanner = ScanController()
    var body: some View {
        VStack {
            RoomCamera(controller: scanner).ignoresSafeArea(edges: .top)
            Text(scanner.status).font(.footnote)
            HStack {
                Button("Start") { scanner.start() }.disabled(scanner.running || !scanner.supported)
                Button("Finish") { scanner.finish() }.disabled(!scanner.running)
                if !scanner.files.isEmpty { Button("Share scan") { scanner.sharing = true } }
            }.padding()
        }.sheet(isPresented: $scanner.sharing) { ShareFiles(items: scanner.files) }
    }
}
struct RoomCamera: UIViewRepresentable {
    let controller: ScanController
    func makeUIView(context: Context) -> RoomCaptureView { controller.capture }
    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}
}
struct ShareFiles: UIViewControllerRepresentable {
    let items: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
final class ScanController: NSObject, ObservableObject, RoomCaptureViewDelegate {
    let capture = RoomCaptureView(frame: .zero)
    let supported = RoomCaptureSession.isSupported
    @Published var running = false
    @Published var status = "Ready — scan on a supported LiDAR device"
    @Published var files: [URL] = []
    @Published var sharing = false
    override init() { super.init(); capture.delegate = self; if !supported { status = "RoomPlan requires supported LiDAR hardware" } }
    func start() { guard supported else { return }; files = []; running = true; status = "Move slowly around the room"; capture.captureSession.run(configuration: RoomCaptureSession.Configuration()) }
    func finish() { capture.captureSession.stop(); running = false; status = "Processing captured geometry" }
    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool { if let error = error { DispatchQueue.main.async { self.status = error.localizedDescription }; return false }; return true }
    func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
        DispatchQueue.main.async {
            if let error = error { self.status = error.localizedDescription; return }
            do {
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let model = dir.appendingPathComponent("Room.usdz")
                try processedResult.export(to: model)
                let full = dir.appendingPathComponent("RoomPlan.json")
                try JSONEncoder().encode(processedResult).write(to: full)
                // Axis-aligned bounds of wall endpoints, not a replacement for the full RoomPlan geometry.
                var xs: [Float] = [], zs: [Float] = [], heights: [Float] = []
                for wall in processedResult.walls {
                    let t = wall.transform; let half = wall.dimensions.x / 2
                    xs += [t.columns.3.x - t.columns.0.x * half, t.columns.3.x + t.columns.0.x * half]
                    zs += [t.columns.3.z - t.columns.0.z * half, t.columns.3.z + t.columns.0.z * half]
                    heights.append(wall.dimensions.y)
                }
                guard let xmin = xs.min(), let xmax = xs.max(), let zmin = zs.min(), let zmax = zs.max(), let h = heights.max(), xmax > xmin, zmax > zmin, h > 0 else { self.files = [model, full]; self.status = "Geometry exported; no valid room bounds"; return }
                let roomID = UUID().uuidString
                let data: [String: Any] = ["version": 1, "rooms": [["id": roomID, "name": "Scanned room", "width": Double(xmax-xmin), "length": Double(zmax-zmin), "height": Double(h), "source": "RoomPlan wall bounding box"]], "pins": [], "points": []]
                let bridge = dir.appendingPathComponent("AK-spatial.json")
                try JSONSerialization.data(withJSONObject: data, options: .prettyPrinted).write(to: bridge)
                self.files = [model, full, bridge]; self.status = "Scan complete — export geometry and inspection JSON"
            } catch { self.status = error.localizedDescription }
        }
    }
}
