// A small botanical plate drawn from petal profiles, veins, stamens and sepals.
const svg = document.getElementById('bloom');
const ns = 'http://www.w3.org/2000/svg';
function draw(parent, name, attributes) {
  const element = document.createElementNS(ns,name);
  for (const [key,value] of Object.entries(attributes)) element.setAttribute(key,value);
  parent.append(element);
  return element;
}
function path(parent,d,stroke,width,fill='none') {
  return draw(parent,'path',{d,stroke,fill,'stroke-width':width,'stroke-linecap':'round'});
}
function group(parent,transform) { return draw(parent,'g',{transform}); }
const ink='#242b19';
const defs = draw(svg,'defs',{});
for (const [name, color] of [['petal','#e43316'],['leaf','#486029']]) {
  const wash = draw(defs,'linearGradient',{id:name,x1:'0',y1:'1',x2:'.1',y2:'0'});
  for (const [offset,opacity] of [[0,1],[.55,.93],[1,.78]]) {
    draw(wash,'stop',{offset,'stop-color':color,'stop-opacity':opacity});
  }
}
for (const [d, width] of [
  ['M41 103C90 124 54 258 211 250S359 341 553 291S756 322 931 262S1075 55 1158 87', 2.8],
  ['M98 208C129 230 113 113 228 181S353 244 477 282S632 322 760 275S964 296 1010 184S1154 98 1158 87', 2],
  ['M65 145C145 244 94 73 202 95Q237 100 250 129', 1.6],
  ['M153 241Q210 275 285 206', 2],
  ['M193 251Q267 230 294 273T365 294', 1.4],
  ['M219 250Q325 321 365 294', 1.1],
  ['M452 274Q508 274 515 251', 1.1],
  ['M575 308Q626 290 652 260', 1.2],
  ['M747 280Q783 302 814 299', 1.4],
  ['M907 269Q927 220 894 205', 1.5],
  ['M955 254Q1064 213 1111 253', 2],
  ['M975 217Q969 187 950 178', 1.4],
  ['M1008 191Q1081 19 972 80', 2],
  ['M1111 132Q1138 153 1158 192', 1.8],
  ['M1094 111Q1125 78 1104 50', 1.2]
]) path(svg, d, ink, width);
const leaf = draw(defs, 'g', { id: 'foliage' });
path(leaf,'M0 0 Q-41 -39 8 -105 Q43 -38 0 0',ink,.7,'url(#leaf)');
path(leaf,'M0 0 Q-5 -44 8 -105',ink,.95);
for(let i=0;i<13;i++) {
  const y=-6-i*6,x=1+Math.max(i-6,0)*.65;
  const w=Math.sin((i+2)*.2)*14;
  for(const dir of [-1,1]) path(leaf,'M'+x+' '+y+' q'+dir*w*.75+' -8 '+dir*w+' -18',ink,.36);
}

const fan = draw(defs, 'g', { id: 'corolla' });
path(fan,'M0 5 C-16 -3 -69 -40 -54 -82 C-49 -108 -30 -110 -16 -106 Q-2 -121 14 -105 Q55 -112 58 -68 Q57 -35 0 5','#8d2416',1.2,'url(#petal)');
for(let j=-17;j<=17;j++){
  const t=j/17;
  const h=102-32*t*t+Math.sin(j*2)*3;
  path(fan,'M0 0 Q'+(t*66)+' -53 '+(t*52)+' '+(-h),'#812318',j%4===0?.9:.4);
}

const heart = draw(defs, 'g', { id: 'stamens' });
for(let j=0;j<48;j++) {
  const stamen=group(heart,'rotate('+j*7.5+')');
  const h=18+9*Math.cos(j*13)**2;
  path(stamen,'M0 0 Q-5 -8 0 '+(-h),ink,1.35);
  draw(stamen,'ellipse',{cx:0,cy:-h,rx:1.7,ry:3.2,fill:ink});
}
draw(heart,'circle',{r:11,fill:'#c6b982',stroke:ink,'stroke-width':1.3});
for(let i=0;i<10;i++) path(group(heart,'rotate('+i*36+')'),'M0 0V-9',ink,1.2);

function addLeaf(x,y,angle,scale) {
  draw(svg, 'use', { href: '#foliage', transform: `translate(${x} ${y}) rotate(${angle}) scale(${scale})` });
}
for (const params of [
  [41,103,4,.63],[78,172, -68,.83],[98,208,192,.72],[112,213,145,.85],
  [132,129,-18,.74],[154,101,-47,.58],[250,129,-58,.31],[211,249,156,.54],[232,178,62,.6],
  [234,245,29,.46],[287,263,176,.45],[314,234,-21,.5],[342,248,59,.34],
  [367,295,129,.4],[413,263,51,.29],[490,300,129,.35],[529,295,9,.34],
  [574,301,202,.32],[648,285,39,.36],[693,294,152,.32],[747,280,-14,.31],
  [810,264,58,.49],[853,270,126,.44],[916,244,-12,.55],[951,252,176,.66],
  [982,222,-71,.52],[1010,186,15,.88],[1030,111,-27,.79],
  [1053,232,129,.63],[1106,121,-13,.61],[1115,160,159,.73],[1158,87,18,.59],
  [1168,114,118,.7]
]) addLeaf(...params);
function flower(x,y,size,angle,flatten,delay) {
  const flower=group(svg,'translate('+x+' '+y+') rotate('+angle+') scale('+size+' '+size*flatten+')');
  for(let i=0;i<7;i++) {
    const pivot = group(flower,'rotate('+(i*137.51)+')');
    const petal = draw(pivot,'g',{class:'petal','data-start':delay+i*75});
    const r = .86+.16*Math.sin(i*5);
    draw(petal, 'use', { href: '#corolla', transform: `scale(${r})` });
  }
  draw(flower, 'use', { href: '#stamens', class: 'heart', 'data-start': delay + 350 });
}
for (const params of [
  [70,147,.69,-22,.81,120], [184,94,.41,45,.82,360],
  [195,201,.79,12,.74,200], [285,206,.28,33,.81,620],
  [365,294,.32,-16,.71,730], [515,251,.18,22,.78,1060],
  [651,260,.23,-12,.7,1270], [817,296,.34,24,.74,1080],
  [894,205,.29,-12,.9,850], [988,175,.69,25,.85,590],
  [976,79,.31,-31,.7,680], [1097,238,.42,44,.95,350],
  [1127,133,.67,-24,.82,40], [1105,50,.2,-21,.86,210]
]) flower(...params);

// Drive petals from the section’s viewport position so reversing the scroll closes them.
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const parts = [...svg.querySelectorAll('[data-start]')];
const section = svg.parentElement;
const flight = section.querySelector('.flight');

let frame;
let previous;
function update() {
  frame = null;
  const top = svg.getBoundingClientRect().top;
  const scrollProgress = reduced.matches ? 1 : Math.max(0, Math.min(1, (innerHeight - top) / (innerHeight * .36)));
  if (scrollProgress === previous) return;
  previous = scrollProgress;
  flight.setAttribute('transform', 'translate(' + (-54 * (1 - scrollProgress)) + ' ' + (60 * (1 - scrollProgress)) + ')');
  for (const el of parts) {
    const p = Math.max(0, Math.min(1, (scrollProgress * 3660 - Number(el.dataset.start)) / 1660));
    const closed = (1 - p) ** 2;
    el.style.transform = 'rotate(' + 58*closed + 'deg) scale(' + (1-.89*closed) + ',' + (1-.76*closed) + ')';
    el.style.opacity = 1-.35*closed;
  }
}
function schedule() {
  if (!frame) frame = requestAnimationFrame(update);
}
addEventListener('scroll', schedule, {passive:true});
addEventListener('resize', schedule);
reduced.addEventListener('change', schedule);
new ResizeObserver(schedule).observe(document.body);
update();
