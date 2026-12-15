"""Build a local, dependency-free match viewer for SK_TRACE output."""
import argparse
import json
from pathlib import Path

PAGE = """<!doctype html>
<html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>SoloKick • Attack review</title>
<style>
body{background:#0a141e;color:#f4faf7;font:16px system-ui;margin:auto;max-width:880px;padding:3vw}
h1{font-size:clamp(24px,4vw,44px);letter-spacing:-.04em;margin:.5em 0}
small{font-weight:bold;letter-spacing:.16em;color:#c5fc50}
button,select{background:#203547;color:white;font:inherit;border:none;padding:12px;border-radius:8px}
button{background:#c5fc50;color:#0a141e;font-weight:700;min-width:105px}
canvas{width:100%;background:#112735;border-radius:12px;margin:16px 0}
section{display:flex;align-items:center;gap:12px;flex-wrap:wrap}
input{flex:1;accent-color:#c5fc50}
p{color:#b9cdda;line-height:1.5}
</style>
<small>SOLOKICK / 2.6.1</small><h1>Attack review</h1>
<section><select id="game" aria-label="Trial"></select>
<select id="view" aria-label="Overlay"><option>Player paths</option>
<option>Blue possession</option><option>Red possession</option></select></section>
<canvas id="pitch" width="960" height="610"></canvas>
<section><button id="play">Play</button><input aria-label="Time" id="scrub" type="range" min="0" value="0"><span id="clock"></span></section>
<p>Blue attacks right. Red attacks left. The heatmap shows where each team controlled the ball during this sequence.</p>
<p id="shots"></p>
<script>
const records=DATA_HERE;
const el=id=>document.getElementById(id), game=el("game"), view=el("view"), bar=el("scrub"), c=el("pitch").getContext("2d");
let run=null, data;
for(const name in records)game.add(new Option(name,name));
function draw(){
 const n=Number(bar.value), f=data.frames[n], w=data.width,l=data.length;
 const X=z=>480-z*850/l,Y=x=>305+x*510/w;
 c.clearRect(0,0,960,610);
 c.fillStyle="#15473f";c.fillRect(55,50,850,510);
 if(view.selectedIndex){
  const team=view.selectedIndex-1,grid=data.grid[team];
  for(let i=0;i<48;i++){
   const y=team?5-i%6:i%6,x=team?7-Math.floor(i/6):Math.floor(i/6);
   c.fillStyle="rgba(212,255,72,"+grid[i]/Math.max(1,...grid)+")";
   c.fillRect(55+x*850/8,50+y*85,850/8,85);
  }
 }
 c.lineWidth=2;c.strokeStyle="#a7d9c6";c.strokeRect(55,50,850,510);
 c.beginPath();c.moveTo(480,50);c.lineTo(480,560);c.stroke();
 c.beginPath();c.arc(480,305,4*850/l,0,Math.PI*2);c.stroke();
 for(let side of [-1,1]){
   c.strokeRect(480+425*side,Y(-5.5),-side*6*850/l,11*510/w);
   c.strokeRect(480+425*side,Y(-2.9),side*19,5.8*510/w);
 }
 f.forEach(([x,z],i)=>{
   const ball=i===data.size*2, color=ball?"#fff":i<data.size?"#45a2ff":"#ff6873";
   if(!view.selectedIndex){
     c.beginPath();c.strokeStyle=color;c.globalAlpha=.45;c.lineWidth=4;
     for(let j=Math.max(n-9,0);j<=n;j++){const [a,b]=data.frames[j][i];c.lineTo(X(b),Y(a))}
     c.stroke();c.globalAlpha=1;
   }
   c.beginPath();c.arc(X(z),Y(x),ball?7:12,0,Math.PI*2);
   c.fillStyle=color;c.fill();c.strokeStyle="#0c1926";c.lineWidth=2;c.stroke();
 });
 el("clock").textContent=(n/10).toFixed(1)+" s";
}
function stop(){clearInterval(run);run=null;el("play").textContent="Play"}
function load(){
 stop();data=records[game.value];bar.max=data.frames.length-1;bar.value=0;
 el("shots").textContent=data.shots.map(([t,tick,d,m])=>
 (t?"Red":"Blue")+" at "+(tick/60).toFixed(1)+" s • "+d+" m to goal • "+m+" m to nearest opponent").join(" / ") || "No shot in this sequence.";
 draw();
}
el("play").onclick=()=>{
 if(run){stop();return}
 if(bar.value===bar.max)bar.value=0;
 el("play").textContent="Pause";
 run=setInterval(()=>{bar.value=Number(bar.value)+1;draw();if(bar.value===bar.max)stop()},100)
};
bar.oninput=draw;game.onchange=load;view.onchange=draw;load();
</script></html>"""


def build(folder, output):
    traces = {}
    for file in sorted(folder.glob("trace-*.json")):
        _, size, trial, start = file.stem.split("-")
        label = f"{int(size)}v{int(size)} / Trial {int(trial)} / {['Blue','Red'][int(start)]} start"
        data = json.loads(file.read_text(encoding="utf8"))
        assert data["frames"] and all(len(frame) == 2*data["size"]+1 for frame in data["frames"])
        assert all(len(grid) == 48 for grid in data["grid"])
        traces[label] = data
    if not traces:
        raise ValueError("No traces found")
    output.write_text(PAGE.replace("DATA_HERE", json.dumps(traces).replace("<","\\u003c")), encoding="utf8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    build(args.folder, args.output)
