// Packs ../models into one self-contained page: npm install && node build.mjs -> dist/moodboard.html
// Preview pictures (thumbs/*.webp) come from thumbs.mjs; without them the list shows names only.
import { NodeIO } from "@gltf-transform/core";
import { ALL_EXTENSIONS } from "@gltf-transform/extensions";
import { dedup, prune, quantize, resample } from "@gltf-transform/functions";
import { build } from "esbuild";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { gzipSync } from "node:zlib";

const here = path.dirname(fileURLToPath(import.meta.url));
const at = (...p) => path.join(here, ...p);
const manifest = JSON.parse(fs.readFileSync(at("../models/manifest.json"), "utf8"));
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);

const packed = [];
for (const m of manifest.models) {
  const doc = await io.read(at("../models", m.file));
  // the stone and lava images are embedded once for all models, see `textures`
  for (const t of doc.getRoot().listTextures()) t.dispose();
  await doc.transform(resample(), dedup(), prune({ keepAttributes: true }), quantize({ quantizeColor: 8, quantizePosition: 14, quantizeNormal: 8, quantizeTexcoord: 14 }));
  const glb = await io.writeBinary(doc);
  packed.push(`<script type="text/plain" id="glb-${m.name}">${gzipSync(glb, { level: 9 }).toString("base64")}</script>`);
}
const inline = (dir, ext) => Object.fromEntries((fs.existsSync(at(dir)) ? fs.readdirSync(at(dir)) : []).filter((f) => f.endsWith(ext))
  .map((f) => [f.slice(0, -ext.length), `data:image/${ext === ".jpg" ? "jpeg" : "webp"};base64,${fs.readFileSync(at(dir, f)).toString("base64")}`]));
const data = { manifest, concept: inline("concept", ".webp"), thumbs: inline("thumbs", ".webp"), textures: inline("../blender/textures", ".jpg") };
const js = await build({ entryPoints: [at("viewer.js")], bundle: true, minify: true, format: "iife", write: false, legalComments: "none" });
const put = (html, mark, text) => html.split(mark).join(text);
let html = fs.readFileSync(at("page.html"), "utf8");
html = put(html, "<!--MODELS-->", packed.join("\n"));
html = put(html, "<!--DATA-->", `<script type="application/json" id="data">${JSON.stringify(data).replaceAll("<", "\\u003c")}</script>`);
html = put(html, "<!--CODE-->", `<script>${js.outputFiles[0].text.replaceAll("</script", "<\\/script")}</script>`);
fs.mkdirSync(at("dist"), { recursive: true });
fs.writeFileSync(at("dist/moodboard.html"), html);
console.log("dist/moodboard.html", (html.length / 1e6).toFixed(1), "MB,", manifest.models.length, "models");
