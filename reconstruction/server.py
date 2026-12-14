"""Private single-user reconstruction service. Serve web app and API on same HTTPS origin."""
import os, secrets, pathlib, json, threading, subprocess, sys, time, hmac
from fastapi import FastAPI, HTTPException, Request, Header
from fastapi.staticfiles import StaticFiles
from fastapi.responses import FileResponse
from concurrent.futures import ThreadPoolExecutor
ROOT=pathlib.Path(__file__).resolve().parent.parent
DATA=pathlib.Path(os.environ.get("AK_DATA","./private-jobs")).resolve()
DATA.mkdir(parents=True,exist_ok=True)
TOKEN=os.environ.get("AK_TOKEN","")
if len(TOKEN)<24: raise RuntimeError("Set AK_TOKEN to a private random token of at least 24 characters")
app=FastAPI(docs_url=None,redoc_url=None,openapi_url=None)
pool=ThreadPoolExecutor(max_workers=1)
lock=threading.Lock()
jobs={}
ENGINE=os.environ.get("AK_ENGINE","colmap")
if ENGINE not in ("colmap","lingbot"): raise RuntimeError("Unknown AK_ENGINE")
if ENGINE=="lingbot" and os.environ.get("AK_LINGBOT_LICENSE_ACK")!="yes": raise RuntimeError("LingBot license acknowledgement required")
def auth(token):
    if not hmac.compare_digest(token or "",TOKEN): raise HTTPException(401,"Invalid access token")
def work(jid):
    folder=DATA/jid
    with lock: jobs[jid]["state"]="processing"
    try:
        with (folder/"process.log").open("w") as log:
            subprocess.run([sys.executable,str(ROOT/"reconstruction"/("lingbot.py" if ENGINE=="lingbot" else "reconstruct.py")),str(folder/"capture.json"),str(folder/"output")],stdout=log,stderr=subprocess.STDOUT,check=True,timeout=7200)
        result=folder/"output/AK-reconstruction.json"
        if not result.is_file(): raise RuntimeError("No model produced")
        with lock: jobs[jid]["state"]="complete"
    except Exception as e:
        with lock: jobs[jid].update(state="failed",message="Reconstruction failed or timed out. Inspect process.log on the host; try more overlapping textured views.")
@app.get("/api/health")
def health(): return {"service":"ak-reconstruction","version":1,"engine":ENGINE}
@app.post("/api/jobs")
async def submit(request:Request, x_ak_token:str=Header(default="")):
    auth(x_ak_token)
    jid=secrets.token_hex(16)
    folder=DATA/jid
    with lock:
        if sum(j["state"] in ("queued","processing","uploading") for j in jobs.values())>=2: raise HTTPException(429,"Reconstruction queue busy")
        jobs[jid]={"state":"uploading"}
    folder.mkdir()
    try:
        size=0
        with (folder/"capture.json").open("wb") as f:
            async for chunk in request.stream():
                size+=len(chunk)
                if size>220*1024*1024: raise HTTPException(413,"Capture exceeds 220 MB")
                f.write(chunk)
        data=json.loads((folder/"capture.json").read_text())
        if data.get("schema")!="ak-photo-scan-v1" or not isinstance(data.get("frames"),list) or not 8<=len(data["frames"])<=350: raise HTTPException(400,"Expected 8–350 capture frames")
        del data
        with lock: jobs[jid]["state"]="queued"
        pool.submit(work,jid)
        return {"id":jid,"state":"queued"}
    except Exception as e:
        with lock: jobs[jid]["state"]="failed"
        if isinstance(e,HTTPException): raise
        raise HTTPException(400,"Invalid capture file")
@app.get("/api/jobs/{jid}")
def status(jid:str,x_ak_token:str=Header(default="")):
    auth(x_ak_token)
    if len(jid)!=32 or any(c not in "0123456789abcdef" for c in jid): raise HTTPException(404)
    with lock: j=jobs.get(jid)
    if j is None:
        if (DATA/jid/"output/AK-reconstruction.json").is_file(): return {"state":"complete"}
        raise HTTPException(404,"Job not found or interrupted by server restart")
    return dict(j)
@app.get("/api/jobs/{jid}/model")
def model(jid:str,x_ak_token:str=Header(default="")):
    j=status(jid,x_ak_token)
    if j["state"]!="complete": raise HTTPException(409,"Model not ready")
    return FileResponse(DATA/jid/"output/AK-reconstruction.json",media_type="application/json")
@app.get("/")
def home(): return FileResponse(ROOT/"index.html")
@app.get("/scan.html")
def scan(): return FileResponse(ROOT/"scan.html")
@app.get("/index.html")
def index(): return FileResponse(ROOT/"index.html")
@app.get("/Web/ReportBuilder.html")
def report(): return FileResponse(ROOT/"Web/ReportBuilder.html")
