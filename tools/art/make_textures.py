"""Paints every texture for the art spike (numpy + Pillow only; text uses Pillow's bundled Aileron font, CC0).
usage: .engine/venv/bin/python tools/art/make_textures.py"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
sys.path.insert(0, os.path.dirname(__file__))
import facelib as F

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures")
rng = np.random.default_rng(11)


def noise(h, w, cells, octaves=4, seed=0, tile=True):
    r = np.random.default_rng(seed)
    out = np.zeros((h, w)); amp = 1.0; tot = 0
    for o in range(octaves):
        cy, cx = max(1, int(cells[0] * 2 ** o)), max(1, int(cells[1] * 2 ** o))
        g = r.random((cy, cx))
        y = np.arange(h) / h * cy; x = np.arange(w) / w * cx
        y0 = y.astype(int); x0 = x.astype(int)
        fy = y - y0; fx = x - x0
        fy = fy * fy * (3 - 2 * fy); fx = fx * fx * (3 - 2 * fx)
        a = g[y0 % cy][:, x0 % cx]; b = g[y0 % cy][:, (x0 + 1) % cx]
        c = g[(y0 + 1) % cy][:, x0 % cx]; d = g[(y0 + 1) % cy][:, (x0 + 1) % cx]
        out += amp * ((a * (1 - fx) + b * fx) * (1 - fy[:, None]) + (c * (1 - fx) + d * fx) * fy[:, None])
        tot += amp; amp *= 0.55
    return out / tot


def normal_from(h, strength):
    gy, gx = np.gradient(h)
    n = np.dstack([-gx * strength, gy * strength, np.ones_like(h)])       # v points up
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def mix(a, b, t):
    return a * (1 - t[..., None]) + np.asarray(b, float) * t[..., None]


def save(name, rgb, h, rough, metal, emis, nstr):
    os.makedirs(OUT, exist_ok=True)
    Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).save(f"{OUT}/{name}_albedo.png")
    Image.fromarray(normal_from(h, nstr)).save(f"{OUT}/{name}_normal.png")
    orm = np.dstack([emis, rough, metal])
    Image.fromarray((np.clip(orm, 0, 1) * 255).astype(np.uint8)).save(f"{OUT}/{name}_orm.png")
    print("painted", name, rgb.shape)


def font(sz):
    return ImageFont.load_default(sz)


def cracks(h, w, n, seed, length=160):
    im = Image.new("L", (w, h), 0); d = ImageDraw.Draw(im); r = np.random.default_rng(seed)
    for _ in range(n):
        x, y, a = r.uniform(0, w), r.uniform(0, h), r.uniform(0, 6.28)
        for k in range(int(length * r.uniform(0.3, 1))):
            a += r.normal(0, 0.35); nx, ny = x + np.cos(a) * 4, y + np.sin(a) * 4
            d.line((x, y, nx, ny), fill=255, width=2 if k < 12 else 1); x, y = nx, ny
            if r.random() < 0.03: a += r.choice([-1, 1]) * 0.9
    return np.asarray(im) / 255.0


def newsprint(h, w, seed):
    """torn strips of unreadable print, for papier-mache"""
    r = np.random.default_rng(seed)
    base = Image.new("L", (w, h), 226)
    words = ["NOTICE", "please wait", "the queue", "sleep", "RETURN", "seat", "page 4", "no one", "behind you", "ticket", "hours", "late"]
    for _ in range(170):
        sw, sh = int(r.integers(90, 260)), int(r.integers(34, 74))
        st = Image.new("L", (sw, sh), int(r.integers(196, 246))); d = ImageDraw.Draw(st)
        y = 2
        while y < sh:
            fs = int(r.integers(9, 13)) if r.random() < 0.85 else 24
            line = " ".join(r.choice(words) for _ in range(9))
            d.text((-int(r.integers(0, 40)), y), line, fill=int(r.integers(70, 130)), font=font(fs)); y += fs + 2
        m = Image.new("L", (sw, sh), 255)
        st = st.rotate(float(r.uniform(-35, 35)), expand=True, fillcolor=0); m = m.rotate(0)
        mask = st.point(lambda v: 255 if v > 0 else 0)
        base.paste(st, (int(r.integers(-60, w)), int(r.integers(-40, h))), mask)
    return np.asarray(base) / 255.0


# ------------------------------------------------------------------------------------------------ heads
def swatches(rgb, rough, emis, style, S):
    """strip above the face: [eye][teeth][dark][hair][strap][spare]   each S/8 square"""
    k = S // 8
    yy, xx = np.mgrid[0:k, 0:k] / (k - 1) * 2 - 1
    rr = np.hypot(xx, yy)
    cells = np.zeros((k, S, 3)); cr = np.full((k, S), 0.35)
    if style == "doll":
        eye = np.ones((k, k, 3)) * [0.012, 0.010, 0.014]
    else:
        iris = [0.30, 0.42, 0.40] if style == "clerk" else [0.55, 0.16, 0.05]
        eye = np.ones((k, k, 3)) * [0.93, 0.89, 0.80]
        vein = noise(k, k, (7, 7), 3, 5)
        eye = mix(eye, [0.72, 0.30, 0.24], np.clip((vein - 0.58) * 5, 0, 0.5) * F.sstep(0.25, 0.9, rr))
        eye = mix(eye, iris, F.sstep(0.30, 0.27, rr)); eye = mix(eye, [0.1, 0.12, 0.12], F.sstep(0.31, 0.29, rr) * F.sstep(0.24, 0.29, rr))
        eye = mix(eye, [0.01, 0.01, 0.01], F.sstep(0.075, 0.06, rr))            # pin-prick pupils
    cells[:, 0:k] = eye; cr[:, 0:k] = 0.08
    t = noise(k, k, (3, 9), 3, 8)
    cells[:, k:2 * k] = mix(np.ones((k, k, 3)) * [0.86, 0.80, 0.62], [0.50, 0.38, 0.20], np.clip(t * 1.3 - 0.4, 0, 1)); cr[:, k:2 * k] = 0.3
    cells[:, 2 * k:3 * k] = [0.045, 0.006, 0.008]; cr[:, 2 * k:3 * k] = 0.5
    hr = noise(k, k, (2, 60), 3, 9)[..., None]
    cells[:, 3 * k:4 * k] = np.array([0.10, 0.075, 0.055]) * (0.5 + hr); cr[:, 3 * k:4 * k] = 0.42
    cells[:, 4 * k:5 * k] = np.array([0.42, 0.33, 0.22]) * (0.7 + 0.5 * noise(k, k, (40, 4), 2, 3)[..., None]); cr[:, 4 * k:5 * k] = 0.9
    cells[:, 5 * k:6 * k] = np.array([0.60, 0.50, 0.30]); cr[:, 5 * k:6 * k] = 0.9
    rgb[:k] = cells; rough[:k] = cr


def head(style, S=1024):
    H = int(S * F.FACE_V)
    v = 1 - (np.arange(H) + 0.5) / H
    t = ((np.arange(S) + 0.5) / S * 2 - 1) * F.PI
    T, V = np.meshgrid(t, v)
    az = F.az_of(T); el = F.el_of(style, az, V)
    ea, ee, er = F.EYES[style]; m = F.mouth_el(style, az); p = F.STYLES[style]
    n1 = noise(H, S, (6, 6), 5, 21); n2 = noise(H, S, (60, 60), 3, 22)
    front = F.sstep(1.9, 1.2, np.abs(az))
    line = np.exp(-((el - m) / 0.018) ** 2) * F.sstep(p["w"] + 0.03, p["w"] - 0.03, np.abs(az))
    sock = sum(F.G(az, el, s * ea, ee, 0.17, 0.12) for s in (-1, 1))
    if style == "doll":
        rgb = np.ones((H, S, 3)) * [0.90, 0.83, 0.74]
        rgb = mix(rgb, [0.76, 0.66, 0.54], np.clip((n1 - 0.5) * 2.2, 0, 1) * 0.5)
        for s in (-1, 1):
            rgb = mix(rgb, [0.80, 0.30, 0.22], 0.75 * F.G(az, el, s * 0.60, -0.20, 0.15, 0.13))       # painted cheeks
            for k in range(5):                                                                          # painted lashes
                a0 = s * (ea + (k - 2) * 0.075); lash = np.exp(-((az - a0 - s * (k - 2) * 0.10 * (el - ee)) / 0.008) ** 2) * F.sstep(ee + 0.12, ee + 0.15, el) * F.sstep(ee + 0.27, ee + 0.22, el)
                rgb = mix(rgb, [0.06, 0.04, 0.05], lash * 0.9)
            brow = np.exp(-((el - (ee + 0.36 + 0.10 * np.cos((np.abs(az) - ea) * 5))) / 0.014) ** 2) * F.sstep(0.24, 0.20, np.abs(az - s * ea))
            rgb = mix(rgb, [0.16, 0.09, 0.07], brow * 0.85)
        rgb = mix(rgb, [0.05, 0.02, 0.03], np.clip(sock * 1.25 - 0.28, 0, 1) * 0.92)
        lips = np.exp(-(np.abs(az) / 0.13) ** 2) * np.exp(-((el - m) / 0.062) ** 2)
        rgb = mix(rgb, [0.55, 0.05, 0.06], np.clip(lips * 1.7, 0, 1))
        hair = F.sstep(0.80, 0.84, el + 0.05 * np.cos(az * 3) - 0.75 * F.sstep(1.1, 1.8, np.abs(az)) * -1)
        rgb = mix(rgb, [0.12, 0.075, 0.05], hair); rough = np.full((H, S), 0.22) + 0.35 * hair
        c = cracks(H, S, 9, 4); h = -c * 1.3 + n1 * 0.6
        rgb = mix(rgb, [0.16, 0.10, 0.08], c * 0.9)
        # one missing flake beside an eye
        flake = F.sstep(0.085, 0.07, np.hypot(az - 0.78, el - 0.30) + (n1 - 0.5) * 0.12)
        rgb = mix(rgb, [0.28, 0.20, 0.15], flake); h -= flake * 2; nstr = 2.2
    elif style == "mask":
        np_ = newsprint(H, S, 3)
        rgb = np.ones((H, S, 3)) * [0.87, 0.80, 0.66] * (0.35 + 0.65 * np_[..., None])
        wash = F.sstep(0.30, 0.62, n1) * 0.72
        rgb = mix(rgb, [0.85, 0.78, 0.65], wash)                                                        # uneven white wash over the print
        for s in (-1, 1):
            rgb = mix(rgb, [0.72, 0.26, 0.12], 0.65 * F.sstep(0.16, 0.12, np.hypot(az - s * 0.66, (el + 0.12) * 1.2) + (n2 - .5) * 0.04))
            hole = F.sstep(1.0, 0.82, np.hypot((az - s * ea) / 0.175, (el - ee + 0.05 * np.abs(az)) / 0.075))
            rim = F.sstep(1.45, 1.0, np.hypot((az - s * ea) / 0.175, (el - ee) / 0.075))
            rgb = mix(rgb, [0.22, 0.14, 0.09], rim * 0.75); rgb = mix(rgb, [0.004, 0.003, 0.004], hole)
        band = np.exp(-((el - m) / 0.05) ** 2) * F.sstep(p["w"] + 0.06, p["w"] - 0.02, np.abs(az))
        rgb = mix(rgb, [0.42, 0.05, 0.04], band * 0.85)                                                 # smeared painted lips, far too wide
        hair = np.zeros((H, S))
        edge = np.exp(-((np.abs(az) - 1.55) / 0.03) ** 2)
        rgb = mix(rgb, [0.20, 0.13, 0.08], edge * 0.8)
        back = F.sstep(1.55, 1.60, np.abs(az))                                                          # behind the mask: cloth sack head
        cloth = np.ones((H, S, 3)) * [0.34, 0.25, 0.17] * (0.75 + 0.5 * noise(H, S, (120, 120), 2, 6)[..., None])
        rgb = rgb * (1 - back[..., None]) + cloth * back[..., None]
        rough = np.full((H, S), 0.88); h = np_ * 0.6 + n1 * 3.0; c = cracks(H, S, 5, 14)
        rgb = mix(rgb, [0.25, 0.17, 0.11], c * 0.7); nstr = 2.0
        drip = np.clip(noise(H, S, (2, 46), 3, 31) - 0.60, 0, 1) * 5 * F.sstep(ee, ee - 0.45, el) * F.sstep(0.2, 0.0, np.abs(np.abs(az) - ea)) * front
        rgb = mix(rgb, [0.05, 0.04, 0.05], np.clip(drip, 0, 0.8))                                       # ink tears
    else:
        rgb = np.ones((H, S, 3)) * [0.74, 0.61, 0.50]
        rgb = mix(rgb, [0.60, 0.50, 0.44], F.sstep(0.45, 0.7, n1) * 0.6); rgb = mix(rgb, [0.66, 0.36, 0.30], np.clip(n2 * 1.6 - 0.85, 0, 1) * 0.5)
        rgb = mix(rgb, [0.34, 0.20, 0.23], np.clip(sock * 1.2, 0, 1) * 0.75)                              # bruised, sleepless eyes
        rgb = mix(rgb, [0.72, 0.38, 0.32], 0.5 * F.G(az, el, 0, -0.14, 0.12, 0.09))
        lips = np.exp(-((el - m) / 0.035) ** 2) * F.sstep(p["w"] + 0.02, p["w"] - 0.08, np.abs(az))
        rgb = mix(rgb, [0.46, 0.24, 0.24], lips * 0.8)
        for s in (-1, 1):                                                                              # smile creases, forehead lines
            cr = np.exp(-((np.abs(az) - (0.30 + (ee - el) * 0.50)) / 0.016) ** 2) * F.sstep(-0.08, -0.18, el) * F.sstep(-0.62, -0.5, el)
            rgb = mix(rgb, [0.40, 0.26, 0.22], cr * 0.5)
        for k in range(4):
            rgb = mix(rgb, [0.45, 0.31, 0.26], 0.45 * np.exp(-((el - 0.50 - k * 0.07 - 0.015 * np.sin(az * 9 + k)) / 0.008) ** 2) * F.sstep(0.6, 0.35, np.abs(az)))
        stub = np.clip(noise(H, S, (200, 200), 1, 44) * 2 - 1.0, 0, 1) * F.sstep(-0.25, -0.5, el) * front
        rgb = mix(rgb, [0.16, 0.13, 0.12], stub * 0.7)
        hl = 0.86 - 0.95 * F.sstep(0.95, 1.5, np.abs(az)) + 0.04 * np.sin(az * 17)
        hair = F.sstep(hl, hl + 0.05, el); strands = noise(H, S, (2, 160), 3, 17)
        rgb = rgb * (1 - hair[..., None]) + (np.array([0.13, 0.10, 0.075]) * (0.4 + 1.2 * strands[..., None])) * hair[..., None]
        rough = 0.42 + 0.15 * n2; rough = rough * (1 - hair) + 0.40 * hair; h = n2 * 0.7 + n1 + hair * strands * 2; nstr = 1.8
    if style != "mask":
        rgb = mix(rgb, [0.04, 0.005, 0.01], line * 0.95)
    else:
        rgb = mix(rgb, [0.03, 0.004, 0.006], line)
    h = h - line * 2
    ink = F.sstep(0.70, 0.78, noise(H, S, (5, 5), 4, 77)) * 0.5
    rgb = mix(rgb, [0.06, 0.05, 0.08], ink * 0.6)
    full = np.zeros((S, S, 3)); fr = np.full((S, S), 0.5); fh = np.zeros((S, S)); em = np.zeros((S, S))
    full[S - H:] = rgb; fr[S - H:] = rough; fh[S - H:] = h
    swatches(full, fr, em, style, S)
    save("head_" + style, full, fh, fr, np.zeros((S, S)), em, nstr)


# ------------------------------------------------------------------------------------------------ body atlas
# regions in uv (u0, v0, u1, v1), v up. Keep in sync with REG in meshlib.py
REG = {"jacket": (0, 0, .5, .5), "trousers": (.5, 0, 1, .5), "bib": (.5, .5, .75, .78), "sleeve": (0, .5, .5, .75),
       "glove": (0, .75, .25, 1), "shoe": (.25, .75, .375, .875), "shirt": (.375, .75, .5, .875), "stuff": (.25, .875, .375, 1), "ticket": (.375, .875, .5, 1),
       "bibback": (.75, .5, 1, .78)}


def region(S, k):
    u0, v0, u1, v1 = REG[k]
    return slice(round(S * (1 - v1)), round(S * (1 - v0))), slice(round(S * u0), round(S * u1))


def fabric(h, w, col, seed, stripe=None):
    yy, xx = np.mgrid[0:h, 0:w]
    weave = (np.sin(xx * 1.5 + yy * 0.75) * np.sin(yy * 1.5)) * 0.06
    big = noise(h, w, (4, 4), 4, seed); fine = noise(h, w, (90, 90), 2, seed + 1)
    rgb = np.ones((h, w, 3)) * col * (0.72 + 0.42 * big + 0.22 * (fine - 0.5) + weave)[..., None]
    if stripe is not None:
        s = np.exp(-(((xx % stripe) - stripe / 2) / 1.6) ** 2); rgb = mix(rgb, np.array(col) * 1.55, s * 0.35)
    stain = F.sstep(0.60, 0.72, noise(h, w, (3, 3), 4, seed + 2)); rgb = mix(rgb, np.array(col) * 0.38, stain * 0.65)
    folds = noise(h, w, (5, 9), 2, seed + 3)
    return rgb, weave * 5 + folds * 9 + fine * 0.7


def body(S=2048):
    rgb = np.zeros((S, S, 3)); h = np.zeros((S, S)); ro = np.full((S, S), 0.85); me = np.zeros((S, S)); em = np.zeros((S, S))

    def put(k, c, hh, r, e=None):
        a, b = region(S, k); rgb[a, b] = c; h[a, b] = hh; ro[a, b] = r
        if e is not None: em[a, b] = e
    # jacket torso: u 0.5 = front centre
    a, b = region(S, "jacket"); H, W = a.stop - a.start, b.stop - b.start
    c, hh = fabric(H, W, [0.47, 0.27, 0.12], 1, 34)
    u = np.linspace(-1, 1, W)[None, :].repeat(H, 0); v = np.linspace(1, 0, H)[:, None].repeat(W, 1)
    vw = 0.30 * F.sstep(0.45, 0.95, v); vee = F.sstep(vw + 0.004, vw - 0.004, np.abs(u)) * (v > 0.45)
    shirt = np.ones((H, W, 3)) * [0.76, 0.70, 0.56] * (0.8 + 0.3 * noise(H, W, (8, 8), 3, 9)[..., None])
    c = c * (1 - vee[..., None]) + shirt * vee[..., None]
    tw = 0.035 + 0.03 * F.sstep(0.9, 0.5, v); tie = F.sstep(tw + .003, tw - .003, np.abs(u)) * (v > 0.42)
    stripes = (np.sin((u * 60 + v * 70) * 2) > 0.3)[..., None]
    c = np.where(tie[..., None] > 0.5, np.where(stripes, [0.20, 0.07, 0.07], [0.34, 0.11, 0.08]), c)
    lap = np.exp(-((np.abs(u) - vw - 0.10 * F.sstep(0.45, 0.8, v)) / 0.006) ** 2) * (v > 0.42) * (v < 0.95)
    edge = np.exp(-((np.abs(u) - vw) / 0.005) ** 2) * (v > 0.42); seam = np.exp(-(u / 0.004) ** 2) * (v < 0.46)
    c = mix(c, [0.10, 0.055, 0.03], np.clip(lap + edge + seam, 0, 1) * 0.8); hh -= (lap + edge + seam) * 8
    for vb in (0.18, 0.36):
        bt = F.sstep(0.030, 0.026, np.hypot((u - 0.045) * 1.0, (v - vb) * 1.4)); c = mix(c, [0.07, 0.05, 0.04], bt); hh += bt * 7
    for s in (-1, 1):
        pk = (np.abs(np.abs(u - s * 0.34) - 0.13) < 0.005) * (v < 0.28) * (v > 0.06) + (np.abs(v - 0.28) < 0.006) * (np.abs(u - s * 0.34) < 0.13)
        c = mix(c, [0.10, 0.055, 0.03], np.clip(pk, 0, 1) * 0.7)
    c *= (0.62 + 0.38 * F.sstep(0.0, 0.35, v))[..., None]
    put("jacket", c, hh, 0.9)
    a, b = region(S, "sleeve"); H, W = a.stop - a.start, b.stop - b.start
    c, hh = fabric(H, W, [0.47, 0.27, 0.12], 31, 34); v = np.linspace(1, 0, H)[:, None]
    c = mix(c, [0.30, 0.20, 0.12], (np.exp(-((v - 0.45) / 0.09) ** 2) * 0.5).repeat(W, 1) * noise(H, W, (5, 5), 3, 4)); put("sleeve", c, hh, 0.9)
    a, b = region(S, "trousers"); H, W = a.stop - a.start, b.stop - b.start
    c, hh = fabric(H, W, [0.20, 0.155, 0.12], 51); v = np.linspace(1, 0, H)[:, None]; u = np.linspace(-1, 1, W)[None, :]
    c = mix(c, [0.34, 0.27, 0.21], np.exp(-(u / 0.02) ** 2).repeat(H, 0) * 0.5); c = mix(c, [0.30, 0.25, 0.20], F.sstep(0.16, 0.0, v).repeat(W, 1) * noise(H, W, (8, 8), 3, 2)); put("trousers", c, hh, 0.92)
    # gloves: cream cotton, ink on the fingertips (region v up = toward the fingertips)
    a, b = region(S, "glove"); H, W = a.stop - a.start, b.stop - b.start
    yy, xx = np.mgrid[0:H, 0:W]; knit = np.sin(xx * 1.1) * np.sin(yy * 1.1)
    c = np.ones((H, W, 3)) * [0.84, 0.77, 0.61] * (0.80 + 0.25 * noise(H, W, (6, 6), 4, 61) + knit * 0.04)[..., None]
    v = np.linspace(1, 0, H)[:, None].repeat(W, 1); n = noise(H, W, (9, 9), 4, 62)
    c = mix(c, [0.05, 0.05, 0.10], F.sstep(0.50, 0.66, n * 0.62 + F.sstep(0.45, 1.0, v) * 0.38) * 0.88)
    c = mix(c, [0.40, 0.31, 0.20], F.sstep(0.5, 0.75, noise(H, W, (4, 4), 3, 63)) * 0.45)
    put("glove", c, knit * 0.8 + n * 3, 0.95)
    a, b = region(S, "shoe"); H, W = a.stop - a.start, b.stop - b.start
    n = noise(H, W, (6, 6), 4, 71); put("shoe", np.ones((H, W, 3)) * [0.085, 0.06, 0.05] * (0.6 + 0.9 * n[..., None]), n * 2, 0.38)
    a, b = region(S, "shirt"); H, W = a.stop - a.start, b.stop - b.start
    n = noise(H, W, (6, 6), 4, 72); put("shirt", np.ones((H, W, 3)) * [0.76, 0.70, 0.56] * (0.75 + 0.35 * n[..., None]), n * 2, 0.9)
    a, b = region(S, "stuff"); H, W = a.stop - a.start, b.stop - b.start                                  # cut ends: straw, string, wadding
    im = Image.new("RGB", (W, H), (96, 62, 24)); d = ImageDraw.Draw(im)
    for _ in range(1500):
        x, y, an = rng.uniform(0, W), rng.uniform(0, H), rng.uniform(0, 3.14); l = rng.uniform(8, 34); f = rng.uniform(0.55, 1.15)
        d.line((x, y, x + np.cos(an) * l, y + np.sin(an) * l), fill=(int(214 * f), int(166 * f), int(84 * f)), width=int(rng.integers(1, 3)))
    st = np.asarray(im) / 255.0; put("stuff", st, st.mean(2) * 8, 1.0)
    a, b = region(S, "ticket"); H, W = a.stop - a.start, b.stop - b.start
    im = Image.new("RGB", (W, H), (236, 214, 168)); d = ImageDraw.Draw(im)
    d.text((W / 2, H * .22), "YOUR NUMBER", font=font(28), fill=(80, 40, 30), anchor="mm"); d.text((W / 2, H * .58), "048", font=font(112), fill=(150, 30, 20), anchor="mm")
    put("ticket", np.asarray(im) / 255.0, np.zeros((H, W)), 0.9)
    # the bib
    a, b = region(S, "bib"); H, W = a.stop - a.start, b.stop - b.start
    im = Image.new("L", (W, H), 0); d = ImageDraw.Draw(im)
    d.rectangle((16, 16, W - 17, H - 17), outline=255, width=7)
    d.text((W / 2, H * .13), "NOW SERVING", font=font(54), fill=255, anchor="mm"); d.line((40, H * .20, W - 40, H * .20), fill=255, width=5)
    d.text((W / 2, H * .53), "47", font=font(330), fill=255, anchor="mm", stroke_width=9, stroke_fill=255)
    d.text((W / 2, H * .90), "PLEASE WAIT TO BE CALLED", font=font(28), fill=255, anchor="mm")
    ink = np.asarray(im) / 255.0 * F.sstep(0.22, 0.40, noise(H, W, (30, 30), 3, 81))
    n = noise(H, W, (5, 5), 5, 82)
    c = np.ones((H, W, 3)) * [0.90, 0.80, 0.58] * (0.74 + 0.36 * n[..., None]); c = mix(c, [0.45, 0.28, 0.13], F.sstep(0.58, 0.70, noise(H, W, (3, 3), 4, 83)) * 0.6)
    c = mix(c, [0.70, 0.13, 0.04], ink * 0.95)
    for f in (0.36, 0.69):
        crease = np.exp(-((np.linspace(0, 1, H) - f) / 0.004) ** 2)[:, None].repeat(W, 1); c *= (1 - 0.18 * crease)[..., None]; n = n - crease * 0.25
    put("bib", c, n * 6, 0.9, 0.35 + 0.65 * ink)
    a2, b2 = region(S, "bibback"); rgb[a2, b2] = np.array([0.80, 0.71, 0.52]) * (0.75 + 0.35 * noise(H, W, (5, 5), 4, 84)[..., None]); em[a2, b2] = 0.2
    save("jumper_body", rgb, h, ro, me, em, 1.1)


# ------------------------------------------------------------------------------------------------ first-person arms + weapons atlas
# regions: glove (big), sleeve, shirt cuff, steel, brass, dark metal, leather, usher glove, usher sleeve
def arms(S=2048):
    rgb = np.zeros((S, S, 3)); h = np.zeros((S, S)); ro = np.full((S, S), 0.85); me = np.zeros((S, S)); em = np.zeros((S, S))

    def put(x0, y0, x1, y1, c, hh, r, m=0.0, e=0.0):                      # in units of S/8, y from the TOP
        k = S // 8; a = slice(y0 * k, y1 * k); b = slice(x0 * k, x1 * k); rgb[a, b] = c; h[a, b] = hh; ro[a, b] = r; me[a, b] = m; em[a, b] = e
    k = S // 8
    def glove(H, W, col, seed, ink):
        yy, xx = np.mgrid[0:H, 0:W]; knit = np.sin(xx * 0.8) * np.sin(yy * 0.8)
        v = np.linspace(1, 0, H)[:, None].repeat(W, 1); u = np.linspace(0, 1, W)[None].repeat(H, 0)
        n = noise(H, W, (9, 9), 5, seed)
        c = np.ones((H, W, 3)) * col * (0.84 + 0.22 * noise(H, W, (5, 5), 4, seed + 1) + knit * 0.035)[..., None]
        if ink:
            c = mix(c, [0.045, 0.045, 0.10], F.sstep(0.535, 0.66, n * 0.66 + F.sstep(0.55, 1.0, v) * 0.30) * 0.9)
            c = mix(c, [0.46, 0.35, 0.22], F.sstep(0.52, 0.75, noise(H, W, (4, 4), 3, seed + 2)) * 0.40)
            for _ in range(26):                                              # ink flecks
                cx, cy, r = rng.uniform(0, 1), rng.uniform(0, 1), rng.uniform(.004, .022); c = mix(c, [0.05, 0.05, 0.11], F.sstep(r, r * .6, np.hypot(u - cx, v - cy) + (n - .5) * .02) * 0.85)
        return c, knit * 1.0 + n * 4 + noise(H, W, (14, 3), 3, seed + 5) * 7
    c, hh = glove(3 * k, 3 * k, [0.86, 0.79, 0.63], 101, True); put(0, 0, 3, 3, c, hh, 0.95)
    c, hh = glove(3 * k, 3 * k, [0.95, 0.94, 0.90], 141, False); put(3, 0, 6, 3, c, hh, 0.8)
    c, hh = fabric(3 * k, 4 * k, [0.15, 0.17, 0.20], 111, 40); put(0, 3, 4, 6, c, hh, 0.92)
    c, hh = fabric(3 * k, 4 * k, [0.17, 0.030, 0.045], 121); put(4, 3, 8, 6, c, hh, 0.80)               # the Usher's oxblood sleeve
    n = noise(k, 2 * k, (5, 5), 4, 131); put(6, 0, 8, 1, np.ones((k, 2 * k, 3)) * [0.83, 0.80, 0.72] * (0.8 + 0.25 * n[..., None]), n * 3, 0.9)
    n = noise(k, 4 * k, (60, 3), 4, 132); sc = F.sstep(0.60, 0.72, noise(k, 4 * k, (8, 14), 4, 133))
    c = np.ones((k, 4 * k, 3)) * [0.80, 0.82, 0.84] * (0.82 + 0.25 * n[..., None]); c = mix(c, [0.08, 0.07, 0.12], sc * 0.6)
    im = Image.new("L", (4 * k, k), 0); ImageDraw.Draw(im).text((2 * k, k / 2), "A P P E A L", font=font(110), fill=255, anchor="mm"); eng = np.asarray(im) / 255.0
    c = mix(c, [0.12, 0.10, 0.10], eng * 0.8); put(0, 6, 4, 7, c, n * 0.8 - eng * 3, 0.26 + 0.4 * sc, 0.95)                                       # blade steel
    n = noise(k, 2 * k, (8, 8), 4, 134); c = mix(np.ones((k, 2 * k, 3)) * [0.78, 0.56, 0.24] * (0.65 + 0.5 * n[..., None]), [0.10, 0.13, 0.09], F.sstep(.55, .75, n) * .6); put(4, 6, 6, 7, c, n * 3, 0.36 + .3 * n, 0.9)
    n = noise(k, 2 * k, (6, 12), 4, 135); c = np.ones((k, 2 * k, 3)) * [0.13, 0.125, 0.14] * (0.7 + 0.8 * n[..., None]); wear = F.sstep(0.62, 0.74, noise(k, 2 * k, (12, 12), 4, 139)); c = mix(c, [0.50, 0.46, 0.40], wear * 0.5); put(6, 6, 8, 7, c, n * 2, 0.38 + .2 * n, 0.85)
    yy, xx = np.mgrid[0:k, 0:2 * k]; wrap = np.sin((yy + xx * 0.6) * 0.16); n = noise(k, 2 * k, (6, 6), 4, 136)
    put(0, 7, 2, 8, np.ones((k, 2 * k, 3)) * [0.21, 0.085, 0.05] * (0.75 + 0.35 * wrap + 0.4 * n)[..., None], wrap * 5 + n * 2, 0.62)                # leather wrap
    n = noise(k, 2 * k, (3, 30), 4, 137); put(2, 7, 4, 8, np.ones((k, 2 * k, 3)) * [0.30, 0.15, 0.075] * (0.55 + 0.9 * n[..., None]), n * 4, 0.45)   # walnut
    im = Image.new("L", (2 * k, k), 0); ImageDraw.Draw(im).text((k, k / 2), "FINAL NOTICE", font=font(64), fill=255, anchor="mm"); t = np.asarray(im) / 255.0
    n = noise(k, 2 * k, (5, 5), 4, 138); c = mix(np.ones((k, 2 * k, 3)) * [0.88, 0.80, 0.62] * (0.8 + .25 * n[..., None]), [0.62, 0.08, 0.05], t * .9); put(4, 7, 6, 8, c, n * 2 - t, 0.9)
    put(6, 7, 7, 8, np.ones((k, k, 3)) * [1.0, 0.86, 0.5], np.zeros((k, k)), 0.5, 0.0, 1.0)                                                         # glow swatch
    put(7, 7, 8, 8, np.ones((k, k, 3)) * [0.02, 0.018, 0.02], np.zeros((k, k)), 0.6)                                                               # black
    put(6, 1, 8, 3, np.ones((2 * k, 2 * k, 3)) * [0.80, 0.60, 0.26], noise(2 * k, 2 * k, (6, 6), 3, 5) * 2, 0.35, 0.9)                              # buttons / trim brass
    save("fp_arms", rgb, h, ro, me, em, 1.0)


if __name__ == "__main__":
    for s in F.STYLES: head(s)
    body(); arms()


# ------------------------------------------------------------------------------------------------ splat decals (alpha = shape, white colour: tinted at runtime)
def splats(S=512):
    for k in range(4):
        r = np.random.default_rng(300 + k); im = Image.new("L", (S, S), 0); d = ImageDraw.Draw(im); c = S / 2
        for _ in range(26):
            a = r.uniform(0, 6.283); q = abs(r.normal(0, 0.11)) * S; rad = r.uniform(.03, .10) * S * (1 - q / S); d.ellipse((c + np.cos(a) * q - rad, c + np.sin(a) * q - rad, c + np.cos(a) * q + rad, c + np.sin(a) * q + rad), fill=255)
        for _ in range(int(r.integers(16, 26))):                                      # thrown streaks with a bead at the end
            a = r.uniform(0, 6.283); q0, q1 = .10 * S, r.uniform(.22, .47) * S
            for t in np.linspace(0, 1, 40):
                q = q0 + (q1 - q0) * t; w = (1 - t) * .020 * S + 1.5; x, y = c + np.cos(a) * q, c + np.sin(a) * q; d.ellipse((x - w, y - w, x + w, y + w), fill=255)
            w = r.uniform(.008, .022) * S; d.ellipse((x - w, y - w, x + w, y + w), fill=255)
        m = np.asarray(im.filter(ImageFilter.GaussianBlur(5))) / 255.0; m = F.sstep(0.42, 0.56, m + (noise(S, S, (14, 14), 3, 400 + k) - .5) * .35)
        out = np.dstack([np.ones((S, S, 3)), m]); Image.fromarray((out * 255).astype(np.uint8)).save(f"{OUT}/splat_{k}.png")
    # particle sheet 2x2: paper scrap, straw, ink drop, shard
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    d.polygon([(14, 22), (100, 10), (116, 60), (104, 112), (60, 102), (12, 112)], fill=(255, 250, 236, 255))
    for y in range(30, 100, 11): d.line((24, y, 24 + (y * 37) % 60 + 20, y), fill=(120, 112, 100, 255), width=3)
    for i in range(5): d.line((150 + i * 16, 18 + i * 5, 162 + i * 13, 112 - i * 4), fill=(255, 255, 255, 255), width=5)
    d.ellipse((34, 160, 94, 226), fill=(255, 255, 255, 255)); d.polygon([(40, 180), (64, 136), (88, 180)], fill=(255, 255, 255, 255))
    d.polygon([(150, 150), (200, 136), (240, 190), (196, 246), (160, 220)], fill=(255, 255, 255, 255)); im.save(f"{OUT}/scraps.png"); print("painted splats, scraps")


if __name__ == "__main__":
    splats()


# ------------------------------------------------------------------------------------------------ the Waiting Room kit (tiling, 1 tile = 2 m)
def world(S=1024):
    yy, xx = np.mgrid[0:S, 0:S]; u = xx / S; v = 1 - yy / S
    def grime(seed, lo=.5, hi=.8): return F.sstep(lo, hi, noise(S, S, (4, 4), 5, seed))
    Z = np.zeros((S, S))
    # carpet: worn institutional lozenges with gum and cigarette burns
    n = noise(S, S, (170, 170), 2, 501); big = noise(S, S, (4, 4), 5, 502); d = np.abs((u * 8) % 1 - .5) + np.abs((v * 8) % 1 - .5)
    c = np.ones((S, S, 3)) * [0.155, 0.215, 0.205] * (.62 + .5 * n + .35 * big)[..., None]
    c = mix(c, [0.36, 0.33, 0.20], (F.sstep(.06, .03, np.abs(d - .5)) + F.sstep(.10, .07, d)) * .65 * (.35 + .65 * n)); c = mix(c, [0.06, 0.07, 0.065], grime(503) * .75)
    for _ in range(26):
        x, y, r = rng.uniform(0, 1), rng.uniform(0, 1), rng.uniform(.004, .012); c = mix(c, [0.035, 0.033, 0.033], F.sstep(r, r * .6, np.hypot(u - x, v - y)))
    save("w_carpet", c, n * 2.5 + big * 2, .97 - grime(503) * .25, Z, Z, 1.2)
    # wall: green wallpaper. The wainscot/rail is done in the shader by height, so any wall box gets it
    n = noise(S, S, (5, 5), 5, 511); st = (np.sin(u * 2 * np.pi * 16) > .2); orn = F.sstep(.045, .03, np.abs(np.hypot((u * 8) % 1 - .5, ((v * 4 + .5 * (np.floor(u * 8) % 2)) % 1 - .5) * 1.4) - .22))
    c = np.ones((S, S, 3)) * [0.40, 0.45, 0.30]; c = np.where(st[..., None], c * .90, c); c = mix(c, [0.25, 0.30, 0.20], orn * .7); c *= (.70 + .45 * n)[..., None]
    damp = F.sstep(.55, .72, noise(S, S, (2, 6), 4, 512)); c = mix(c, [0.17, 0.16, 0.09], damp * .75); peel = F.sstep(.735, .75, noise(S, S, (5, 4), 5, 513)); c = mix(c, [0.60, 0.55, 0.43], peel)
    save("w_wall", c, n * 1.5 - peel * 3 + orn * .4, .80 - damp * .35, Z, Z, 1.5)
    # wood panel (wainscot, doors, frames)
    n = noise(S, S, (3, 60), 5, 521); pu = (u * 4) % 1; pv = v; fr = np.maximum(F.sstep(.10, .075, np.minimum(pu, 1 - pu)), F.sstep(.06, .045, np.minimum(pv, 1 - pv))); bev = np.exp(-((np.minimum(np.minimum(pu, 1 - pu) / 1, np.minimum(pv, 1 - pv) * 1.6) - .10) / .012) ** 2)
    c = np.ones((S, S, 3)) * [0.235, 0.135, 0.075] * (.5 + .95 * n[..., None]); c = mix(c, [0.10, 0.055, 0.03], bev * .7); c = mix(c, [0.40, 0.30, 0.20], F.sstep(.62, .8, noise(S, S, (30, 30), 3, 522)) * .35)
    save("w_wood", c, fr * 5 + n * 1.2 - bev * 3, .42 + .3 * n, Z, Z, 1.6)
    # ceiling tiles 1 m, pinholes, stains, dark T-bars
    n = noise(S, S, (6, 6), 5, 531); tu, tv = (u * 2) % 1, (v * 2) % 1; bar_ = F.sstep(.016, .010, np.minimum(np.minimum(tu, 1 - tu), np.minimum(tv, 1 - tv)))
    pin = F.sstep(.80, .86, noise(S, S, (150, 150), 1, 532)) * (1 - bar_); c = np.ones((S, S, 3)) * [0.56, 0.55, 0.46] * (.72 + .4 * n[..., None]); c = mix(c, [0.10, 0.10, 0.09], pin * .7)
    ring = np.exp(-((noise(S, S, (3, 3), 3, 533) - .62) / .012) ** 2); c = mix(c, [0.34, 0.21, 0.09], F.sstep(.60, .70, noise(S, S, (3, 3), 3, 533)) * .45 + ring * .5); c = mix(c, [0.15, 0.155, 0.14], bar_)
    save("w_ceiling", c, -bar_ * 4 - pin * 2 + n, np.full((S, S), .92), Z, Z, 1.5)
    n = noise(S, S, (5, 5), 6, 541); c = np.ones((S, S, 3)) * [0.31, 0.31, 0.30] * (.6 + .7 * n[..., None]); ck = cracks(S, S, 7, 542); c = mix(c, [0.08, 0.08, 0.08], ck * .8); save("w_concrete", c, n * 3 - ck * 2, .85 - grime(543) * .3, Z, Z, 1.6)
    # chair fabric: cracked orange vinyl (benches are threats: they stay warm)
    n = noise(S, S, (10, 10), 5, 551); ck = cracks(S, S, 40, 552, 90); c = np.ones((S, S, 3)) * [0.86, 0.33, 0.06] * (.68 + .5 * n[..., None]); c = mix(c, [0.30, 0.16, 0.07], ck * .8); c = mix(c, [0.93, 0.72, 0.32], F.sstep(.75, .78, noise(S, S, (7, 7), 5, 553)))
    save("w_vinyl", c, n * 2 - ck * 2, .45 + .2 * n, Z, np.full((S, S), .25), 1.4)
    n = noise(S, S, (8, 8), 5, 561); ru = F.sstep(.58, .72, noise(S, S, (9, 9), 5, 562)); c = np.ones((S, S, 3)) * [0.42, 0.43, 0.42] * (.7 + .5 * n[..., None]); c = mix(c, [0.30, 0.14, 0.06], ru * .8); save("w_metal", c, n * 2 + ru * 2, .40 + ru * .5, .7 * (1 - ru), Z, 1.2)
    n = noise(S, S, (8, 8), 6, 571); fib = noise(S, S, (200, 12), 2, 572) * .5 + noise(S, S, (12, 200), 2, 573) * .5; Image.fromarray((np.clip(.60 + .35 * n + .22 * (fib - .5), 0, 1) * 255).astype(np.uint8)).convert("RGB").save(f"{OUT}/paper.png")
    print("painted world kit")


if __name__ == "__main__":
    world()


# ------------------------------------------------------------------------------------------------ props atlas (4x4 cells, from the top-left)
def props(S=1024):
    k = S // 4; rgb = np.zeros((S, S, 3)); h = np.zeros((S, S)); ro = np.full((S, S), .8); me = np.zeros((S, S)); em = np.zeros((S, S))
    def put(cx, cy, w, hh_, c, hh, r, m=0.0, e=0.0):
        a = slice(cy * k, (cy + hh_) * k); b = slice(cx * k, (cx + w) * k); rgb[a, b] = c; h[a, b] = hh; ro[a, b] = r; me[a, b] = m; em[a, b] = e
    def src(n, w, hh_):
        g = lambda t: np.asarray(Image.open(f"{OUT}/{n}_{t}.png").convert("RGB").resize((w * k, hh_ * k))) / 255.0
        return g("albedo"), g("orm")
    for (x, y, w, hh_, n) in ((0, 0, 2, 2, "w_vinyl"), (2, 0, 1, 1, "w_metal"), (3, 0, 1, 1, "w_wood")):
        c, o = src(n, w, hh_); put(x, y, w, hh_, c, noise(hh_ * k, w * k, (9, 9), 4, 601) * 2, o[..., 1], o[..., 2], o[..., 0])
    if True:                                                                     # stitched seams on the vinyl
        yy, xx = np.mgrid[0:2 * k, 0:2 * k]; s = np.exp(-(((xx % (k // 2)) - k // 4) / 2.5) ** 2); rgb[:2 * k, :2 * k] = mix(rgb[:2 * k, :2 * k], [.28, .10, .03], s * .7); h[:2 * k, :2 * k] -= s * 3
    im = Image.new("RGB", (k, k), (222, 208, 172)); d = ImageDraw.Draw(im); c0 = k / 2           # clock: every number is a 4, and there are thirteen
    for i in range(13):
        a = i / 13 * 2 * np.pi; d.text((c0 + np.sin(a) * k * .37, c0 - np.cos(a) * k * .37), "4", font=font(30), fill=(40, 30, 28), anchor="mm")
    d.ellipse((4, 4, k - 5, k - 5), outline=(60, 45, 30), width=7); put(2, 1, 1, 1, np.asarray(im) / 255 * (.75 + .35 * noise(k, k, (5, 5), 4, 602)[..., None]), np.zeros((k, k)), .4, 0, .12)
    c, hh = fabric(k, k, [0.24, 0.20, 0.17], 611); put(3, 1, 1, 1, c, hh, .95)                # overcoat
    im = Image.new("RGB", (2 * k, k), (16, 8, 7)); d = ImageDraw.Draw(im); d.text((k, k * .20), "NOW SERVING", font=font(50), fill=(190, 150, 120), anchor="mm"); d.text((k, k * .63), "46", font=font(170), fill=(255, 92, 40), anchor="mm", stroke_width=4, stroke_fill=(255, 92, 40))
    a = np.asarray(im) / 255; put(0, 2, 2, 1, a, np.zeros((k, 2 * k)), .3, 0, a.max(2) ** 1.5)
    im = Image.new("RGB", (k, k), (206, 190, 150)); d = ImageDraw.Draw(im)
    for i, t in enumerate(["PLEASE", "DO NOT", "WAKE", "THE OTHERS"]): d.text((k / 2, 44 + i * 56), t, font=font(40), fill=(60, 30, 26), anchor="mm")
    d.rectangle((8, 8, k - 9, k - 9), outline=(110, 40, 30), width=5); put(2, 2, 1, 1, np.asarray(im) / 255 * (.7 + .4 * noise(k, k, (5, 5), 4, 621)[..., None]), np.zeros((k, k)), .9)
    put(3, 2, 1, 1, [.02, .02, .022], np.zeros((k, k)), .5); put(0, 3, 1, 1, [1., .97, .85], np.zeros((k, k)), .5, 0, 1.)
    save("props", rgb, h, ro, me, em, 1.0)


if __name__ == "__main__":
    props()
