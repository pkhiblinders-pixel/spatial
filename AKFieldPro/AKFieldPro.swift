import SwiftUI
import UIKit
import ARKit
import RoomPlan
import RealityKit
import SceneKit
import CoreImage
import QuickLook
import AVFoundation
import simd

@main struct AKFieldPro: App {
    var body: some Scene { WindowGroup { Home().preferredColorScheme(.dark) } }
}

struct Evidence: Codable, Identifiable {
    var id = UUID().uuidString
    var timestamp = ISO8601DateFormatter().string(from: Date())
    var projectName: String
    var unitNo: String
    var inspector: String
    var floor: String
    var room: String
    var trade: String
    var severity: String
    var finding: String
    var originalUrl: String
    var worldPosition: [Float]?
    var spatialReference: String
    var jobTitle = "PDI"
}
struct EvidenceExport: Codable { var photos: [Evidence] }
struct WallRecord: Codable { var room: String; var start: [Float]; var end: [Float]; var height: Float }
struct PlanExport: Codable { var units = "m"; var walls: [WallRecord] }

func makeFolder(_ prefix: String) throws -> URL {
    let base = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    let dir = base.appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}
func writeJSON<T: Encodable>(_ value: T, to url: URL) throws {
    let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; try e.encode(value).write(to: url, options: .atomic)
}
struct ShareSheet: UIViewControllerRepresentable {
    let urls: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: urls, applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
struct Preview: UIViewControllerRepresentable {
    let url: URL
    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL; init(_ url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { url as NSURL }
    }
    func makeCoordinator() -> Coordinator { Coordinator(url) }
    func makeUIViewController(context: Context) -> QLPreviewController { let c = QLPreviewController(); c.dataSource = context.coordinator; return c }
    func updateUIViewController(_ c: QLPreviewController, context: Context) {}
}

struct Home: View {
    @State private var mode = "Rooms"
    var body: some View {
        TabView(selection: $mode) {
            RoomScreen().tabItem { Label("Rooms", systemImage: "room") }.tag("Rooms")
            MeshScreen().tabItem { Label("Mesh", systemImage: "cube.transparent") }.tag("Mesh")
            LibraryScreen().tabItem { Label("Files", systemImage: "folder") }.tag("Files")
        }.tint(.yellow)
    }
}

final class RoomController: NSObject, ObservableObject, RoomCaptureViewDelegate {
    let view = RoomCaptureView(frame: .zero)
    let supported = RoomCaptureSession.isSupported
    @Published var status = "Start in the first room. Keep the app open between rooms."
    @Published var phase = "ready"
    @Published var roomNames: [String] = []
    @Published var walls: [WallRecord] = []
    @Published var evidence: [Evidence] = []
    @Published var files: [URL] = []
    @Published var model: URL?
    @Published var project = "", unit = "", inspector = "", floor = "Ground Floor", room = "Living Room"
    private var rooms: [CapturedRoom] = []
    private var dir: URL?
    private var currentName = ""
    private let ci = CIContext()
    override init() { super.init(); view.delegate = self }
    func start() {
        guard supported, phase == "ready" || phase == "between" else { return }
        guard AVCaptureDevice.authorizationStatus(for: .video) != .denied, AVCaptureDevice.authorizationStatus(for: .video) != .restricted else { status = "Allow Camera access in Settings."; return }
        do { if dir == nil { dir = try makeFolder("House") } } catch { status = error.localizedDescription; return }
        currentName = room.trimmingCharacters(in: .whitespacesAndNewlines); if currentName.isEmpty { currentName = "Room \(rooms.count + 1)" }
        phase = "scanning"; status = "Move slowly around \(currentName). Follow the on-screen guidance."
        view.captureSession.run(configuration: RoomCaptureSession.Configuration())
    }
    func finishRoom() {
        guard phase == "scanning" else { return }
        phase = "processing"; status = "Processing room geometry…"
        view.captureSession.stop(pauseARSession: false)
    }
    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
        if let error = error { DispatchQueue.main.async { self.phase = "failed"; self.status = "Capture failed: \(error.localizedDescription)" }; return false }; return true
    }
    func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
        DispatchQueue.main.async {
            guard self.phase == "processing" else { return }
            if let error = error { self.phase = "failed"; self.status = error.localizedDescription; return }
            guard let dir = self.dir else { self.phase = "failed"; return }
            do {
                let n = self.rooms.count + 1
                let json = dir.appendingPathComponent("Room-\(n).json"), usdz = dir.appendingPathComponent("Room-\(n).usdz")
                try writeJSON(processedResult, to: json); try processedResult.export(to: usdz)
                self.rooms.append(processedResult); self.roomNames.append(self.currentName); self.files += [json, usdz]; self.model = usdz
                for w in processedResult.walls {
                    let t = w.transform, h = w.dimensions.x / 2, a = t.columns.3 - t.columns.0 * h, b = t.columns.3 + t.columns.0 * h
                    self.walls.append(WallRecord(room: self.currentName, start: [a.x,a.z], end: [b.x,b.z], height: w.dimensions.y))
                }
                try self.savePlan(); self.phase = "between"; self.status = "\(self.rooms.count) room(s) saved. Walk into the next room, then start it, or finish house."
            } catch { self.phase = "failed"; self.status = "Export failed: \(error.localizedDescription)" }
        }
    }
    private func track(_ u: URL) { if !files.contains(u) { files.append(u) } }
    func savePlan() throws { guard let dir = dir else { return }; let u = dir.appendingPathComponent("FloorPlan.json"); try writeJSON(PlanExport(walls: walls), to: u); track(u) }
    func finishHouse() {
        guard phase == "between", let dir = dir, !rooms.isEmpty else { return }
        phase = "merging"; status = "Merging captured rooms…"; view.captureSession.arSession.pause()
        let source = rooms
        Task { @MainActor in
            do {
                let structure = try await StructureBuilder(options: [.beautifyObjects]).capturedStructure(from: source)
                let json = dir.appendingPathComponent("House.json"), usdz = dir.appendingPathComponent("House.usdz")
                try writeJSON(structure, to: json); try structure.export(to: usdz); track(json); track(usdz); model = usdz
                phase = "complete"; status = "House saved. Open the model, floor plan or share files."
            } catch { phase = "failed"; status = "Merge failed; individual room files retained. \(error.localizedDescription)" }
        }
    }
    func snag(trade: String, severity: String, finding: String) {
        guard phase == "scanning", let dir = dir, let frame = view.captureSession.arSession.currentFrame else { status = "Start a scan before capturing evidence."; return }
        let image = CIImage(cvPixelBuffer: frame.capturedImage).oriented(.right)
        guard let cg = ci.createCGImage(image, from: image.extent), let data = UIImage(cgImage: cg).jpegData(compressionQuality: 0.82) else { status = "Could not encode evidence image."; return }
        // Center-screen raycast from AR camera in world coordinates. Estimated plane hit is not a certified measurement.
        let t = frame.camera.transform; let origin = SIMD3<Float>(t.columns.3.x,t.columns.3.y,t.columns.3.z)
        let direction = -SIMD3<Float>(t.columns.2.x,t.columns.2.y,t.columns.2.z)
        let query = ARRaycastQuery(origin: origin, direction: direction, allowing: .estimatedPlane, alignment: .any)
        let hit = view.captureSession.arSession.raycast(query).first?.worldTransform.columns.3
        let pos = hit.map { [$0.x,$0.y,$0.z] }
        let item = Evidence(projectName: project, unitNo: unit, inspector: inspector, floor: floor, room: currentName, trade: trade, severity: severity, finding: finding, originalUrl: "data:image/jpeg;base64," + data.base64EncodedString(), worldPosition: pos, spatialReference: pos == nil ? "No surface hit" : "Estimated center raycast, AR world metres")
        do {
            let next = evidence + [item], u = dir.appendingPathComponent("PDI-Evidence.json")
            try writeJSON(EvidenceExport(photos: next), to: u); evidence = next; track(u); status = "Snag \(evidence.count) saved" + (pos == nil ? " (no surface position)" : " with estimated position")
        } catch { status = "Evidence save failed: \(error.localizedDescription)" }
    }
    func interrupt() { if ["scanning","processing","between"].contains(phase) { view.captureSession.arSession.pause(); phase = "failed"; status = "Scan interrupted. Saved rooms remain in Files; start a new house rather than merge unaligned scans." } }
    func reset() { guard phase == "complete" || phase == "failed" else { return }; view.captureSession.arSession.pause(); rooms = []; roomNames = []; walls = []; evidence = []; files = []; model = nil; dir = nil; phase = "ready"; status = "New house. Previous exports remain in Files." }
}
struct RoomCamera: UIViewRepresentable {
    let controller: RoomController
    func makeUIView(context: Context) -> RoomCaptureView { controller.view }
    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}
}
struct RoomScreen: View {
    @StateObject private var c = RoomController()
    @Environment(\.scenePhase) private var scenePhase
    @State private var share = false, preview = false, plan = false, settings = false
    @State private var trade = "Tiling & Flooring", severity = "Minor", finding = ""
    let trades = ["Tiling & Flooring", "Waterproofing", "Walls & Painting", "Doors & Hardware", "Windows & Glazing", "Electrical", "Plumbing & Sanitary", "Carpentry & Joinery", "HVAC & Ducting"]
    var body: some View {
        VStack(spacing: 9) {
            HStack { VStack(alignment: .leading) { Text("AK FIELD PRO").font(.headline); Text("LiDAR · Multi-room PDI").font(.caption).foregroundStyle(.secondary) }; Spacer(); Button { settings = true } label: { Image(systemName: "slider.horizontal.3").font(.title2).padding(8) } }
            if c.supported { RoomCamera(controller: c).frame(maxHeight: .infinity).overlay(alignment: .center) { if c.phase == "scanning" { Image(systemName: "plus").font(.title).foregroundStyle(.yellow).allowsHitTesting(false) } }.clipShape(RoundedRectangle(cornerRadius: 22)) }
            else { ContentUnavailableView("LiDAR device required", systemImage: "camera.metering.unknown", description: Text("RoomPlan is unavailable on this device.")).frame(maxHeight: .infinity) }
            Text(c.status).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
            HStack { Label("\(c.roomNames.count) rooms", systemImage: "square.split.2x2"); Spacer(); Label("\(c.evidence.count) snags", systemImage: "camera") }.font(.caption).foregroundStyle(.secondary)
            if c.phase == "scanning" {
                HStack { Picker("Trade", selection: $trade) { ForEach(trades, id: \.self) { Text($0) } }; Picker("Severity", selection: $severity) { Text("Major"); Text("Minor") }.pickerStyle(.segmented) }
                TextField("Observation / snag", text: $finding).textFieldStyle(.roundedBorder)
                HStack { Button("Capture snag") { c.snag(trade: trade, severity: severity, finding: finding) }.buttonStyle(.bordered); Spacer(); Button("Finish room") { c.finishRoom() }.buttonStyle(.borderedProminent) }
            } else if c.phase == "ready" || c.phase == "between" {
                TextField("Room name", text: $c.room).textFieldStyle(.roundedBorder)
                HStack { Button(c.phase == "ready" ? "Start house scan" : "Scan next room") { c.start() }.buttonStyle(.borderedProminent).disabled(!c.supported); if c.phase == "between" { Button("Finish house") { c.finishHouse() }.buttonStyle(.bordered) } }
            } else if c.phase == "failed" || c.phase == "complete" { Button("New house") { c.reset() }.buttonStyle(.bordered) }
            else { ProgressView() }
            HStack { Button("3D model") { preview = true }.disabled(c.model == nil); Spacer(); Button("Floor plan") { plan = true }.disabled(c.walls.isEmpty); Spacer(); Button("Share") { share = true }.disabled(c.files.isEmpty) }.font(.subheadline).padding(.vertical, 5)
        }.padding(12).sheet(isPresented: $share) { ShareSheet(urls: c.files) }.sheet(isPresented: $preview) { if let u = c.model { Preview(url: u) } }.sheet(isPresented: $plan) { PlanScreen(walls: c.walls) }.sheet(isPresented: $settings) { NavigationStack { Form { TextField("Project", text: $c.project); TextField("Unit", text: $c.unit); TextField("Inspector", text: $c.inspector); TextField("Floor", text: $c.floor) }.navigationTitle("Inspection details").toolbar { Button("Done") { settings = false } } } }
        .onChange(of: scenePhase) { _, new in if new == .background { c.interrupt() } }.onDisappear { c.interrupt() }
    }
}
struct PlanScreen: View {
    let walls: [WallRecord]
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack { VStack { Canvas { ctx, size in
            let pts = walls.flatMap { [$0.start,$0.end] }; guard let minX = pts.map({$0[0]}).min(), let maxX = pts.map({$0[0]}).max(), let minY = pts.map({$0[1]}).min(), let maxY = pts.map({$0[1]}).max() else { return }
            let scale = min(max(1,size.width-60)/CGFloat(max(0.1,maxX-minX)),max(1,size.height-60)/CGFloat(max(0.1,maxY-minY)))
            func point(_ a: [Float]) -> CGPoint { CGPoint(x: 30+CGFloat(a[0]-minX)*scale,y: 30+CGFloat(a[1]-minY)*scale) }
            for w in walls { let a=point(w.start), b=point(w.end); var p=Path(); p.move(to:a); p.addLine(to:b); ctx.stroke(p,with:.color(.white),lineWidth:3); let length=hypot(w.start[0]-w.end[0],w.start[1]-w.end[1]); ctx.draw(Text(String(format:"%.2f m",length)).font(.caption2).foregroundColor(.yellow),at:CGPoint(x:(a.x+b.x)/2,y:(a.y+b.y)/2-12)) }
        }.background(Color(white:0.09)); Text("Estimated wall geometry · verify measurements on site").font(.caption).padding() }.navigationTitle("Floor plan").toolbar { Button("Done") { dismiss() } } }
    }
}

final class MeshController: ObservableObject {
    let view = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
    let supported = ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)
    @Published var running = false
    @Published var status = "Capture continuous LiDAR surface geometry."
    @Published var files: [URL] = []
    func start() {
        guard supported, !running else { return }
        let config = ARWorldTrackingConfiguration(); config.sceneReconstruction = .mesh; config.planeDetection = [.horizontal,.vertical]
        view.debugOptions.insert(.showSceneUnderstanding); files = []; view.session.run(config, options: [.resetTracking,.removeExistingAnchors]); running = true; status = "Walk slowly. Scan each surface from multiple angles."
    }
    func finish() {
        guard running else { return }
        let anchors = view.session.currentFrame?.anchors.compactMap { $0 as? ARMeshAnchor } ?? []
        view.session.pause(); running = false
        guard !anchors.isEmpty else { status = "No mesh captured. Retry on a supported LiDAR device."; return }
        do {
            let dir = try makeFolder("Mesh"), obj = dir.appendingPathComponent("HouseMesh.obj"), ply = dir.appendingPathComponent("HousePoints.ply")
            var vertices: [SIMD3<Float>] = [], triangles: [[Int]] = []
            for anchor in anchors {
                let g = anchor.geometry, v = g.vertices, f = g.faces, base = vertices.count
                for i in 0..<v.count {
                    let p = v.buffer.contents().advanced(by: v.offset+i*v.stride)
                    let a = p.load(as: Float.self), b = p.advanced(by:4).load(as: Float.self), c = p.advanced(by:8).load(as: Float.self)
                    let q = anchor.transform * SIMD4<Float>(a,b,c,1); vertices.append(SIMD3(q.x,q.y,q.z))
                }
                guard f.indexCountPerPrimitive == 3, f.bytesPerIndex == 2 || f.bytesPerIndex == 4 else { continue }
                for i in 0..<f.count {
                    var tri: [Int] = []
                    for j in 0..<3 { let p = f.buffer.contents().advanced(by:(i*3+j)*f.bytesPerIndex); let index = f.bytesPerIndex == 2 ? Int(p.load(as:UInt16.self)) : Int(p.load(as:UInt32.self)); if index < v.count { tri.append(base+index+1) } }
                    if tri.count == 3 { triangles.append(tri) }
                }
            }
            guard !vertices.isEmpty else { status = "No vertices captured."; return }
            let positions = vertices.map { "\($0.x) \($0.y) \($0.z)" }
            let objText = "# AK Field Pro | estimated AR world metres\n" + positions.map { "v " + $0 }.joined(separator:"\n") + "\n" + triangles.map { "f \($0[0]) \($0[1]) \($0[2])" }.joined(separator:"\n") + "\n"
            let plyText = "ply\nformat ascii 1.0\nelement vertex \(vertices.count)\nproperty float x\nproperty float y\nproperty float z\nend_header\n" + positions.joined(separator:"\n") + "\n"
            try objText.write(to:obj,atomically:true,encoding:.utf8); try plyText.write(to:ply,atomically:true,encoding:.utf8)
            files = [obj,ply]; status = "Saved \(vertices.count) vertices and \(triangles.count) triangles. Untextured mesh; metres."
        } catch { status = error.localizedDescription }
    }
    func cancel() { if running { view.session.pause(); running = false; status = "Scan interrupted; start a new scan." } }
}
struct MeshCamera: UIViewRepresentable {
    let controller: MeshController
    func makeUIView(context: Context) -> ARView { controller.view }
    func updateUIView(_ uiView: ARView, context: Context) {}
}
struct MeshScreen: View {
    @StateObject private var c = MeshController()
    @Environment(\.scenePhase) private var scenePhase
    @State private var share = false, model = false
    var body: some View {
        VStack(spacing:12) {
            Text("LiDAR surface scan").font(.title2.bold()).frame(maxWidth:.infinity,alignment:.leading)
            if c.supported { MeshCamera(controller:c).frame(maxHeight:.infinity).clipShape(RoundedRectangle(cornerRadius:22)) } else { ContentUnavailableView("LiDAR required",systemImage:"cube.transparent").frame(maxHeight:.infinity) }
            Text(c.status).font(.footnote)
            HStack { Button(c.running ? "Finish mesh" : "Start mesh scan") { if c.running { c.finish() } else { c.start() } }.buttonStyle(.borderedProminent).disabled(!c.supported); Button("Share OBJ / PLY") { share = true }.buttonStyle(.bordered).disabled(c.files.isEmpty) }
            Button("Inspect mesh") { model = true }.disabled(c.files.isEmpty)
        }.padding().sheet(isPresented:$share) { ShareSheet(urls:c.files) }.sheet(isPresented:$model) { if let u = c.files.first { MeshPreview(url:u) } }.onDisappear { c.cancel() }.onChange(of:scenePhase) { _,new in if new == .background { c.cancel() } }
    }
}
struct MeshPreview: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    var body: some View { NavigationStack { Group { if let scene = try? SCNScene(url:url,options:nil) { SceneView(scene:scene,options:[.allowsCameraControl,.autoenablesDefaultLighting]) } else { ContentUnavailableView("Unable to load mesh",systemImage:"cube") } }.navigationTitle("Surface mesh").toolbar { Button("Done") { dismiss() } } } }
}
struct LibraryScreen: View {
    @State private var folders: [URL] = []
    @State private var sharing = false
    @State private var urls: [URL] = []
    func load() { guard let base = FileManager.default.urls(for:.documentDirectory,in:.userDomainMask).first else { return }; folders = ((try? FileManager.default.contentsOfDirectory(at:base,includingPropertiesForKeys:[.isDirectoryKey])) ?? []).filter { $0.lastPathComponent.hasPrefix("House-") || $0.lastPathComponent.hasPrefix("Mesh-") }.sorted { $0.lastPathComponent < $1.lastPathComponent } }
    var body: some View { NavigationStack { List { if folders.isEmpty { Text("No saved scans yet.").foregroundStyle(.secondary) }; ForEach(folders,id:\.self) { folder in Button { urls = (try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)) ?? []; sharing = !urls.isEmpty } label: { VStack(alignment:.leading) { Text(folder.lastPathComponent.hasPrefix("Mesh-") ? "Surface mesh" : "House scan"); Text(folder.lastPathComponent).font(.caption).foregroundStyle(.secondary) } } } }.navigationTitle("Saved inspections").toolbar { Button("Refresh") { load() } }.onAppear { load() }.sheet(isPresented:$sharing) { ShareSheet(urls:urls) } } }
}
