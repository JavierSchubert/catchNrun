// Clicks through every model, animation, skin and level of dist/moodboard.html: node check.mjs [part parts]
import { createRequire } from "node:module"; const { chromium } = createRequire(import.meta.url)("playwright");
const [part = 0, parts = 1] = process.argv.slice(2).map(Number);
const b=await chromium.launch({args:["--use-gl=angle","--use-angle=swiftshader","--enable-unsafe-swiftshader"]});
const p=await b.newPage({viewport:{width:900,height:620},deviceScaleFactor:0.2,reducedMotion:"reduce"}); let bad=0,n=0,clicks=0;
p.on("console",m=>{if(m.type()==="error"){bad++;console.log("LOG",m.text().slice(0,200))}});p.on("pageerror",e=>{bad++;console.log("ERR",e.message)});
p.on("request",r=>{if(!/^(file|data|blob):/.test(r.url())){bad++;console.log("NET",r.url())}});
await p.goto(new URL("dist/moodboard.html", import.meta.url).href);
await p.waitForFunction(()=>board.state.name,null,{timeout:40000});
const names=(await p.evaluate(()=>board.names)).filter((x,i)=>i%parts===part);
for(const m of names){await p.evaluate(x=>board.show(x),m);
 const r=await p.evaluate(()=>{const o=[];for(const P of Object.values(board.panes)){const a=P.shown.actors[0];const c=Object.keys(a.clips);const st=board.state.name==="arena"?[]:P.library.info[board.state.name].animations.map(x=>x.name);if(board.state.name!=="arena"&&st.some(x=>!c.includes(x)))o.push(P.id+" missing clip");o.push(P.id+":"+c.length+":"+P.renderer.info.memory.geometries)}return o});
 n++; if(r.some(x=>/missing/.test(x))){bad++;console.log(m,r)}
 const done=await p.evaluate(async()=>{const wait=()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r)));let c=0;const err=[];
  for(const box of ["#anims","#skins","#tiers"]){const n=document.querySelectorAll(box+" button").length;
   for(let i=0;i<n;i++){const b=document.querySelectorAll(box+" button")[i];const l=b.textContent;b.click();await wait();c++;
    if(document.querySelectorAll(box+" button")[i]?.getAttribute("aria-pressed")!=="true"&&box!=="#anims")err.push(box+" "+l);
    if(box==="#anims"){const a=Object.values(board.panes).map(P=>P.shown.actors[0].now?.getClip().name);if(a[0]!==a[1]||!a[0])err.push("anim "+l+" "+a)}
    if(box==="#tiers"){const v=Object.values(board.panes).map(P=>{let k=0;P.shown.root.traverse(o=>{if(o.isMesh&&o.visible)k++});return k});if(!v[0]||!v[1])err.push("tier "+l+" "+v)}}}
  return {c,err}});clicks+=done.c;if(done.err.length){bad++;console.log(m,done.err)}}
console.log("part",part,"models",n,"clicks",clicks,"problems",bad);await b.close();process.exit(bad?1:0);
