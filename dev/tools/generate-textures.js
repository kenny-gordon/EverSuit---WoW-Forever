// Generates EverCore's original status bar textures (greyscale, tinted in game
// by the bar color). Run: node dev\tools\generate-textures.js
const fs = require('fs');
const path = require('path');

const WIDTH = 128;
const HEIGHT = 32;
const OUT = path.join(__dirname, '..', '..', 'EverCore', 'Media', 'Textures');

// Each shader returns brightness 0..1 for a pixel; v runs 0 (top) to 1 (bottom).
const textures = {
  Smooth: (u, v) => 1 - 0.3 * v,
  Gloss: (u, v) => (v < 0.5 ? 1 - 0.18 * (v / 0.5) : 0.7 + 0.12 * ((v - 0.5) / 0.5)),
  Silk: (u, v) => 0.72 + 0.28 * Math.cos((v - 0.4) * Math.PI),
  Bevel: (u, v) => (v < 0.12 ? 1 : v > 0.88 ? 0.62 : 0.86),
  Brushed: (() => {
    let seed = 1337;
    const rows = Array.from({ length: HEIGHT }, () => {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      return 0.84 + 0.16 * (seed / 0x7fffffff);
    });
    return (u, v) => rows[Math.min(HEIGHT - 1, Math.floor(v * HEIGHT))] * (1 - 0.12 * v);
  })(),
};

function tga(shader) {
  const header = Buffer.alloc(18);
  header[2] = 2;
  header.writeUInt16LE(WIDTH, 12);
  header.writeUInt16LE(HEIGHT, 14);
  header[16] = 24;
  header[17] = 0x20; // top-left origin
  const pixels = Buffer.alloc(WIDTH * HEIGHT * 3);
  for (let y = 0; y < HEIGHT; y++) {
    for (let x = 0; x < WIDTH; x++) {
      const value = Math.round(255 * Math.max(0, Math.min(1, shader(x / (WIDTH - 1), y / (HEIGHT - 1)))));
      pixels.fill(value, (y * WIDTH + x) * 3, (y * WIDTH + x) * 3 + 3);
    }
  }
  return Buffer.concat([header, pixels]);
}

for (const [name, shader] of Object.entries(textures)) {
  fs.writeFileSync(path.join(OUT, name + '.tga'), tga(shader));
  console.log('wrote ' + name + '.tga');
}
