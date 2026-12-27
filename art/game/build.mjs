// Makes the models the game loads (../../assets/models) from the detailed ones (../models).
//   node build.mjs                 everything
//   node build.mjs tower wall      only these
//
// Units and structures: fewer triangles, without what is hidden inside; then bake.py transfers the look of the detailed model
// onto the new shape. One surface per upgrade level = one draw call. The images are separate files:
// <name>_color, _normal, _surface (red = self-lit, green = roughness, blue = metal).
// Needs the Blender Python module (../README.md); PYTHON=path/to/venv/bin/python if it is not "python3".
// Map: tint and shading go into the vertex colour (square root, for precision in dark tones),
// surfaces are grouped by tileable image and cut into chunks, so the camera can skip the rest.
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { execFile } from "node:child_process";
import { promisify } from "node:util";
import { fileURLToPath } from "node:url";
import { Document, NodeIO } from "@gltf-transform/core";
import { ALL_EXTENSIONS } from "@gltf-transform/extensions";
import { dedup, prune, resample } from "@gltf-transform/functions";
import { MeshoptSimplifier } from "meshoptimizer";
import sharp from "sharp";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const MODELS = path.join(HERE, "../models"), OUT = path.join(HERE, "../../assets/models");
// Which iteration of the detailed models the game shows.
const VERSION = { runner: "v2", other: "v3" };
const TEXTURES = "../blender/textures_v3"; // tileable images of the map, same iteration as the map
// triangles of the first level; the additions of later levels keep the same share
const BUDGET = { hunter: 10000, runner: 6500, wall: 1600, crystal_extractor: 3200, collector_drone: 1800, item_shop: 7000, building: 5500, caldera_map: 66000, winter_map: 110000, oasis_map: 110000 };
// image edge in px: at the closest zoom a Hunter is about 200 px tall
const IMAGE = 512;
// The colours the game ships, so the two sides are easy to tell apart. Both are there for every model.
const SKIN = { hunter: "crimson" };
const GOLD = [1.2, 1.34, 1.55]; // exponent per colour channel for the gold of the buildings
// map material -> [surface, tint]; the tint comes from the material itself
const SURFACE = { ground: "ground", slate: "slate", magma: "magma", lava: "magma", crystal: "vein", basalt: "rock", basalt_light: "rock", basalt_dark: "rock", rim: "rock", rail: "rock", tread: "rock", ember: "rock", ice_crystal: "vein" };
const surfaceOf = (material) => SURFACE[material] ?? (/^(winter|oasis)_/.test(material) ? material : "rock"); // the other materials of these maps are tints of the rock image
// plain rock faces the camera with its shaded sides: lifted, or it would be nearly black in the game light
const LIFT = { basalt_dark: 3.6, basalt: 2.2, ember: 3.4, basalt_light: 1.5, rim: 1.5, rail: 1.5, tread: 1.5, frost: 1.7, frost_dark: 1.9, sandstone: 1.6, sandstone_dark: 1.8 };
const PLAIN = /^(basalt|frost(_dark)?$|sandstone)/; // rock that may lose triangles; everything else on the rock image keeps its shape
// images of the maps: file in textures_v3 -> edge in px
const MAP_IMAGES = { ground: 1024, ground_n: 512, slate: 1024, slate_n: 512, rock: 1024, rock_n: 512, magma: 512, vein: 512, winter_ground: 1024, winter_ground_n: 512, winter_slate: 1024, winter_slate_n: 512, winter_ice: 1024,
  oasis_ground: 1024, oasis_ground_n: 512, oasis_slate: 1024, oasis_slate_n: 512, oasis_water: 1024 };

const ATTRIBUTES = [["POSITION", "VEC3", 3], ["NORMAL", "VEC3", 3], ["TEXCOORD_0", "VEC2", 2], ["COLOR_0", "VEC4", 4], ["JOINTS_0", "VEC4", 4], ["WEIGHTS_0", "VEC4", 4]];

const kind = (name) => (name.startsWith("hunter") ? "hunter" : name.startsWith("runner") ? "runner" : ["wall", "item_shop", "crystal_extractor", "collector_drone"].includes(name) ? name : "building");
const source = (name) => path.join(MODELS, VERSION[kind(name)] ?? VERSION.other);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
await MeshoptSimplifier.ready;

/** Reads primitives into one vertex list; `colour(prim, i)` gives the RGBA vertex colour (map only). */
function gather(prims, colour) {
  const count = prims.reduce((s, p) => s + p.getAttribute("POSITION").getCount(), 0);
  const out = { index: [], count, POSITION: new Float32Array(count * 3), NORMAL: new Float32Array(count * 3), TEXCOORD_0: new Float32Array(count * 2) };
  if (colour) out.COLOR_0 = new Uint8Array(count * 4);
  if (prims[0].getAttribute("JOINTS_0")) { out.JOINTS_0 = new Uint16Array(count * 4); out.WEIGHTS_0 = new Float32Array(count * 4); }
  let at = 0;
  for (const p of prims) {
    const n = p.getAttribute("POSITION").getCount(), v = [];
    for (const [key, , size] of ATTRIBUTES) {
      if (!out[key] || key === "COLOR_0") continue;
      const a = p.getAttribute(key);
      for (let i = 0; i < n; i++) out[key].set(a.getElement(i, v).slice(0, size), (at + i) * size);
    }
    if (colour) for (let i = 0; i < n; i++) out.COLOR_0.set(colour(p, i), (at + i) * 4);
    for (const i of p.getIndices().getArray()) out.index.push(i + at);
    at += n;
  }
  return out;
}

/** Fewer triangles. Points only move onto existing points, so bones and shading stay valid.
 *  `keepLayout`: also keep the place in the image and the colour (the map; everything else is baked anew). */
function simplify(mesh, target, keepLayout = false) {
  const uv = keepLayout ? 0.6 : 0, tint = mesh.COLOR_0 ? 0.8 : 0, n = 8, attributes = new Float32Array(mesh.count * n);
  for (let i = 0; i < mesh.count; i++) {
    attributes.set(mesh.NORMAL.subarray(i * 3, i * 3 + 3), i * n);
    attributes.set(mesh.TEXCOORD_0.subarray(i * 2, i * 2 + 2), i * n + 3);
    if (tint) for (let k = 0; k < 3; k++) attributes[i * n + 5 + k] = mesh.COLOR_0[i * 4 + k] / 255;
  }
  [mesh.index] = MeshoptSimplifier.simplifyWithAttributes(new Uint32Array(mesh.index), mesh.POSITION, 3, attributes, n, [0.35, 0.35, 0.35, uv, uv, tint, tint, tint], null, Math.min(target * 3, mesh.index.length), 1, ["Permissive", "Prune"]);
  // without the triangles that lost their area
  const place = (i) => Array.from(mesh.POSITION.subarray(i * 3, i * 3 + 3), (v) => v.toFixed(5)).join();
  const index = [];
  for (let i = 0; i < mesh.index.length; i += 3) {
    const t = mesh.index.subarray(i, i + 3);
    if (new Set([...t].map(place)).size === 3) index.push(...t);
  }
  mesh.index = index;
  return mesh;
}

function primitive(doc, buffer, material, mesh) {
  const used = compact(mesh), points = used.POSITION.length / 3;
  const prim = doc.createPrimitive().setMaterial(material);
  prim.setIndices(doc.createAccessor().setBuffer(buffer).setType("SCALAR").setArray(points > 65535 ? new Uint32Array(used.index) : new Uint16Array(used.index)));
  for (const [key, type] of ATTRIBUTES)
    if (used[key]) prim.setAttribute(key, doc.createAccessor().setBuffer(buffer).setType(type).setNormalized(key === "COLOR_0").setArray(used[key]));
  return prim;
}

/** Runs one of the Python steps in a folder of its own. */
async function python(step, use) {
  const work = fs.mkdtempSync(path.join(os.tmpdir(), "model-"));
  const run = (...args) => promisify(execFile)(process.env.PYTHON ?? "python3", [path.join(HERE, step), ...args], { maxBuffer: 1 << 26, env: { ...process.env, PYTHONDONTWRITEBYTECODE: "1" } });
  try { return await use(work, run); } finally { fs.rmSync(work, { recursive: true }); }
}

/** Drops the triangles hidden inside the model. `cover`: more shapes that can hide them. */
const withoutHidden = (mesh, ground, cover = []) => python("hidden.py", async (work, run) => {
  const input = path.join(work, "in.json"), output = path.join(work, "out.json");
  const position = [...mesh.POSITION], index = [...mesh.index], bone = Array.from({ length: mesh.count }, (_, i) => mesh.JOINTS_0?.[i * 4] ?? 0);
  for (const c of cover) {
    for (const i of c.index) index.push(i + bone.length);
    for (const v of c.POSITION) position.push(v);
    for (let i = 0; i < c.count; i++) bone.push(0);
  }
  fs.writeFileSync(input, JSON.stringify({ position, index, bone, test: mesh.index.length / 3 }));
  await run(input, output, ...(ground ? ["ground"] : []));
  const visible = JSON.parse(fs.readFileSync(output, "utf8"));
  mesh.index = mesh.index.filter((_, i) => visible[Math.floor(i / 3)]);
  return mesh;
});

/** Lava cracks are thin strips just above the stones: as a picture on the stones they are enough. */
function withoutCracks(prims) {
  const mesh = gather(prims), place = (i) => mesh.POSITION.subarray(i * 3, i * 3 + 3).join(), parent = new Map(), edges = new Map();
  const root = (k) => { while (parent.get(k) !== k) k = parent.get(k); return k; };
  const name = Array.from({ length: mesh.count }, (_, i) => place(i));
  for (const n of name) parent.set(n, n);
  for (let i = 0; i < mesh.index.length; i += 3) for (const [a, b] of [[0, 1], [1, 2], [2, 0]]) {
    const p = name[mesh.index[i + a]], q = name[mesh.index[i + b]], key = p < q ? p + "/" + q : q + "/" + p;
    edges.set(key, [(edges.get(key)?.[0] ?? 0) + 1, p]);
    parent.set(root(p), root(q));
  }
  const open = new Set(); // only the cracks have loose edges, everything else that glows is a closed body
  for (const [n, p] of edges.values()) if (n === 1) open.add(root(p));
  mesh.index = mesh.index.filter((_, i) => !open.has(root(name[mesh.index[i - (i % 3)]])));
  return mesh;
}

/** One vertex list from several. */
function join(...meshes) {
  const out = { index: [], count: 0 };
  for (const [key] of ATTRIBUTES) if (meshes[0][key]) out[key] = new meshes[0][key].constructor(meshes.reduce((s, m) => s + m[key].length, 0));
  const at = {};
  for (const m of meshes) {
    for (const i of m.index) out.index.push(i + out.count);
    for (const [key] of ATTRIBUTES) if (out[key]) { out[key].set(m[key], at[key] ?? 0); at[key] = (at[key] ?? 0) + m[key].length; }
    out.count += m.count;
  }
  return out;
}

/** The game light is brighter than the one the models were painted for: deeper gold, or its upper sides look cream. */
function deepGold(colour, surface) {
  for (let i = 0; i < colour.length; i += 3) {
    const warm = Math.max(0, Math.min(1, (colour[i] - colour[i + 2] - 20) / 40)) * (1 - surface[i] / 255);
    if (!warm) continue;
    const c = [0, 1, 2].map((k) => 255 * (colour[i + k] / 255) ** GOLD[k]);
    for (let k = 0; k < 3; k++) colour[i + k] += (c[k] - colour[i + k]) * warm;
  }
}

/** New image layout and images for the reduced meshes {tier: mesh}. */
const bake = (entry, meshes, size, folder) => python("bake.py", async (work, run) => {
  const skin = SKIN[kind(entry.name)];
  fs.writeFileSync(path.join(work, "low.json"), JSON.stringify(Object.fromEntries(Object.entries(meshes).map(([t, m]) => {
    const c = compact(m);
    return [t, { position: [...c.POSITION], normal: [...c.NORMAL], index: c.index }];
  }))));
  await run(work, path.join(source(entry.name), entry.file), String(size), ...(skin ? [path.join(source(entry.name), entry.skins[skin])] : []));
  fs.mkdirSync(folder, { recursive: true });
  const raw = Object.fromEntries(["color", "normal", "surface"].map((k) => [k, fs.readFileSync(path.join(work, k + ".raw"))]));
  if (kind(entry.name) !== "runner" && !skin) deepGold(raw.color, raw.surface);
  for (const kind of ["color", "normal", "surface"])
    await sharp(raw[kind], { raw: { width: size, height: size, channels: 3 } }).resize(kind === "surface" ? size / 2 : size).webp({ quality: 94, effort: 5 }).toFile(path.join(folder, `${entry.name}_${kind}.webp`));
  const uv = JSON.parse(fs.readFileSync(path.join(work, "uv.json"), "utf8"));
  for (const [t, m] of Object.entries(meshes)) meshes[t] = withLayout(m, uv[t]);
});

/** Only the points that are still used, in order of use. */
function compact(mesh) {
  const seen = new Map(), out = { index: [] };
  for (const i of mesh.index) { if (!seen.has(i)) seen.set(i, seen.size); out.index.push(seen.get(i)); }
  return pick(mesh, [...seen.keys()], out);
}

/** A point is split where its corners lie at different places in the image. */
function withLayout(mesh, uv) {
  const seen = new Map(), from = [], at = [], out = { index: [] };
  mesh.index.forEach((i, corner) => {
    const u = uv[corner * 2], v = uv[corner * 2 + 1], key = `${i}/${u}/${v}`;
    if (!seen.has(key)) { seen.set(key, from.length); from.push(i); at.push(u, v); }
    out.index.push(seen.get(key));
  });
  pick(mesh, from, out).TEXCOORD_0 = new Float32Array(at);
  return out;
}

function pick(mesh, from, out) {
  for (const [key, , size] of ATTRIBUTES) {
    if (!mesh[key]) continue;
    out[key] = new mesh[key].constructor(from.length * size);
    from.forEach((i, to) => out[key].set(mesh[key].subarray(i * size, i * size + size), to * size));
  }
  return out;
}

async function model(entry) {
  const { name } = entry, type = kind(name), folder = path.join(OUT, path.dirname(entry.file));
  const doc = await io.read(path.join(source(name), entry.file)), buffer = doc.getRoot().listBuffers()[0];
  const material = doc.createMaterial("model"), share = BUDGET[type] / entry.triangles["1"], meshes = {}, triangles = {};
  const nodes = doc.getRoot().listNodes().filter((n) => n.getMesh()), tierOf = (n) => n.getMesh().getName().match(/_tier(\d)/)[1];
  for (const node of nodes) {
    const tier = tierOf(node), prims = node.getMesh().listPrimitives(), count = prims.reduce((s, p) => s + p.getIndices().getCount() / 3, 0);
    const building = path.dirname(entry.file) === "buildings", glows = (p) => p.getMaterial().getName().endsWith("_glow");
    const parts = building ? [prims.filter((p) => !glows(p)).map((p) => gather([p])), prims.filter(glows).map((p) => withoutCracks([p]))].flat() : [gather(prims)];
    const all = await withoutHidden(join(...parts), building);
    // small additions are already simple; they keep at least a third
    meshes[tier] = simplify(all, Math.round(count * (tier === "1" ? share : Math.max(share, 0.35))));
  }
  await bake(entry, meshes, IMAGE, path.join(folder, "textures"));
  for (const node of nodes) {
    const tier = tierOf(node), mesh = node.getMesh();
    for (const p of mesh.listPrimitives()) p.dispose();
    mesh.addPrimitive(primitive(doc, buffer, material, meshes[tier])).setName(`tier${tier}`);
    node.setName(`tier${tier}`);
    triangles[tier] = meshes[tier].index.length / 3;
  }
  for (const m of doc.getRoot().listMaterials()) if (m !== material) m.dispose();
  for (const t of doc.getRoot().listTextures()) t.dispose();
  await doc.transform(resample(), dedup(), prune({ keepAttributes: true }));
  await io.write(path.join(folder, `${name}.glb`), doc);
  return { triangles, animations: Object.fromEntries(entry.animations.map((a) => [a.name, a.loop])) };
}

async function map({ name: file }) {
  const detailed = await io.read(path.join(source(file), `terrain/${file}.gltf`)), doc = new Document(), buffer = doc.createBuffer(), scene = doc.createScene("map");
  doc.getRoot().setDefaultScene(scene);
  const surfaces = {}, folder = path.join(OUT, "map");
  for (const p of detailed.getRoot().listMeshes().flatMap((m) => m.listPrimitives())) (surfaces[surfaceOf(p.getMaterial().getName())] ??= []).push(p);
  const span = detailed.getRoot().listMeshes().flatMap((m) => m.listPrimitives()).map((p) => p.getAttribute("POSITION")), size = [0, 1, 2].map((k) => Math.max(...span.map((a) => a.getMax([])[k])) - Math.min(...span.map((a) => a.getMin([])[k])));
  const chunks = {}, count = (prims) => prims.reduce((s, p) => s + p.getIndices().getCount() / 3, 0);
  // lava cracks are thin lines, a few points are enough; the rock gets what the other surfaces leave
  const wanted = (surface, have) => /ground$|_slate$/.test(surface) || have <= 1500 ? have : Math.round(Math.min(have * 0.6, surface === "magma" ? 10000 : Infinity));
  const left = Object.entries(surfaces).reduce((s, [surface, prims]) => s - (surface === "rock" ? 0 : wanted(surface, count(prims))), BUDGET[file]);
  let triangles = 0;
  for (const [name, prims] of Object.entries(surfaces)) {
    const v = [], read = (list) => gather(list, (p, i) => {
      const m = p.getMaterial(), tint = m.getBaseColorFactor(), lava = name === "magma", lamp = m.getName().startsWith("light_");
      p.getAttribute("COLOR_0").getElement(i, v);
      // on plain snow the baked shading of the large triangles would show as dark spikes: softer there
      const lift = LIFT[m.getName()] ?? 1.25;
      const c = lava ? [1, 1, 1] : lamp ? tint : v.map((x, k) => tint[k] * (name === "rock" ? lift * (0.4 + 0.6 * x) : name.startsWith("winter_") ? 0.75 + 0.25 * x : x));
      return [...[0, 1, 2].map((k) => Math.round(255 * Math.sqrt(Math.min(1, c[k])))), lamp ? 230 : Math.round(255 * m.getEmissiveFactor()[0])];
    });
    let all;
    if (name === "rock") {
      // edge stones carry the glowing rim and the stairs, trees and figures are simple already: they stay as they are, the plain rock gives way
      const edge = (p) => !PLAIN.test(p.getMaterial().getName());
      const cover = Object.entries(surfaces).filter(([n]) => n !== "rock").map(([, list]) => gather(list));
      const visible = await withoutHidden(read(prims.filter(edge).concat(prims.filter((p) => !edge(p)))), true, cover);
      const border = gather(prims.filter(edge)).count, index = visible.index, is = (i) => index[i - (i % 3)] < border;
      const stones = { ...visible, index: index.filter((_, i) => !is(i)) }, edges = { ...visible, index: index.filter((_, i) => is(i)) };
      simplify(stones, left - edges.index.length / 3, true);
      all = { ...visible, index: [...edges.index, ...stones.index] };
    } else {
      all = read(prims);
      const have = all.index.length / 3, want = wanted(name, have);
      if (want < have) simplify(all, want, true);
    }
    const material = doc.createMaterial(name);
    const cut = {}, chunk = [0, 2].map((k) => size[k] / 3); // 3 x 3 pieces, so the camera can skip the rest
    for (let i = 0; i < all.index.length; i += 3) {
      const t = all.index.slice(i, i + 3);
      const [x, z] = [0, 2].map((k, n) => Math.floor((t.reduce((s, a) => s + all.POSITION[a * 3 + k], 0) / 3) / chunk[n] + 0.5));
      (cut[`${Math.max(-1, Math.min(1, x))}_${Math.max(-1, Math.min(1, z))}`] ??= []).push(...t);
    }
    for (const [key, index] of Object.entries(cut)) {
      chunks[key] ??= doc.createMesh("chunk_" + key.replaceAll("-", "m"));
      chunks[key].addPrimitive(primitive(doc, buffer, material, { ...all, index }));
      triangles += index.length / 3;
    }
  }
  for (const m of Object.values(chunks)) scene.addChild(doc.createNode(m.getName()).setMesh(m));
  fs.mkdirSync(path.join(folder, "textures"), { recursive: true });
  // plateaus a little lighter: a player must see at a glance where the ground is high
  for (const [t, edge] of Object.entries(MAP_IMAGES)) {
    const target = path.join(folder, "textures", t.replace(/_n$/, "_normal") + ".webp");
    if (surfaces[t.replace(/_n$/, "")]) await sharp(path.join(HERE, TEXTURES, t + ".jpg")).resize(edge).modulate({ brightness: t === "slate" ? 1.25 : 1 }).webp({ quality: 92, effort: 5 }).toFile(target);
  }
  await io.write(path.join(folder, `${file}.glb`), doc);
  return { triangles: { 1: triangles }, animations: {} };
}

/** Godot import settings: small download (Basis Universal), mipmaps. Godot adds the rest on import. */
function importSettings() {
  for (const group of ["units", "buildings", "map"]) {
    const folder = path.join(OUT, group, "textures");
    if (!fs.existsSync(folder)) continue;
    for (const f of fs.readdirSync(folder).filter((f) => f.endsWith(".webp") && !fs.existsSync(path.join(folder, f + ".import"))))
      fs.writeFileSync(path.join(folder, f + ".import"), `[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=4\ncompress/normal_map=${f.includes("_normal") ? 1 : 2}\nmipmaps/generate=true\ndetect_3d/compress_to=0\n`);
  }
}

const only = process.argv.slice(2), info = path.join(OUT, "models.json");
const result = only.length && fs.existsSync(info) ? JSON.parse(fs.readFileSync(info, "utf8")) : {};
const models = [...new Set(Object.values(VERSION))].flatMap((v) => JSON.parse(fs.readFileSync(path.join(MODELS, v, "manifest.json"), "utf8")).models.filter((m) => source(m.name) === path.join(MODELS, v)));
const jobs = models.filter((m) => (!m.file.startsWith("terrain") || m.name.endsWith("_map")) && (!only.length || only.includes(m.name))); // the map contains the pieces the game shows
async function worker() {
  for (let m; (m = jobs.shift()); ) {
    result[m.name] = m.name.endsWith("_map") ? await map(m) : await model(m);
    console.log(m.name.padEnd(20), Object.entries(result[m.name].triangles).map(([t, n]) => `${m.triangles[t]} -> ${n}`).join(", "));
  }
}
await Promise.all([worker(), worker(), worker()]);
importSettings();
fs.writeFileSync(info, JSON.stringify(Object.fromEntries(Object.entries(result).sort()), null, 1) + "\n");
