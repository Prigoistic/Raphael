import { clouds } from './parts.js';
import { T, mergeGeometries, rnd, seed, mat, stone, leafy, mesh, box, wall, archivolt, inst, render, sky, sun, NOISE } from './lib.js';
const S = new T.Scene(), TX = 58, TZ = -125, HH = 38;
const Q = new URLSearchParams(location.search), DUSK = Q.get('t') === 'dusk', TALL = Q.get('t') === 'tall';
S.add(DUSK ? sky('#20246e', '#f2935a') : sky('#1433b4', '#3f74dc'));
const n2 = (x, z) => Math.sin(x * .031 + 1.3) * Math.cos(z * .027) * 2.2 + Math.sin(x * .07 + z * .05) * .8;
const hill = d => HH * (d < 24 ? 1 : Math.pow(Math.max(0, 1 - (d - 24) / 74), 2.1));
const H = (x, z) => { const d = Math.hypot(x - TX, z - TZ), ang = Math.atan2(z - TZ, x - TX); const rough = d > 25 && d < 60 ? Math.sin(ang * 9 + d * .2) * 1.1 + Math.sin(ang * 17) * .6 : 0; return n2(x, z) * Math.min(1, d / 90) + hill(d) + rough; };
const roads = [
  [[-14, 92], [-8, 70], [6, 52], [22, 38], [18, 20], [0, 6], [4, -12], [28, -24], [46, -40], [44, -56], [50, -66]],
  [[-120, 20], [-92, 12], [-66, 16], [-44, 4], [-30, -18], [-4, -30], [18, -44], [34, -52], [48, -64]],
  [[128, 40], [108, 26], [96, 4], [104, -18], [92, -36], [70, -48], [54, -62]]].map(r => new T.CatmullRomCurve3(r.map(([x, z]) => new T.Vector3(x, 0, z))).getPoints(38));
const seg = roads.flatMap(r => r.slice(1).map((p, i) => new T.Vector4(r[i].x, r[i].z, p.x, p.z)));
const roadD = (x, z) => { let m = 1e9; for (const s of seg) { const dx = s.z - s.x, dz = s.w - s.y, t = Math.max(0, Math.min(1, ((x - s.x) * dx + (z - s.y) * dz) / (dx * dx + dz * dz))); m = Math.min(m, Math.hypot(x - s.x - dx * t, z - s.y - dz * t)); } return m; };
const ponds = [[-58, -34, 17, 6], [104, -4, 0, 0], [-6, -62, 12, 4]].filter(p => p[2]);
{
  const g = new T.PlaneGeometry(900, 520, 900, 520); g.rotateX(-Math.PI / 2); g.translate(0, 0, -110); const p = g.attributes.position; for (let i = 0; i < p.count; i++) p.setY(i, H(p.getX(i), p.getZ(i))); g.computeVertexNormals();
  S.add(mesh(g, mat('#4f8f2c', `
   float dr=1e9;for(int i=0;i<${seg.length};i++){vec4 s=seg[i];vec2 e=s.zw-s.xy;float t=clamp(dot(wp.xz-s.xy,e)/dot(e,e),0.,1.);dr=min(dr,length(wp.xz-s.xy-e*t));}
   float th=length(wp.xz-vec2(${TX}.,${TZ}.));float st=vn(vec3(wp.x*.7,wp.z*3.2,0.));float bl=fbm(vec3(wp.xz*.035,2.));
   diffuseColor.rgb=mix(vec3(.10,.30,.035),vec3(.25,.47,.06),step(.42,st*.45+bl*.6));diffuseColor.rgb=mix(diffuseColor.rgb,vec3(.42,.58,.10),step(.66,bl+.2*st));diffuseColor.rgb*=.72+.28*step(.2,st);
   float rk=smoothstep(.86,.80,wn.y)*step(th,75.);float rn=fbm(wp*vec3(.28,.16,.28));vec3 rock=mix(vec3(.33,.24,.15),vec3(.70,.57,.40),step(.47,rn));rock*=1.-.6*step(abs(fbm(wp*.33+5.)-.5),.012);
   diffuseColor.rgb=mix(diffuseColor.rgb,rock,step(.5,rk+(rn-.5)*.9));
   float w=2.2+.7*(fbm(vec3(wp.xz*.25,1.))-.5);float dirt=step(dr,w);vec3 rd=mix(vec3(.86,.74,.53),vec3(.70,.56,.37),step(.6,vn(vec3(wp.xz*vec2(1.3,2.6),4.))));
   diffuseColor.rgb=mix(diffuseColor.rgb,rd,dirt);diffuseColor.rgb*=1.-.7*step(abs(dr-w),.17)*step(.3,vn(vec3(wp.xz*.8,3.)));
   ${ponds.map(q => `{vec2 k=(wp.xz-vec2(${q[0]}.,${q[1]}.))/vec2(${q[2]}.,${q[3]}.);float r=length(k)+.16*(fbm(vec3(wp.xz*.12,7.))-.5);if(r<1.){diffuseColor.rgb=mix(vec3(.02,.07,.42),vec3(.16,.30,.75),step(.72,vn(vec3(wp.x*.25,wp.z*2.6,1.))));}else if(r<1.06)diffuseColor.rgb=vec3(.05,.07,.03);}`).join('')}`,
    { decl: `uniform vec4 seg[${seg.length}];`, uniforms: { seg: { value: seg } } })));
}
S.add(mesh(new T.PlaneGeometry(6000, 2400).rotateX(-Math.PI / 2), mat('#1c49b8', 'diffuseColor.rgb=mix(vec3(.02,.09,.45),vec3(.62,.74,.95),step(.80,vn(vec3(wp.x*.02,wp.z*.11,1.))));'), [0, -6, -1560])).children.at(-1).userData.noInk = true;
// Tower
const st = stone('#e9dbbf', [3.4, 1.25]), dk = stone('#cdbb99', [2.6, 1.1]), Tw = new T.Group(); Tw.position.set(TX, HH - 1, TZ); Tw.rotation.y = -.42; Tw.scale.setScalar(1.16); S.add(Tw);
const add = (...m) => Tw.add(...m), W = 25, D = 21, BH = 60;
{
  add(wall(W, BH, D, [[0, 0, 10.5, 46]], st));
  for (const f of [1, -1]) {
    const z = f * D / 2;
    for (const x of [-11, -7.3, 7.3, 11]) add(box(1.7, BH - 3, .9, st, [x, (BH - 3) / 2, z + f * .45]), box(2.3, 1, 1.5, dk, [x, .5, z + f * .5]), box(2.4, 1.1, 1.6, dk, [x, BH - 3, z + f * .5]));
    const a = archivolt(10.5, 46 - 5.25, 1.3, .7, dk); a.position.z = f > 0 ? z : z - .7; add(a); add(box(1.6, 2.6, 1.2, dk, [0, 47, z + f * .4]));
    for (const x of [-9.15, 9.15]) for (const y of [14, 27, 40]) { const n = wall(1.5, 5, .3, [], mat('#231b14')); n.position.set(x, y, z + f * .05); add(n); }
    add(box(W + 1, .5, .9, dk, [0, 51, z + f * .3]));
  }
  for (const f of [1, -1]) {
    const x = f * W / 2; for (const z of [-9, -5.4, -1.8, 1.8, 5.4, 9]) add(box(.9, BH - 3, 1.5, st, [x + f * .45, (BH - 3) / 2, z]));
    for (const z of [-7.2, -3.6, 0, 3.6, 7.2]) for (const y of [8, 22, 36]) { const n = wall(1.5, 10, .3, [], mat('#231b14')); n.geometry = new T.ShapeGeometry(new T.Shape(((p) => p.getPoints(24))((() => { const p = new T.Path(); p.moveTo(-.8, 0); p.lineTo(-.8, 9); p.absarc(0, 9, .8, Math.PI, 0, true); p.lineTo(.8, 0); return p; })()))); n.material.side = 2; n.rotation.y = f * Math.PI / 2; n.position.set(x + f * .06, y, z); add(n); }
    add(box(.9, .5, D + 1, dk, [x + f * .3, 51, 0]));
  }
  const cor = (y, o, h) => add(box(W + o, h, D + o, dk, [0, y, 0])); cor(BH + .3, 2, 1); cor(BH + 1.2, 3.2, .8);
  const gal = (len, n) => wall(len, 9, 1.6, Array.from({ length: n }, (_, i) => [(i - (n - 1) / 2) * (len - 1.6) / n, 1.2, (len - 1.6) / n - 1.1, 6]), st), y = BH + 1.6;
  for (const f of [1, -1]) { const a = gal(W, 7); a.position.set(0, y, f * (D / 2 - .8)); const b = gal(D, 6); b.rotation.y = Math.PI / 2; b.position.set(f * (W / 2 - .8), y, 0); add(a, b); }
  cor(y + 9.3, 1.6, .8); for (let i = 0; i < 26; i++) for (const f of [1, -1]) add(box(.55, .7, .55, dk, [(i - 12.5) * .98, y + 10, f * (D / 2 + .4)])); cor(y + 10.7, 2.2, .5);
  add(box(W + 7, 3, D + 7, dk, [0, -1.3, 0]), box(W + 13, 5, D + 13, st, [0, -5, 0]), box(W + 14, .7, D + 14, dk, [0, -2.4, 0]));
  for (let i = 0; i < 9; i++) add(box(12 + i * .5, .5, 1, dk, [0, -.2 - i * .5, D / 2 + 3.6 + i * .8]));
}
// Terraces cut into the hill, carried on small arches
for (const [r, yb, a0, a1, h] of [[37, 21.5, .1, 2.5, 6.5], [50, 11.5, .55, 2.95, 5.5]]) {
  const n = 26, da = (a1 - a0) / n, L = 2 * r * Math.sin(da / 2) + .2; for (let i = 0; i < n; i++) { const a = a0 + da * (i + .5), y = yb + (i / n) * (r < 40 ? 6 : 4.5); const w = wall(L, h, 3, [[0, 0, L * .62, h * .62]], st); w.position.set(TX + Math.cos(a) * r, y, TZ + Math.sin(a) * r); w.rotation.y = Math.PI / 2 - a; S.add(w); const c = box(L + .15, .6, 3.7, dk, [TX + Math.cos(a) * r, y + h, TZ + Math.sin(a) * r]); c.rotation.y = Math.PI / 2 - a; S.add(c); const bk = box(L, h, .4, mat('#2a2018'), [TX + Math.cos(a) * (r - 1.2), y + h / 2, TZ + Math.sin(a) * (r - 1.2)]); bk.rotation.y = Math.PI / 2 - a; S.add(bk); }
}
seed(21); const wh = stone('#f3ead6', [9, 9]), roof = mat('#b5462a', 'diffuseColor.rgb*=.75+.35*step(.45,fract(wp.x*1.6+wp.z*1.1));');
for (let i = 0; i < 190; i++) { const a = rnd(.75, 2.9), r = rnd(54, 80), x = TX + Math.cos(a) * r, z = TZ + Math.sin(a) * r; if (roadD(x, z) < 4) continue; const w = rnd(1.6, 3.4), h = rnd(1.4, 3.2), d = rnd(1.5, 2.8), y = H(x, z), ry = rnd(-.5, .5); S.add(box(w, h + 2, d, wh, [x, y + h / 2 - 1, z], [0, ry, 0])); const rf = mesh(new T.CylinderGeometry(.01, w * .74, 1.3, 4, 1).rotateY(Math.PI / 4), roof, [x, y + h + .6, z], [0, ry, 0]); rf.scale.z = d / w; S.add(rf); }
// Trees
const blob = new T.IcosahedronGeometry(1, 3); { const p = blob.attributes.position, v = new T.Vector3(); for (let i = 0; i < p.count; i++) { v.fromBufferAttribute(p, i); const k = 1 + .16 * Math.sin(v.x * 7 + v.y * 5) * Math.cos(v.z * 6); p.setXYZ(i, v.x * k, v.y * k, v.z * k); } blob.computeVertexNormals(); }
const bush = []; const clump = (x, z, r, n) => { for (let i = 0; i < n; i++) { const a = rnd(0, 6.28), q = Math.sqrt(rnd()) * r, bx = x + Math.cos(a) * q * 1.7, bz = z + Math.sin(a) * q; const k = r * rnd(.28, .5); bush.push({ p: [bx, H(bx, bz) + k * .55, bz], s: [k * 1.15, k, k], r: [0, rnd(0, 6), 0] }); } };
[[-92, 28, 7, 22], [-74, -8, 6, 18], [-36, -46, 5, 16], [62, -8, 5, 14], [118, -34, 8, 20], [-120, -40, 9, 20], [-20, -72, 5, 14], [10, -82, 5, 14], [100, -76, 7, 18], [120, -100, 8, 16], [-34, 34, 4.5, 14]].forEach(c => clump(...c));
for (let i = 0; i < 90; i++) { const a = rnd(0, 3.1), r = rnd(40, 74); const x = TX + Math.cos(a) * r, z = TZ + Math.sin(a) * r; if (roadD(x, z) > 4) clump(x, z, rnd(1.5, 3.4), 5); }
for (let i = 0; i < 60; i++) { const x = rnd(-260, 260), z = rnd(-250, -100); if (Math.hypot(x - TX, z - TZ) > 80) clump(x, z, rnd(2, 5), 6); }
S.add(inst(blob, leafy('#1f4016', '#0c1f0b', 1.7), bush));
function cypress(x, z, h, r, n) { const L = []; for (let i = 0; i < n; i++) { const t = Math.pow(rnd(), .8), a = rnd(0, 6.28), k = r * Math.pow(Math.sin(Math.PI * Math.pow(1 - t, .62) * .93 + .06), .75) * rnd(.72, 1.06); L.push({ p: [x + Math.cos(a) * k, H(x, z) + .6 + t * h, z + Math.sin(a) * k], r: [rnd(-.5, .5), rnd(0, 6), rnd(-.6, .6)], s: [rnd(.5, 1), rnd(.9, 1.7), rnd(.5, 1)].map(q => q * h * .018) }); } const g = new T.ConeGeometry(.8, 2, 5); S.add(inst(g, mat('#fff'), L, () => ['#16300f', '#1f4315', '#0b1c09', '#2f5a1c', '#0b1c09'][Math.floor(rnd(0, 5))])); S.add(mesh(new T.SphereGeometry(1, 16, 16).scale(r * .72, h * .47, r * .72), mat('#081207'), [x, H(x, z) + h * .47, z])); }
if (!TALL) { cypress(45, 47, 40, 4.6, 6500); cypress(56, 38, 32, 4.2, 3600); } cypress(-84, -58, 17, 2.4, 900); cypress(-90, -60, 14, 2.1, 800); cypress(-78, -62, 13, 2, 800); cypress(22, -58, 12, 1.8, 600); cypress(16, -60, 10, 1.6, 600);
// Poppies and grass near the viewer
seed(5); const camP = [-6, 12.5, 104], red = [], cent = [], blades = [];
for (let i = 0; i < 60000; i++) { const x = rnd(-95, 95), z = 96 - Math.pow(rnd(), 1.3) * 90; const d = roadD(x, z); if (d < 3) continue; const f = Math.sin(x * .06 + 2) * 6 + (z - 44); if (f < rnd(-14, 6)) continue; const y = H(x, z), k = rnd(.15, .32), t = [rnd(-.5, .9), rnd(0, 6), rnd(-.4, .4)]; if (red.length < 9000 && Math.sin(x * .35) * Math.cos(z * .4) + rnd(-1, 1) > -.1) { const hy = y + rnd(.8, 1.5); red.push({ p: [x, hy, z], r: t, s: [k, k * .55, k] }); cent.push({ p: [x, hy + k * .34, z + k * .3], s: k * .3 }); } }
for (let i = 0; i < 170000; i++) { const x = rnd(-95, 95), z = 97 - Math.pow(rnd(), 1.6) * 80; if (roadD(x, z) < 2.7) continue; blades.push({ p: [x, H(x, z), z], r: [rnd(-.5, .5), rnd(0, 6), rnd(-.5, .5)], s: [rnd(.6, 1.2), rnd(.5, 1.35), 1] }); }
const blade = new T.ConeGeometry(.06, 1, 3).translate(0, .5, 0);
const gr = inst(blade, mat('#fff'), blades, () => ['#3f7d22', '#2a5c18', '#5b9a2c', '#1b4212'][Math.floor(rnd(0, 4))]); gr.userData.noInk = true; S.add(gr);
const pop = new T.IcosahedronGeometry(1, 2); { const p = pop.attributes.position; for (let i = 0; i < p.count; i++) { const a = Math.atan2(p.getZ(i), p.getX(i)), k = 1 + .2 * Math.cos(a * 4); p.setXYZ(i, p.getX(i) * k, p.getY(i), p.getZ(i) * k); } pop.computeVertexNormals(); }
S.add(inst(pop, mat('#fff', '', { soft: true }), red, () => ['#e0241a', '#d41c14', '#ee3a22'][Math.floor(rnd(0, 3))])); const cc = inst(new T.IcosahedronGeometry(1, 0), mat('#1a0f0c'), cent); cc.userData.noInk = true; S.add(cc);
// Travellers, one on each road
function walker(x, z, ry, cloak, k) { const g = new T.Group(), c = mat(cloak, 'diffuseColor.rgb*=.8+.3*step(.4,vn(vec3(wp.x*6.,wp.y*.6,wp.z*6.)));'), m = mat('#2b2a2c'), b = mat('#b98d3e'); const pts = [[0, 0], [.95, 0], [.86, 1.2], [.66, 2.5], [.5, 3.1], [.2, 3.35], [0, 3.4]].map(p => new T.Vector2(...p)); const cl = mesh(new T.LatheGeometry(pts, 18), c); const cp = cl.geometry.attributes.position; for (let i = 0; i < cp.count; i++) { const a = Math.atan2(cp.getZ(i), cp.getX(i)), q = 1 + .09 * Math.sin(a * 9) * (1 - cp.getY(i) / 3.4); cp.setX(i, cp.getX(i) * q); cp.setZ(i, cp.getZ(i) * q * .8); } cl.geometry.computeVertexNormals(); g.add(cl, mesh(new T.SphereGeometry(.42, 18, 14), b, [0, 3.72, 0]), mesh(new T.TorusGeometry(.5, .13, 8, 20, 3.4), mat('#141214'), [0, 3.72, 0], [0, Math.PI / 2, 0]), mesh(new T.CylinderGeometry(.85, .85, .12, 28).rotateX(Math.PI / 2), m, [-.8, 1.9, .35], [0, -.5, 0]), mesh(new T.TorusGeometry(.6, .05, 6, 28), b, [-.83, 1.9, .43], [0, -.5, 0]), mesh(new T.CylinderGeometry(.04, .04, 5.2), m, [.95, 2.4, .1], [.05, 0, -.05])); g.position.set(x, H(x, z), z); g.rotation.y = ry; g.scale.setScalar(k); S.add(g); }
walker(18.5, 33, 0, '#c8361f', 1.25); walker(-49, 8.5, -.6, '#e9e2d2', 1.35); walker(79, -44.5, .5, '#1fa39a', 2);
// Clouds
clouds(S, [[-250, -10, -560, 120, 88, 1], [-130, -10, -590, 95, 52, 2], [-345, -12, -600, 110, 62, 3], [345, -10, -600, 135, 178, 4], [250, -10, -620, 90, 80, 7], [215, -10, -640, 90, 44, 5], [-20, -12, -660, 80, 34, 6]], DUSK);
DUSK ? sun(S, [-230, 62, 60], [20, 20, -50], 190, { i: 3.0, c: '#ffb06a', ac: '#5a4f9a', ai: 1.0 }) : sun(S, [-170, 190, 150], [20, 20, -50], 190, { i: 3.1, ac: '#7f86b8', ai: 1.0 });
const [Wd, Hd] = (new URLSearchParams(location.search).get('s') || '1600x950').split('x').map(Number);
const cam = new T.PerspectiveCamera(46, Wd / Hd, 1, 3000); cam.position.set(...camP); cam.lookAt(camP[0], camP[1], -60); if (TALL) { cam.fov = 88; cam.position.set(24, 9.5, 88); cam.lookAt(44, 9.5, -60); } if (DUSK) { cam.fov = 40; cam.position.set(4, 7.5, 92); cam.lookAt(24, 7.5, -60); } cam.updateProjectionMatrix(); cam.setViewOffset(Wd, Hd, 0, -Hd * (TALL ? .32 : DUSK ? .30 : .25), Wd, Hd); cam.updateMatrixWorld();
render(S, cam, Wd, Hd, { ss: 2, line: +(new URLSearchParams(location.search).get('l') || .8), fade: 420 });
