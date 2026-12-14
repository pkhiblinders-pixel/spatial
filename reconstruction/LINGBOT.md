# LingBot-Map 2.0 evaluation integration

This adapter uses the official geometric streaming base model (not GCR or Map2SLAM). Upstream source and weights are CC BY-NC 4.0. Obtain separate commercial permission before any commercial PDI deployment. Do not send client photos to the public demo without authorization.

On a private Linux host with a BF16-capable NVIDIA CUDA GPU and compatible driver, follow https://github.com/Robbyant/lingbot-map-v2#installation .
Install Python 3.11, PyTorch 2.8 CUDA 12.8 and the upstream package:
```sh
git clone https://github.com/Robbyant/lingbot-map-v2.git
cd lingbot-map-v2
pip install torch==2.8.0 --index-url https://download.pytorch.org/whl/cu128
pip install -e .
pip install fastapi uvicorn pillow opencv-python-headless numpy
cd ../spatial
export AK_ENGINE=lingbot
export AK_LINGBOT_LICENSE_ACK=yes # only for authorized non-commercial evaluation or separately licensed use
export AK_TOKEN="$(python -c 'import secrets; print(secrets.token_urlsafe(32))')"
echo "$AK_TOKEN"
python -m uvicorn reconstruction.server:app --host 127.0.0.1 --port 8000
```
Place trusted HTTPS reverse proxy in front of port 8000; permit upload up to 220 MB. Open that private HTTPS URL on iPhone. Export capture JSON from Pages before switching origins; import it on the private site, enter token and tap Finish scan & reconstruct. The existing job API returns a confidence-filtered colored point cloud, subsampled to 150000 points, from predicted depth/intrinsics/poses. The camera captures first; inference runs after submit, not live while walking. Scale is arbitrary until calibrated. The existing COLMAP engine remains default. The old Dockerfile targets COLMAP, not CUDA. GPU environment and real image inference have not been tested; no server was provisioned. No textured mesh, automatic floor plan or commercial validation.
