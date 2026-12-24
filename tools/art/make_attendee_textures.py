"""Paints the meeting attendees: one face texture per attendee (face_<id>_{albedo,normal,orm}) on facelib's face layout
(so the paint lands on the features build_attendees.py models), and the shared clothing/skin atlas attendee_body.
Stylized Cinematic Liminal Realism: believable skin with pores, under-eye shadow, stubble, fine lines; muted office cloth
(faded white, light blue, grey, beige, dark green, brown, navy) with weave, knit and seams. Nothing glossy.
usage: .engine/venv/bin/python tools/art/make_attendee_textures.py"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw
sys.path.insert(0, os.path.dirname(__file__))
import facelib as F
from make_textures import noise, save, mix
import attendee_cast as AC

AC.register()


def face(k, c, S=1024, seed=0):
    st = "att_" + k
    H = int(S * F.FACE_V)
    v = 1 - (np.arange(H) + 0.5) / H
    t = ((np.arange(S) + 0.5) / S * 2 - 1) * F.PI
    T, V = np.meshgrid(t, v)
    az = F.az_of(T); el = F.el_of(st, az, V)
    ea, ee, er = F.EYES[st]; m = F.mouth_el(st, az); p = F.STYLES[st]
    n1 = noise(H, S, (6, 6), 5, 21 + seed); n2 = noise(H, S, (90, 90), 3, 22 + seed); pores = noise(H, S, (260, 260), 2, 23 + seed)
    front = F.sstep(1.9, 1.2, np.abs(az))
    skin = np.array(c["skin"])
    rgb = np.ones((H, S, 3)) * skin
    rgb = mix(rgb, skin * [0.90, 0.86, 0.86], F.sstep(0.40, 0.75, n1) * 0.55)                       # uneven tone
    rgb = mix(rgb, skin * [1.04, 0.92, 0.90], 0.35 * sum(F.G(az, el, s * 0.60, -0.18, 0.22, 0.16) for s in (-1, 1)))   # cheeks
    rgb = mix(rgb, skin * [1.02, 0.88, 0.86], 0.30 * F.G(az, el, 0, -0.10, 0.10, 0.10))             # nose tip
    rgb *= (0.97 + 0.06 * pores)[..., None]
    sock = sum(F.G(az, el, s * ea, ee - 0.05, 0.19, 0.10) for s in (-1, 1))
    under = sum(F.G(az, el, s * ea, ee - 0.13, 0.17, 0.06) for s in (-1, 1))
    rgb = mix(rgb, skin * [0.62, 0.50, 0.55], np.clip(sock * 0.35 + under * c["under"], 0, 0.85))   # sockets and tired eyes
    lips = np.exp(-((el - m + 0.006) / 0.052) ** 2) * F.sstep(p["w"] + 0.03, p["w"] - 0.08, np.abs(az))
    rgb = mix(rgb, c["lips"], lips * 0.55)
    line = np.exp(-((el - m) / 0.012) ** 2) * F.sstep(p["w"] + 0.02, p["w"] - 0.03, np.abs(az))
    rgb = mix(rgb, np.array(c["lips"]) * 0.55, line * 0.4)
    if c["brows"] is not None:
        for s in (-1, 1):
            arch = ee + 0.25 + 0.035 * np.cos((az - s * ea) * 4.0) * c["brow_w"]
            brow = np.exp(-((el - arch) / (0.015 * c["brow_w"])) ** 2) * F.sstep(0.22, 0.17, np.abs(az - s * (ea + 0.02)))
            brow *= 0.6 + 0.6 * noise(H, S, (3, 120), 2, 31 + seed)
            rgb = mix(rgb, c["brows"], np.clip(brow, 0, 1) * 0.62)
    if c["lines"] > 0:                                                                              # forehead lines, smile creases
        for k2 in range(3):
            rgb = mix(rgb, skin * 0.72, c["lines"] * 0.35 * np.exp(-((el - 0.50 - k2 * 0.07 - 0.012 * np.sin(az * 9 + k2)) / 0.007) ** 2) * F.sstep(0.55, 0.3, np.abs(az)))
        for s in (-1, 1):
            cr = np.exp(-((np.abs(az) - (0.30 + (ee - el) * 0.45)) / 0.014) ** 2) * F.sstep(-0.06, -0.16, el) * F.sstep(-0.60, -0.48, el)
            rgb = mix(rgb, skin * 0.70, cr * c["lines"] * 0.6)
    if c["stubble"] > 0:
        stub = np.clip(noise(H, S, (220, 220), 1, 44 + seed) * 2 - 0.9, 0, 1) * F.sstep(-0.24, -0.42, el) * F.sstep(1.3, 0.9, np.abs(az)) * (1 - lips) * F.sstep(-1.25, -0.95, el)
        rgb = mix(rgb, np.array(c["hair_col"]) * 0.8, stub * c["stubble"])
    hl = AC.HAIRLINE + 0.10 * F.sstep(0.0, 0.5, np.abs(az)) - 0.75 * F.sstep(1.05, 1.6, np.abs(az)) + 0.015 * np.sin(az * 13)                    # painted hairline under the hair mesh
    hair = F.sstep(hl, hl + 0.06, el)
    strands = noise(H, S, (2, 160), 3, 17 + seed)
    rgb = rgb * (1 - hair[..., None]) + (np.array(c["hair_col"]) * (0.55 + 0.9 * strands[..., None])) * hair[..., None]
    rough = 0.52 + 0.12 * n2 - 0.08 * F.G(az, 0 * el, 0, 0, 0.3, 1) * 0
    rough = rough * (1 - hair) + 0.8 * hair
    h = pores * 0.6 + n1 * 0.6 - line * 2 + hair * strands * 1.5
    full = np.zeros((S, S, 3)); fr = np.full((S, S), 0.5); fh = np.zeros((S, S)); em = np.zeros((S, S))
    full[S - H:] = rgb; fr[S - H:] = rough; fh[S - H:] = h
    strip(full, fr, c, S)
    save("face_" + k, full, fh, fr, np.zeros((S, S)), em, 1.4)


def strip(rgb, rough, c, S):
    """the strip above the face: [eye][teeth][mouth][hair][skin (lids)][spare], each S/8 square (build_attendees.sw(i))"""
    k = S // 8
    yy, xx = np.mgrid[0:k, 0:k] / (k - 1) * 2 - 1
    rr = np.hypot(xx, yy)
    cells = np.zeros((k, S, 3)); cr = np.full((k, S), 0.4)
    eye = np.ones((k, k, 3)) * [0.90, 0.87, 0.82]
    vein = noise(k, k, (7, 7), 3, 5)
    eye = mix(eye, [0.75, 0.40, 0.36], np.clip((vein - 0.6) * 4, 0, 0.35) * F.sstep(0.35, 0.95, rr))
    fib = noise(k, k, (40, 3), 2, 6)
    iris = np.array(c["iris"]) * (0.7 + 0.6 * fib[..., None])
    eye = mix(eye, iris, F.sstep(0.31, 0.28, rr))
    eye = mix(eye, [0.08, 0.08, 0.08], F.sstep(0.32, 0.30, rr) * F.sstep(0.26, 0.30, rr))          # limbal ring
    eye = mix(eye, [0.015, 0.015, 0.018], F.sstep(0.115, 0.10, rr))                                 # pupil
    eye = mix(eye, [1.0, 1.0, 1.0], F.sstep(0.06, 0.03, np.hypot(xx + 0.12, yy - 0.12)) * 0.8)       # catchlight
    cells[:, 0:k] = eye; cr[:, 0:k] = 0.1
    cells[:, k:2 * k] = [0.86, 0.82, 0.70]; cr[:, k:2 * k] = 0.3
    cells[:, 2 * k:3 * k] = [0.20, 0.06, 0.06]; cr[:, 2 * k:3 * k] = 0.5
    hr = noise(k, k, (2, 80), 3, 9)[..., None]
    cells[:, 3 * k:4 * k] = np.array(c["hair_col"]) * (0.55 + 0.9 * hr); cr[:, 3 * k:4 * k] = 0.8
    cells[:, 4 * k:5 * k] = np.array(c["skin"]) * 0.97; cr[:, 4 * k:5 * k] = 0.55
    cells[:, 5 * k:6 * k] = np.array(c["skin"]) * [0.6, 0.45, 0.45]; cr[:, 5 * k:6 * k] = 0.6
    rgb[:k] = cells; rough[:k] = cr


def body(S=2048):
    K = S // 4
    rgb = np.zeros((S, S, 3)); h = np.zeros((S, S)); ro = np.full((S, S), .85); me = np.zeros((S, S)); em = np.zeros((S, S))
    yy, xx = np.mgrid[0:K, 0:K]

    def put(name, c, hh, r):
        x, y = AC.BODY_CELLS[name]; a = slice(y * K, (y + 1) * K); b = slice(x * K, (x + 1) * K)
        rgb[a, b] = c; h[a, b] = hh; ro[a, b] = r

    def cloth(seed, col, kind="weave", var=.08):
        n = noise(K, K, (5, 5), 4, seed)
        base = np.ones((K, K, 3)) * np.asarray(col) * (1 - var / 2 + var * n)[..., None]
        if kind == "weave":
            w = (np.sin(xx * 2.1) * np.sin(yy * 2.1) * .5 + .5)
            hh = w * .6 + n
        elif kind == "knit":
            w = np.abs(np.sin(xx * .9 + np.sin(yy * .45) * 1.4)) * (np.sin(yy * 1.8) * .5 + .5)
            hh = w * 1.6 + n
            base *= (.85 + .25 * w)[..., None]
        elif kind == "tweed":
            w = noise(K, K, (120, 120), 2, seed + 1)
            hh = w * 1.2 + n
            base = mix(base, np.asarray(col) * 1.4, np.clip(w - .7, 0, 1) * 1.5)
        else:
            hh = n
        folds = noise(K, K, (2, 9), 3, seed + 7)                                                    # soft fold shading
        base *= (.88 + .2 * folds)[..., None]
        return base, hh + folds * 1.5

    for name, col, kind, r in (("shirt_white", (.84, .83, .78), "weave", .85), ("shirt_blue", (.58, .66, .74), "weave", .85),
                               ("blazer_navy", (.13, .15, .22), "weave", .8), ("blazer_grey", (.34, .34, .33), "tweed", .82),
                               ("sweater_beige", (.66, .58, .46), "knit", .95), ("cardigan_green", (.20, .29, .22), "knit", .95),
                               ("jacket_brown", (.32, .23, .16), "tweed", .85), ("sweater_grey", (.42, .42, .41), "knit", .95),
                               ("trousers_charcoal", (.17, .17, .18), "weave", .8), ("trousers_brown", (.30, .24, .18), "weave", .82),
                               ("skirt_navy", (.14, .16, .24), "weave", .82)):
        c, hh = cloth(hash(name) % 997, col, kind)
        if name.startswith("shirt"):                                                               # button placket line
            pl = np.exp(-((xx - K * .5) / 3.0) ** 2); c = mix(c, np.asarray(col) * .8, pl * .5); hh -= pl
        put(name, c, hh, r)
    c, hh = cloth(901, (.09, .07, .06), "plain", .1); put("shoes", c, hh * .5, .45)
    for name, col in (("skin_light", (.78, .64, .53)), ("skin_medium", (.62, .45, .35)), ("skin_deep", (.42, .29, .22))):
        n = noise(K, K, (60, 60), 2, hash(name) % 991); c = np.ones((K, K, 3)) * np.asarray(col) * (.95 + .08 * n)[..., None]
        put(name, c, n * .5, .55)
    # misc quarters: tie (muted red-brown, diagonal stripe), tie_dark, lanyard (dark green), badge card
    q = K // 2; misc = np.zeros((K, K, 3)); mh = np.zeros((K, K))
    qy, qx = np.mgrid[0:q, 0:q]
    stripe = (np.sin((qx + qy) * .35) > .6).astype(float)
    misc[:q, :q] = mix(np.ones((q, q, 3)) * [.40, .13, .11], [.55, .45, .30], stripe * .6)
    misc[:q, q:] = mix(np.ones((q, q, 3)) * [.10, .11, .14], [.25, .26, .30], stripe * .3)
    misc[q:, :q] = np.ones((q, q, 3)) * [.16, .26, .19] * (.9 + .2 * (np.sin(qx * 1.3) * .5 + .5))[..., None]
    im = Image.new("RGB", (q, q), (226, 222, 210)); d = ImageDraw.Draw(im)
    d.rectangle((0, 0, q - 1, q * .28), fill=(46, 72, 58)); d.rectangle((q * .1, q * .36, q * .42, q * .78), fill=(150, 140, 130))
    for i in range(3): d.line((q * .5, q * (.42 + i * .1), q * .9, q * (.42 + i * .1)), fill=(80, 80, 80), width=4)
    misc[q:, q:] = np.asarray(im) / 255.
    x, y = AC.BODY_CELLS["misc"]; rgb[y * K:(y + 1) * K, x * K:(x + 1) * K] = misc; ro[y * K:(y + 1) * K, x * K:(x + 1) * K] = .7
    save("attendee_body", rgb, h, ro, me, em, 1.3)


if __name__ == "__main__":
    body()
    for i, (k, c) in enumerate(AC.CAST.items()):
        face(k, c, seed=i * 7)
