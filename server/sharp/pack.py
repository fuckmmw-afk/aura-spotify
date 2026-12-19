"""SHARP scene (.ply) -> .gsz, the file Aura downloads (Sources/Aura/Features/AUSharp.m reads it).

usage: pack.py scene.ply out.gsz [--keep 0.65] [--disp 0.06]

Layout, little endian: a 48-byte header, then zlib (with its header) of the arrays, one after another:
  header: 'AGS1', u32 count, u32 width, u32 height, f32 focal_px, f32 z_near (0.1 % depth quantile),
          f32 z_focus (10 %), f32 log_scale_min, f32 log_scale_max, u32 raw_bytes, u32 flags (0), u32 reserved
  f16[count*3]  x/z, y/z, ln z            (the camera at rest is the identity, OpenCV axes)
  u8 [count*3]  ln scale, quantized over [log_scale_min, log_scale_max]
  i8 [count*4]  rotation quaternion w x y z, ×127
  u8 [count*4]  sRGB colour, opacity
Gaussians come in order of how much they show (most first), so the phone may keep a head of the list.
"""
import argparse, math, struct, zlib
import numpy as np
import splat

ap = argparse.ArgumentParser()
ap.add_argument("ply"); ap.add_argument("out")
ap.add_argument("--keep", type=float, default=0.65)
ap.add_argument("--disp", type=float, default=0.06, help="the widest swing the ranking looks from")
a = ap.parse_args()

m, s, q, col, op, f, W, H = splat.load(a.ply)
z = m[:, 2][m[:, 2] > 0]
zmin, zfocus = np.quantile(z, [0.001, 0.1])
diag = math.sqrt((W / f) ** 2 + (H / f) ** 2)
lat = a.disp * diag * zmin
look = np.array([0.0, 0.0, max(2.0, zfocus)])
fx = fy = np.float32(f); cx = np.float32((W - 1) / 2); cy = np.float32((H - 1) / 2)
acc = np.zeros(len(op), np.float32)
for e in splat.trajectory("rotate", 8, lat, lat, 0) + [np.zeros(3)]:
    Rv, tv = splat.view_matrix(e, look)
    P = splat.project(m, s, q, Rv, tv, fx, fy, cx, cy, W, H)
    vis = np.nonzero(P[:, 7] > 0)[0]
    splat.contrib_pass(P, vis[np.argsort(P[vis, 6], kind="stable")], op, W, H, acc)
order = np.argsort(-acc, kind="stable")
n = int(min(len(order) * a.keep, np.count_nonzero(acc > 1.0 / 255)))
idx = order[:n]
m, s, q, op = m[idx], s[idx], q[idx], op[idx]

zz = np.maximum(m[:, 2], 1e-4)
pos = np.stack([m[:, 0] / zz, m[:, 1] / zz, np.log(zz)], 1).astype(np.float16)
ls = np.log(np.maximum(s, 1e-12))
lo, hi = float(np.percentile(ls, 0.01)), float(np.percentile(ls, 99.99))
sc = np.clip(np.round((ls - lo) / (hi - lo) * 255), 0, 255).astype(np.uint8)
qn = q / np.maximum(np.linalg.norm(q, axis=1, keepdims=True), 1e-12)
qn *= np.where(qn[:, :1] < 0, -1, 1)
rot = np.clip(np.round(qn * 127), -127, 127).astype(np.int8)
# sRGB colour back from the linear one splat.load made
lin = col[idx]
srgb = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.power(np.maximum(lin, 0), 1 / 2.4) - 0.055)
rgba = np.concatenate([np.clip(np.round(srgb * 255), 0, 255), np.clip(np.round(op[:, None] * 255), 0, 255)], 1).astype(np.uint8)

raw = pos.tobytes() + sc.tobytes() + rot.tobytes() + rgba.tobytes()
head = struct.pack("<4sIIIffffffII", b"AGS1", n, W, H, f, zmin, zfocus, lo, hi, len(raw), 0, 0)
assert len(head) == 48, len(head)
with open(a.out, "wb") as fh:
    fh.write(head + zlib.compress(raw, 9))
print(f"{len(op)} of {len(acc)} kept ({n / len(acc):.0%}), raw {len(raw) / 1e6:.1f} MB")
