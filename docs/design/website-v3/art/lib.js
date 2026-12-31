import * as T from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
export { T, mergeGeometries };
let s = 7; export const seed = n => { s = n; }; export const rnd = (a = 0, b = 1) => { s = (s * 16807) % 2147483647; return a + (b - a) * (s / 2147483647); };
export const NOISE = `
float h1(vec3 p){p=fract(p*.3183099+vec3(.1,.17,.13));p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float vn(vec3 x){vec3 i=floor(x),f=fract(x);f=f*f*(3.-2.*f);return mix(mix(mix(h1(i),h1(i+vec3(1,0,0)),f.x),mix(h1(i+vec3(0,1,0)),h1(i+vec3(1,1,0)),f.x),f.y),mix(mix(h1(i+vec3(0,0,1)),h1(i+vec3(1,0,1)),f.x),mix(h1(i+vec3(0,1,1)),h1(i+vec3(1,1,1)),f.x),f.y),f.z);}
float fbm(vec3 p){float a=.5,r=0.;for(int i=0;i<5;i++){r+=a*vn(p);p=p*2.03+7.1;a*=.5;}return r;}`;
const grad = new T.DataTexture(new Uint8Array([0, 0, 255, 255]), 4, 1, T.RedFormat); grad.minFilter = grad.magFilter = T.NearestFilter; grad.needsUpdate = true;
const soft = new T.DataTexture(new Uint8Array([0, 60, 150, 255]), 4, 1, T.RedFormat); soft.minFilter = soft.magFilter = T.NearestFilter; soft.needsUpdate = true;
/** Toon material whose colour can be edited in GLSL: `body` sees wp (world), wn (world normal) and diffuseColor. */
export function mat(color, body = '', o = {}) {
  const m = new T.MeshToonMaterial({ color, gradientMap: o.soft ? soft : grad, side: o.side ?? T.FrontSide, vertexColors: !!o.vc });
  m.onBeforeCompile = sh => {
    Object.assign(sh.uniforms, o.uniforms || {});
    sh.vertexShader = sh.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 wp;varying vec3 wn;')
      .replace('#include <project_vertex>', `#include <project_vertex>
      vec4 wq=vec4(transformed,1.);vec3 nq=objectNormal;
      #ifdef USE_INSTANCING
      wq=instanceMatrix*wq;nq=mat3(instanceMatrix)*nq;
      #endif
      wp=(modelMatrix*wq).xyz;wn=normalize(mat3(modelMatrix)*nq);`);
    sh.fragmentShader = sh.fragmentShader.replace('#include <common>', `#include <common>\nvarying vec3 wp;varying vec3 wn;${NOISE}${o.decl || ''}`)
      .replace('#include <color_fragment>', `#include <color_fragment>\n${body}`);
  };
  m.customProgramCacheKey = () => body + (o.decl || ''); return m;
}
export const stone = (c = '#efe3cb', block = [3.2, 1.3], o = {}) => mat(c, `
  vec3 an=abs(wn);float u=an.x>an.z?wp.z:wp.x;float v=wp.y;if(an.y>.7){u=wp.x;v=wp.z;}
  float row=floor(v/${block[1].toFixed(2)});u+=mod(row,2.)*${(block[0] / 2).toFixed(2)}+h1(vec3(row))*.6;
  vec2 q=vec2(mod(u,${block[0].toFixed(2)}),mod(v,${block[1].toFixed(2)}));float cell=h1(vec3(floor(u/${block[0].toFixed(2)}),row,3.));
  float w=${(o.joint ?? .05).toFixed(3)}*(.4+1.2*vn(wp*1.7));
  float j=(q.x<w||q.y<w)?1.:0.;j*=step(.32,vn(wp*.9+4.));
  float cr=abs(fbm(wp*vec3(.55,.35,.55))-.5);float crack=${(o.crack ?? 1).toFixed(1)}*step(cr,.006)*step(.55,vn(wp*.25+9.));
  float pit=${(o.crack ?? 1).toFixed(1)}*step(.8,vn(wp*vec3(5.,9.,5.)))*step(.5,vn(wp*.5));
  diffuseColor.rgb*=.93+.1*cell;diffuseColor.rgb=mix(diffuseColor.rgb,diffuseColor.rgb*vec3(.86,.78,.66),smoothstep(.45,.75,fbm(wp*vec3(.3,.08,.3)))*.7);
  diffuseColor.rgb*=1.-.62*max(j,crack)-.22*pit;`, { side: T.DoubleSide, ...o });
export const leafy = (c, c2, f = 2.2) => mat(c, `float l=vn(wp*${f.toFixed(2)});float l2=vn(wp*${(f * 2.7).toFixed(2)}+3.);diffuseColor.rgb=mix(diffuseColor.rgb,vec3(${new T.Color(c2).toArray().map(x => x.toFixed(4))}),step(.52,l*.55+l2*.45));diffuseColor.rgb*=.55+.45*step(.36,l2);`);
export function mesh(g, m, p = [0, 0, 0], r = [0, 0, 0]) { const o = new T.Mesh(g, m); o.position.set(...p); o.rotation.set(...r); o.castShadow = o.receiveShadow = true; return o; }
export const box = (w, h, d, m, p, r) => mesh(new T.BoxGeometry(w, h, d), m, p, r);
export function arch(x, y, w, h) { const p = new T.Path(); p.moveTo(x - w / 2, y); p.lineTo(x - w / 2, y + h - w / 2); p.absarc(x, y + h - w / 2, w / 2, Math.PI, 0, true); p.lineTo(x + w / 2, y); p.closePath(); return p; }
export function wall(w, h, d, holes, m) { const s = new T.Shape(); s.moveTo(-w / 2, 0); s.lineTo(w / 2, 0); s.lineTo(w / 2, h); s.lineTo(-w / 2, h); s.closePath(); s.holes = holes.map(a => arch(...a)); const g = new T.ExtrudeGeometry(s, { depth: d, bevelEnabled: false, curveSegments: 40 }); g.translate(0, 0, -d / 2); return mesh(g, m); }
export function archivolt(w, y, t, d, m) { const s = new T.Shape(); s.absarc(0, y, w / 2 + t, 0, Math.PI, false); s.absarc(0, y, w / 2, Math.PI, 0, true); const g = new T.ExtrudeGeometry(s, { depth: d, bevelEnabled: false, curveSegments: 48 }); return mesh(g, m); }
export function inst(g, m, list, colors) { const o = new T.InstancedMesh(g, m, list.length), d = new T.Object3D(); list.forEach((t, i) => { d.position.set(...t.p); d.rotation.set(...(t.r || [0, 0, 0])); const k = t.s ?? 1; Array.isArray(k) ? d.scale.set(...k) : d.scale.setScalar(k); d.updateMatrix(); o.setMatrixAt(i, d.matrix); if (colors) o.setColorAt(i, new T.Color(colors(i))); }); o.castShadow = o.receiveShadow = true; o.frustumCulled = false; return o; }
export function render(scene, cam, W, H, o = {}) {
  const ss = o.ss ?? 2, r = new T.WebGLRenderer({ antialias: false, preserveDrawingBuffer: true }); r.setPixelRatio(1); r.setSize(W, H); document.body.append(r.domElement);
  r.shadowMap.enabled = true; r.shadowMap.type = T.PCFShadowMap; r.toneMapping = T.NoToneMapping;
  const rt = () => { const t = new T.WebGLRenderTarget(W * ss, H * ss, { type: T.HalfFloatType, minFilter: T.LinearFilter, magFilter: T.LinearFilter }); t.depthTexture = new T.DepthTexture(W * ss, H * ss, T.FloatType); return t; };
  const a = rt(), b = rt(); r.setRenderTarget(a); r.render(scene, cam);
  const hid = []; scene.traverse(x => { if (x.userData.noInk) { hid.push([x, x.visible]); x.visible = false; } });
  const bg = scene.background; scene.background = null; r.setClearColor(0x8080ff, 1); scene.overrideMaterial = new T.MeshNormalMaterial({ side: T.DoubleSide }); r.setRenderTarget(b); r.render(scene, cam); scene.overrideMaterial = null; hid.forEach(([x, v]) => x.visible = v); scene.background = bg;
  const q = new T.Mesh(new T.PlaneGeometry(2, 2), new T.ShaderMaterial({
    uniforms: { c: { value: a.texture }, n: { value: b.texture }, d: { value: b.depthTexture }, px: { value: new T.Vector2(1 / W / ss, 1 / H / ss) }, nf: { value: new T.Vector2(cam.near, cam.far) }, lw: { value: (o.line ?? 1.1) * ss }, ink: { value: new T.Color(o.ink || '#14110d') }, res: { value: new T.Vector2(W, H) }, fade: { value: o.fade ?? 260 }, canvas: { value: o.canvas ?? .06 } },
    vertexShader: 'varying vec2 u;void main(){u=uv;gl_Position=vec4(position.xy,0.,1.);}',
    fragmentShader: `varying vec2 u;uniform sampler2D c,n,d;uniform vec2 px,nf,res;uniform float lw,fade,canvas;uniform vec3 ink;${NOISE}
    float z(vec2 p){float t=texture2D(d,p).r;return nf.x*nf.y/(nf.y-t*(nf.y-nf.x));}
    float edge(vec2 p,float w){float z0=z(p);vec3 n0=texture2D(n,p).xyz;float e=0.;for(int i=0;i<4;i++){vec2 o=i==0?vec2(1,0):i==1?vec2(0,1):i==2?vec2(.7,.7):vec2(.7,-.7);o*=px*w;float za=z(p+o),zb=z(p-o);e=max(e,smoothstep(.012,.03,abs(za+zb-2.*z0)/z0));vec3 a=texture2D(n,p+o).xyz,b=texture2D(n,p-o).xyz;e=max(e,.85*smoothstep(.35,.7,length(a-b)));}return e*mix(1.,.35,smoothstep(fade*.4,fade*1.6,z0));}
    void main(){vec3 col=vec3(0.);float e=0.;vec2 wob=(vec2(vn(vec3(u*res*.03,1.)),vn(vec3(u*res*.03,5.)))-.5)*px*2.4;
      for(int i=0;i<2;i++)for(int k=0;k<2;k++){vec2 o=(vec2(i,k)-.5)*px;col+=texture2D(c,u+o+wob).rgb*.25;e+=edge(u+o+wob,lw*(.7+.6*vn(vec3(u*res*.02,2.))))*.25;}
      col=mix(col,ink,e*.92);
      vec2 p=u*res;float g=fbm(vec3(p.x*.09,p.y*.6,1.))*.5+fbm(vec3(p.x*.6,p.y*.09,8.))*.5;col*=1.+canvas*(g-.47)*4.;
      col=mix(vec3(dot(col,vec3(.3,.59,.11))),col,1.06);
      gl_FragColor=vec4(pow(clamp(col,0.,1.),vec3(1./2.2)),1.);}` }));
  const s2 = new T.Scene(); s2.add(q); r.setRenderTarget(null); r.render(s2, new T.Camera()); window.done = true; return r;
}
export function sky(top, low, o = {}) { return mesh(new T.SphereGeometry(o.r ?? 1500, 64, 32), new T.ShaderMaterial({ side: T.BackSide, depthWrite: false, uniforms: { a: { value: new T.Color(top) }, b: { value: new T.Color(low) } }, vertexShader: 'varying vec3 p;void main(){p=position;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}', fragmentShader: `varying vec3 p;uniform vec3 a,b;${NOISE}void main(){vec3 d=normalize(p);float an=fbm(d*5.)*6.28;vec3 k=vec3(d.x*cos(an)-d.y*sin(an),d.x*sin(an)+d.y*cos(an),d.z);float st=vn(vec3(k.x*260.,k.y*24.,1.));vec3 c=mix(b,a,smoothstep(-.02,.42,d.y));c*=.94+.12*st;gl_FragColor=vec4(c,1.);}` })); }
export function sun(scene, p, target, size, o = {}) { const l = new T.DirectionalLight(o.c || '#fff4dc', o.i ?? 2.7); l.position.set(...p); l.target.position.set(...target); l.castShadow = true; l.shadow.mapSize.set(8192, 8192); Object.assign(l.shadow.camera, { left: -size, right: size, top: size, bottom: -size, near: 1, far: 900 }); l.shadow.bias = -.0006; l.shadow.normalBias = o.nb ?? .12; scene.add(l, l.target, new T.AmbientLight(o.ac || '#6f7fb8', o.ai ?? .95)); return l; }
