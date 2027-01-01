'use strict';
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const canvas = document.querySelector('canvas');
const ctx = canvas.getContext('2d');
const tau = 2 * Math.PI;
let burst = 0, frame = 0, visible = true, last = -100;
function path(r, ry, angle, color, width=1) {
  ctx.beginPath();
  ctx.ellipse(0,0,r,ry,angle,0,tau);
  ctx.strokeStyle=color;
  ctx.lineWidth=width;
  ctx.stroke();
}
function glow(x,y,r,c) {
  const gradient = ctx.createRadialGradient(x,y,0,x,y,r);
  gradient.addColorStop(0,c);
  gradient.addColorStop(1,'transparent');
  ctx.fillStyle=gradient;
  ctx.fillRect(x-r,y-r,2*r,2*r);
}
function draw(ms) {
  const t = reduced.matches ? 0 : ms/1000;
  const pulse = reduced.matches ? 0 : Math.max(0,burst-ms)/850;
  ctx.setTransform(1,0,0,1,425,404);
  ctx.clearRect(-425,-404,850,850);
  for(let i=0;i<110;i++){
    const a=i*2.39996+t*.01, r=231+Math.sin(i*13.6)**2*177;
    ctx.fillStyle='rgba(160,215,255,'+(.32+.24*Math.cos(i+t))+')';
    ctx.beginPath();ctx.arc(r*Math.cos(a),r*Math.sin(a),.6+(i%6)*.17,0,tau);ctx.fill();
  }
  for(const r of [295,360]) path(r,r,0,'#9dcfff20');
  const tilt=-.41+Math.sin(t*.25)*.025;
  path(394,127,tilt,'#99d3ff56');
  ctx.globalCompositeOperation='lighter';
  for(const angle of [0.12,3.55]){
    const a=angle+t*.09;
    const x=394*Math.cos(a),y=127*Math.sin(a);
    ctx.save();ctx.rotate(tilt);
    glow(x,y,25,'#127dff');glow(x,y,8,'#c1ecff');
    ctx.fillStyle='white';ctx.beginPath();ctx.arc(x,y,3.8,0,tau);ctx.fill();ctx.restore();
  }
  ctx.globalCompositeOperation='source-over';
  const r=224+Math.sin(t*.92)*3+14*pulse;
  const ball=ctx.createRadialGradient(-76,-102,9,0,0,r);
  for(const [p,c] of [[0,'#277fd0'],[.36,'#0d51ac'],[.74,'#032772'],[.91,'#093f9c'],[.985,'#419afe'],[1,'#bcefff']])ball.addColorStop(p,c);
  ctx.shadowColor='#157fff';ctx.shadowBlur=50;
  ctx.beginPath();ctx.arc(0,0,r,0,tau);ctx.fillStyle=ball;ctx.fill();ctx.shadowBlur=0;
  ctx.save();ctx.clip();ctx.globalCompositeOperation='lighter';
  glow(-96,-153,151,'#47abef');glow(92,139,145,'#1660b2');
  // Trace two moving sheets of light inside the sphere.
  for(let band=0;band<2;band++){
    ctx.save();ctx.rotate(-.35+band*.73+Math.sin(t*.35)*.12);
    for(let j=0;j<=68;j++){
      const f=j/68;
      ctx.beginPath();
      for(let i=0;i<=100;i++){
        const u=i/50-1,x=u*(r+2),z=Math.sqrt(1-u*u);
        const y=z*((f-.5)*r*.92+Math.sin(u*3.7+f*2.4+t*.75+band*2.1)*r*(.43+pulse*.18)+Math.cos(t*.58+u*2+f*5)*28);
        if(i===0)ctx.moveTo(x,y);else ctx.lineTo(x,y);
      }
      ctx.strokeStyle=band?'rgba(39,139,250,.23)':'rgba(80,193,255,.34)';
      ctx.lineWidth=j%17===0?2:1.05;ctx.stroke();
    }
    ctx.restore();
  }
  ctx.restore();
  ctx.save();ctx.rotate(tilt);
  ctx.beginPath();ctx.ellipse(0,0,394,127,0,.1,Math.PI-.1);
  ctx.strokeStyle='#cef3ff84';ctx.lineWidth=1.25;ctx.stroke();ctx.restore();
  path(r,r,0,'#c8edff99',2);
}
function loop(ms){
  if(ms-last>=33){draw(ms);last=ms;}
  if(visible&&!document.hidden&&!reduced.matches)frame=requestAnimationFrame(loop);
}
function resume(){
  cancelAnimationFrame(frame);
  if(visible&&!document.hidden){last=-100;loop(performance.now());}
}
new IntersectionObserver(([e])=>{visible=e.isIntersecting;resume();}).observe(canvas);
document.addEventListener('visibilitychange',resume);
reduced.addEventListener('change',resume);
resume();
const line=document.querySelector('.phrase span');
const ideas=[line.textContent,'«Покажи экран компьютера»','«Найди маршрут до парка»','«Напомни позвонить маме»'];
let current=0;
document.querySelectorAll('.orb,.phrase').forEach(button=>button.onclick=()=>{
  current=(current+1)%ideas.length;
  line.textContent=ideas[current];burst=performance.now()+850;
  if(!reduced.matches)line.animate([{opacity:0,transform:'translateY(5px)'},{opacity:1,transform:'none'}],{duration:350});
});
const preview=document.querySelector('.phone img');
const options=document.querySelectorAll('.options button');
options.forEach(option=>option.onclick=()=>{
  if(option.getAttribute('aria-pressed')==='true')return;
  options.forEach(b=>b.setAttribute('aria-pressed',String(b===option)));
  preview.alt=option.dataset.alt;
  preview.src=option.dataset.image;
  if(!reduced.matches)preview.animate([{opacity:.2,transform:'scale(.96)'},{opacity:1,transform:'scale(1)'}],{duration:380,easing:'ease-out'});
});
