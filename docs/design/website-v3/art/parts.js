import { T, rnd, seed, mat, stone, mesh, box, inst, NOISE } from './lib.js';
/** Cumulus: a pile of big puffs, each covered in smaller ones; shaded by the pile's own shape. */
export function clouds(S, list, dusk) {
  const g = new T.IcosahedronGeometry(1, 3), L = [], C = [];
  for (const [x, y, z, w, h, sd] of list) {
    seed(sd * 97 + 5); const big = [];
    const lobes = Math.round(9 + h / 9); for (let i = 0; i < lobes; i++) { const t = Math.pow(i / lobes, .9), k = w * (.27 - .13 * t); big.push([x + rnd(-1, 1) * w * .5 * (1 - t * .75) + Math.sin(t * 5 + sd) * w * .1, y + k * .3 + t * (h - k), z + rnd(-20, 20), k]); }
    for (const [a, b, c, k] of big) { L.push({ p: [a, b, c], s: k * .93 }); C.push([a, b, c, k]); for (let i = 0; i < 150; i++) { const u = rnd(-1, 1), f = rnd(0, 6.283), q = Math.sqrt(1 - u * u), v = [q * Math.cos(f), u, Math.abs(q * Math.sin(f))]; if (u < -.5) continue; const m = k * rnd(.1, .27); L.push({ p: [a + v[0] * k * .95, b + v[1] * k * .95, c + v[2] * k * .95], s: m }); C.push([a, b, c, k]); } }
  }
  const m = new T.ShaderMaterial({
    vertexShader: `attribute vec4 lobe;varying vec3 n,w,l;${NOISE}void main(){vec4 q=instanceMatrix*vec4(position*(1.+.3*(fbm(position*3.+instanceMatrix[3].xyz)-.45)),1.);n=normalize(position);w=q.xyz;l=(q.xyz-lobe.xyz)/lobe.w;gl_Position=projectionMatrix*viewMatrix*q;}`,
    uniforms: { uD: { value: dusk ? 1 : 0 } }, fragmentShader: `uniform float uD;varying vec3 n,w,l;${NOISE}void main(){vec3 L=normalize(vec3(-.62,.62,.48));float s=dot(normalize(n*.62+normalize(l)*.9),L)+(fbm(w*.09)-.48)*.55;vec3 c=mix(vec3(.16,.33,.74),vec3(.45,.60,.90),step(-.16,s));c=mix(c,vec3(.80,.87,.96),step(.12,s));c=mix(c,vec3(1.,.985,.94),step(.32,s));if(uD>.5)c=mix(c*vec3(1.,.62,.55),vec3(.42,.30,.55),step(s,.12)*.7);float rim=dot(normalize(n),vec3(0.,0.,1.));c*=1.-.35*step(rim,.13)*step(.1,s);gl_FragColor=vec4(c,1.);}` });
  g.setAttribute('lobe', new T.InstancedBufferAttribute(new Float32Array(C.flat()), 4));
  const o = inst(g, m, L); o.castShadow = o.receiveShadow = false; o.userData.noInk = true; S.add(o); return o;
}
export function column(h, r, m, cm) {
  const G = new T.Group(), col = [], N = 20 * 8, R = 46, pos = [], idx = [];
  for (let j = 0; j <= R; j++) { const t = j / R, k = r * (1 - .16 * Math.pow(t, 1.8)); for (let i = 0; i <= N; i++) { const a = i / N * Math.PI * 2, f = Math.abs(Math.sin(a * 10)), q = k * (1 - .075 * Math.sqrt(f) * (t > .025 && t < .975 ? 1 : 0)); pos.push(Math.cos(a) * q, t * h, Math.sin(a) * q); { const v = t > .03 && t < .97 && f > .62 ? .66 : 1; col.push(v, v * .98, v * .94); } if (j < R && i < N) { const p = j * (N + 1) + i; idx.push(p, p + N + 1, p + 1, p + 1, p + N + 1, p + N + 2); } } }
  const g = new T.BufferGeometry(); g.setAttribute('position', new T.Float32BufferAttribute(pos, 3)); g.setIndex(idx); g.setAttribute('color', new T.Float32BufferAttribute(col, 3)); g.computeVertexNormals(); G.add(mesh(g, m));
  const tor = (R0, q, y) => mesh(new T.TorusGeometry(R0, q, 14, 64).rotateX(Math.PI / 2), cm, [0, y, 0]);
  G.add(tor(r * 1.08, r * .16, -.1 * r), tor(r * 1.2, r * .2, -.55 * r), box(r * 2.9, r * .5, r * 2.9, cm, [0, -r, 0]), tor(r * .88, r * .07, h + r * .02), mesh(new T.CylinderGeometry(r * 1.12, r * .86, r * .34, 48), cm, [0, h + r * .2, 0]));
  for (const f of [1, -1]) for (const e of [1, -1]) { const p = []; for (let i = 0; i <= 90; i++) { const t = i / 90, a = t * Math.PI * 4.6, q = r * (.62 - .54 * t); p.push(new T.Vector3(e * (r * 1.02 + Math.sin(a) * q), h + r * .22 + Math.cos(a) * q - r * .1, f * r * 1.12)); } G.add(mesh(new T.TubeGeometry(new T.CatmullRomCurve3(p), 160, r * .065, 8), cm)); const s = mesh(new T.CylinderGeometry(r * .62, r * .62, r * 2.2, 40).rotateX(Math.PI / 2), cm, [e * r * 1.02, h + r * .12, 0]); G.add(s, mesh(new T.SphereGeometry(r * .12, 12, 10), cm, [e * r * 1.02, h + r * .12, f * r * 1.13])); }
  G.add(box(r * 2.1, r * .36, r * 2.2, cm, [0, h + r * .58, 0]), box(r * 2.7, r * .26, r * 2.6, cm, [0, h + r * .9, 0])); return G;
}
export function poppies(S, spots, o = {}) {
  const pet = [], cen = [], leaf = [], stem = [];
  for (const [x, y, z, k] of spots) { const f = [rnd(.5, 1.25), rnd(-.5, .5), rnd(-.4, .4)], e = new T.Euler(...f), q = new T.Quaternion().setFromEuler(e); const up = new T.Vector3(0, 1, 0).applyQuaternion(q); const n = 5; for (let ring = 0; ring < 2; ring++) for (let i = 0; i < n; i++) { const a = i / n * 6.283 + ring * .6 + rnd(-.1, .1), R = (ring ? .36 : .6) * k, v = new T.Vector3(Math.cos(a) * R, ring * .16 * k, Math.sin(a) * R).applyQuaternion(q), rr = new T.Euler().setFromQuaternion(q.clone().multiply(new T.Quaternion().setFromEuler(new T.Euler(0, -a, .38 + ring * .35)))); pet.push({ p: [x + v.x, y + v.y, z + v.z], r: [rr.x, rr.y, rr.z], s: [k * .52, k * .1, k * .5] }); } cen.push({ p: [x + up.x * k * .24, y + up.y * k * .24, z + up.z * k * .24], s: k * .17 }); stem.push({ p: [x, y - k * 1.6, z - .1], s: [k * .07, k * 3.2, k * .07] }); }
  S.add(inst(new T.SphereGeometry(1, 16, 10), mat('#fff', 'diffuseColor.rgb*=.8+.24*step(.42,vn(wp*7.));'), pet, () => ['#e3271c', '#cf1a14', '#ee3d27'][Math.floor(rnd(0, 3))]), inst(new T.IcosahedronGeometry(1, 1), mat('#190d0b'), cen), inst(new T.CylinderGeometry(1, 1, 1, 5), mat('#2c5f1c'), stem));
}
export function foliage(S, spots, cols, size) { const sh = new T.Shape(); sh.moveTo(0, 0); sh.quadraticCurveTo(.42, .45, 0, 1.25); sh.quadraticCurveTo(-.42, .45, 0, 0); const g = new T.ShapeGeometry(sh, 6), m = mat('#fff', '', { side: T.DoubleSide }); S.add(inst(g, m, spots.map(p => ({ p, r: [rnd(-1.1, .5), rnd(-1.2, 1.2), rnd(-1.5, 1.5)], s: size * rnd(.6, 1.3) })), () => cols[Math.floor(rnd(0, cols.length))])); }
