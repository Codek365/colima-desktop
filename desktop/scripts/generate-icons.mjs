import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const buildDir = path.resolve(__dirname, '../build');
fs.mkdirSync(buildDir, { recursive: true });

// CRC32 table for pure-Node PNG encoding
const crcTable = new Uint32Array(256);
for (let n = 0; n < 256; n++) {
  let c = n;
  for (let k = 0; k < 8; k++) {
    c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
  }
  crcTable[n] = c >>> 0;
}

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c = crcTable[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function makeChunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const typeBuf = Buffer.from(type, 'ascii');
  const crcBuf = Buffer.alloc(4);
  crcBuf.writeUInt32BE(crc32(Buffer.concat([typeBuf, data])), 0);
  return Buffer.concat([len, typeBuf, data, crcBuf]);
}

function encodePNG(width, height, rgba) {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;

  const stride = width * 4;
  const raw = Buffer.alloc((stride + 1) * height);
  for (let y = 0; y < height; y++) {
    const rowStart = y * (stride + 1);
    raw[rowStart] = 0; // filter none
    rgba.copy(raw, rowStart + 1, y * stride, (y + 1) * stride);
  }

  const compressed = zlib.deflateSync(raw, { level: 9 });
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    makeChunk('IHDR', ihdr),
    makeChunk('IDAT', compressed),
    makeChunk('IEND', Buffer.alloc(0))
  ]);
}

function roundedRectSDF(px, py, cx, cy, halfW, halfH, radius) {
  const dx = Math.abs(px - cx) - (halfW - radius);
  const dy = Math.abs(py - cy) - (halfH - radius);
  const outDist = Math.hypot(Math.max(dx, 0), Math.max(dy, 0));
  const inDist = Math.min(Math.max(dx, dy), 0);
  return outDist + inDist - radius;
}

function mix(a, b, t) {
  return a + (b - a) * Math.max(0, Math.min(1, t));
}

function blendPixel(buf, idx, r, g, b, alpha) {
  const a = Math.max(0, Math.min(1, alpha));
  if (a <= 0) return;
  const inv = 1 - a;
  const curA = buf[idx + 3] / 255;
  const outA = a + curA * inv;
  if (outA <= 0) return;
  buf[idx] = Math.round((r * a + buf[idx] * curA * inv) / outA);
  buf[idx + 1] = Math.round((g * a + buf[idx + 1] * curA * inv) / outA);
  buf[idx + 2] = Math.round((b * a + buf[idx + 2] * curA * inv) / outA);
  buf[idx + 3] = Math.round(outA * 255);
}

function renderOrbIcon(size) {
  const buf = Buffer.alloc(size * size * 4);
  const half = size * 0.44;
  const corner = size * 0.21;
  const center = size * 0.5;

  const layers = [
    { cy: 0.32, c1: [71, 230, 168], c2: [36, 198, 224] },
    { cy: 0.50, c1: [56, 189, 248], c2: [99, 102, 241] },
    { cy: 0.68, c1: [99, 102, 241], c2: [168, 85, 247] }
  ];

  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const idx = (y * size + x) * 4;
      const dist = roundedRectSDF(x + 0.5, y + 0.5, center, center, half, half, corner);
      const bgAlpha = Math.max(0, Math.min(1, 0.5 - dist));
      if (bgAlpha > 0) {
        const t = ((x / size) * 0.55 + (y / size) * 0.45);
        const r = mix(20, 18, t) + mix(0, 10, 1 - y / size);
        const g = mix(28, 48, t);
        const b = mix(48, 88, t);
        blendPixel(buf, idx, r, g, b, bgAlpha);

        // Ambient teal/indigo orb glow
        const gDist = Math.hypot((x + 0.5) / size - 0.5, (y + 0.5) / size - 0.48);
        if (gDist < 0.38) {
          const glow = (1 - gDist / 0.38) * 0.25 * bgAlpha;
          blendPixel(buf, idx, 56, 210, 180, glow);
        }

        // Rim highlight
        if (dist > -size * 0.015 && dist <= 0.5) {
          blendPixel(buf, idx, 255, 255, 255, 0.16 * bgAlpha);
        }
      }

      // Three stacked container slices
      const sliceHalfW = size * 0.27;
      const sliceHalfH = size * 0.064;
      const sliceRadius = sliceHalfH * 0.72;
      for (const layer of layers) {
        const lDist = roundedRectSDF(x + 0.5, y + 0.5, center, size * layer.cy, sliceHalfW, sliceHalfH, sliceRadius);
        const lAlpha = Math.max(0, Math.min(1, 0.5 - lDist));
        if (lAlpha > 0) {
          const tx = (x / size - 0.23) / 0.54;
          const lr = mix(layer.c1[0], layer.c2[0], tx);
          const lg = mix(layer.c1[1], layer.c2[1], tx);
          const lb = mix(layer.c1[2], layer.c2[2], tx);
          blendPixel(buf, idx, lr, lg, lb, lAlpha * 0.96);
          if (lDist > -size * 0.008 && lDist <= 0.5) {
            blendPixel(buf, idx, 255, 255, 255, 0.22 * lAlpha);
          }
        }
      }
    }
  }

  return encodePNG(size, size, buf);
}

function buildICO(pngEntries) {
  // pngEntries: [{ size, data }]
  const header = Buffer.alloc(6);
  header.writeUInt16LE(0, 0); // reserved
  header.writeUInt16LE(1, 2); // ICO type
  header.writeUInt16LE(pngEntries.length, 4);

  const dir = Buffer.alloc(16 * pngEntries.length);
  let offset = 6 + dir.length;
  for (let i = 0; i < pngEntries.length; i++) {
    const { size, data } = pngEntries[i];
    const entryOffset = i * 16;
    dir[entryOffset] = size >= 256 ? 0 : size;
    dir[entryOffset + 1] = size >= 256 ? 0 : size;
    dir[entryOffset + 2] = 0;
    dir[entryOffset + 3] = 0;
    dir.writeUInt16LE(1, entryOffset + 4);
    dir.writeUInt16LE(32, entryOffset + 6);
    dir.writeUInt32LE(data.length, entryOffset + 8);
    dir.writeUInt32LE(offset, entryOffset + 12);
    offset += data.length;
  }

  return Buffer.concat([header, dir, ...pngEntries.map((e) => e.data)]);
}

const png512 = renderOrbIcon(512);
const png256 = renderOrbIcon(256);
const png64 = renderOrbIcon(64);
const png32 = renderOrbIcon(32);
const png16 = renderOrbIcon(16);

fs.writeFileSync(path.join(buildDir, 'icon.png'), png512);
fs.writeFileSync(path.join(buildDir, 'trayTemplate.png'), png32);
fs.writeFileSync(
  path.join(buildDir, 'icon.ico'),
  buildICO([
    { size: 256, data: png256 },
    { size: 64, data: png64 },
    { size: 32, data: png32 },
    { size: 16, data: png16 }
  ])
);

// Generate .icns on macOS when iconutil is present
if (process.platform === 'darwin' && fs.existsSync('/usr/bin/iconutil')) {
  const iconsetDir = path.join(buildDir, 'AppIcon.iconset');
  fs.rmSync(iconsetDir, { recursive: true, force: true });
  fs.mkdirSync(iconsetDir, { recursive: true });
  const setEntries = [
    ['icon_16x16.png', 16],
    ['icon_16x16@2x.png', 32],
    ['icon_32x32.png', 32],
    ['icon_32x32@2x.png', 64],
    ['icon_128x128.png', 128],
    ['icon_128x128@2x.png', 256],
    ['icon_256x256.png', 256],
    ['icon_256x256@2x.png', 512],
    ['icon_512x512.png', 512],
    ['icon_512x512@2x.png', 1024]
  ];
  for (const [name, sz] of setEntries) {
    fs.writeFileSync(path.join(iconsetDir, name), renderOrbIcon(sz));
  }
  execFileSync('/usr/bin/iconutil', ['-c', 'icns', iconsetDir, '-o', path.join(buildDir, 'icon.icns')]);
  fs.rmSync(iconsetDir, { recursive: true, force: true });
}

console.log('Generated desktop/build icons:', fs.readdirSync(buildDir).join(', '));
