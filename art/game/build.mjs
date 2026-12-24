// Makes the models the game loads (../../assets/models) from the detailed ones (../models/v2).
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
const SOURCE = path.join(HERE, "../models/v2"), OUT = path.join(HERE, "../../assets/models");
// triangles of the first level; the additions of later levels keep the same share
const BUDGET = { hunter: 10000, runner: 6500, wall: 1600, item_shop: 7000, building: 5500, map: 45000 };
// image edge in px: at the closest zoom a Hunter is about 200 px tall
const IMAGE = 512;
// The colours the game ships, so the two sides are easy to tell apart. v2 has both for every model.
const SKIN = { hunter: "crimson" };
const CHUNK = [24, 16]; // map cells per chunk
// map material -> [surface, tint]; the tint comes from the material itself
const SURFACE = { ground: "ground", slate: "slate", magma: "magma", lava: "magma", crystal: "vein", basalt: "rock", basalt_light: "rock", basalt_dark: "rock", rim: "rock", rail: "rock", tread: "rock", heat: "rock" };

const ATTRIBUTES = [["POSITION", "VEC3", 3], ["NORMAL", "VEC3", 3], ["TEXCOORD_0", "VEC2", 2], ["COLOR_0", "VEC4", 4], ["JOINTS_0", "VEC4", 4], ["WEIGHTS_0", "VEC4", 4]];

const kind = (name) => (name.startsWith("hunter") ? "hunter" : name.startsWith("runner") ? "runner" : ["wall", "item_shop"].includes(name) ? name : "building");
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
 *  `keepLayout`: also keep the place in the image (the map; everything else is baked anew). */
function simplify(mesh, target, keepLayout = false) {
  const attributes = new Float32Array(mesh.count * 5), uv = keepLayout ? 0.6 : 0;
  for (let i = 0; i < mesh.count; i++) {
    attributes.set(mesh.NORMAL.subarray(i * 3, i * 3 + 3), i * 5);
    attributes.set(mesh.TEXCOORD_0.subarray(i * 2, i * 2 + 2), i * 5 + 3);
  }
  [mesh.index] = MeshoptSimplifier.simplifyWithAttributes(new Uint32Array(mesh.index), mesh.POSITION, 3, attributes, 5, [0.35, 0.35, 0.35, uv, uv], null, target * 3, 1, ["Permissive", "Prune"]);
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

/** Drops the triangles hidden inside the model. */
const withoutHidden = (mesh, ground) => python("hidden.py", async (work, run) => {
  const input = path.join(work, "in.json"), output = path.join(work, "out.json");
  const bone = Array.from({ length: mesh.count }, (_, i) => mesh.JOINTS_0[i * 4]);
  fs.writeFileSync(input, JSON.stringify({ position: [...mesh.POSITION], index: mesh.index, bone }));
  await run(input, output, ...(ground ? ["ground"] : []));
  const visible = JSON.parse(fs.readFileSync(output, "utf8"));
  mesh.index = mesh.index.filter((_, i) => visible[Math.floor(i / 3)]);
  return mesh;
});

/** New image layout and images for the reduced meshes {tier: mesh}. */
const bake = (entry, meshes, size, folder) => python("bake.py", async (work, run) => {
  const skin = SKIN[kind(entry.name)];
  fs.writeFileSync(path.join(work, "low.json"), JSON.stringify(Object.fromEntries(Object.entries(meshes).map(([t, m]) => {
    const c = compact(m);
    return [t, { position: [...c.POSITION], normal: [...c.NORMAL], index: c.index }];
  }))));
  await run(work, path.join(SOURCE, entry.file), String(size), ...(skin ? [path.join(SOURCE, entry.skins[skin])] : []));
  fs.mkdirSync(folder, { recursive: true });
  for (const kind of ["color", "normal", "surface"])
    await sharp(fs.readFileSync(path.join(work, kind + ".raw")), { raw: { width: size, height: size, channels: 3 } }).resize(kind === "surface" ? size / 2 : size).webp({ quality: 94, effort: 5 }).toFile(path.join(folder, `${entry.name}_${kind}.webp`));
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
  const doc = await io.read(path.join(SOURCE, entry.file)), buffer = doc.getRoot().listBuffers()[0];
  const material = doc.createMaterial("model"), share = BUDGET[type] / entry.triangles["1"], meshes = {}, triangles = {};
  const nodes = doc.getRoot().listNodes().filter((n) => n.getMesh()), tierOf = (n) => n.getMesh().getName().match(/_tier(\d)/)[1];
  for (const node of nodes) {
    const tier = tierOf(node), full = gather(node.getMesh().listPrimitives()), count = full.index.length / 3;
    const all = await withoutHidden(full, path.dirname(entry.file) === "buildings");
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

async function map() {
  const source = await io.read(path.join(SOURCE, "terrain/caldera_map.gltf")), doc = new Document(), buffer = doc.createBuffer(), scene = doc.createScene("map");
  doc.getRoot().setDefaultScene(scene);
  const surfaces = {}, folder = path.join(OUT, "map");
  for (const p of source.getRoot().listMeshes().flatMap((m) => m.listPrimitives())) (surfaces[SURFACE[p.getMaterial().getName()]] ??= []).push(p);
  const total = Object.values(surfaces).flat().reduce((s, p) => s + p.getIndices().getCount() / 3, 0), chunks = {};
  let triangles = 0;
  for (const [name, prims] of Object.entries(surfaces)) {
    const v = [], all = gather(prims, (p, i) => {
      const m = p.getMaterial(), tint = m.getBaseColorFactor(), lava = name === "magma";
      p.getAttribute("COLOR_0").getElement(i, v);
      // rock faces the camera with its shaded sides: lifted, or it would be nearly black in the game light
      const lift = m.getName() === "basalt_dark" ? 3.6 : m.getName() === "basalt" ? 2.2 : 1.5;
      const c = lava ? [1, 1, 1] : v.map((x, k) => tint[k] * (name === "rock" ? lift * (0.4 + 0.6 * x) : x));
      return [...[0, 1, 2].map((k) => Math.round(255 * Math.sqrt(Math.min(1, c[k])))), Math.round(255 * m.getEmissiveFactor()[0])];
    });
    const have = all.index.length / 3;
    if (have > 1500 && name !== "ground") simplify(all, Math.round(name === "rock" ? BUDGET.map - (total - have) * 0.6 : have * 0.6), true);
    const material = doc.createMaterial(name);
    const cut = {};
    for (let i = 0; i < all.index.length; i += 3) {
      const t = all.index.slice(i, i + 3);
      const [x, z] = [0, 2].map((k, n) => Math.floor((t.reduce((s, a) => s + all.POSITION[a * 3 + k], 0) / 3) / CHUNK[n] + 0.5));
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
  for (const t of ["ground", "ground_n", "slate", "slate_n", "rock", "rock_n", "magma", "vein"])
    await sharp(path.join(HERE, "../blender/textures", t + ".jpg")).resize(["ground", "slate", "rock"].includes(t) ? 1024 : 512).webp({ quality: 92, effort: 5 }).toFile(path.join(folder, "textures", t.replace(/_n$/, "_normal") + ".webp"));
  await io.write(path.join(folder, "caldera_map.glb"), doc);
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
const { models } = JSON.parse(fs.readFileSync(path.join(SOURCE, "manifest.json"), "utf8"));
const jobs = models.filter((m) => (!m.file.startsWith("terrain") || m.name === "caldera_map") && (!only.length || only.includes(m.name))); // the map contains the pieces the game shows
async function worker() {
  for (let m; (m = jobs.shift()); ) {
    result[m.name] = m.name === "caldera_map" ? await map() : await model(m);
    console.log(m.name.padEnd(20), Object.entries(result[m.name].triangles).map(([t, n]) => `${m.triangles[t]} -> ${n}`).join(", "));
  }
}
await Promise.all([worker(), worker(), worker()]);
importSettings();
fs.writeFileSync(info, JSON.stringify(Object.fromEntries(Object.entries(result).sort()), null, 1) + "\n");
