"""Shared head maths: used by the Blender mesh builder AND the texture painter, so paint lands on the features.
Head space: origin = head centre, -Y = forward, +Z = up, +X = the character's left. Angles in radians."""
import numpy as np

PI = np.pi
ROW_M = 0.42          # texture v of the mouth line inside the face area
FACE_V = 0.875        # face uses v 0..FACE_V; the strip above holds swatches (eyes, teeth, dark, hair)

STYLES = {
    # mouth half-width, line height, smile lift at the corners
    "doll":  dict(w=0.17, el=-0.44, smile=0.03, nose=0.55, socket=0.9, brow=0.4, cheek=1.3, rx=0.083, ry=0.094, rz=0.118, jaw=0.10),
    "mask":  dict(w=0.80, el=-0.40, smile=0.17, nose=1.25, socket=1.5, brow=1.5, cheek=1.6, rx=0.090, ry=0.098, rz=0.132, jaw=0.06),
    "clerk": dict(w=0.40, el=-0.42, smile=0.05, nose=1.05, socket=1.0, brow=0.9, cheek=0.5, rx=0.076, ry=0.096, rz=0.126, jaw=0.20),
}
EYES = {"doll": (0.40, 0.10, 0.0185), "mask": (0.42, 0.16, 0.013), "clerk": (0.37, 0.11, 0.0215)}   # az, el, radius


def sstep(a, b, x):
    t = np.clip((np.asarray(x, dtype=float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def az_of(t):
    """grid angle t (-pi..pi) -> azimuth: squeezed so the face gets most of the vertices and texels"""
    return t - 0.55 * np.sin(t)


def mouth_el(s, az):
    p = STYLES[s]
    a = np.abs(az)
    return p["el"] + p["smile"] * np.minimum((a / max(p["w"], 0.2)) ** 2, 1.3) * sstep(2.4, 1.2, a)


def el_of(s, az, v):
    """v 0..1 up the face area -> elevation; v = ROW_M is exactly the mouth line"""
    m = mouth_el(s, az)
    lo = -PI / 2 + (m + PI / 2) * (v / ROW_M)
    hi = m + (PI / 2 - m) * ((v - ROW_M) / (1 - ROW_M))
    return np.where(v <= ROW_M, lo, hi)


def G(az, el, a0, e0, sa, se):
    return np.exp(-((az - a0) / sa) ** 2 - ((el - e0) / se) ** 2)


def surface(s, az, el):
    p = STYLES[s]
    ce, se = np.cos(el), np.sin(el)
    narrow = 1 - p["jaw"] * sstep(-0.15, -1.0, el)
    x = p["rx"] * ce * np.sin(az) * narrow
    y = -p["ry"] * ce * np.cos(az)
    z = p["rz"] * se
    y = np.where(y > 0, y * 1.08, y)                       # fuller back of the skull
    out = np.zeros_like(x)
    ea, ee, er = EYES[s]
    for sd in (-1, 1):
        out -= 0.013 * p["socket"] * G(az, el, sd * ea, ee, 0.20, 0.14)
        out += 0.006 * p["brow"] * G(az, el, sd * ea * 0.95, ee + 0.24, 0.26, 0.08)
        out += 0.007 * p["cheek"] * G(az, el, sd * 0.58, -0.17, 0.21, 0.17)
    m = mouth_el(s, az)
    near = sstep(p["w"] + 0.18, p["w"] - 0.05, np.abs(az))
    out += 0.0045 * near * (np.exp(-((el - m - 0.065) / 0.05) ** 2) + np.exp(-((el - m + 0.075) / 0.055) ** 2))
    out += 0.009 * G(az, el, 0, -0.80, 0.30, 0.16)
    if s == "mask":                                        # lumpy paper, hard brow ridge
        out += 0.0016 * np.sin(az * 9 + 2 * np.sin(el * 7)) * np.sin(el * 11 + az * 3) * ce
    if s == "clerk":                                       # sunken cheeks and temples
        for sd in (-1, 1):
            out -= 0.006 * G(az, el, sd * 0.80, -0.34, 0.22, 0.20)
            out -= 0.004 * G(az, el, sd * 1.15, 0.30, 0.25, 0.22)
    r = np.sqrt(x * x + y * y + z * z) + 1e-9
    x, y, z = x * (1 + out / r), y * (1 + out / r), z * (1 + out / r)
    y = y - p["nose"] * (0.024 * G(az, el, 0, -0.13, 0.115, 0.085) + 0.013 * G(az, el, 0, 0.05, 0.075, 0.17))
    return x, y, z


def jaw_weight(s, az, el):
    """how much a vertex BELOW the mouth line follows the jaw bone"""
    p = STYLES[s]
    depth = mouth_el(s, az) - el
    edge = p["w"] + 0.75 * np.clip(depth, 0, 1)
    side = sstep(edge + 0.12, edge - 0.16, np.abs(az))
    return side * sstep(-1.35, -1.0, el)
