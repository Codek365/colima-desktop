import esbuild from "esbuild";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const outDir = path.join(__dirname, "bin");
const distDir = path.join(__dirname, "dist");
const outFile = path.join(outDir, "colima-desktop-mcp.cjs");

fs.mkdirSync(outDir, { recursive: true });
fs.mkdirSync(distDir, { recursive: true });

await esbuild.build({
  entryPoints: [path.join(__dirname, "src", "index.ts")],
  bundle: true,
  platform: "node",
  target: "node20",
  format: "cjs",
  outfile: outFile,
  minify: false,
  sourcemap: false,
  logLevel: "info"
});

await esbuild.build({
  entryPoints: [path.join(__dirname, "src", "redact.ts"), path.join(__dirname, "src", "engine.ts")],
  bundle: true,
  platform: "node",
  target: "node20",
  format: "cjs",
  outdir: distDir,
  outExtension: { ".js": ".cjs" },
  logLevel: "silent"
});

fs.chmodSync(outFile, 0o755);
console.log(`Built ${outFile}`);
