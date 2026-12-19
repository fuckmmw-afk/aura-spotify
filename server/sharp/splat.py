"""CPU 3DGS renderer for SHARP .ply scenes (mirrors gsplat classic rasterization + SHARP camera).

usage: splat_cpu.py scene.ply out.mp4 [--disp 0.04] [--traj rotate|swipe|dolly] [--frames 120] [--size 640]
"""
import argparse, math, time
import numpy as np
from numba import njit, prange
from plyfile import PlyData
import imageio.v2 as iio

C0 = math.sqrt(1.0 / (4.0 * math.pi))


def load(path):
    ply = PlyData.read(path)
    v = ply["vertex"].data
    m = np.stack([v["x"], v["y"], v["z"]], 1).astype(np.float32)
    s = np.exp(np.stack([v["scale_0"], v["scale_1"], v["scale_2"]], 1)).astype(np.float32)
    q = np.stack([v["rot_0"], v["rot_1"], v["rot_2"], v["rot_3"]], 1).astype(np.float32)
    srgb = np.stack([v["f_dc_0"], v["f_dc_1"], v["f_dc_2"]], 1) * C0 + 0.5
    srgb = np.clip(srgb, 0, 1)
    lin = np.where(srgb <= 0.04045, srgb / 12.92, ((srgb + 0.055) / 1.055) ** 2.4).astype(np.float32)
    op = (1 / (1 + np.exp(-v["opacity"]))).astype(np.float32)
    intr = np.asarray(ply["intrinsic"]["intrinsic"]).reshape(3, 3)
    size = np.asarray(ply["image_size"]["image_size"])
    return m, s, q, lin, op, float(intr[0, 0]), int(size[0]), int(size[1])


def load_gsz(path):
    """The phone's file (pack.py) back into what load() gives, to look at what the phone gets."""
    import struct, zlib
    data = open(path, "rb").read()
    magic, n, W, H, f, zmin, zfocus, lo, hi, rawlen, _, _ = struct.unpack("<4sIIIffffffII", data[:48])
    assert magic == b"AGS1"
    raw = zlib.decompress(data[48:])
    o = 0
    pos = np.frombuffer(raw, np.float16, n * 3, o).reshape(n, 3).astype(np.float32); o += n * 6
    sc = np.frombuffer(raw, np.uint8, n * 3, o).reshape(n, 3).astype(np.float32); o += n * 3
    rot = np.frombuffer(raw, np.int8, n * 4, o).reshape(n, 4).astype(np.float32); o += n * 4
    rgba = np.frombuffer(raw, np.uint8, n * 4, o).reshape(n, 4).astype(np.float32) / 255
    z = np.exp(pos[:, 2])
    m = np.stack([pos[:, 0] * z, pos[:, 1] * z, z], 1).astype(np.float32)
    s = np.exp(lo + sc / 255 * (hi - lo)).astype(np.float32)
    q = (rot / 127).astype(np.float32)
    srgb = rgba[:, :3]
    lin = np.where(srgb <= 0.04045, srgb / 12.92, ((srgb + 0.055) / 1.055) ** 2.4).astype(np.float32)
    return m, s, q, lin, rgba[:, 3].astype(np.float32).copy(), float(f), int(W), int(H)


def view_matrix(eye, look):
    up = np.array([0.0, -1.0, 0.0])
    f = look - eye; f /= np.linalg.norm(f)
    r = np.cross(f, up); r /= np.linalg.norm(r)
    d = np.cross(f, r)
    R = np.stack([r, d, f], 1)  # columns
    return R.T.astype(np.float32), (-R.T @ eye).astype(np.float32)


@njit(parallel=True, fastmath=True, cache=True)
def project(m, s, q, Rv, tv, fx, fy, cx, cy, W, H):
    n = m.shape[0]
    out = np.zeros((n, 8), np.float32)  # u, v, conic a b c, radius, depth, valid
    for i in prange(n):
        x = Rv[0, 0]*m[i, 0] + Rv[0, 1]*m[i, 1] + Rv[0, 2]*m[i, 2] + tv[0]
        y = Rv[1, 0]*m[i, 0] + Rv[1, 1]*m[i, 1] + Rv[1, 2]*m[i, 2] + tv[1]
        z = Rv[2, 0]*m[i, 0] + Rv[2, 1]*m[i, 1] + Rv[2, 2]*m[i, 2] + tv[2]
        if z < 0.01:
            continue
        w, qx, qy, qz = q[i, 0], q[i, 1], q[i, 2], q[i, 3]
        nq = math.sqrt(w*w + qx*qx + qy*qy + qz*qz) + 1e-12
        w /= nq; qx /= nq; qy /= nq; qz /= nq
        r00 = 1-2*(qy*qy+qz*qz); r01 = 2*(qx*qy-w*qz); r02 = 2*(qx*qz+w*qy)
        r10 = 2*(qx*qy+w*qz); r11 = 1-2*(qx*qx+qz*qz); r12 = 2*(qy*qz-w*qx)
        r20 = 2*(qx*qz-w*qy); r21 = 2*(qy*qz+w*qx); r22 = 1-2*(qx*qx+qy*qy)
        # M = Rv * Rq * S
        s0, s1, s2 = s[i, 0], s[i, 1], s[i, 2]
        M = np.empty((3, 3), np.float32)
        for a in range(3):
            M[a, 0] = (Rv[a, 0]*r00 + Rv[a, 1]*r10 + Rv[a, 2]*r20) * s0
            M[a, 1] = (Rv[a, 0]*r01 + Rv[a, 1]*r11 + Rv[a, 2]*r21) * s1
            M[a, 2] = (Rv[a, 0]*r02 + Rv[a, 1]*r12 + Rv[a, 2]*r22) * s2
        # J rows
        iz = 1.0 / z
        j00 = fx*iz; j02 = -fx*x*iz*iz
        j11 = fy*iz; j12 = -fy*y*iz*iz
        # T = J*M (2x3)
        t0 = np.empty(3, np.float32); t1 = np.empty(3, np.float32)
        for k in range(3):
            t0[k] = j00*M[0, k] + j02*M[2, k]
            t1[k] = j11*M[1, k] + j12*M[2, k]
        a = t0[0]*t0[0] + t0[1]*t0[1] + t0[2]*t0[2]
        b = t0[0]*t1[0] + t0[1]*t1[1] + t0[2]*t1[2]
        c = t1[0]*t1[0] + t1[1]*t1[1] + t1[2]*t1[2]
        det = a*c - b*b
        if det <= 1e-12:
            continue
        mid = 0.5*(a+c)
        lam = mid + math.sqrt(max(0.1, mid*mid - det))
        rad = math.ceil(3.0*math.sqrt(lam))
        u = fx*x*iz + cx; vv = fy*y*iz + cy
        if u + rad < 0 or u - rad >= W or vv + rad < 0 or vv - rad >= H:
            continue
        out[i, 0] = u; out[i, 1] = vv
        out[i, 2] = c/det; out[i, 3] = -b/det; out[i, 4] = a/det
        out[i, 5] = rad; out[i, 6] = z; out[i, 7] = 1.0
    return out


@njit(parallel=True, fastmath=True, cache=True)
def raster(P, order, col, op, W, H):
    img = np.zeros((H, W, 3), np.float32)
    T = np.ones((H, W), np.float32)
    nb = 64
    bh = (H + nb - 1) // nb
    for b in prange(nb):
        by0 = b * bh
        by1 = min(H - 1, by0 + bh - 1)
        if by0 > by1:
            continue
        for oi in range(order.shape[0]):
            i = order[oi]
            v = P[i, 1]; r = P[i, 5]
            y0 = max(by0, int(v - r)); y1 = min(by1, int(v + r))
            if y0 > y1:
                continue
            u = P[i, 0]; ca = P[i, 2]; cb = P[i, 3]; cc = P[i, 4]
            x0 = max(0, int(u - r)); x1 = min(W - 1, int(u + r))
            o = op[i]
            for py in range(y0, y1 + 1):
                dy = py - v
                for px in range(x0, x1 + 1):
                    t = T[py, px]
                    if t < 1e-4:
                        continue
                    dx = px - u
                    pw = 0.5*(ca*dx*dx + cc*dy*dy) + cb*dx*dy
                    if pw < 0:
                        continue
                    al = min(0.99, o*math.exp(-pw))
                    if al < 1.0/255.0:
                        continue
                    img[py, px, 0] += t*al*col[i, 0]
                    img[py, px, 1] += t*al*col[i, 1]
                    img[py, px, 2] += t*al*col[i, 2]
                    T[py, px] = t*(1 - al)
    return img


@njit(fastmath=True, cache=True)
def contrib_pass(P, order, op, W, H, acc):
    T = np.ones((H, W), np.float32)
    for oi in range(order.shape[0]):
        i = order[oi]
        u = P[i, 0]; v = P[i, 1]; ca = P[i, 2]; cb = P[i, 3]; cc = P[i, 4]; r = P[i, 5]
        x0 = max(0, int(u - r)); x1 = min(W - 1, int(u + r))
        y0 = max(0, int(v - r)); y1 = min(H - 1, int(v + r))
        o = op[i]
        for py in range(y0, y1 + 1):
            dy = py - v
            for px in range(x0, x1 + 1):
                t = T[py, px]
                if t < 1e-4:
                    continue
                dx = px - u
                pw = 0.5*(ca*dx*dx + cc*dy*dy) + cb*dx*dy
                if pw < 0:
                    continue
                al = min(0.99, o*math.exp(-pw))
                if al < 1.0/255.0:
                    continue
                w = t*al
                if w > acc[i]:
                    acc[i] = w
                T[py, px] = t*(1 - al)


def to_srgb(lin):
    lin = np.clip(lin, 0, 1)
    return np.where(lin <= 0.0031308, lin*12.92, 1.055*np.power(lin, 1/2.4) - 0.055)


def trajectory(kind, n, ox, oy, oz):
    ts = np.linspace(0, 1, n, endpoint=False)
    if kind == "rotate":
        return [np.array([ox*math.sin(2*math.pi*t), oy*math.cos(2*math.pi*t), 0.0]) for t in ts]
    if kind == "swipe":
        return [np.array([ox*math.sin(2*math.pi*t), 0.0, 0.0]) for t in ts]
    if kind == "dolly":
        return [np.array([ox*math.sin(2*math.pi*t), 0.0, oz*(1-math.cos(2*math.pi*t))/2]) for t in ts]
    raise ValueError(kind)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("ply"); ap.add_argument("out")
    ap.add_argument("--disp", type=float, default=0.04)
    ap.add_argument("--zoom", type=float, default=0.15)
    ap.add_argument("--traj", default="rotate")
    ap.add_argument("--frames", type=int, default=120)
    ap.add_argument("--size", type=int, default=0)
    ap.add_argument("--still", type=int, default=-1, help="render only this frame index to PNG")
    ap.add_argument("--keep", type=float, default=1.0, help="keep this fraction of gaussians (prune by opacity*footprint)")
    a = ap.parse_args()
    m, s, q, col, op, f, W, H = load_gsz(a.ply) if a.ply.endswith(".gsz") else load(a.ply)
    z = m[:, 2][m[:, 2] > 0]
    zmin, zfocus = np.quantile(z, [0.001, 0.1])
    k = (a.size / W) if a.size else 1.0
    Wr, Hr = int(round(W*k)) // 2 * 2, int(round(H*k)) // 2 * 2
    fx = fy = np.float32(f*k); cx = np.float32((Wr-1)/2); cy = np.float32((Hr-1)/2)
    diag = math.sqrt((W/f)**2 + (H/f)**2)
    lat = a.disp*diag*zmin
    look = np.array([0.0, 0.0, max(2.0, zfocus)])
    eyes = trajectory(a.traj, a.frames, lat, lat, a.zoom*zmin)
    if a.keep < 1.0:
        acc = np.zeros(len(op), np.float32)
        for e in trajectory("rotate", 8, lat * 1.25, lat * 1.25, 0) + [np.zeros(3)]:
            Rv, tv = view_matrix(e, look)
            P = project(m, s, q, Rv, tv, fx, fy, cx, cy, Wr, Hr)
            vis = np.nonzero(P[:, 7] > 0)[0]
            contrib_pass(P, vis[np.argsort(P[vis, 6], kind="stable")], op, Wr, Hr, acc)
        idx = np.argsort(-acc)[: int(len(op) * a.keep)]
        m, s, q, col, op = m[idx], s[idx], q[idx], col[idx], op[idx]
    print(f"{m.shape[0]} gaussians, {W}x{H}->{Wr}x{Hr}, f={f:.0f}, zmin={zmin:.2f} focus={zfocus:.2f} offset={lat:.3f}m", flush=True)
    frames = range(a.frames) if a.still < 0 else [a.still]
    wr = None if a.still >= 0 else iio.get_writer(a.out, fps=30, quality=8, macro_block_size=2)
    t0 = time.time()
    for fi in frames:
        Rv, tv = view_matrix(eyes[fi], look)
        P = project(m, s, q, Rv, tv, fx, fy, cx, cy, Wr, Hr)
        vis = np.nonzero(P[:, 7] > 0)[0]
        order = vis[np.argsort(P[vis, 6], kind="stable")]
        img = (to_srgb(raster(P, order, col, op, Wr, Hr))*255 + 0.5).astype(np.uint8)
        if wr is None:
            iio.imwrite(a.out, img)
        else:
            wr.append_data(img)
    if wr is not None:
        wr.close()
    print(f"rendered {len(frames)} frames in {time.time()-t0:.1f}s", flush=True)


if __name__ == "__main__":
    main()
