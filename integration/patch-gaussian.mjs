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
