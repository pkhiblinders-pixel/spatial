# Camera-only scan (no LiDAR)
Open the deployed scan.html in Safari over HTTPS. Enable camera, capture overlapping frames while moving around the rooms, stop, then download capture JSON. The photographs remain on your device until you transfer the JSON. Avoid capturing occupants or private details unnecessarily.
On your computer install Python 3.10+ and COLMAP 3.11 (CPU feature extraction/matching options in this script target that CLI version). Official binaries: https://github.com/colmap/colmap/releases . Add COLMAP to PATH, or pass --colmap with the full executable path. Run:
```
python reconstruction/reconstruct.py AK-capture.json output-scan
```
Import output-scan/AK-reconstruction.json in scan.html. Drag to orbit; tap two points and enter a physically measured distance to calibrate. Export calibrated points if desired. Original PDI camera and report remain in index.html.
This is actual sparse structure-from-motion, not dense surface reconstruction, a floor plan, a textured walkthrough, or verified measurement. Reconstruction can fail for low texture, reflections, insufficient overlap or disconnected rooms. No cloud server is included. Keep images private; do not commit capture JSON to public GitHub. Requires desktop processing; no Apple developer account needed. The COLMAP pipeline and iPhone camera have not been end-to-end tested by the author.

## Automatic reconstruction (private host)
Build from the repository root using Docker:

```sh
docker build -t ak-spatial .
docker run --rm -p 127.0.0.1:8000:8000 -e AK_TOKEN=REPLACE_WITH_PRIVATE_RANDOM_32_CHARACTER_TOKEN -v ak-scan-data:/data ak-spatial
```
Use a cryptographically random secret instead of the placeholder. Put a trusted HTTPS reverse proxy in front of port 8000 (allow request bodies up to 220 MB), and open that HTTPS site on the iPhone. Do not expose the unencrypted port publicly. GitHub Pages is static and cannot execute the API. On the scanner enter the private token, restore the saved capture JSON (from Files) or capture new frames, then Finish scan & reconstruct. It submits to the private server and loads the returned sparse point cloud automatically. Same-origin hosting avoids cross-origin issues. Browser storage on the Pages domain is separate: export the original capture before switching hosts. Jobs run one at a time; restart interrupts active jobs. Private scan files persist in the Docker volume; the operator must manage retention and deletion. Docker image / COLMAP compatibility, native mobile and end-to-end reconstruction have not been validated. This is sparse point geometry, not a textured Matterport digital twin.
