import fs from "node:fs";
import path from "node:path";
const root=process.argv[2];
function patch(file,from,to){const p=path.join(root,file);let s=fs.readFileSync(p,"utf8");if(!s.includes(from))throw Error("Upstream changed: "+file);fs.writeFileSync(p,s.replace(from,to))}
patch("web/vite.config.ts",'root: import.meta.dirname,','root: import.meta.dirname,\n  base: "/spatial/gaussian/",');
patch("web/index.html","<title>Gausify Orbit</title>","<title>AK Gaussian Studio</title>");
patch("web/public/manifest.webmanifest",'"name": "Gausify Orbit"','"name": "AK Gaussian Studio"');
patch("web/public/manifest.webmanifest",'"short_name": "Gausify Orbit"','"short_name": "AK Gaussian"');
patch("web/src/host/index.ts","const dropHandlers = new Set<(paths: string[]) => void>();",`const dropHandlers = new Set<(paths: string[]) => void>();
let akImport: Promise<string[]> | null = null;
function importAkCapture(): Promise<string[]> {
  if (akImport) return akImport;
  akImport=(async()=>{
    const db=await new Promise<IDBDatabase>((resolve,reject)=>{
      const req=indexedDB.open("ak-local-model",1);
      req.onupgradeneeded=()=>req.result.createObjectStore("models");
      req.onsuccess=()=>resolve(req.result);req.onerror=()=>reject(req.error);
    });
    let transfer: {frames:{image:string;timestamp:string}[];created:number}|undefined;
    try { transfer=await new Promise((resolve,reject)=>{
      const req=db.transaction("models").objectStore("models").get("gaussian-transfer");
      req.onsuccess=()=>resolve(req.result);req.onerror=()=>reject(req.error);
    }); } finally {db.close();}
    if(!transfer?.frames?.length)throw Error("No AK capture found. Return to AK Field Pro and capture photos.");
    const files:File[]=[];
    for(const [i,f] of transfer.frames.entries()){
      if(!f.image.startsWith("data:image/jpeg;base64,"))throw Error("Invalid captured image");
      const blob=await (await fetch(f.image)).blob();
      files.push(new File([blob],"frame_"+String(i+1).padStart(4,"0")+".jpg",{type:"image/jpeg",lastModified:transfer.created}));
    }
    return addImages(files,"AK-scan-"+transfer.created);
  })();
  return akImport;
}`);
patch("web/src/host/index.ts",'    openUrlVideo();\n    return () => dropHandlers.delete(handler);',`    openUrlVideo();
    if(params.get("akCapture")==="1"){
      let active=true;
      importAkCapture().then(paths=>{if(active)handler(paths)},err=>{if(active)alert(String(err))});
      return ()=>{active=false;dropHandlers.delete(handler)};
    }
    return () => dropHandlers.delete(handler);`);
patch("src/lib/presets.ts",'frames: { targetFrames: 90, maxSide: 1280, oversample: 3 },','frames: { targetFrames: 60, maxSide: 800, oversample: 3 },');
patch("src/lib/presets.ts",'totalSteps: 5000,','totalSteps: 2000,');
patch("src/lib/presets.ts",'maxSplats: 1_000_000,','maxSplats: 250_000,');
patch("src/lib/presets.ts",'maxResolution: 1280,','maxResolution: 800,');
patch("src/lib/presets.ts",'exportEvery: 1000,','exportEvery: 500,');

patch("src/App.tsx","<div className=\"app\" style=","<div className=\"app\" data-mobile-pane={mobilePane} style=");

patch("src/App.tsx","      {sidebar.handle}","      <nav className=\"ak-mobile-nav\" aria-label=\"Mobile workspace\">\n        <button type=\"button\" aria-pressed={mobilePane===\"setup\"} onClick={()=>setMobilePane(\"setup\")}>Setup</button>\n        <button type=\"button\" aria-pressed={mobilePane===\"view\" && tab===\"viewer\"} onClick={()=>{setTab(\"viewer\");setMobilePane(\"view\")}}>3D model</button>\n        <button type=\"button\" aria-pressed={mobilePane===\"view\" && tab===\"frames\"} onClick={()=>{setTab(\"frames\");setMobilePane(\"view\")}}>Frames</button>\n        <button type=\"button\" aria-pressed={mobilePane===\"view\" && tab===\"log\"} onClick={()=>{setTab(\"log\");setMobilePane(\"view\")}}>Log</button>\n      </nav>\n      <div className=\"ak-mobile-status\" role=\"status\">\n        {job.error ? \"Failed: \"+(job.error.stage || \"processing\")+\" — open Log for details\" : job.running ? \"Processing — keep this page open\" : job.finalPly ? \"Model ready — open 3D model\" : \"Choose photos or a video. Tap Generate splat.\"}\n        {job.running && <button onClick={cancel}>Stop</button>}\n      </div>\n      {sidebar.handle}");

patch("src/App.tsx","  const [estimator, setEstimator] = useState<PoseEstimator>(loadEstimator);","  const [mobilePane,setMobilePane]=useState<\"setup\"|\"view\">(\"setup\");\n  const [estimator, setEstimator] = useState<PoseEstimator>(loadEstimator);");

patch("src/App.tsx","onRun={() => item && run(item.id, fromStage)}","onRun={() => {if(item){setMobilePane(\"view\");setTab(\"viewer\");void run(item.id, fromStage);}}}");

fs.appendFileSync(path.join(root,"src/styles.css"),"\n/* AK phone-first workspace; desktop retains original split view. */\n.ak-mobile-nav,.ak-mobile-status{display:none}\n@media(max-width:800px), (pointer:coarse) and (max-width:950px){\nhtml,body,#root{width:100%;height:100%;overflow:hidden}\nbody{font-size:14px}\n.app{display:grid;grid-template-columns:minmax(0,1fr);grid-template-rows:auto auto minmax(0,1fr);height:100vh;height:100dvh;width:100%;overflow:hidden;min-width:0}\n.sidebar-resize{display:none!important}\n.ak-mobile-nav{display:grid;grid-template-columns:1fr 1fr 1fr .8fr;gap:4px;padding:8px 8px 6px;padding-top:max(8px,env(safe-area-inset-top));background:#141619;border-bottom:1px solid var(--border)}\n.ak-mobile-nav button{min-width:0;min-height:44px;border:1px solid var(--border);background:var(--panel-2);border-radius:9px;font-size:12px;padding:5px 3px;color:var(--text)}\n.ak-mobile-nav button[aria-pressed=true]{background:var(--accent);color:#151515;font-weight:700}\n.ak-mobile-status{display:flex;align-items:center;gap:8px;justify-content:space-between;padding:7px 12px;background:var(--panel);color:var(--text-2);font-size:12px;overflow-wrap:anywhere}\n.ak-mobile-status button{flex:none;min-height:36px;border:1px solid var(--border);border-radius:8px;background:var(--panel-2);padding:4px 12px}\n.app>.sidebar,.app>.main{grid-column:1;grid-row:3;min-width:0;width:100%;min-height:0;overflow:hidden}\n.app[data-mobile-pane=setup]>.main,.app[data-mobile-pane=view]>.sidebar{visibility:hidden;pointer-events:none}\n.sidebar{border-right:0}\n.sidebar-scroll{padding:12px;overflow-y:auto;overflow-x:hidden;overscroll-behavior:contain;-webkit-overflow-scrolling:touch}\n.sidebar-scroll>*{flex-shrink:0;min-width:0}\n.brand{height:40px}\n.run{padding-bottom:max(12px,env(safe-area-inset-bottom));flex:none}\n.run button,.btn-primary,.btn-secondary,.btn-sm{min-height:44px;white-space:normal;height:auto}\n.panel{min-width:0;overflow-wrap:anywhere}\n.panel-head,.panel-actions,.package-row,.trim-actions,.meta-row{flex-wrap:wrap}\ninput,select,textarea{max-width:100%;font-size:16px}\n.grid2>*{min-width:0}\n.topbar{height:auto;min-height:44px;padding:6px 10px;gap:6px;flex-wrap:wrap}\n.topbar .tabs{display:none}\n.topbar .lang-select{width:110px;max-width:45%}\n.main{overflow-y:auto!important;overflow-x:hidden;padding-bottom:env(safe-area-inset-bottom)}\n.main>.content{flex:1 0 280px;min-height:280px;min-width:0}\n.pane,.viewer{min-width:0}\n.stages{grid-template-columns:repeat(2,minmax(0,1fr))}\n.stage{padding:8px;min-height:94px}\n.stage-head{gap:4px;flex-wrap:wrap}\n.stage-title,.stage-tool,.stage-msg{white-space:normal;overflow-wrap:anywhere}\n.stage-run{width:32px;height:32px;margin:0 0 0 auto}\n.metrics{gap:4px 8px}\n.banner{margin:8px;flex-shrink:0;max-height:30vh;overflow:auto}\n.banner pre{white-space:pre-wrap;overflow-wrap:anywhere;max-width:100%;margin:0}\n.viewer-tools{max-width:calc(100% - 20px);flex-wrap:wrap}\n.tool{min-height:38px}\n.placeholder{padding:16px;max-width:100%;font-size:13px}\n.placeholder h1{font-size:17px}\n}\n");

const phone = 'typeof window !== "undefined" && window.matchMedia("(max-width:800px), (pointer:coarse) and (max-width:950px)").matches';
const presets = "src/lib/presets.ts";
patch(presets, "export const PRESETS:", "export const akPhone = " + phone + ";\nexport const PRESETS:");
patch(presets, "frames: { targetFrames: 60", "frames: akPhone ? {targetFrames: 30, maxSide: 640, oversample: 1} : { targetFrames: 60");
patch(presets, "maxResolution: 800,", "maxResolution: akPhone ? 640 : 800,");
patch(presets, "maxSplats: 250_000,", "maxSplats: akPhone ? 100_000 : 250_000,");
patch(presets, "exportEvery: 500,", "exportEvery: akPhone ? 1000 : 500,");
patch("src/App.tsx","import { PRESETS,", "import { akPhone, PRESETS,");
patch("src/App.tsx",'const STORE_KEY = "splatforge.settings.v3";','const STORE_KEY = akPhone ? "ak.phone.settings.v1" : "splatforge.settings.v3";');
patch("src/App.tsx",'return { preset: "balanced", settings:', 'if (akPhone) return { preset: "preview", settings: presetById("preview").settings };\n  return { preset: "balanced", settings:');
const sidebar="src/components/Sidebar.tsx";
patch(sidebar,"import { PRESETS,", "import { akPhone, PRESETS,");
patch(sidebar,'{p.videoPath ? (', '{akPhone && p.running ? <p>Preview paused to save memory.</p> : p.videoPath ? (');
patch(sidebar,'{p.batch}',`{p.batch}
          {akPhone && !p.running && <div className="ak-guide">
            <strong>{p.preset === "preview" ? "Phone preview · up to 30 views" : "Higher settings can exceed phone memory"}</strong>
            <div>{!p.videoPath && !p.imageSet ? "Use 20–30 overlapping photos or a short video. Walk slowly around one still subject in good light." :
              p.video && Math.max(p.video.width,p.video.height)>1920 ? "This video is large. If processing stops, try a 720p or 1080p clip instead." :
              "Tap Generate splat below. Keep this tab open until the 3D model appears."}</div>
            {p.preset !== "preview" && <button className="btn-secondary" onClick={()=>p.onPreset("preview")}>Use phone preview</button>}
          </div>}`);
patch(sidebar,'{t.presets[pr.id].hint}', '{akPhone && pr.id==="preview" ? "Phone · 640 px" : t.presets[pr.id].hint}');
fs.appendFileSync(path.join(root,"src/styles.css"),`
.ak-guide{margin:12px 0;padding:12px 14px;display:grid;gap:6px;border:1px solid var(--border);border-radius:12px;background:var(--panel-2);font-size:15px;line-height:1.4;color:var(--text)}
@media(max-width:800px), (pointer:coarse) and (max-width:950px){
.ak-mobile-status,.ak-mobile-nav button{font-size:14px}
.sidebar .btn-primary,.sidebar .btn-secondary{min-height:44px}
}
`);
const frames="web/src/pipeline/frames.ts";
patch(frames,"640 / Math.max(W, H)", "(opts.maxSide <= 640 ? 256 : 640) / Math.max(W, H)");
patch(frames,"640 / Math.max(bmp.width, bmp.height)", "(opts.maxSide <= 640 ? 256 : 640) / Math.max(bmp.width, bmp.height)");
patch(frames,"  const total = files.length;",`  // Sample before decoding. Each phone photo can occupy tens of MB decoded.
  if (opts.maxSide <= 640 && opts.oversample === 1 && files.length > opts.targetFrames && opts.targetFrames > 1) {
    const input = files;
    files = Array.from({length: opts.targetFrames}, (_, i) => input[Math.round(i*(input.length-1)/(opts.targetFrames-1))]);
  }
  const total = files.length;`);
patch(frames,"    full.width = W;\n    full.height = H;", "    if (full.width !== W) full.width = W;\n    if (full.height !== H) full.height = H;");
patch(frames,"    release(video);\n  }\n  return frames;", "    release(video);\n    full.width = thumb.width = 0;\n  }\n  return frames;");
patch(frames,"    (best as { bmp:", "    full.width = thumb.width = 0;\n    (best as { bmp:");

patch("src/App.tsx","import { useCallback,", "import { Component, type ReactNode, useCallback,");
patch("src/App.tsx","const STORE_KEY =",`class AkViewerBoundary extends Component<{children:ReactNode}, {failed:boolean}> {
  override state = {failed:false};
  static getDerivedStateFromError(){return {failed:true};}
  override render(){
    if (!this.state.failed) return this.props.children;
    return <div role="alert" className="ak-guide">
      <strong>3D preview unavailable</strong>
      This browser could not open the 3D viewer. Close other graphics apps and reload, or use a device with WebGL 2 for viewing and WebGPU for training.
    </div>;
  }
}
const STORE_KEY =`);
patch("src/App.tsx","            <Viewer",`            {(!akPhone || (mobilePane === "view" && tab === "viewer") || viewerSplat || job.impostor) && <AkViewerBoundary><Viewer`);
patch("src/App.tsx","            />\n          </div>\n          {camFrame","            /></AkViewerBoundary>}\n          </div>\n          {camFrame");
