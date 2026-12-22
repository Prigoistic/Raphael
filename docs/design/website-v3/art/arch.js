import { clouds, column, poppies, foliage } from './parts.js';
import { T, rnd, seed, mat, stone, mesh, box, wall, archivolt, inst, render, sky, sun, arch } from './lib.js';
const S = new T.Scene(); S.add(sky('#1433b4', '#4a80e0'));
const st = stone('#f0e9da', [3.4, 1.5], { joint: .035 }), dk = stone('#e6dcc6', [30, 30]), fl = stone('#f3ecdd', [90, 90]), cs = stone('#f6efe1', [90, 5.5], { vc: true, joint: .03 });
const W = 74, Hh = 36, D = 9, CW = 33, CH = 28.5, SW = 9.5, SH = 17;
const w = wall(W, Hh, D, [[0, 0, CW, CH], [-27.5, 0, SW, SH], [27.5, 0, SW, SH]], st); S.add(w);
const av = (x, wd, h, t) => { for (const [k, d] of [[t, .5], [t * .55, .85]]) { const a = archivolt(wd + .02, h - wd / 2, k, d, dk); a.position.set(x, 0, D / 2); S.add(a); } };
av(0, CW, CH, 2.1); av(-27.5, SW, SH, 1); av(27.5, SW, SH, 1); 
{ const n = 60, r = CW / 2 + 2.35, L = []; for (let i = 0; i <= n; i++) { const a = Math.PI * i / n; L.push({ p: [Math.cos(a) * r, CH - CW / 2 + Math.sin(a) * r, D / 2 + .5], r: [0, 0, a], s: [.42, .5, .7] }); } S.add(inst(new T.BoxGeometry(1, 1, 1), dk, L)); }
S.add(box(3, 4.6, 2, dk, [0, CH + 1.9, D / 2 + .6]));
for (const x of [-20.4, 20.4, -34.6, 34.6]) { const c = column(24, 1.55, cs, dk); c.position.set(x, 3.4, D / 2 + 3.1); S.add(c); S.add(box(5, 2.2, 5, st, [x, .6, D / 2 + 3.1])); S.add(box(5, Hh - 29.2, 5.4, st, [x, (Hh + 29.2) / 2 + .2, D / 2 + 1.9])); }
const cor = (y, h, o) => S.add(box(W + o * 2, h, D + o * 2 + 5, dk, [0, y, 1])); 
cor(Hh + .4, 1, .6); cor(Hh + 4.2, 1, 1); cor(Hh + 5.1, .8, 2); S.add(box(W + 1, 3.4, D + 5.6, st, [0, Hh + 2.4, 1])); { const L = []; for (let i = 0; i < 74; i++) L.push({ p: [(i - 36.5) * 1.03, Hh + 3.4, D / 2 + 4.6], s: [.55, .7, .8] }); S.add(inst(new T.BoxGeometry(1, 1, 1), dk, L)); }
for (let i = 0; i < 17; i++) S.add(box(W + 8 + i * 2.4, .62, 2.6 + (i ? 0 : 60), fl, [0, -.8 - i * .6, i ? D / 2 + 6 + i * 1.7 : -20.5]));
for (const f of [1, -1]) { S.add(box(4.6, 6, 17, st, [f * 37.4, -2.2, 16])); S.add(box(5.4, .8, 18, dk, [f * 37.4, 1.1, 16.2])); const v = [[0, 0], [1.1, 0], [1.1, .3], [.45, .8], [.4, 1.3], [1.3, 2.2], [1.75, 3.3], [1.55, 4], [1.95, 4.4], [1.7, 4.5], [0, 4.4]].map(p => new T.Vector2(...p)); S.add(mesh(new T.LatheGeometry(v, 48), dk, [f * 37.4, 1.5, 21.4])); }
// Cypresses behind the side arches, and foliage in front
seed(9); function cyp(x, z, h, r, n) { const L = []; for (let i = 0; i < n; i++) { const t = rnd(), a = rnd(0, 6.283), k = r * Math.pow(Math.sin(Math.PI * Math.pow(1 - t, .62) * .93 + .06), .75) * rnd(.75, 1.05); L.push({ p: [x + Math.cos(a) * k, -2 + t * h, z + Math.sin(a) * k], r: [rnd(-.5, .5), rnd(0, 6), rnd(-.6, .6)], s: [rnd(.3, .6), rnd(.6, 1.2), rnd(.3, .6)] }); } S.add(inst(new T.ConeGeometry(.8, 2, 5), mat('#fff'), L, () => ['#16300f', '#1f4315', '#0b1c09', '#2f5a1c'][Math.floor(rnd(0, 4))]), mesh(new T.SphereGeometry(1, 16, 16).scale(r * .7, h * .47, r * .7), mat('#081207'), [x, -2 + h * .47, z])); }
cyp(-30, -26, 21, 2.6, 2600); cyp(-37, -34, 25, 2.8, 2600); cyp(33, -28, 23, 2.7, 2600); cyp(47, 14, 40, 5, 7000); cyp(-48, 10, 33, 4.4, 5000);
const spots = [], lf = []; for (let i = 0; i < 5200; i++) { const f = rnd() < .5 ? -1 : 1, x = f * rnd(8, 52), edge = (Math.abs(x) - 8) / 44, top = -5.6 + edge * 7.4, y = top - rnd(0, 6); lf.push([x, y, 26 + rnd(-2, 3) + (top - y) * .5]); } foliage(S, lf, ['#1c4a18', '#2f6d22', '#123210', '#3f8429', '#0d250c'], 1.5);
for (let i = 0; i < 105; i++) { const f = i % 2 ? -1 : 1, x = f * rnd(9, 50), edge = (Math.abs(x) - 8) / 44, top = -5 + edge * 7.4; spots.push([x, top - rnd(-.2, 5), 28.6 + rnd(0, 2), rnd(.75, 1.3)]); } poppies(S, spots);
S.add(mesh(new T.PlaneGeometry(3000, 1000).rotateX(-Math.PI / 2), mat('#1c49b8', 'diffuseColor.rgb=mix(vec3(.02,.09,.45),vec3(.62,.74,.95),step(.80,vn(vec3(wp.x*.03,wp.z*.2,1.))));'), [0, -9, -560])).children.at(-1).userData.noInk = true;
clouds(S, [[-70, -12, -420, 90, 70, 8], [60, -12, -440, 100, 48, 3], [-190, -12, -460, 90, 60, 5], [190, -12, -460, 90, 60, 6]]);
sun(S, [-70, 92, 78], [0, 12, 0], 78, { i: 3.1, c: '#fffaf0', ac: '#8f93ad', ai: 1.0, nb: .05 });
const [Wd, Hd] = (new URLSearchParams(location.search).get('s')).split('x').map(Number);
const cam = new T.PerspectiveCamera(34, Wd / Hd, 1, 3000); cam.position.set(0, 5, 92); cam.lookAt(0, 5, 0); cam.setViewOffset(Wd, Hd, 0, -Hd * .2, Wd, Hd); cam.updateMatrixWorld();
render(S, cam, Wd, Hd, { ss: 2, line: .8, fade: 420 });
