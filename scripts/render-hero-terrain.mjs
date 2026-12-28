// Run `node scripts/render-hero-terrain.mjs` with FFmpeg installed to rebuild the three WebPs.
// Each elevation sample maps to a 2 x 2 pixel block in the exported WebP.
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const palette = ["082e3c", "093a4a", "095966", "0f8590", "42baac", "a6f6db"]
  .map(hex => Buffer.from(hex, "hex"));
const bayer = [
   0, 48, 12, 60,  3, 51, 15, 63,
  32, 16, 44, 28, 35, 19, 47, 31,
   8, 56,  4, 52, 11, 59,  7, 55,
  40, 24, 36, 20, 43, 27, 39, 23,
   2, 50, 14, 62,  1, 49, 13, 61,
  34, 18, 46, 30, 33, 17, 45, 29,
  10, 58,  6, 54,  9, 57,  5, 53,
  42, 26, 38, 22, 41, 25, 37, 21,
];

const clamp = t => Math.max(0, Math.min(1, t));
function smooth(t) {
  const s = clamp(t);
  return s * s * (3 - 2 * s);
}

// Deterministic value noise for the terrain and its smaller irregularities.
function hash(x, y) {
  let n = Math.imul(x, 374761393) + Math.imul(y, 668265263);
  n = Math.imul(n ^ (n >>> 13), 1274126177);
  return ((n ^ (n >>> 16)) >>> 0) / 4294967296;
}

function noise(x, y) {
  const i = Math.floor(x), j = Math.floor(y);
  const a = smooth(x - i), b = smooth(y - j);
  return (hash(i, j) * (1 - a) + hash(i + 1, j) * a) * (1 - b)
    + (hash(i, j + 1) * (1 - a) + hash(i + 1, j + 1) * a) * b;
}

function elevation(u, v, aspect) {
  const x = u + .22 * (noise(2.3*u + 6, 2.4*v) - .5) + .055 * (noise(6*u, 6*v + 6) - .5);
  const y = v + .19 * (noise(2.2*u - 2, 2.2*v + 2) - .5) + .053 * (noise(5*u + 9, 5*v) - .5);
  function hill(cx, cy, rx, ry, tilt) {
    const dx = x - cx * aspect, dy = y - cy;
    return Math.exp(-((dx / rx) ** 2 + ((dy + tilt * dx) / ry) ** 2));
  }
  const terrain = hill(.105, .34, .26, .24, .45) + .85 * hill(.84, .70, .26, .23, -.48)
    + .56 * hill(.28, .96, .26, .19, -.4) + .65 * hill(.97, .07, .34, .20, .55)
    + .55 * hill(.24, -.03, .38, .13, .26) - .25 * hill(.52, .56, .46, .32, -.42);
  return .11 + .7 * terrain + .49 * noise(2.6*x + 13, 2.6*y + 2) + .14 * noise(5*x - 13, 5*y)
    + .045 * noise(10*x + 4, 10*y + 5) + .014 * noise(21*x, 21*y);
}

function render(name, width, height, halfTitle, titleTop, titleBottom) {
  const w = width / 2, h = height / 2, stride = w + 2;
  const aspect = Math.max(1.25, w / h);
  const interval = .053 + clamp((820 - width) / 510) * .02;
  // Include a one-sample border for central differences at the edges.
  const grid = Float32Array.from({length: stride * (h + 2)}, (_, k) =>
    elevation((k % stride - 1) / w * aspect, (Math.floor(k / stride) - 1) / h, aspect));
  const pixels = Buffer.alloc(w * h * 3);
  for (let j = 0; j < h; ++j) {
    for (let i = 0; i < w; ++i) {
      const k = (j + 1) * stride + i + 1;
      const z = grid[k];
      const dx = (grid[k + 1] - grid[k - 1]) * h / 2;
      const dy = (grid[k + stride] - grid[k - stride]) * h / 2;
      const slope = Math.hypot(dx, dy);
      const light = (dx + .75 * dy + 2) / Math.sqrt(slope * slope + 4);
      const x = Math.abs(2 * i - width / 2), y = 2 * j;
      const behindText = smooth((y - titleTop + 72) / 72) * smooth((titleBottom + 64 - y) / 64)
        * (1 - smooth((x - halfTitle + 8) / 60));
      const mask = (.16 + .84 * smooth((x / width - .12) / .29)) * (1 - .88 * behindText);

      // Estimate distance to the nearest contour in pixels. Soften its edges
      // and combine it with the relief before applying a single Bayer screen.
      const band = Math.round(z / interval);
      const distance = Math.abs(z - band * interval) * height / Math.max(slope, 1e-6);
      const major = band % 5 === 0;
      const contour = (major ? 1.02 : .58) * smooth(1 - distance / (major ? 4.2 : 3.1));
      const value = .15 + mask * (.26 + z * 1.82 + .75 * light + contour);
      const threshold = (bayer[(i % 8) + 8 * (j % 8)] + .5) / 64;
      const index = Math.max(0, Math.min(palette.length - 1, Math.floor(value + threshold)));
      pixels.set(palette[index], (j * w + i) * 3);
    }
  }

  execFileSync("ffmpeg", [
    "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", w + "x" + h, "-i", "-",
    "-vf", "scale=iw*2:ih*2:flags=neighbor", "-c:v", "libwebp", "-lossless", "1",
    "-compression_level", "6", "-y", fileURLToPath(new URL(`../images/terrain-${name}.webp`, import.meta.url)),
  ], {input: pixels});
}

// Output dimensions followed by the bounds of the centered title and subtitle.
render("mobile", 420, 406, 155.5, 186, 267);
render("tablet", 844, 440, 191.5, 229, 339);
render("wide", 1440, 488, 233.5, 237, 368);
