// Preview pictures for the list: node build.mjs && node thumbs.mjs && node build.mjs (needs Playwright with Chromium)
import fs from "node:fs";
import path from "node:path";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";
import sharp from "sharp";

const { chromium } = createRequire(import.meta.url)("playwright");
const here = path.dirname(fileURLToPath(import.meta.url));
fs.mkdirSync(path.join(here, "thumbs"), { recursive: true });
const browser = await chromium.launch({ args: ["--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
const page = await browser.newPage({ viewport: { width: 560, height: 400 }, reducedMotion: "reduce" });
await page.goto("file://" + path.join(here, "dist/moodboard.html"));
await page.addStyleTag({ content: "body{display:block!important}#list,#controls,#title,#concept,#busy{display:none!important}main{position:static!important;display:block!important}#stage{display:block!important;width:200px!important;height:200px!important}#stage.wide{width:400px!important}.pane{width:100%!important;height:100%!important}.tag{display:none!important}" });
await page.evaluate(() => { board.state.mode = board.NEW; });
const only = process.argv.slice(2);
for (const name of await page.evaluate(() => board.names)) {
  if (only.length && !only.includes(name)) continue;
  await page.evaluate((n) => { document.querySelector("#stage").classList.toggle("wide", n === "arena"); }, name);
  await page.waitForTimeout(60);
  await page.evaluate((n) => board.show(n), name);
  await page.waitForTimeout(250);
  const png = await page.locator(".pane:not([hidden]) canvas").screenshot();
  await sharp(png).webp({ quality: 80 }).toFile(path.join(here, "thumbs", name + ".webp"));
}
await browser.close();
