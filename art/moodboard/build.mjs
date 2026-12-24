// Packs both model iterations (../models/v1, ../models/v2) into one self-contained page: npm install && node build.mjs -> dist/moodboard.html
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
const packed = [], versions = {};
for (const v of ["v1", "v2"]) {
  const manifest = JSON.parse(fs.readFileSync(at("../models", v, "manifest.json"), "utf8"));
  // tileable stone and lava images, embedded once for all models
  const tiles = {}, folder = v === "v1" ? "tiles_v1" : "../blender/textures";
  for (const f of fs.readdirSync(at(folder))) tiles[f.slice(0, -4)] = await webp(fs.readFileSync(at(folder, f)), 1024, f.includes("_n") ? 72 : 80);
  const painted = {};
  for (const m of manifest.models) {
    const doc = await io.read(at("../models", v, m.file));
    const main = doc.getRoot().listMaterials().find((x) => x.getName() === m.name);
    if (main) {
      const size = m.name.startsWith("hunter") ? 1280 : 1024;
      painted[m.name] = {
        original: await webp(main.getBaseColorTexture().getImage(), size, 84),
        normal: await webp(main.getNormalTexture().getImage(), 1024, 78),
        surface: await webp(main.getMetallicRoughnessTexture().getImage(), 512, 80),
      };
      for (const [skin, file] of Object.entries(m.skins ?? {})) painted[m.name][skin] = await webp(fs.readFileSync(at("../models", v, file)), 1024, 80);
    }
    for (const t of doc.getRoot().listTextures()) t.dispose();
    await doc.transform(resample(), dedup(), prune({ keepAttributes: true }), weld(), meshopt({ encoder: MeshoptEncoder, level: "high", quantizeColor: 8, quantizePosition: 13, quantizeNormal: 8, quantizeTexcoord: 13 }));
    const glb = await io.writeBinary(doc);
    packed.push(`<script type="text/plain" id="glb-${v}-${m.name}">${gzipSync(glb, { level: 9 }).toString("base64")}</script>`);
  }
  versions[v] = { manifest, tiles, painted };
}
const data = { versions, concept: inline("concept", ".webp"), thumbs: inline("thumbs", ".webp") };
const js = await build({ entryPoints: [at("viewer.js")], bundle: true, minify: true, format: "iife", write: false, legalComments: "none" });
const put = (html, mark, text) => html.split(mark).join(text);
let html = fs.readFileSync(at("page.html"), "utf8");
html = put(html, "<!--MODELS-->", packed.join("\n"));
html = put(html, "<!--DATA-->", `<script type="application/json" id="data">${JSON.stringify(data).replaceAll("<", "\\u003c")}</script>`);
html = put(html, "<!--CODE-->", `<script>${js.outputFiles[0].text.replaceAll("</script", "<\\/script")}</script>`);
fs.mkdirSync(at("dist"), { recursive: true });
fs.writeFileSync(at("dist/moodboard.html"), html);
console.log("dist/moodboard.html", (html.length / 1048576).toFixed(1), "MB");
