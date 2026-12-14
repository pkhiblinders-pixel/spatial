# Camera-only scan (no LiDAR)
Open the deployed scan.html in Safari over HTTPS. Enable camera, capture overlapping frames while moving around the rooms, stop, then download capture JSON. The photographs remain on your device until you transfer the JSON. Avoid capturing occupants or private details unnecessarily.
On your computer install Python 3.10+ and COLMAP 3.11 (CPU feature extraction/matching options in this script target that CLI version). Official binaries: https://github.com/colmap/colmap/releases . Add COLMAP to PATH, or pass --colmap with the full executable path. Run:
```
python reconstruction/reconstruct.py AK-capture.json output-scan
```
Import output-scan/AK-reconstruction.json in scan.html. Drag to orbit; tap two points and enter a physically measured distance to calibrate. Export calibrated points if desired. Original PDI camera and report remain in index.html.
This is actual sparse structure-from-motion, not dense surface reconstruction, a floor plan, a textured walkthrough, or verified measurement. Reconstruction can fail for low texture, reflections, insufficient overlap or disconnected rooms. No cloud server is included. Keep images private; do not commit capture JSON to public GitHub. Requires desktop processing; no Apple developer account needed. The COLMAP pipeline and iPhone camera have not been end-to-end tested by the author.
