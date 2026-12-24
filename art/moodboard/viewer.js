import * as THREE from "three";
import { OrbitControls } from "three/addons/controls/OrbitControls.js";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { EffectComposer } from "three/addons/postprocessing/EffectComposer.js";
import { OutputPass } from "three/addons/postprocessing/OutputPass.js";
import { RenderPass } from "three/addons/postprocessing/RenderPass.js";
import { UnrealBloomPass } from "three/addons/postprocessing/UnrealBloomPass.js";
import { clone } from "three/addons/utils/SkeletonUtils.js";

const { manifest, concept, thumbs, textures } = JSON.parse(document.getElementById("data").textContent);
const info = Object.fromEntries(manifest.models.map((m) => [m.name, m]));
const $ = (s) => document.querySelector(s);

// --- texts ---
const GROUPS = [
  ["Arena", { arena: ["Arena", "Eure Karte mit Shop, einer Basis und einer Verfolgungsjagd um die Lavanadel", "t_map"] }],
  ["Hunter", {
    hunter_guardian: ["Guardian", "V1: S-Hörner, Schultersicheln und Schweif"], hunter_specter: ["Specter", "V2: schlank, Energieflossen und Keramiktuch"],
    hunter_archon: ["Archon", "V3: schwere Schultern und schwebende Krone"], hunter_phaseblade: ["Phaseblade", "V4: große Schulterflügel und gebogene Klingen"],
    hunter_conduit: ["Conduit", "V5: Energiering hinter dem Kopf"] }],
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

// --- renderer ---
const stage = $("#stage");
const renderer = new THREE.WebGLRenderer({ antialias: false, alpha: true, powerPreference: "high-performance" });
renderer.toneMapping = THREE.NeutralToneMapping;
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
stage.prepend(renderer.domElement);
renderer.domElement.setAttribute("aria-label", "3D-Ansicht des gewählten Modells");
const scene = new THREE.Scene();
scene.background = new THREE.Color("#101927");
scene.environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
scene.environmentIntensity = 0.5;
const sun = new THREE.DirectionalLight("#ffe7c8", 2.6);
sun.castShadow = true;
sun.shadow.mapSize.set(2048, 2048);
sun.shadow.normalBias = 0.03;
const rim = new THREE.DirectionalLight("#7fb4ff", 1.6);
scene.add(sun, sun.target, rim, rim.target);
const floor = new THREE.Mesh(new THREE.CircleGeometry(1, 96), new THREE.MeshStandardMaterial({ color: "#1a2536", roughness: 0.95 }));
floor.rotation.x = -Math.PI / 2;
floor.receiveShadow = true;
scene.add(floor);
const camera = new THREE.PerspectiveCamera(32, 1, 0.1, 400);
const orbit = new OrbitControls(camera, renderer.domElement);
orbit.enableDamping = true;
orbit.maxPolarAngle = 1.62;
orbit.autoRotateSpeed = 1.4;
const composer = new EffectComposer(renderer, new THREE.WebGLRenderTarget(4, 4, { type: THREE.HalfFloatType, samples: 4 }));
composer.addPass(new RenderPass(scene, camera));
const bloom = new UnrealBloomPass(new THREE.Vector2(4, 4), 0.32, 0.55, 1.0);
composer.addPass(bloom);
composer.addPass(new OutputPass());

function resize() {
  const w = stage.clientWidth, h = stage.clientHeight;
  if (!w || !h) return;
  const ratio = Math.min(devicePixelRatio, 2);
  renderer.setPixelRatio(ratio);
  renderer.setSize(w, h, false);
  composer.setPixelRatio(ratio);
  composer.setSize(w, h);
  camera.aspect = w / h;
  camera.updateProjectionMatrix();
}
new ResizeObserver(() => { resize(); frame(); }).observe(stage);

// --- models ---
const maps = {};
function image(name, colour) {
  if (!maps[name]) {
    const t = maps[name] = new THREE.TextureLoader().load(textures[name]);
    t.wrapS = t.wrapT = THREE.RepeatWrapping;
    t.flipY = false;
    t.anisotropy = 8;
    if (colour) t.colorSpace = THREE.SRGBColorSpace;
  }
  return maps[name];
}
const GLOW = 2.2; // the page adds bloom, so glowing parts are brighter than in the files
function paint(root, skin) {
  root.traverse((o) => {
    if (!o.isMesh) return;
    const m = o.material, s = manifest.skins[skin][m.name];
    if (!s) return;
    m.color.set(s.color);
    m.metalness = s.metallic;
    m.roughness = s.roughness;
    m.emissive.set(s.emission || "#000000");
    m.emissiveIntensity = s.strength * GLOW;
  });
}
const cache = {};
function load(name) {
  return cache[name] ??= (async () => {
    const raw = Uint8Array.from(atob(document.getElementById("glb-" + name).textContent), (c) => c.charCodeAt(0));
    const bin = await new Response(new Blob([raw]).stream().pipeThrough(new DecompressionStream("gzip"))).arrayBuffer();
    const gltf = await new GLTFLoader().parseAsync(bin, "");
    gltf.scene.traverse((o) => {
      if (!o.isMesh) return;
      o.castShadow = o.receiveShadow = true;
      o.frustumCulled = false;
      const m = o.material;
      m.emissiveIntensity *= GLOW;
      if (["ground", "slate", "magma"].includes(m.name)) {
        m.map = image(m.name, true);
        if (m.name === "magma") { m.emissiveMap = m.map; m.emissive.set("#ffffff"); m.emissiveIntensity = 0.9; m.color.set("#000000"); } else m.normalMap = image(m.name + "_n");
        m.needsUpdate = true;
      }
    });
    return gltf;
  })();
}
class Actor {
  constructor(gltf, skin = "original") {
    this.root = clone(gltf.scene);
    this.root.traverse((o) => { if (o.isMesh) o.material = o.material.clone(); });
    this.mixer = new THREE.AnimationMixer(this.root);
    this.clips = Object.fromEntries(gltf.animations.map((a) => [a.name, a]));
    if (skin !== "original") paint(this.root, skin);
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
async function arena() {
  const group = new THREE.Group(), actors = [], movers = [];
  const add = async (name, x, z, { y = 0, yaw = 0, anim = "idle", tier = 1, skin, at = 0 } = {}) => {
    const g = await load(name);
    const a = new Actor(g, skin);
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

// --- page ---
const state = { name: "", skin: "original", tier: 1, anim: "", spin: !matchMedia("(prefers-reduced-motion: reduce)").matches, wire: false, speed: 1 };
let shown = null, clock = 0, last = 0, ticket = 0;

function aim(target, dist, yaw, pitch) {
  orbit.target.set(...target);
  camera.position.set(target[0] + Math.sin(yaw) * Math.cos(pitch) * dist, target[1] + Math.sin(pitch) * dist, target[2] + Math.cos(yaw) * Math.cos(pitch) * dist);
  orbit.update();
}
const VIEWS = { Jagd: [[0, 0.5, 1.6], 24, 0.25, 0.8], Basis: [[-23.5, 1.4, -10.6], 21, 0.2, 0.75], "Ganze Karte": [[0, 0, 1], 82, 0, 0.95] };

function frameModel(name) {
  const big = name === "arena";
  floor.visible = !big;
  scene.fog = null;
  orbit.maxDistance = big ? 110 : 40;
  orbit.minDistance = big ? 6 : 1;
  sun.shadow.normalBias = big ? 0.06 : 0.03;
  // narrow stages need more distance for the same width
  const fit = Math.max(1, 1.05 / Math.min(camera.aspect, 1.05));
  if (big) {
    const v = VIEWS.Jagd;
    aim(v[0], v[1] * fit, v[2], v[3]);
    lights([0, 0, 0], 44);
    return;
  }
  const [w, d, h] = info[name].size, r = Math.max(w * 0.62, h * 0.62, d * 0.55);
  const y = name.startsWith("runner") ? 0.78 : h * 0.47;
  const flat = h < 0.6;
  aim([0, y, 0], r * 4.5 * fit, 0.55, flat ? 0.7 : 0.3);
  floor.position.y = info[name].file.startsWith("terrain") ? -0.36 : 0;
  floor.scale.setScalar(Math.max(r * 3, 3));
  lights([0, y, 0], r * 2);
}
function lights(c, r) {
  sun.position.set(c[0] - r * 0.9, c[1] + r * 1.9, c[2] + r * 1.1);
  sun.target.position.set(...c);
  rim.position.set(c[0] + r, c[1] + r * 0.8, c[2] - r * 1.4);
  rim.target.position.set(...c);
  const s = sun.shadow.camera;
  s.left = s.bottom = -r; s.right = s.top = r;
  s.near = 0.1; s.far = r * 5;
  s.updateProjectionMatrix();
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
  buttons("#anims", anims.map((a) => [a.name, ANIM[a.name] ?? a.name]), (k) => k === state.anim, play);
  const tiers = m ? Object.keys(m.triangles) : [];
  buttons("#tiers", tiers.length > 1 ? tiers.map((t) => [+t, t]) : [], (k) => k === state.tier, (t) => { state.tier = t; shown.actors[0].tier(t); facts(); });
  const skinned = anims.length > 0;
  buttons("#skins", skinned ? [["original", "Original"], ["crimson", "Crimson Obsidian"]] : [], (k) => k === state.skin, (s) => { state.skin = s; paint(shown.root, s); look(); });
  buttons("#view", [
    ...(state.name === "arena" ? Object.keys(VIEWS).map((v) => [v, v]) : []),
    ["spin", "Drehen"], ["slow", "Zeitlupe"], ["wire", "Drahtgitter"],
  ], (k) => ({ spin: state.spin, slow: state.speed < 1, wire: state.wire })[k] ?? false, (k) => {
    if (k === "spin") state.spin = !state.spin;
    else if (k === "slow") state.speed = state.speed < 1 ? 1 : 0.25;
    else if (k === "wire") { state.wire = !state.wire; wire(); } else aim(VIEWS[k][0], VIEWS[k][1] * Math.max(1, 1.05 / Math.min(camera.aspect, 1.05)), VIEWS[k][2], VIEWS[k][3]);
  });
  facts();
}
function facts() {
  const m = info[state.name];
  const rows = m ? [["Dreiecke", Object.entries(m.triangles).filter(([t]) => +t <= state.tier).reduce((s, [, n]) => s + n, 0).toLocaleString("de-DE")],
    ["Höhe", m.size[2].toLocaleString("de-DE") + " Felder"], ...(m.bones ? [["Knochen", m.bones]] : [])] : [];
  $("#facts").replaceChildren(...rows.map(([k, v]) => { const d = document.createElement("div"), a = document.createElement("dt"), b = document.createElement("dd"); a.textContent = k; b.textContent = v; d.append(a, b); return d; }));
}
function wire() { shown.root.traverse((o) => { if (o.isMesh) o.material.wireframe = state.wire; }); }
function play(name) {
  state.anim = name;
  const a = info[state.name].animations.find((x) => x.name === name);
  shown.actors[0].play(name, a.loop);
  shown.once = a.loop ? null : a;
}
function look() {
  const crimson = state.skin === "crimson" && info[state.name]?.animations.length > 0;
  document.body.classList.toggle("crimson", crimson);
  const n = state.name;
  const key = crimson && /^(hunter|runner)/.test(n) ? n.split("_")[0] + "_crimson" : TEXT[n][2] ?? n;
  $("#concept").hidden = !concept[key];
  if (concept[key]) { $("#concept img").src = concept[key]; $("#concept img").alt = "Konzeptbild: " + TEXT[n][0]; }
}
async function show(name, anim) {
  const mine = ++ticket;
  $("#busy").textContent = "Lädt …";
  for (const b of document.querySelectorAll("[data-model]")) b.setAttribute("aria-pressed", String(b.dataset.model === name));
  let next;
  try {
    if (name === "arena") next = await (cache.arena ??= arena());
    else { const a = new Actor(await load(name), "original"); next = { root: a.root, actors: [a] }; }
  } catch (e) {
    if (mine === ticket) $("#busy").textContent = "Dieses Modell konnte nicht geladen werden: " + e.message;
    return;
  }
  if (mine !== ticket) return;
  if (shown) scene.remove(shown.root);
  shown = next;
  state.name = name;
  state.tier = 1;
  scene.add(shown.root);
  $("#title h2").textContent = TEXT[name][0];
  $("#title p").textContent = TEXT[name][1];
  $("#busy").textContent = "";
  if (name !== "arena") {
    shown.actors[0].tier(1);
    if (info[name].animations.length) { if (state.skin !== "original") paint(shown.root, state.skin); play(anim ?? "idle"); }
  }
  if (name === "arena") state.anim = "";
  wire();
  frameModel(name);
  look();
  panel();
}
function frame() {
  if (!shown) return;
  composer.render();
}
renderer.setAnimationLoop((ms) => {
  const dt = Math.min(0.05, (ms - last) / 1000 || 0) * state.speed;
  last = ms;
  if (!shown || document.hidden) return;
  clock += dt;
  for (const a of shown.actors) a.mixer.update(dt);
  shown.tick?.(clock);
  // one-shot animations hold their last pose for a moment, then return to idle
  const once = shown.once;
  if (once && shown.actors[0].now.paused) {
    shown.hold = (shown.hold ?? 0) + dt;
    if (shown.hold > 0.7) { shown.hold = 0; play("idle"); panel(); }
  }
  orbit.autoRotate = state.spin && state.name !== "arena";
  orbit.update();
  frame();
});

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
window.board = { show, state, names: Object.keys(TEXT), pick: (o) => { Object.assign(state, o); }, get shown() { return shown; }, VIEWS, aim };
resize();
show("arena");
