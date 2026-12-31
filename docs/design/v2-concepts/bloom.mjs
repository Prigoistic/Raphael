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
const ink='#282e23';
const defs = draw(svg,'defs',{});
for (const [name, color] of [['petal','#da3924'],['leaf',ink]]) {
  const wash = draw(defs,'linearGradient',{id:name,x1:'0',y1:'1',x2:'.1',y2:'0'});
  for (const [offset,opacity] of [[0,.94],[.55,.5],[1,.17]]) {
    draw(wash,'stop',{offset,'stop-color':color,'stop-opacity':opacity});
  }
}
const branch = group(svg,'translate(700 0) scale(-1 1)');
for (const [d,w] of [
  ['M-20 490 Q155 365 259 336 T461 187 Q505 118 599 118',5],
  ['M-12 490 Q142 368 258 332 T458 187 Q502 120 583 117',1],
  ['M112 399 Q221 304 211 166 Q210 117 263 64',3],
  ['M256 336 C334 317 346 388 446 378 S564 315 609 360',3],
  ['M352 281 Q337 260 346 173 T312 63',2],
  ['M399 252 Q445 214 504 240 T639 184',2],
  ['M403 378 Q433 416 507 438 T565 506',2],
  ['M195 278 Q172 203 116 182',2],
  ['M256 335 Q199 400 237 474',2],
  ['M148 373 Q127 399 129 462',2]
]) path(branch,d,ink,w);
function leaf(x,y,angle,scale) {
  const leaf=group(branch,'translate('+x+' '+y+') rotate('+angle+') scale('+scale+')');
  path(leaf,'M0 0 Q-41 -39 8 -105 Q43 -38 0 0',ink,.7,'url(#leaf)');
  path(leaf,'M0 0 Q-5 -44 8 -105',ink,.95);
  for(let i=0;i<13;i++) {
    const y=-6-i*6,x=1+Math.max(i-6,0)*.65;
    const w=Math.sin((i+2)*.2)*14;
    for(const dir of [-1,1]) path(leaf,'M'+x+' '+y+' q'+dir*w*.75+' -8 '+dir*w+' -18',ink,.36);
  }
}
for (const params of [[58,437,-20,1.45],[75,425,95,1.15],[143,370,-43,1.2],[176,328,13,.9],[206,217,42,1.2],[225,105,-18,.64],[217,375,115,1.24],[219,411,178,1.12],[306,314,24,.99],[346,185,-27,.89],[347,155,38,.64],[452,203,46,.73],[510,145,-14,.79],[484,232,88,.8],[560,230,27,.63],[474,375,121,.77],[511,432,61,1.05],[440,403,164,.67],[122,420,138,.8]]) leaf(...params);
function flower(x,y,size,angle,flatten,delay) {
  const flower=group(branch,'translate('+x+' '+y+') rotate('+angle+') scale('+size+' '+size*flatten+')');
  for(let i=0;i<7;i++) {
    const pivot = group(flower,'rotate('+(i*137.51)+')');
    const petal = draw(pivot,'g',{class:'petal',style:'--delay:'+(delay+i*75)+'ms'});
    const r = .86+.16*Math.sin(i*5);
    const fan=group(petal,'scale('+r+')');
    path(fan,'M0 5 C-16 -3 -69 -40 -54 -82 C-49 -108 -30 -110 -16 -106 Q-2 -121 14 -105 Q55 -112 58 -68 Q57 -35 0 5','#b63320',.64,'url(#petal)');
    for(let j=-17;j<=17;j++){
      const t=j/17;
      const h=102-32*t*t+Math.sin(j*2)*3;
      path(fan,'M0 0 Q'+(t*66)+' -53 '+(t*52)+' '+(-h),'#9e281c',j%4===0?.55:.23);
    }
  }
  const heart=draw(flower,'g',{class:'heart',style:'--delay:'+(delay+350)+'ms'});
  for(let j=0;j<48;j++) {
    const stamen=group(heart,'rotate('+j*7.5+')');
    const h=18+9*Math.cos(j*13)**2;
    path(stamen,'M0 0 Q-5 -8 0 '+(-h),ink,1.35);
    draw(stamen,'ellipse',{cx:0,cy:-h,rx:1.7,ry:3.2,fill:ink});
  }
  draw(heart,'circle',{r:11,fill:'#c6b982',stroke:ink,'stroke-width':1.3});
  for(let i=0;i<10;i++) path(group(heart,'rotate('+i*36+')'),'M0 0V-9',ink,1.2);
}
for(const params of [[128,463,.52,-30,.71,0],[113,180,.73,38,.8,120],[274,78,.42,38,.7,320],[248,335,1.1,36,.96,280],[308,66,.34,-18,.58,740],[389,232,1.38,22,.86,640],[575,502,.72,-44,.69,780],[465,380,.72,26,.9,980],[606,355,.54,-42,.79,1150],[609,113,.76,-47,.73,1330],[639,177,.33,-45,.53,1530]]) flower(...params);
document.querySelector('.replay').onclick = () => {
  for(const animation of svg.getAnimations({subtree:true})) {
    animation.currentTime=0;
    animation.play();
  }
};
