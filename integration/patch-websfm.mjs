import fs from 'node:fs';
const path=process.argv[2]+'/src/App.vue';
let s=fs.readFileSync(path,'utf8');
const marker='  await openOnStart({ openLast: openLastProject.value })';
if(!s.includes(marker))throw Error('Upstream startup hook changed');
s=s.replace(marker,`  await openOnStart({ openLast: openLastProject.value })
  if (new URLSearchParams(location.search).get('akCapture') === '1') {
    try {
      const db = await new Promise((resolve,reject)=>{
        const req=indexedDB.open('ak-local-model',1)
        req.onupgradeneeded=()=>req.result.createObjectStore('models')
        req.onsuccess=()=>resolve(req.result)
        req.onerror=()=>reject(req.error)
      })
      let transfer
      try { transfer=await new Promise((resolve,reject)=>{
        const req=db.transaction('models').objectStore('models').get('websfm-transfer')
        req.onsuccess=()=>resolve(req.result)
        req.onerror=()=>reject(req.error)
      }) } finally { db.close() }
      if (!transfer?.frames?.length) throw Error('No saved AK capture found')
      const files=[]
      for (const [i,frame] of transfer.frames.entries()) {
        const bytes=await (await fetch(frame.image)).blob()
        files.push(new File([bytes], 'AK-'+String(i+1).padStart(4,'0')+'.jpg',{type:'image/jpeg'}))
      }
      await handleCreateProject({name:'AK Scan '+new Date().toISOString(),sceneType:'object',crs:null})
      await addImages(files)
      alert('AK capture imported. Use Reconstruct: Detect Features, Match Features, Sparse Reconstruction, Depth Maps, Dense Cloud, then Mesh. Start with low settings on a phone.')
    } catch (err) { alert('AK capture handoff failed: '+err.message+'. Your capture remains saved in AK Field Pro.') }
  }`);
fs.writeFileSync(path,s);
