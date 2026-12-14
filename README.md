# AK Field Pro — spatial inspection foundation

## Browser
Serve `index.html` over HTTPS (or localhost for desktop development). The interface is self-contained; the embedded BHAAJE report builder's PDF dependency still needs internet. Mobile local-file previews may block live camera, GPS, storage or downloads. Use a real browser. No automatic LiDAR or photogrammetry is claimed in the HTML. The Scan workspace supports manual rectangular rooms, imported room bounds, imported local point samples, rotation, plan view, coordinate-based component pins linked to evidence, and spatial JSON export. Camera JSON includes spatial data; the report builder does not yet render spatial geometry or pins. Keep separate spatial exports as backups. The original report builder remains embedded.

## iOS native source
Create an iOS SwiftUI app in Xcode, set deployment target iOS 17+, add both Swift files, add NSCameraUsageDescription to target Info settings, sign and run on a supported LiDAR device. RoomPlan performs the scan; share USDZ, full RoomPlan JSON, and simplified AK-spatial.json (bounding rectangle only). Import the latter into the browser workspace. Full geometry rendering and multi-room alignment are not implemented in the browser. Native files have not been compiled or tested on hardware here.

## Android native source
DepthFrameSampler.kt is an ARCore integration module, not a complete installable Android application. Add it to an ARCore app, configure camera permissions and ARCore session, check `isDepthModeSupported(Config.DepthMode.AUTOMATIC)` and enable depth. Call sample on tracking frames. The output contains pixel/depth and pose, not a registered metric point cloud. Camera intrinsics, depth-to-camera alignment, unprojection, fusion, meshing and export need implementation. No APK is supplied.

## Not implemented
Automatic component recognition, metric defect detection, photogrammetry, full dollhouse reconstruction, multi-room fusion, walkthrough, model formats beyond native RoomPlan USDZ, calibrated engineering measurements, cloud processing and authentication. Native compilation, mobile hardware testing and precision validation are required before field use.
