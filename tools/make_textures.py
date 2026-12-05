"""Makes the tiling surface textures (albedo + normal) used on the town and the rooms. Run: python3 tools/make_textures.py"""
import numpy as np
from PIL import Image
import os
N = 512
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "tex")
rng = np.random.default_rng(7)


def fnoise(scale, size=N, seed=None):
    """Tileable smooth noise in 0..1 made by filtering white noise in the frequency domain."""
    r = np.random.default_rng(seed) if seed is not None else rng
    w = r.standard_normal((size, size))
    f = np.fft.fft2(w)
    fy = np.fft.fftfreq(size)[:, None]
    fx = np.fft.fftfreq(size)[None, :]
    d = np.sqrt(fx * fx + fy * fy) + 1e-6
    f *= 1.0 / (d ** scale)
    f[0, 0] = 0
    out = np.real(np.fft.ifft2(f))
    out -= out.min()
    return out / out.max()


def fine(size=N):
    return rng.random((size, size))


def save(name, height, colour, extra_rough=None, strength=2.0):
    """colour: (N,N,3) 0..1 albedo; height drives the normal map."""
    img = (np.clip(colour, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(img).save(os.path.join(OUT, name + ".png"))
    gx = np.roll(height, -1, 1) - np.roll(height, 1, 1)
    gy = np.roll(height, -1, 0) - np.roll(height, 1, 0)
    nx, ny = -gx * strength * 8, -gy * strength * 8
    nz = np.ones_like(nx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    n = np.stack([nx / ln, ny / ln, nz / ln], -1) * 0.5 + 0.5
    Image.fromarray((n * 255).astype(np.uint8)).save(os.path.join(OUT, name + "_n.png"))


def grey(v, lo=0.55, hi=1.0):
    v = lo + (hi - lo) * v
    return np.stack([v, v, v], -1)


# brick: rows of bricks offset by half, with mortar
rows, cols = 16, 8
bh, bw = N // rows, N // cols
h = np.zeros((N, N))
shade = np.zeros((N, N))
for r in range(rows):
    off = (bw // 2) if r % 2 else 0
    for c in range(cols + 1):
        x0 = (c * bw - off) % N
        tone = rng.uniform(0.7, 1.0)
        for y in range(r * bh + 2, (r + 1) * bh - 1):
            for x in range(x0 + 2, x0 + bw - 2):
                h[y, x % N] = 1.0
                shade[y, x % N] = tone
grain = fnoise(1.5, seed=1) * 0.5 + fine() * 0.5
col = np.where(h[..., None] > 0, grey(shade * 0.8 + grain * 0.2, 0.55, 1.0), np.array([0.78, 0.76, 0.72])[None, None, :])
col = col * (0.9 + 0.1 * grain[..., None])
save("brick", h * 0.8 + grain * 0.15, col, strength=1.6)

# plaster / stucco
g = fnoise(1.2, seed=2) * 0.6 + fnoise(2.4, seed=3) * 0.25 + fine() * 0.15
save("plaster", g, grey(g, 0.82, 1.0), strength=1.2)

# roof tiles: scalloped rows
h = np.zeros((N, N))
tw, th = 64, 48
for y in range(N):
    row = y // th
    off = (tw // 2) if row % 2 else 0
    for x in range(N):
        u = ((x + off) % tw) / tw
        v = (y % th) / th
        h[y, x] = (0.6 + 0.4 * v) * (1 - 0.4 * abs(u - 0.5) * 2) - (0.25 if v < 0.1 else 0)
g = fnoise(2, seed=4)
col = grey(h * 0.55 + g * 0.45, 0.45, 1.0)
save("roof", h + g * 0.2, col, strength=2.2)

# asphalt
g = fine() * 0.55 + fnoise(1.6, seed=5) * 0.45
specks = (rng.random((N, N)) > 0.985) * 0.35
save("asphalt", g, grey(np.clip(g + specks, 0, 1), 0.6, 1.0), strength=1.0)

# concrete / pavement slabs with joints
g = fnoise(1.4, seed=6) * 0.5 + fine() * 0.3 + fnoise(3, seed=8) * 0.2
slab = np.ones((N, N))
for k in (0, N // 2):
    slab[k:k + 3, :] = 0.55
    slab[:, k:k + 3] = 0.55
save("concrete", g * slab, grey(g, 0.78, 1.0) * slab[..., None], strength=1.4)

# grass
g = fine() * 0.5 + fnoise(1.0, seed=9) * 0.35 + fnoise(2.5, seed=10) * 0.15
col = np.stack([0.7 + 0.3 * g, 0.85 + 0.15 * g, 0.55 + 0.3 * g], -1)
save("grass", g, col, strength=1.0)

# wooden floor planks
h = np.zeros((N, N))
col = np.zeros((N, N, 3))
pw = N // 6
for p in range(6):
    tone = rng.uniform(0.75, 1.0)
    grain = fnoise(0.8, seed=20 + p)
    streak = np.sin((np.arange(N)[:, None] * 0.04) + fnoise(2, seed=30 + p) * 9) * 0.5 + 0.5
    for y in range(N):
        pass
    xs = slice(p * pw + 2, (p + 1) * pw - 1)
    base = (tone * (0.8 + 0.2 * streak[:, :1]) * (0.85 + 0.15 * grain[:, xs]))
    col[:, xs, :] = np.stack([base, base * 0.9, base * 0.78], -1)
    h[:, xs] = 0.8
    # staggered end joints
    j = rng.integers(0, N)
    col[j:j + 2, xs, :] *= 0.6
col[col.sum(-1) == 0] = [0.3, 0.25, 0.2]
save("wood", h + fnoise(1.5, seed=40) * 0.1, col, strength=1.0)

# floor tiles
h = np.ones((N, N))
for k in range(0, N, N // 4):
    h[k:k + 4, :] = 0.2
    h[:, k:k + 4] = 0.2
g = fnoise(2.5, seed=11)
tone = np.zeros((N, N))
for i in range(4):
    for j in range(4):
        tone[i * 128:(i + 1) * 128, j * 128:(j + 1) * 128] = rng.uniform(0.9, 1.0)
col = grey(tone * (0.9 + 0.1 * g), 0.0, 1.0) * np.where(h[..., None] > 0.5, 1.0, 0.55)
save("tiles", h, col, strength=1.6)

# bare soil / bark-like
g = fnoise(1.3, seed=12) * 0.6 + fine() * 0.4
save("rough", g, grey(g, 0.65, 1.0), strength=1.5)
print("textures written to", os.path.abspath(OUT))
