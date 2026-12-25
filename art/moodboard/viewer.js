import * as THREE from "three";
import { OrbitControls } from "three/addons/controls/OrbitControls.js";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { EffectComposer } from "three/addons/postprocessing/EffectComposer.js";
import { OutputPass } from "three/addons/postprocessing/OutputPass.js";
import { RenderPass } from "three/addons/postprocessing/RenderPass.js";
import { UnrealBloomPass } from "three/addons/postprocessing/UnrealBloomPass.js";
import { MeshoptDecoder } from "./node_modules/meshoptimizer/meshopt_decoder_reference.js"; // plain JavaScript: works under strict page rules
import { clone } from "three/addons/utils/SkeletonUtils.js";

const { versions, concept, thumbs } = JSON.parse(document.getElementById("data").textContent);
for (const v of Object.values(versions)) v.info = Object.fromEntries(v.manifest.models.map((m) => [m.name, m]));
const [OLD, NEW] = Object.keys(versions);
const info = versions[NEW].info;
const $ = (s) => document.querySelector(s);

// --- texts ---
const GROUPS = [
  ["Arena", { arena: ["Arena", "Eure Karte mit Shop, Basis und einer Verfolgungsjagd", "t_map"] }],
  ["Hunter", {
    hunter_guardian: ["Guardian", "S-Hörner, Schultersicheln und Schweif"], hunter_specter: ["Specter", "Schlank, Energieflossen und Keramiktuch"],
    hunter_archon: ["Archon", "Schwere Schultern und schwebende Krone"], hunter_phaseblade: ["Phaseblade", "Große Schulterflügel und gebogene Klingen"],
    hunter_conduit: ["Conduit", "Energiering hinter dem Kopf"] }],
  ["Runner", {
    runner_core: ["Core", "Variante A: hohe Finne und zwei Ringmodule"], runner_arc: ["Arc", "Variante B: offene Bögen und Seitenklingen"],
    runner_shield: ["Shield", "Variante C: Schildsegmente über dem Rumpf"], runner_orbit: ["Orbit", "Variante D: kreisender Ring"], runner_spire: ["Spire", "Variante E: Mittelturm und Krallenflügel"] }],
  ["Gebäude", {
    wall: ["Mauer", "1 × 1 Feld"], tower: ["Turm", "2 × 2 Felder, drehbarer Kopf"], crystal_mine: ["Kristallmine", "2 × 2 Felder"],
    heal_tower: ["Heilturm", "2 × 2 Felder"], research_center: ["Forschungszentrum", "2 × 2 Felder"], item_shop: ["Item-Shop", "3 × 3 Felder"] }],
  ["Terrain", {
    ground_center: ["Boden", "Baustein, 4 × 4 Felder", "t_ground"], ground_crack: ["Boden mit Riss", "Baustein, 4 × 4 Felder", "t_ground"], plateau_fill: ["Plateau", "Fläche oben, etwas heller als der Boden", "t_cliff"],
    cliff_straight: ["Klippe gerade", "Basaltsäulen mit warmer Kante", "t_cliff"], cliff_outer_corner: ["Außenecke", "Klippe", "t_cliff"], cliff_inner_corner: ["Innenecke", "Klippe", "t_cliff"],
    ramp_straight: ["Rampe", "Stufen mit Bernsteinkante", "t_ramp"], lava_fill: ["Lava", "Baustein, 4 × 4 Felder", "t_lava"], lava_shore_straight: ["Ufer gerade", "Gebrochene Basaltkante", "t_lava"],
    lava_shore_corner: ["Ufer Ecke", "Gebrochene Basaltkante", "t_lava"] }],
  ["Requisiten", {
    rock_cluster: ["Felsgruppe", "Für den Kartenrand", "t_props"], rock_boulder: ["Felsbrocken", "Für den Kartenrand", "t_props"], basalt_spire: ["Basaltnadel", "Requisite", "t_props"], obsidian_shards: ["Obsidian", "Requisite", "t_props"],
    crystal_cluster: ["Kristalle", "Markieren die Ecken der Karte", "t_props"], ember_vent: ["Glutschlot", "Requisite", "t_props"], lava_spire: ["Lavanadel", "Mitte der Karte", "t_map"] }],
];
const TEXT = Object.assign({}, ...GROUPS.map((g) => g[1]));
const ANIM = { idle: "Ruhe", walk: "Gehen", sprint: "Sprint", attack_a: "Hieb rechts", attack_b: "Hieb links", heavy: "Schwerer Hieb", cast: "Fähigkeit", hit: "Treffer", death: "Tod", spawn: "Erscheinen",
  move: "Fliegen", dodge: "Ausweichrolle", build: "Bauen", destroy: "Zerstört", upgrade: "Ausbau", fire: "Schuss", income: "Ertrag", heal: "Heilen", working: "Forschen", trade: "Handel" };

// --- images and models of one version ---
const loader = new THREE.TextureLoader();
function image(src, { colour = false, repeat = false } = {}) {
  const t = loader.load(src);
  if (repeat) t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.flipY = false;
  t.anisotropy = 8;
  if (colour) t.colorSpace = THREE.SRGBColorSpace;
  return t;
}
// painted versions, terrain: material name -> tileable image (kit.py, TEXTURED)
const TILE = { ground: "ground", slate: "slate", magma: "magma", lava: "magma", crystal: "vein", obsidian: "vein", basalt: "rock", basalt_light: "rock", basalt_dark: "rock", rim: "rock", rail: "rock", tread: "rock", heat: "rock" };

class Library {
  constructor(id) {
    this.id = id;
    this.info = versions[id].info;
    this.maps = {};
    this.images = {}; // model -> painted images
    this.cache = {};
  }
  map(key, src, options) { return this.maps[key] ??= image(src, options); }
  tile(name, colour) { const src = versions[this.id].tiles[name]; return src && this.map(name, src, { colour, repeat: true }); }
  paintedMap(model, kind) { return this.map(model + "/" + kind, this.images[model][kind], { colour: kind !== "normal" && kind !== "surface" }); }
  load(name) {
    return this.cache[name] ??= (async () => {
      const id = `${this.id}-${name}`, inPage = document.getElementById("pack-" + id);
      const pack = inPage ? JSON.parse(inPage.textContent) : await fetch(`models/${id}.json`).then((r) => r.ok ? r.json() : Promise.reject(new Error("HTTP " + r.status)));
      this.images[name] = pack.images;
      const raw = Uint8Array.from(atob(pack.glb), (c) => c.charCodeAt(0));
      const bin = await new Response(new Blob([raw]).stream().pipeThrough(new DecompressionStream("gzip"))).arrayBuffer();
      const gltf = await new GLTFLoader().setMeshoptDecoder(MeshoptDecoder).parseAsync(bin, "");
      gltf.scene.traverse((o) => { if (o.isMesh) { o.castShadow = o.receiveShadow = true; o.frustumCulled = false; this.dress(o.material, name); } });
      return gltf;
    })().catch((e) => { delete this.cache[name]; throw e; }); // try again on the next click
  }
  dress(m, model) {
    if (m.userData.dressed) return;
    m.userData.dressed = true;
    if (m.name === model) {
      m.map = this.paintedMap(model, "original");
      m.normalMap = this.paintedMap(model, "normal");
      m.roughnessMap = m.metalnessMap = this.paintedMap(model, "surface");
      m.roughness = m.metalness = 1;
      m.color.set("#ffffff");
    } else if (m.name === model + "_glow") {
      m.emissiveMap = this.paintedMap(model, "original");
      m.emissive.set("#ffffff");
      m.emissiveIntensity = 1.5;
      m.color.set("#000000");
    } else {
      const t = this.id !== "v1" ? TILE[m.name] : ["ground", "slate", "magma"].includes(m.name) ? m.name : null;
      if (t) {
        m.map = this.tile(t, true);
        const n = this.tile(t + "_n", false);
        if (n) m.normalMap = n;
      }
      if (t === "magma") { m.emissiveMap = m.map; m.emissive.set("#ffffff"); m.emissiveIntensity = 0.95; m.color.set("#000000"); }
      else if (m.name === "crystal") { m.emissive.set("#1a90b0"); m.emissiveIntensity = 0.55; m.emissiveMap = m.map; }
      else if (m.name === "heat") m.emissiveIntensity = 0.25;
      else if (m.name !== "lava") m.emissiveIntensity *= 2.2; // the page adds bloom
    }
    m.needsUpdate = true;
  }
  skin(root, model, skin) {
    const flat = versions[this.id].manifest.skins?.[skin];
    root.traverse((o) => {
      if (!o.isMesh) return;
      const m = o.material;
      if (m.name === model) m.map = this.paintedMap(model, skin);
      else if (m.name === model + "_glow") m.emissiveMap = this.paintedMap(model, skin);
      else if (flat?.[m.name]) {
        const s = flat[m.name];
        m.color.set(s.color);
        m.metalness = s.metallic;
        m.roughness = s.roughness;
        m.emissive.set(s.emission || "#000000");
        m.emissiveIntensity = s.strength * 2.2;
      }
    });
  }
}
class Actor {
  constructor(library, name, gltf, skin = "original") {
    this.root = clone(gltf.scene);
    this.root.traverse((o) => { if (o.isMesh) o.material = o.material.clone(); });
    this.mixer = new THREE.AnimationMixer(this.root);
    this.clips = Object.fromEntries(gltf.animations.map((a) => [a.name, a]));
    if (skin !== "original") library.skin(this.root, name, skin);
  }
  play(name, loop, fade = 0.15) {
    const next = this.mixer.clipAction(this.clips[name]);
    next.reset().setLoop(loop ? THREE.LoopRepeat : THREE.LoopOnce, Infinity);
    next.clampWhenFinished = true;
    if (this.now && this.now !== next) { this.now.fadeOut(fade); next.fadeIn(fade); }
    this.now = next.play();
    return this;
  }
  tier(n) {
    this.root.traverse((o) => { const k = /_tier(\d)/.exec(o.name); if (k) o.visible = +k[1] <= n; });
    return this;
  }
}

// --- arena scene: everything stands on the real map positions ---
const H = 1.1;
async function arena(library) {
  const group = new THREE.Group(), actors = [], movers = [];
  const add = async (name, x, z, { y = 0, yaw = 0, anim = "idle", tier = 1, skin, at = 0 } = {}) => {
    const a = new Actor(library, name, await library.load(name), skin);
    a.root.position.set(x, y, z);
    a.root.rotation.y = yaw;
    a.tier(tier);
    if (a.clips[anim]) { a.play(anim, true); a.mixer.update(at); }
    actors.push(a);
    group.add(a.root);
    return a;
  };
  await add("caldera_map", 0, 0);
  await add("item_shop", 0, 3.44);
  const base = { y: H };
  await add("crystal_mine", -27, -12, { ...base, tier: 3, anim: "income" });
  await add("crystal_mine", -24, -14, { ...base, tier: 1, anim: "income", at: 1 });
  await add("heal_tower", -24, -11, { ...base, tier: 2 });
  await add("research_center", -20.5, -13, { ...base, tier: 3, anim: "working" });
  await add("tower", -26, -8.6, { ...base, tier: 4, at: 1 });
  await add("tower", -20, -9.6, { ...base, tier: 2 });
  await add("runner_shield", -22.2, -11.6, { ...base, yaw: -2, anim: "build" });
  await add("runner_orbit", -22.6, -8.4, { ...base, yaw: 0.4 });
  await add("runner_spire", 14, 6.5, { ...base, yaw: -1, skin: "crimson" });
  await add("runner_arc", 9, -4, { yaw: -0.8 });
  await add("hunter_archon", -13, 1, { yaw: -1.4, skin: "crimson", anim: "walk" });
  for (const [name, anim, lag, skin] of [["runner_core", "move", 0], ["hunter_guardian", "sprint", 0.62]]) movers.push([await add(name, 0, 0, { anim, skin }), lag]);
  const move = (time) => {
    for (const [a, lag] of movers) {
      const w = time * 0.55 - lag, x = Math.cos(w) * 5.4, z = 1.3 + Math.sin(w) * 6;
      a.root.position.set(x, 0, z);
      a.root.rotation.y = Math.atan2(-Math.sin(w) * 5.4, Math.cos(w) * 6);
    }
  };
  move(0);
  return { root: group, actors, tick: move };
}

// --- one half of the comparison: own canvas, own scene ---
class Pane {
  constructor(id) {
    this.id = id;
    this.box = $("#pane-" + id);
    this.library = new Library(id);
    this.shown = null;
    const r = this.renderer = new THREE.WebGLRenderer({ antialias: false, powerPreference: "high-performance" });
    r.toneMapping = THREE.NeutralToneMapping;
    r.shadowMap.enabled = true;
    r.shadowMap.type = THREE.PCFSoftShadowMap;
    r.domElement.setAttribute("aria-label", "3D-Ansicht, Version " + id[1]);
    this.box.prepend(r.domElement);
    const s = this.scene = new THREE.Scene();
    s.background = new THREE.Color("#101927");
    s.environment = new THREE.PMREMGenerator(r).fromScene(new RoomEnvironment(), 0.04).texture;
    s.environmentIntensity = 0.5;
    this.sun = new THREE.DirectionalLight("#ffe9cc", 2.6);
    this.sun.castShadow = true;
    this.sun.shadow.mapSize.set(2048, 2048);
    this.rim = new THREE.DirectionalLight("#7fb4ff", 1.8);
    s.add(this.sun, this.sun.target, this.rim, this.rim.target);
    this.floor = new THREE.Mesh(new THREE.CircleGeometry(1, 96), new THREE.MeshStandardMaterial({ color: "#1a2536", roughness: 0.95 }));
    this.floor.rotation.x = -Math.PI / 2;
    this.floor.receiveShadow = true;
    s.add(this.floor);
    this.camera = new THREE.PerspectiveCamera(32, 1, 0.1, 400);
    const o = this.orbit = new OrbitControls(this.camera, r.domElement);
    o.enableDamping = true;
    o.maxPolarAngle = 1.62;
    o.autoRotateSpeed = 1.4;
    o.addEventListener("start", () => { lead = this; });
    this.composer = new EffectComposer(r, new THREE.WebGLRenderTarget(4, 4, { type: THREE.HalfFloatType, samples: 4 }));
    this.composer.addPass(new RenderPass(s, this.camera));
    this.composer.addPass(new UnrealBloomPass(new THREE.Vector2(4, 4), 0.32, 0.5, 0.95));
    this.composer.addPass(new OutputPass());
    new ResizeObserver(() => this.resize()).observe(this.box);
    this.resize();
  }
  get visible() { return !this.box.hidden; }
  resize() {
    const w = this.box.clientWidth, h = this.box.clientHeight;
    if (!w || !h) return;
    const ratio = Math.min(devicePixelRatio, 2);
    this.renderer.setPixelRatio(ratio);
    this.renderer.setSize(w, h, false);
    this.composer.setPixelRatio(ratio);
    this.composer.setSize(w, h);
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    if (this.shown) this.composer.render();
  }
  async get(name) {
    if (name === "arena") return this.arena ??= arena(this.library);
    const a = new Actor(this.library, name, await this.library.load(name));
    return { root: a.root, actors: [a] };
  }
  put(next, name) {
    if (this.shown) this.scene.remove(this.shown.root);
    this.shown = next;
    this.name = name;
    this.scene.add(next.root);
  }
  lights(c, r) {
    const { sun, rim } = this;
    sun.position.set(c[0] - r * 0.9, c[1] + r * 1.7, c[2] + r * 1.3);
    sun.target.position.set(...c);
    rim.position.set(c[0] + r, c[1] + r * 0.8, c[2] - r * 1.4);
    rim.target.position.set(...c);
    const s = sun.shadow.camera;
    s.left = s.bottom = -r; s.right = s.top = r;
    s.near = 0.1; s.far = r * 5;
    s.updateProjectionMatrix();
  }
}
let lead = null; // the half whose camera was moved last; the other one follows

// --- page ---
const state = { name: "", skin: "original", tier: 1, anim: "", mode: "both", spin: !matchMedia("(prefers-reduced-motion: reduce)").matches, wire: false, speed: 1 };
const panes = { [OLD]: new Pane(OLD), [NEW]: new Pane(NEW) };
const active = () => Object.values(panes).filter((p) => p.visible);
const loaded = () => active().filter((p) => p.shown && p.name === state.name);
let clock = 0, last = 0, ticket = 0, once = null, hold = 0;
lead = panes[NEW];

function aim(target, dist, yaw, pitch) {
  for (const { orbit, camera } of Object.values(panes)) {
    orbit.target.set(...target);
    camera.position.set(target[0] + Math.sin(yaw) * Math.cos(pitch) * dist, target[1] + Math.sin(pitch) * dist, target[2] + Math.cos(yaw) * Math.cos(pitch) * dist);
    orbit.update();
  }
}
const VIEWS = { Jagd: [[0, 0.5, 1.6], 25, 0.25, 0.75], Basis: [[-23.5, 1.4, -10.6], 17, 0.2, 0.7], "Ganze Karte": [[0, 0, 1], 82, 0, 0.95] };
// narrow halves need more distance for the same width
const fit = () => Math.max(1, 1 / Math.min(...active().map((p) => p.camera.aspect)));

// the larger of both versions, so that the camera shows either one whole
const size = (name) => info[name].size.map((x, i) => Math.max(x, versions[OLD].info[name]?.size[i] ?? 0));

function frameModel(name) {
  const big = name === "arena";
  for (const p of Object.values(panes)) {
    p.floor.visible = !big;
    p.orbit.maxDistance = big ? 130 : 40;
    p.orbit.minDistance = big ? 4 : 0.8;
    p.sun.shadow.normalBias = big ? 0.06 : 0.02;
    if (big) { p.lights([0, 0, 0], 44); continue; }
    const [w, d, h] = size(name), r = Math.max(w * 0.62, h * 0.62, d * 0.55);
    p.floor.position.y = info[name].file.startsWith("terrain") ? -0.36 : 0;
    p.floor.scale.setScalar(Math.max(r * 3, 3));
    p.lights([0, h * 0.47, 0], r * 1.9);
  }
  if (big) { const v = VIEWS.Jagd; return aim(v[0], v[1] * fit(), v[2], v[3]); }
  const [w, d, h] = size(name);
  const wide = Math.max(Math.hypot(w, d) * 0.46, 0.1), tall = h * 0.6;
  const ratio = Math.min(...active().map((p) => p.camera.aspect));
  const y = name.startsWith("runner") ? 1.05 : h * 0.47;
  aim([0, y, 0], Math.max(tall, wide / ratio) * 3.7 + d * 0.3, 0.55, h < 0.6 ? 0.7 : 0.3);
}

function buttons(box, entries, active, pick) {
  const row = $(box + " .row");
  $(box).hidden = !entries.length;
  row.replaceChildren(...entries.map(([key, label]) => {
    const b = document.createElement("button");
    b.type = "button";
    b.textContent = label;
    b.setAttribute("aria-pressed", String(active(key)));
    b.onclick = () => { pick(key); panel(); };
    return b;
  }));
}
function panel() {
  const m = info[state.name], anims = m?.animations ?? [];
  buttons("#compare", [["both", "Nebeneinander"], [OLD, "Nur Version " + OLD[1]], [NEW, "Nur Version " + NEW[1]]], (k) => k === state.mode, (k) => { state.mode = k; show(state.name, true); });
  buttons("#anims", anims.map((a) => [a.name, ANIM[a.name] ?? a.name]), (k) => k === state.anim, play);
  const tiers = m ? Object.keys(m.triangles) : [];
  buttons("#tiers", tiers.length > 1 ? tiers.map((t) => [+t, t]) : [], (k) => k === state.tier, (t) => { state.tier = t; for (const p of loaded()) p.shown.actors[0].tier(t); tags(); });
  buttons("#skins", anims.length ? [["original", "Original"], ["crimson", "Crimson Obsidian"]] : [], (k) => k === state.skin, (s) => { state.skin = s; for (const p of loaded()) p.library.skin(p.shown.root, state.name, s); look(); });
  buttons("#view", [
    ...(state.name === "arena" ? Object.keys(VIEWS).map((v) => [v, v]) : []),
    ["spin", "Drehen"], ["slow", "Zeitlupe"], ["wire", "Drahtgitter"],
  ], (k) => ({ spin: state.spin, slow: state.speed < 1, wire: state.wire })[k] ?? false, (k) => {
    if (k === "spin") state.spin = !state.spin;
    else if (k === "slow") state.speed = state.speed < 1 ? 1 : 0.25;
    else if (k === "wire") { state.wire = !state.wire; wire(); } else aim(VIEWS[k][0], VIEWS[k][1] * fit(), VIEWS[k][2], VIEWS[k][3]);
  });
  tags();
}
function tags() {
  for (const p of Object.values(panes)) {
    const m = p.library.info[state.name];
    p.box.querySelector("small").textContent = m ? Object.entries(m.triangles).filter(([t]) => +t <= state.tier).reduce((s, [, n]) => s + n, 0).toLocaleString("de-DE") + " Dreiecke" : "";
  }
}
function wire() { for (const p of loaded()) p.shown.root.traverse((o) => { if (o.isMesh) o.material.wireframe = state.wire; }); }
function play(name) {
  state.anim = name;
  const a = info[state.name].animations.find((x) => x.name === name);
  for (const p of loaded()) p.shown.actors[0].play(name, a.loop);
  once = a.loop ? null : a;
  hold = 0;
}
function look() {
  const n = state.name, crimson = state.skin === "crimson" && info[n]?.animations.length > 0;
  document.body.classList.toggle("crimson", crimson);
  const key = crimson && /^(hunter|runner)/.test(n) ? n.split("_")[0] + "_crimson" : TEXT[n][2] ?? n;
  $("#concept").hidden = !concept[key];
  if (concept[key]) { $("#concept img").src = concept[key]; $("#concept img").alt = "Konzeptbild: " + TEXT[n][0]; }
  layout();
}
function layout() {
  for (const [id, p] of Object.entries(panes)) p.box.hidden = state.mode !== "both" && state.mode !== id;
  $("#stage").classList.toggle("one", state.mode !== "both");
  $("#stage").classList.toggle("bare", $("#concept").hidden);
  for (const p of active()) p.resize();
}
async function show(name, keep = false) {
  const mine = ++ticket;
  $("#busy").textContent = "Lädt …";
  for (const b of document.querySelectorAll("[data-model]")) b.setAttribute("aria-pressed", String(b.dataset.model === name));
  const wanted = Object.values(panes).filter((p) => state.mode === "both" || state.mode === p.id);
  let next;
  try {
    next = await Promise.all(wanted.map((p) => (keep && p.name === name && p.shown) || p.get(name)));
  } catch (e) {
    if (mine === ticket) $("#busy").textContent = "Dieses Modell konnte nicht geladen werden: " + e.message;
    return;
  }
  if (mine !== ticket) return;
  state.name = name;
  if (!keep) state.tier = 1;
  once = null;
  wanted.forEach((p, i) => p.put(next[i], name));
  $("#title h2").textContent = TEXT[name][0];
  $("#title p").textContent = TEXT[name][1];
  $("#busy").textContent = "";
  look();
  if (name === "arena") state.anim = "";
  else for (const p of loaded()) {
    p.shown.actors[0].tier(state.tier);
    if (info[name].animations.length && state.skin !== "original") p.library.skin(p.shown.root, name, state.skin);
  }
  if (info[name]?.animations.length) play(keep && state.anim ? state.anim : "idle");
  wire();
  frameModel(name);
  panel();
}
function frame(ms) {
  requestAnimationFrame(frame);
  const dt = Math.min(0.05, (ms - last) / 1000 || 0) * state.speed;
  last = ms;
  const now = loaded();
  if (!now.length || document.hidden) return;
  clock += dt;
  for (const p of now) {
    for (const a of p.shown.actors) a.mixer.update(dt);
    p.shown.tick?.(clock);
  }
  // one-shot animations hold their last pose for a moment, then return to idle
  if (once && now[0].shown.actors[0].now.paused && (hold += dt) > 0.7) { play("idle"); panel(); }
  if (!now.includes(lead)) lead = now[0];
  lead.orbit.autoRotate = state.spin && state.name !== "arena";
  lead.orbit.update();
  for (const p of now) {
    if (p !== lead) {
      p.camera.position.copy(lead.camera.position);
      p.orbit.target.copy(lead.orbit.target);
      p.camera.lookAt(p.orbit.target);
    }
    p.composer.render();
  }
}
requestAnimationFrame(frame);

for (const [title, models] of GROUPS) {
  const h = document.createElement("h2"), box = document.createElement("div");
  h.textContent = title;
  box.className = "items";
  for (const name of Object.keys(models)) {
    const b = document.createElement("button"), s = document.createElement("span");
    b.type = "button";
    b.dataset.model = name;
    if (name === "arena") b.className = "wide";
    if (thumbs[name]) { const i = document.createElement("img"); i.src = thumbs[name]; i.alt = ""; b.append(i); }
    s.textContent = models[name][0];
    b.append(s);
    b.onclick = () => show(name);
    box.append(b);
  }
  $("#list").append(h, box);
}
// used by thumbs.mjs and the page check
window.board = { NEW, show, state, panel, play, names: Object.keys(TEXT), VIEWS, aim, panes };
show("hunter_guardian");
