"""Convert AK camera capture JSON to actual COLMAP sparse reconstruction. Python 3.10+."""
import argparse, base64, json, pathlib, shutil, subprocess, sys
def run(*args):
    print("Running:", *args, flush=True)
    subprocess.run(args, check=True)
def main():
    p=argparse.ArgumentParser()
    p.add_argument("capture",type=pathlib.Path)
    p.add_argument("output",type=pathlib.Path)
    p.add_argument("--colmap",default="colmap")
    a=p.parse_args()
    if a.output.exists(): raise ValueError("Output directory already exists; choose a new directory")
    data=json.loads(a.capture.read_text(encoding="utf-8"))
    if data.get("schema")!="ak-photo-scan-v1": raise ValueError("Invalid capture schema")
    frames=data.get("frames",[])
    if not 8<=len(frames)<=350: raise ValueError("Capture 8–350 overlapping frames")
    a.output.mkdir(parents=True)
    images=a.output/"images"; images.mkdir()
    sparse=a.output/"sparse"; sparse.mkdir()
    for i,f in enumerate(frames):
        prefix,encoded=f["image"].split(",",1)
        if prefix!="data:image/jpeg;base64": raise ValueError("Expected JPEG frame")
        raw=base64.b64decode(encoded,validate=True)
        if not raw.startswith(b"\xff\xd8"): raise ValueError("Invalid JPEG")
        (images/f"{i:04d}.jpg").write_bytes(raw)
    db=a.output/"database.db"
    col=a.colmap
    run(col,"feature_extractor","--database_path",str(db),"--image_path",str(images),"--ImageReader.single_camera","1","--SiftExtraction.use_gpu","0")
    run(col,"exhaustive_matcher","--database_path",str(db),"--SiftMatching.use_gpu","0")
    run(col,"mapper","--database_path",str(db),"--image_path",str(images),"--output_path",str(sparse))
    models=[x for x in sparse.iterdir() if x.is_dir() and (x/"points3D.bin").exists()]
    if not models: raise RuntimeError("No connected reconstruction. Retake with more overlap and textured surfaces.")
    candidates=[]
    for i,m in enumerate(models):
        txt=a.output/f"model-{i}";txt.mkdir()
        run(col,"model_converter","--input_path",str(m),"--output_path",str(txt),"--output_type","TXT")
        pts=[]
        for line in (txt/"points3D.txt").read_text().splitlines():
            if not line.strip() or line.startswith("#"): continue
            v=line.split()
            pts.append([float(x) for x in v[1:4]]+[int(x) for x in v[4:7]])
        candidates.append((len(pts),pts,txt))
    _,pts,txt=max(candidates,key=lambda x:x[0])
    if len(pts)<20: raise RuntimeError("Insufficient reconstructed points; capture more overlapping views")
    if len(models)>1: print("WARNING: disconnected components; exporting largest point set only.")
    step=max(1,(len(pts)+149999)//150000)
    out={"schema":"ak-point-cloud-v1","metresPerUnit":None,"points":pts[::step],"source":"COLMAP sparse SfM","components":len(models)}
    (a.output/"AK-reconstruction.json").write_text(json.dumps(out,allow_nan=False))
    print("Exported",len(out["points"]),"actual reconstructed points. Scale is unknown.")
if __name__=="__main__":
    try: main()
    except (ValueError,RuntimeError,OSError,subprocess.CalledProcessError) as e:
        print("Reconstruction failed:",e,file=sys.stderr);sys.exit(1)
