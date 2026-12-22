import { T, rnd, seed, mat, stone, mesh, box, wall, archivolt, inst, render, sky, sun, NOISE } from './lib.js';
const S = new T.Scene(); S.background = new T.Color('#15181d');
const N = 26, R = 24, TH = 9.2, tiers = 3, bay = 2 * R * Math.tan(Math.PI / N);
const st = mat('#a0a7a5', 'float a=atan(wp.x,-wp.z);float lit=step(abs(a+.10+.02*sin(wp.y*.7)),.24);diffuseColor.rgb=mix(diffuseColor.rgb*(.62+.3*step(.5,fbm(wp*.25))),vec3(1.,1.,.97),lit);diffuseColor.rgb*=1.-.55*step(abs(fbm(wp*vec3(.5,.2,.5))-.5),.005);', { side: T.DoubleSide });
const bl = mat('#050607', '', { side: T.DoubleSide });
for (let t = 0; t < tiers; t++) for (let i = 0; i < N; i++) {
  const g = new T.Group(), a = i / N * Math.PI * 2; g.position.set(Math.sin(a) * R, t * TH, -Math.cos(a) * R); g.rotation.y = -a; S.add(g);
  const aw = bay * .5, ah = TH * .66; g.add(wall(bay + .1, TH, 1.6, [[0, 1.1, aw, ah]], st)); const b = box(bay, TH, .1, bl, [0, TH / 2, -1.9]); g.add(b);
  for (const k of [.55, .28]) { const v = archivolt(aw, 1.1 + ah - aw / 2, k, k > .4 ? .25 : .5, st); v.position.z = .8; g.add(v); }
  for (const x of [-1, 1]) { g.add(mesh(new T.CylinderGeometry(.27, .32, TH - 2, 14), st, [x * bay * .36, TH / 2 - .1, 1.15]), box(.9, .4, .9, st, [x * bay * .36, TH - 1.25, 1.1]), box(.9, .5, .9, st, [x * bay * .36, .5, 1.1])); }
  g.add(box(bay + .3, .35, 2.6, st, [0, TH - .8, .6]), box(bay + .4, .3, 3.4, st, [0, TH - .4, .8]), box(bay + .5, .25, 4, st, [0, TH - .1, .9]));
  if (t) { g.add(box(bay + .3, .2, .3, st, [0, 1.5, 2.4])); const L = []; for (let q = 0; q < 9; q++) L.push({ p: [(q - 4) * bay / 9, .75, 2.4], s: [.12, 1.4, .12] }); g.add(inst(new T.CylinderGeometry(1, 1, 1, 7), st, L)); }
  for (let q = 0; q < 8; q++) g.add(box(.28, .3, .5, st, [(q - 3.5) * bay / 8, TH - .95, 1.9]));
}
// A tree that grows out through the open roof
seed(33); const wood = mat('#0a0a09'), tips = [], up = new T.Vector3(0, 1, 0);
function limb(p, d, len, r, k) { const pts = [p.clone()], q = p.clone(), v = d.clone(); const n = 6; for (let i = 0; i < n; i++) { v.add(new T.Vector3(rnd(-.2, .2), rnd(-.06, .16), rnd(-.2, .2))).normalize(); q.addScaledVector(v, len / n); pts.push(q.clone()); if (k < 4 && i > 1) tips.push([q.clone(), k]); } const c = new T.CatmullRomCurve3(pts), g = new T.TubeGeometry(c, 18, 1, 9), P = g.attributes.position, V = new T.Vector3(); for (let i = 0; i <= 18; i++) { const o = c.getPointAt(i / 18), rr = r * (1 - .42 * i / 18); for (let j = 0; j <= 9; j++) { const x = i * 10 + j; V.fromBufferAttribute(P, x).sub(o).multiplyScalar(rr).add(o); P.setXYZ(x, V.x, V.y, V.z); } } S.add(mesh(g, wood)); if (!k) return; const m = k > 4 ? 3 : 2 + (rnd() < .45); for (let i = 0; i < m; i++) { const a = i / m * 6.283 + rnd(-.6, .6), sp = rnd(.5, .95), side = new T.Vector3(Math.cos(a), 0, Math.sin(a)); limb(q, v.clone().multiplyScalar(1 - sp * .35).addScaledVector(side, sp).add(new T.Vector3(0, .15, 0)).normalize(), len * rnd(.62, .84), r * .56, k - 1); } }
limb(new T.Vector3(-12.5, 0, -6), new T.Vector3(-.02, 1, .0).normalize(), 17, 1.3, 5);
seed(12); limb(new T.Vector3(17, 38, 12), new T.Vector3(-.75, .35, -.35).normalize(), 9, .5, 3);
const lf = [], bk = [], sh = new T.Shape(); [[0, .62], [.55, .3], [.42, -.38], [-.2, -.6], [-.6, .05]].forEach((p, i) => i ? sh.lineTo(...p) : sh.moveTo(...p)); const lg = new T.ShapeGeometry(sh);
const eye = new T.Vector3(1, 2, 12);
for (const [c] of tips) for (let i = 0; i < 22; i++) { const p = c.clone().add(new T.Vector3(rnd(-1, 1), rnd(-.7, .8), rnd(-1, 1)).multiplyScalar(2.3)); if (Math.hypot(p.x, p.z) > R - 1.5 && p.y < tiers * TH) continue; const m = new T.Matrix4().lookAt(eye, p, up), e = new T.Euler().setFromRotationMatrix(m), z = rnd(0, 6.28), k = rnd(.42, .95), dir = p.clone().sub(eye).normalize().multiplyScalar(.05); const E = new T.Euler().setFromQuaternion(new T.Quaternion().setFromEuler(e).multiply(new T.Quaternion().setFromAxisAngle(new T.Vector3(0, 0, 1), z))); lf.push({ p: p.toArray(), r: [E.x, E.y, E.z], s: k }); bk.push({ p: p.add(dir).toArray(), r: [E.x, E.y, E.z], s: k * 1.22 }); }
const flat = c => new T.MeshBasicMaterial({ color: c, side: T.DoubleSide }); const pal = ['#b9c52f', '#a2b02a', '#d3da4a', '#7f8c26', '#5c681d', '#94a228'];
const F = inst(lg, flat('#fff'), lf, i => pal[Math.floor(rnd(0, 6))]), K = inst(lg, flat('#101306'), bk); F.userData.noInk = K.userData.noInk = true; S.add(K, F);
{ const L = []; for (let i = 0; i < 2600; i++) { const a = rnd(0, 6.28), e = Math.acos(rnd(.2, 1)); L.push({ p: [Math.sin(e) * Math.cos(a) * 800, Math.cos(e) * 800, Math.sin(e) * Math.sin(a) * 800], s: rnd(.5, 1.7) * (rnd() < .06 ? 1.9 : 1) }); } const o = inst(new T.IcosahedronGeometry(1, 1), flat('#f3f1e4'), L); o.userData.noInk = true; S.add(o); }
S.add(new T.AmbientLight('#dfe6ea', 1.7)); const l = sun(S, [12, 90, 26], [0, 12, 0], 60, { i: 1.7, ac: '#8892a0', ai: .5 });
const [Wd, Hd] = (new URLSearchParams(location.search).get('s')).split('x').map(Number);
const cam = new T.PerspectiveCamera(98, Wd / Hd, .2, 1600); cam.position.copy(eye); cam.lookAt(0, 32, -1); cam.updateMatrixWorld();
render(S, cam, Wd, Hd, { ss: 2, line: .8, fade: 200, ink: '#050607', canvas: .03 });
