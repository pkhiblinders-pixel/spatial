# AK Field Pro — native LiDAR scanner (development source)

## What this package is
An iOS 17+ SwiftUI Xcode project that calls Apple's real RoomPlan and ARKit APIs. It is not an IPA, a signed app, or a browser simulation. It has not been compiled with an Apple SDK or tested on an iPhone. Linux Swift parser and project property-list checks passed. Android is not a complete application: the previous ARCore depth-sampling module is included in Android/ for further development only. The prior PDI web app and original BHAAJE report builder are retained in Web/ as separate companion applications.

## Run on an iPhone
1. Extract the ZIP on a Mac with Xcode supporting iOS 17 or later.
2. Open AKFieldPro.xcodeproj. Select the AKFieldPro target, Signing & Capabilities, enable automatic signing, select your Apple development team, and choose a unique bundle ID if needed.
3. Connect a supported LiDAR-equipped iPhone or iPad, trust the Mac, enable Developer Mode if prompted, and choose the physical device as the run destination. A simulator cannot perform LiDAR capture.
4. Build/run using Cmd+R; grant camera access. If the compiler reports an SDK/API issue, resolve it before distributing; no Xcode build was available here.
5. For repeat installations and team distribution, use the normal Apple signing/TestFlight process. Do not install an unsigned IPA.

## Rooms tab — actual RoomPlan capture
Enter project/unit/inspector/floor in the slider settings, name the room, then tap Start house scan. Follow RoomPlan guidance while walking slowly. Capture snags by aiming the center crosshair at the defect, choosing the trade/severity and entering an observation. Finish room; stay in the app and walk to the next room without resetting the session. Name it and tap Scan next room. When finished, tap Finish house to merge captured rooms. Interruption/backgrounding invalidates the continuous capture; already exported rooms remain in Files. This is a continuous same-floor workflow, not validated multi-storey alignment. Do not scan stairs while looking at the screen.

Outputs stored in app Documents: Room-N.usdz, Room-N.json, House.usdz, House.json, FloorPlan.json and PDI-Evidence.json. Floor plan shows wall segments with estimated wall lengths; it does not reconstruct all openings in the 2D view. The 3D preview uses Quick Look. Snags store the photo and estimated center-raycast world position; no hit is stored as null, never fabricated. Markers are not rendered in the USDZ. The native evidence capture is a scan-time frame capture, not a full replacement for the Apple-style web PDI photo/video camera. No GPS or automatic component classification in the native app.

## Mesh tab — real ARKit scene reconstruction
Start mesh scan, walk slowly, then Finish mesh. Exports actual ARMeshAnchor vertices transformed to shared world coordinates and triangle faces as OBJ, plus uncolored ASCII PLY vertices. Native SceneKit preview attempts to load OBJ. Raw mesh is untextured, unmerged at anchor seams, may have gaps and has no persistent cross-session alignment. Large captures can consume substantial memory and time. The Rooms and Mesh tabs are separate capture sessions; their world coordinate frames are not interchangeable.

## Report workflow
Share PDI-Evidence.json to Files/AirDrop. Open Web/ReportBuilder.html on your computer and import it. The original report builder accepts a photos array, originalUrl data URLs, room, floor, trade, severity and finding. Inspect the output before issuing. It will not automatically display worldPosition or render the 3D geometry; keep the scan files alongside the report. The report builder still needs its external PDF library for direct PDF generation. Web/PDI.html is the previous browser companion, not a LiDAR scanner; serve over HTTPS for camera/GPS. Its spatial import expects its original simplified schema, not the full RoomPlan JSON.

## Validation / remaining work
- Linux Swift parser: passed (syntax only).
- OpenStep project configuration: passed plutil syntax check.
- Native SDK compile, signing, installation, camera permission, actual scanning, alignment, export, and report ingestion on a real device: NOT validated.
- Android native full scanner, automatic electrical socket recognition, texture reconstruction, Matterport walkthrough, integrated 3D markers, calibration, cross-platform sync, and combined native/web workflow: not implemented.
- LiDAR geometry is an estimate. Verify all construction acceptance measurements with calibrated equipment. No claim of millimetre accuracy.

Apple reference: https://developer.apple.com/documentation/roomplan/scanning-the-rooms-of-a-single-structure and https://developer.apple.com/documentation/arkit/visualizing-and-interacting-with-a-reconstructed-scene
