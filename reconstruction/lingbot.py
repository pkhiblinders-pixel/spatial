"""LingBot-Map 2.0 evaluation adapter. Upstream CC BY-NC 4.0; obtain permission for commercial use."""
import argparse, base64, io, json, os
from pathlib import Path
import numpy as np

def project(depth, confidence, K, pose, rgb, stride=6):
    """Backproject z-depth in OpenCV coordinates and transform to world space."""
    depth=np.asarray(depth).squeeze(-1) if np.asarray(depth).ndim==3 else np.asarray(depth)
    h,w=depth.shape
    yy,xx=np.mgrid[0:h:stride,0:w:stride]
    z=depth[yy,xx]
    good=np.isfinite(z)&(z>0)&np.isfinite(confidence[yy,xx])&(confidence[yy,xx]>=1.5)
    pixels=np.stack([xx[good],yy[good],np.ones(good.sum())],axis=1)
    xyz=(pixels@np.linalg.inv(K).T)*z[good,None]
    xyz=xyz@pose[:3,:3].T+pose[:3,3]
    colors=rgb[yy[good],xx[good]]
    valid=np.isfinite(xyz).all(axis=1)
    return np.concatenate([xyz[valid],colors[valid]],axis=1)

def main():
    if os.environ.get("AK_LINGBOT_LICENSE_ACK")!="yes":
        raise RuntimeError("LingBot-Map v2 requires non-commercial use or separate permission; set AK_LINGBOT_LICENSE_ACK=yes only if authorized.")
    import torch, cv2
    from PIL import Image
    from lingbot_map2 import GCRStream
    from lingbot_map2.utils.load_fn import uniform_keyframe_ids
    p=argparse.ArgumentParser()
    p.add_argument("capture",type=Path);p.add_argument("output",type=Path)
    a=p.parse_args()
    if not torch.cuda.is_available() or not torch.cuda.is_bf16_supported(): raise RuntimeError("BF16 CUDA GPU required")
    j=json.loads(a.capture.read_text())
    if j.get("schema")!="ak-photo-scan-v1" or not 8<=len(j["frames"])<=350: raise ValueError("Expected 8–350 RGB frames")
    a.output.mkdir(parents=True,exist_ok=False)
    model=GCRStream.from_pretrained("robbyant/lingbot-map-v2-base-streaming").to("cuda").eval()
    frames=sorted(j["frames"],key=lambda f:f["timestamp"])
    keys=set(uniform_keyframe_ids(len(frames),prefix=model.config.scale_frames))
    pending=[];chunks=[];trajectory=[]
    with torch.inference_mode(),model.create_stream() as stream:
        for i,f in enumerate(frames):
            prefix,encoded=f["image"].split(",",1)
            if prefix!="data:image/jpeg;base64": raise ValueError("JPEG expected")
            with Image.open(io.BytesIO(base64.b64decode(encoded,validate=True))) as im:
                rgb=np.asarray(im.convert("RGB"))
            pending.append(rgb)
            pred=stream.online(rgb,persistent=i in keys)
            if pred is None: continue
            depths=pred["depth"]; conf=pred["depth_conf"]; poses=pred["poses_c2w"]; ks=pred["intrinsics"]
            if len(depths)!=len(pending): raise RuntimeError("Unexpected prediction batch size")
            for d,c,T,K,source in zip(depths,conf,poses,ks,pending):
                h,w=d.shape[:2]; sh,sw=source.shape[:2]
                factor=max(w/sw,h/sh)
                rw,rh=max(w,round(sw*factor)),max(h,round(sh*factor))
                resized=cv2.resize(source,(rw,rh),interpolation=cv2.INTER_AREA)
                x,y=(rw-w)//2,(rh-h)//2
                color=resized[y:y+h,x:x+w]
                chunks.append(project(d,c,K,T,color))
                trajectory.append(T[:3,3].tolist())
            pending.clear()
            print("Processed",i+1,"/",len(frames),flush=True)
    if not chunks: raise RuntimeError("No predictions")
    points=np.concatenate(chunks)
    if len(points)<20: raise RuntimeError("Insufficient confident points")
    step=max(1,(len(points)+149999)//150000)
    points=points[::step]
    result={"schema":"ak-point-cloud-v1","source":"LingBot-Map 2.0 base streaming","metresPerUnit":None,"points":points.tolist(),"trajectory":trajectory,"inputFrames":len(frames)}
    (a.output/"AK-reconstruction.json").write_text(json.dumps(result,allow_nan=False))
if __name__=="__main__": main()
