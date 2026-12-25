// Puts two model iterations of ../models side by side: npm install && node build.mjs [v2 v3]
// -> dist/moodboard.html (one self-contained file) and dist/site/ (the same page, models as files of their own, for hosting)
// Preview pictures (thumbs/*.webp) come from thumbs.mjs; without them the list shows names only.
import { NodeIO } from "@gltf-transform/core";
import { ALL_EXTENSIONS } from "@gltf-transform/extensions";
import { dedup, meshopt, prune, resample, weld } from "@gltf-transform/functions";
import { build } from "esbuild";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { gzipSync } from "node:zlib";
import { MeshoptEncoder } from "meshoptimizer";
import sharp from "sharp";

const here = path.dirname(fileURLToPath(import.meta.url));
const at = (...p) => path.join(here, ...p);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ "meshopt.encoder": MeshoptEncoder });
const uri = (type, buf) => `data:image/${type};base64,${Buffer.from(buf).toString("base64")}`;
const inline = (dir, ext) => Object.fromEntries((fs.existsSync(at(dir)) ? fs.readdirSync(at(dir)) : []).filter((f) => f.endsWith(ext))
  .map((f) => [f.slice(0, -ext.length), uri(ext === ".jpg" ? "jpeg" : "webp", fs.readFileSync(at(dir, f)))]));
const webp = async (buf, size, quality) => uri("webp", await sharp(buf).resize(size, size).webp({ quality, effort: 5 }).toBuffer());

await MeshoptEncoder.ready;
const packs = {}, versions = {};
const pair = process.argv.length > 3 ? process.argv.slice(2, 4) : ["v2", "v3"]; // left and right half
const TILES = { v1: "tiles_v1", v2: "../blender/textures", v3: "../blender/textures_v3" };
for (const v of pair) {
  const manifest = JSON.parse(fs.readFileSync(at("../models", v, "manifest.json"), "utf8"));
  // tileable stone and lava images, embedded once for all models
  const tiles = {}, folder = TILES[v];
  for (const f of fs.readdirSync(at(folder))) tiles[f.slice(0, -4)] = await webp(fs.readFileSync(at(folder, f)), 1024, f.includes("_n") ? 72 : 80);
  for (const m of manifest.models) {
    const doc = await io.read(at("../models", v, m.file));
    const pack = {};
    const main = doc.getRoot().listMaterials().find((x) => x.getName() === m.name);
    if (main) {
      const size = m.name.startsWith("hunter") ? 1280 : 1024;
      pack.images = {
        original: await webp(main.getBaseColorTexture().getImage(), size, 84),
        normal: await webp(main.getNormalTexture().getImage(), 1024, 78),
        surface: await webp(main.getMetallicRoughnessTexture().getImage(), 512, 80),
      };
      for (const [skin, file] of Object.entries(m.skins ?? {})) pack.images[skin] = await webp(fs.readFileSync(at("../models", v, file)), 1024, 80);
    }
    for (const t of doc.getRoot().listTextures()) t.dispose();
    await doc.transform(resample(), dedup(), prune({ keepAttributes: true }), weld(), meshopt({ encoder: MeshoptEncoder, level: "high", quantizeColor: 8, quantizePosition: 13, quantizeNormal: 8, quantizeTexcoord: 13 }));
    const glb = await io.writeBinary(doc);
    pack.glb = gzipSync(glb, { level: 9 }).toString("base64");
    packs[`${v}-${m.name}`] = JSON.stringify(pack);
  }
  versions[v] = { manifest, tiles };
}
const data = { versions, concept: inline("concept", ".webp"), thumbs: inline("thumbs", ".webp") };
const js = await build({ entryPoints: [at("viewer.js")], bundle: true, minify: true, format: "iife", write: false, legalComments: "none" });
const put = (html, mark, text) => html.split(mark).join(text);
let html = fs.readFileSync(at("page.html"), "utf8");
html = put(put(html, "{{OLD}}", pair[0].slice(1)), "{{NEW}}", pair[1].slice(1));
html = put(html, "<!--DATA-->", `<script type="application/json" id="data">${JSON.stringify(data).replaceAll("<", "\\u003c")}</script>`);
html = put(html, "<!--CODE-->", `<script>${js.outputFiles[0].text.replaceAll("</script", "<\\/script")}</script>`);
fs.rmSync(at("dist/site"), { recursive: true, force: true });
fs.mkdirSync(at("dist/site/models"), { recursive: true });
fs.writeFileSync(at("dist/site/index.html"), put(html, "<!--MODELS-->", ""));
for (const [id, json] of Object.entries(packs)) fs.writeFileSync(at("dist/site/models", id + ".json"), json);
html = put(html, "<!--MODELS-->", Object.entries(packs).map(([id, json]) => `<script type="application/json" id="pack-${id}">${json}</script>`).join("\n"));
fs.writeFileSync(at("dist/moodboard.html"), html);
console.log("dist/moodboard.html", (html.length / 1048576).toFixed(1), "MB,", Object.keys(packs).length, "models");
