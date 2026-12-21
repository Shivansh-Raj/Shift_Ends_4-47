"""Builds the Queue Jumper (mesh in pre-cut pieces, 3 heads, rig, clips) -> assets/models/queue_jumper.glb (+ .blend to edit by hand)
usage: .engine/Blender.app/Contents/MacOS/Blender -b --factory-startup -P tools/art/build_jumper.py"""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, numpy as np
from mathutils import Vector, Matrix
import meshlib as ml, handlib as hl, facelib as F
from meshlib import Part, REG, wmix

ml.reset()
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)); FRONT = -Y
HC = Vector((0, -0.014, 1.792))            # head centre
SH, EL, WR = Vector((.170, 0, 1.530)), Vector((.208, .014, 1.195)), Vector((.228, -.008, .895))
HIP, KN, AN = Vector((.088, 0, .985)), Vector((.094, -.012, .520)), Vector((.092, .010, .095))


def side(v, s): return Vector((v.x * s, v.y, v.z))


# ------------------------------------------------------------------ skeleton
bones = [("root", None, (0, 0, 0), (0, 0, .2)), ("hips", "root", (0, 0, 1.0), (0, 0, 1.12)), ("spine", "hips", (0, 0, 1.12), (0, 0, 1.33)), ("chest", "spine", (0, 0, 1.33), (0, 0, 1.56)),
         ("neck", "chest", (0, .004, 1.57), (0, -.004, 1.67)), ("head", "neck", (0, -.004, 1.67), (0, -.004, 1.93)), ("jaw", "head", (0, .002, 1.767), (0, -.087, 1.702)), ("bib", "chest", (0, -.135, 1.485), (0, -.150, 1.150))]
hands = {}
for s, n in ((1, "L"), (-1, "R")):
    sh, el, wr = side(SH, s), side(EL, s), side(WR, s); d = (wr - el).normalized()
    # hanging hand: fingers down, palm toward the thigh, thumb forward
    M = Matrix((d, FRONT - d * FRONT.dot(d), Vector((s, 0, 0)) - d * (s * d.x))).transposed().to_4x4(); M.translation = wr; hands[n] = M
    js = hl.joints(1.06, 1.18); tip = M @ ((js[1][3] + js[2][3]) / 2); kn = M @ ((js[1][0] + js[2][0]) / 2); mid = M @ ((js[1][1] + js[2][1]) / 2)
    bones += [("clav." + n, "chest", side(Vector((.03, 0, 1.545)), s), sh), ("uarm." + n, "clav." + n, sh, el), ("farm." + n, "uarm." + n, el, wr), ("hand." + n, "farm." + n, wr, kn), ("finga." + n, "hand." + n, kn, mid), ("fingb." + n, "finga." + n, mid, tip),
              ("thumb." + n, "hand." + n, M @ js[4][0], M @ js[4][3]), ("thigh." + n, "hips", side(HIP, s), side(KN, s)), ("shin." + n, "thigh." + n, side(KN, s), side(AN, s)), ("foot." + n, "shin." + n, side(AN, s), side(Vector((.10, -.15, .03)), s))]
arm = ml.armature("Jumper", bones)
MB, MH = ml.material("body"), {s: ml.material("head_" + s) for s in F.STYLES}

# ------------------------------------------------------------------ torso
def sp(z):
    if z < 1.06: return {"hips": 1}
    if z < 1.20: return wmix({"hips": 1}, {"spine": 1}, (z - 1.06) / .14)
    if z < 1.28: return {"spine": 1}
    if z < 1.40: return wmix({"spine": 1}, {"chest": 1}, (z - 1.28) / .12)
    return {"chest": 1}

t = Part("torso")
prof = [(.865, .172, .124, .004), (.90, .168, .122, .004), (.955, .163, .118, .002), (1.02, .157, .111, 0), (1.09, .150, .104, 0), (1.16, .148, .102, 0), (1.24, .153, .106, -.002), (1.32, .163, .112, -.004),
        (1.40, .173, .115, -.004), (1.465, .180, .112, 0), (1.515, .176, .100, .004), (1.548, .150, .085, .008), (1.572, .105, .070, .008), (1.590, .074, .062, .006), (1.618, .062, .058, .004)]
t.tube([dict(c=(0, y, z), u=X, v=FRONT, ru=a, rv=b, w=sp(z), e=2.5 if z < 1.5 else 2.1, t=(z - .865) / .753, wr=1 if z < 1.45 else .2) for z, a, b, y in prof], REG["jacket"], segs=26, wrinkle=.018, seed=2, caps=(REG["stuff"], None))
t.tube([dict(c=(0, .004, z), u=X, v=FRONT, ru=a, rv=a * .95, w={"chest": .6, "neck": .4}) for z, a in ((1.580, .064), (1.612, .060), (1.648, .054), (1.640, .044))], REG["shirt"], segs=18)          # shirt collar
t.tube([dict(c=(0, .002, z), u=X, v=FRONT, ru=a, rv=a, w=w) for z, a, w in ((1.56, .042, {"chest": 1}), (1.62, .040, {"neck": 1}), (1.672, .040, {"neck": 1}))], REG["shirt"], segs=14, caps=(None, REG["stuff"]))        # cloth neck
t.box((0, -.073, 1.606), (.034, .024, .030), (.10, .27, .14, .31), {"chest": .6, "neck": .4}, None)                                                                                          # tie knot
# the bib: a curved sheet of card on strings
n, m, w2, h2 = 9, 9, .165, .335
for back in (0, 1):
    P, UV, W = [], [], []; r = REG["bibback" if back else "bib"]
    for i in range(n):
        v = i / (n - 1); row, ru, rw = [], [], []
        for j in range(m):
            u = j / (m - 1) * 2 - 1; z = 1.150 + h2 * v
            y = -(.150 - .022 * u * u + .010 * (1 - v) + .006 * math.sin(u * 3 + v * 5) * (1 - v)) + (.0035 if back else 0)
            row.append(Vector((u * w2, y, z + .010 * u * u))); uu = (j / (m - 1)); uu = 1 - uu if back else uu
            ru.append((ml.lerp(r[0], r[2], .004 + .992 * uu), ml.lerp(r[1], r[3], .004 + .992 * v))); rw.append(wmix({"bib": 1}, {"chest": 1}, max(0, (v - .85) / .15)))
        P.append(row); UV.append(ru); W.append(rw)
    t.grid(P, UV, W, flip=bool(back))
for s in (-1, 1):                                                                                                                                              # strings over the shoulders
    pts = [(.140 * s, -.140, 1.480), (.120 * s, -.112, 1.535), (.092 * s, -.050, 1.588), (.084 * s, .02, 1.592), (.10 * s, .10, 1.50)]
    t.tube([dict(c=p, u=X, v=Vector((0, -.7, .7)), ru=.004, rv=.004, w={"chest": 1}) for p in pts], (.40, .80, .45, .85), segs=5)
torso = t

# ------------------------------------------------------------------ limbs
def arm_part(s, n):
    p = Part("arm_" + n); sh, el, wr = side(SH, s), side(EL, s), side(WR, s); rings = []
    for k, (f, r, r2) in enumerate([(-.175, .012, .012), (-.165, .030, .031), (-.13, .048, .050), (-.07, .060, .062), (.0, .064, .067), (.10, .063, .066), (.30, .056, .060), (.50, .050, .054), (.72, .046, .050), (.88, .046, .049), (1.0, .047, .050), (1.12, .045, .048), (1.30, .043, .045), (1.55, .042, .043), (1.78, .043, .043), (1.90, .045, .045), (1.94, .045, .045), (1.935, .037, .037)]):
        c = sh.lerp(el, f) if f <= 1 else el.lerp(wr, f - 1); d = (el - sh if f <= 1 else wr - el).normalized(); u = (X - d * X.dot(d)).normalized(); v = (FRONT - d * FRONT.dot(d)).normalized()
        w = {"uarm." + n: 1} if f < .88 else ({"farm." + n: 1} if f > 1.12 else wmix({"uarm." + n: 1}, {"farm." + n: 1}, (f - .88) / .24))
        if f < .1: w = wmix({"clav." + n: 1}, {"uarm." + n: 1}, .5 + f * 4) if f > -.1 else {"clav." + n: .5, "uarm." + n: .5}
        rings.append(dict(c=c, u=u, v=v, ru=r, rv=r2, w=w, t=1 - (f + .175) / 2.13, wr=1.6 if .6 < f < 1.4 else .7))
    p.tube(rings, REG["sleeve"], segs=14, wrinkle=.045, seed=s * 3)
    p.ball(sh + Vector((-s * .045, 0, -.030)), (.040, .046, .052), REG["stuff"], {"clav." + n: .5, "uarm." + n: .5}, 10, 7)      # torn end, hidden inside the torso until it comes off
    d = (wr - el).normalized(); u = (X - d * X.dot(d)).normalized(); v = (FRONT - d * FRONT.dot(d)).normalized()
    p.tube([dict(c=wr - d * a, u=u, v=v, ru=r, rv=r, w={"farm." + n: 1}) for a, r in ((.07, .034), (.0, .036), (-.004, .031))], REG["shirt"], segs=14)
    def bone(f, k): return "hand." + n if f == "hand" else (("thumb." if f == 4 else ("finga." if k == 0 else "fingb.")) + n)
    hl.build(p, hands[n], REG["glove"], bone, scale=1.06, long=1.18, segs=8, fat=1.08)
    return p

def leg_part(s, n):
    p = Part("leg_" + n); hp, kn, an = side(HIP, s), side(KN, s), side(AN, s); rings = []
    for f, r, r2 in [(-.12, .080, .092), (.0, .088, .096), (.15, .084, .092), (.40, .074, .080), (.65, .064, .069), (.85, .060, .064), (1.0, .060, .065), (1.15, .058, .063), (1.40, .056, .061), (1.65, .055, .060), (1.80, .057, .062), (1.86, .058, .063), (1.855, .045, .048)]:
        c = hp.lerp(kn, f) if f <= 1 else kn.lerp(an, f - 1)
        w = {"thigh." + n: 1} if f < .85 else ({"shin." + n: 1} if f > 1.15 else wmix({"thigh." + n: 1}, {"shin." + n: 1}, (f - .85) / .30))
        if f < .1: w = wmix({"hips": 1}, {"thigh." + n: 1}, .45 + (f + .12) * 2.4)
        rings.append(dict(c=c, u=X, v=FRONT, ru=r, rv=r2, w=w, t=1 - (f + .12) / 2.0, wr=1.5 if f > .7 else .5))
    p.tube(rings, REG["trousers"], segs=14, wrinkle=.035, seed=s * 5 + 1, caps=(REG["stuff"], None))
    p.tube([dict(c=an + Z * z, u=X, v=FRONT, ru=.036, rv=.038, w={"shin." + n: 1}) for z in (.10, -.02)], (.50, .10, .53, .16), segs=10)                          # ankle: trousers a little too short
    cx = an.x
    prof = [(.092, .030, .036, .044), (.075, .036, .044, .050), (.03, .039, .050, .052), (-.03, .040, .050, .046), (-.09, .045, .040, .034), (-.14, .044, .032, .027), (-.175, .034, .026, .022), (-.196, .014, .018, .014)]
    p.tube([dict(c=(cx + s * .004, y + .01, zc), u=Vector((-1, 0, 0)), v=Z, ru=a, rv=b, w=wmix({"foot." + n: 1}, {"shin." + n: 1}, 0), e=2.4) for y, a, zc, b in prof], REG["shoe"], segs=12, caps=(REG["shoe"], REG["shoe"]))
    p.box((cx + s * .004, -.048, .008), (.062, .235, .012), (.26, .76, .29, .78), {"foot." + n: 1}); p.box((cx + s * .004, .065, .014), (.060, .050, .026), (.26, .76, .29, .78), {"foot." + n: 1})
    return p

# ------------------------------------------------------------------ heads
def sw(i): k = 1 / 8; e = .006; return (i * k + e, 1 - k + e, (i + 1) * k - e, 1 - e)

def head_part(st):
    p = Part("head_" + st); NT, LO, HI = 44, 15, 23; q = F.STYLES[st]
    T = np.linspace(-math.pi, math.pi, NT + 1); az = F.az_of(T)
    def sheet(vs, lower):
        P, UV, W = [], [], []
        for v in vs:
            el = F.el_of(st, az, np.full_like(az, v)); x, y, z = F.surface(st, az, el); jw = F.jaw_weight(st, az, el) if lower else np.zeros_like(az); row, ru, rw = [], [], []
            for j in range(NT + 1):
                row.append(HC + Vector((x[j], y[j], z[j]))); ru.append((min(.9985, max(.0015, j / NT)), max(.002, v * F.FACE_V - (.001 if v > .99 else 0)))); w = float(jw[j]); rw.append({"jaw": w, "head": 1 - w} if 0 < w < 1 else ({"jaw": 1} if w >= 1 else {"head": 1}))
            P.append(row); UV.append(ru); W.append(rw)
        p.grid(P, UV, W)
    vlo = F.ROW_M * (1 - (1 - np.linspace(0, 1, LO + 1)) ** 1.0); vhi = F.ROW_M + (1 - F.ROW_M) * np.linspace(0, 1, HI + 1) ** 1.25
    sheet(vlo, True); sheet(vhi, False)
    # inside of the mouth + teeth
    dark = sw(2); p.ball(HC + Vector((0, .006, -.040)), (q["rx"] * .80, q["ry"] * .80, .050), dark, "head", 14, 8)
    nt = {"doll": 5, "mask": 13, "clerk": 9}[st]; wmax = q["w"] * .93
    for low in (0, 1):
        for k in range(nt):
            a = (k / (nt - 1) * 2 - 1) * wmax; e0 = float(F.mouth_el(st, np.array([a]))[0]); ex = .05 if not low else -.055; x, y, z = [float(c[0]) for c in F.surface(st, np.array([a]), np.array([e0 + ex]))]
            inw = .86; hh = .021 if st == "mask" else .014; ww = q["rx"] * wmax * 2 / nt * (1.02 if st != "mask" else .86); M = Matrix.Translation(HC + Vector((x * inw, y * inw + .004, z + (-.004 if not low else .003)))) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(math.radians(((k * 37) % 11 - 5) * (1.6 if st == "mask" else .5)), 4, "Y")
            p.box((0, 0, 0), (ww, .006, hh * (1 + .18 * ((k * 53) % 7 - 3) / 3)), sw(1), "jaw" if low else "head", M)
    # eyes
    ea, ee, er = F.EYES[st]
    for s in (-1, 1):
        x, y, z = [float(c[0]) for c in F.surface(st, np.array([s * ea]), np.array([ee]))]
        if st == "mask": c = HC + Vector((x * .93, y * .90, z)); look = (s * -.05, -1, -.05)
        else: c = HC + Vector((x * .97, y * .97 + er * .50, z)); look = (s * .05, -1, 0)
        if st == "clerk": look = (.05, -1, -.02) if s > 0 else (-.62, -1, .30)                       # one eye on you, the other on something behind you
        p.ball(c, er, sw(0), "head", 16, 12, look, iris=True)
        if st == "clerk":                                                                               # heavy lids that stop too high
            P, UV, W = [], [], []
            for i in range(4):
                ph = .10 + i * .16; row, ru, rw = [], [], []
                for j in range(9):
                    a2 = (j / 8 * 2 - 1) * 1.35; r = er * 1.09; row.append(c + Vector((r * math.sin(a2), -r * math.cos(a2) * math.cos(ph + .42), r * math.sin(ph + .42) * (1 - .12 * a2 * a2)))); ru.append((.36 + .02 * j / 8, .50 + .01 * i)); rw.append("head")
                P.append(row); UV.append(ru); W.append(rw)
            p.grid(P, UV, W)
    if st == "clerk":
        for s in (-1, 1): p.ball(HC + Vector((s * .080, .010, -.002)), (.009, .020, .031), (.30, .30, .34, .34), "head", 10, 7)                                            # ears
        for k in range(7):                                                                              # a thin comb-over, wet
            a0 = -.60 + k * .20; pts = [F.surface(st, np.array([a0 + i * .16]), np.array([.93 + .10 * math.sin(i * .9)])) for i in range(6)]
            p.tube([dict(c=HC + Vector([float(c[0]) * 1.025 for c in q3]), u=X, v=Vector((0, -.5, .85)), ru=.004, rv=.002, w="head") for q3 in pts], sw(3), segs=5)
    if st == "mask":                                                                                    # card edge and string: it is clearly worn, not grown
        rim = []
        for j in range(25):
            el = (j / 24 * 2 - 1) * 1.30; a = 1.50; x, y, z = [float(c[0]) for c in F.surface(st, np.array([a]), np.array([el]))]; rim.append((x, y, z))
        for s in (-1, 1): p.tube([dict(c=HC + Vector((s * x * 1.05, y - .004, z * 1.02)), u=X * s, v=FRONT, ru=.005, rv=.010, w="head") for x, y, z in rim], sw(5), segs=6)
        for z0 in (.032, -.030): p.tube([dict(c=HC + Vector((math.sin(a) * q["rx"] * 1.05, -math.cos(a) * q["ry"] * 1.12, z0 + .012 * math.cos(a))), u=Vector((math.sin(a), -math.cos(a), 0)), v=Z, ru=.003, rv=.004, w="head") for a in np.linspace(1.5, 2 * math.pi - 1.5, 15)], sw(4), segs=5)
    if st == "doll":                                                                                    # a moulded kiss-curl and a join line round the neck
        p.tube([dict(c=HC + Vector((.018 * math.cos(a) * (1 - a / 9), -.083 + .001 * a, .083 + .014 * math.sin(a) * (1 - a / 9))), u=X, v=FRONT, ru=.005, rv=.004, w="head") for a in np.linspace(0, 5.5, 13)], sw(3), segs=6)
    p.tube([dict(c=HC + Vector((0, .012, z)), u=X, v=FRONT, ru=a, rv=a, w="head") for z, a in ((-.140, .038), (-.085, .042))], REG2, segs=14, caps=(sw(5), None))
    return p
REG2 = (.02, .02, .10, .05)

objs = [torso.to_object(MB, arm)]
for s, n in ((1, "L"), (-1, "R")): objs += [arm_part(s, n).to_object(MB, arm), leg_part(s, n).to_object(MB, arm)]
for st in F.STYLES: objs.append(head_part(st).to_object(MH[st], arm))

# ---- the paper ticket it waves at you (right hand)
tk = Part("ticket"); M = hands["R"]; c = M @ Vector((.150, .020, -.020))
tk.box((0, 0, 0), (.004, .085, .085), REG["ticket"], "fingb.R", Matrix.Translation(c) @ Matrix.Rotation(math.radians(12), 4, "X")); tk.to_object(MB, arm)

# ---- the Whistle-Blower's whistle (hidden on the others): a referee's black whistle, too big, on a string round the neck
wh = Part("whistle"); W0 = HC + Vector((0, -.118, -.058))
wh.tube([dict(c=W0 + Vector((0, -y, 0)), u=X, v=Z, ru=r, rv=r * .8, w="jaw") for y, r in ((-.010, .016), (.020, .017), (.060, .016), (.072, .012))], REG["shoe"], segs=10, caps=(REG["shoe"], REG["shoe"]))
wh.ball(W0 + Vector((0, -.040, -.022)), (.024, .030, .020), REG["shoe"], "jaw", 10, 7)
wh.tube([dict(c=p, u=X, v=Vector((0, -.7, .7)), ru=.0025, rv=.0025, w=w) for p, w in (((0, -.12, 1.70), "jaw"), ((.05, -.09, 1.62), "chest"), ((.07, -.02, 1.58), "chest"), ((0, .05, 1.57), "chest"))], REG["shirt"], segs=4)
wh.to_object(MB, arm)

# ------------------------------------------------------------------ clips (30 fps). Character space: see Clips.
C = ml.Clips(arm)
def LR(b, v, r=None):
    """same pose both sides, mirrored (or explicit right side)"""
    return {b + ".L": v, b + ".R": (v[0], -v[1], -v[2]) if r is None else r}
def P(*ds, **k):
    out = {}
    for d in ds: out.update(d)
    out.update({a.replace("__", "."): v for a, v in k.items()}); return out
FLAT = P(LR("finga", (0, 0, 0)), LR("fingb", (0, 0, 0)), LR("thumb", (0, 0, 0)))
def CURL(a): return P(LR("finga", (0, a, 0)), LR("fingb", (0, a, 0)), LR("thumb", (0, a * .3, 0)))      # hanging hand, palm in: fingers curl toward the thigh
SPLAY = P(LR("finga", (0, -22, 0)), LR("fingb", (0, 24, 0)), LR("thumb", (-32, -20, 0)))

STAND = P(LR("uarm", (0, 2, 0)), LR("farm", (-4, 0, 0)), CURL(6), hips=((0, 0, 0), (0, 0, 0)), spine=(-2, 0, 0), chest=(-3, 0, 0), neck=(2, 0, 0), head=(2, 0, 0), jaw=(0, 0, 0), bib=(2, 0, 0))
# dormant: unnaturally straight. Almost nothing moves: one finger, and the head is a few degrees off true.
C.add("dormant-loop", {0: P(STAND, head=(3, 7, 0)), 40: P(finga__L=(0, 6, 0)), 43: P(finga__L=(0, 22, 0), fingb__L=(0, 20, 0)), 47: P(finga__L=(0, 6, 0), fingb__L=(0, 6, 0)), 90: P(head=(3, 7, 0))})

# shuffle-run: far too eager, tiny fast steps from bent knees, ticket thrust out, the head lolling and NOT looking at you.
def step(ph, lift):
    """one leg at phase ph (0..1): short stride, knee never straight"""
    a = math.sin(ph * 2 * math.pi); up = max(0.0, math.cos(ph * 2 * math.pi)); return (-26 * a - 24 - 16 * up * lift, 44 + 40 * up * lift, 12 * a - 14)
keys = {}
pace = [0, 1, 2, 3, 4, 5, 6, 7, 8, 8, 8, 9, 10, 11, 12, 13, 14, 15, 16]                              # phase ticks (8 per cycle) with a 2-frame HOLD: the stutter
for fr, tick in enumerate(pace):
    ph = tick / 8.0; l, r = step(ph, 1.0), step(ph + .5, .72); s1 = math.sin(ph * 2 * math.pi); bob = abs(math.cos(ph * 2 * math.pi))
    keys[fr] = {"hips": ((19, 4 * s1, 9 * s1), (.012 * s1, 0, -.085 + .035 * bob)), "spine": (13, 0, -7 * s1), "chest": (11, 5, -8 * s1), "neck": (-6, 12, 10), "head": (4 + 5 * bob, 27 + 4 * s1, 38), "jaw": (6 + 6 * bob, 0, 0), "bib": (-24 + 13 * math.sin(ph * 4 * math.pi), 6 * s1, 0),
                "thigh.L": (l[0], -2, 5), "shin.L": (l[1], 0, 0), "foot.L": (l[2], 0, 0), "thigh.R": (r[0], 2, -9), "shin.R": (r[1], 0, 0), "foot.R": (r[2], 0, 0),
                "clav.R": (0, 0, 14), "uarm.R": (-92 + 5 * s1, 10, 6), "farm.R": (-16 - 8 * bob, 0, 0), "hand.R": (12 * s1, 0, 0), "finga.R": (0, -34, 0), "fingb.R": (0, -44, 0), "thumb.R": (0, 0, 0),
                "clav.L": (0, 6, 0), "uarm.L": (34 - 7 * s1, -20, 0), "farm.L": (-10, 0, 0), "hand.L": (38, 0, 0), "finga.L": (0, -18, 0), "fingb.L": (0, 6, 0), "thumb.L": (-20, 0, 0)}
C.add("run-loop", keys)

# telegraph: dead stop. Frames 0-2 the head SNAPS round to you and the jaw drops; then it rises, arms opening; frames 13-19 hold the pose. Commit = last frame.
WIDE = P(LR("clav", (0, -14, 0)), LR("uarm", (-52, -58, 14)), LR("farm", (-62, 0, 0)), LR("hand", (-26, 0, 0)), SPLAY)
CROUCH = P(LR("thigh", (-58, -10, 12)), LR("shin", (88, 0, 0)), LR("foot", (-30, 0, 0)))
C.add("telegraph", {
    0: P(LR("thigh", (-30, -2, 5)), LR("shin", (50, 0, 0)), LR("foot", (-18, 0, 0)), hips=((14, 0, 0), (0, 0, -.06)), spine=(8, 0, 0), chest=(6, 0, 0), neck=(0, 10, 10), head=(4, 27, 38), jaw=(8, 0, 0), bib=(-14, 0, 0),
         uarm__R=(-70, 10, 6), farm__R=(-16, 0, 0), finga__R=(0, -34, 0), fingb__R=(0, -44, 0), uarm__L=(24, -18, 0), farm__L=(-10, 0, 0), hand__L=(30, 0, 0)),
    2: P(neck=(-4, 0, 0), head=(-8, 0, 0), jaw=(30, 0, 0)),
    4: P(hips=((3, 0, 0), (0, 0, -.03)), spine=(-2, 0, 0), chest=(-4, 0, 0), bib=(6, 0, 0)),
    13: P(CROUCH, WIDE, hips=((30, 0, 0), (0, .05, -.20)), spine=(8, 0, 0), chest=(-12, 0, 0), neck=(-16, 0, 0), head=(-18, 0, 0), jaw=(40, 0, 0), bib=(-26, 0, 0)),
    19: P(hips=((33, 0, 0), (0, .07, -.23)), head=(-20, 6, 0), jaw=(43, 0, 0))}, interp={0: "LINEAR"})

# lunge: everything goes forward at once. 2 frames to full extension, then it flies.
REACH = P(LR("clav", (0, 0, -16)), LR("uarm", (-128, 4, -6)), LR("farm", (-8, 0, 0)), LR("hand", (-14, 0, 0)), SPLAY)
C.add("lunge", {
    0: P(CROUCH, WIDE, hips=((33, 0, 0), (0, .07, -.23)), spine=(8, 0, 0), chest=(-12, 0, 0), neck=(-16, 0, 0), head=(-20, 0, 0), jaw=(43, 0, 0), bib=(-26, 0, 0)),
    2: P(REACH, hips=((58, 0, 0), (0, -.12, -.16)), spine=(10, 0, 0), chest=(4, 0, 0), neck=(-30, 0, 0), head=(-34, 0, 0), jaw=(52, 0, 0), bib=(-52, 0, 0), thigh__L=(-40, 0, 4), shin__L=(34, 0, 0), thigh__R=(38, 0, -4), shin__R=(30, 0, 0), foot__L=(6, 0, 0), foot__R=(40, 0, 0)),
    9: P(hips=((66, 0, 0), (0, -.14, -.20)), jaw=(46, 0, 0), thigh__L=(-30, 0, 4), thigh__R=(30, 0, -4))}, interp={0: "LINEAR"})

# recover: overshoots, catches itself, looks at its empty hands, then at you. This is the punish window.
C.add("recover", {
    0: P(REACH, hips=((66, 0, 0), (0, -.14, -.20)), spine=(10, 0, 0), chest=(4, 0, 0), neck=(-30, 0, 0), head=(-34, 0, 0), jaw=(46, 0, 0), bib=(-52, 0, 0), thigh__L=(-30, 0, 4), shin__L=(34, 0, 0), thigh__R=(30, 0, -4), shin__R=(30, 0, 0)),
    4: P(hips=((62, 8, 0), (0, -.10, -.34)), neck=(10, 0, 0), head=(16, 8, 0), jaw=(14, 0, 0), bib=(-70, 0, 0), thigh__L=(-76, 0, 6), shin__L=(84, 0, 0), foot__L=(-16, 0, 0), thigh__R=(-8, 0, -4), shin__R=(70, 0, 0), uarm__L=(-62, -12, 0), uarm__R=(-40, 18, 0), farm__L=(-12, 0, 0), farm__R=(-30, 0, 0)),
    11: P(CURL(20), LR("uarm", (-44, -4, 0)), LR("farm", (-74, 0, 0)), LR("hand", (-20, 0, 0)), hips=((30, 0, 0), (0, 0, -.20)), spine=(14, 0, 0), chest=(8, 0, 0), neck=(14, 0, 0), head=(22, -10, 0), jaw=(6, 0, 0), bib=(-38, 0, 0), thigh__L=(-52, 0, 4), shin__L=(62, 0, 0), thigh__R=(-28, 0, -4), shin__R=(56, 0, 0)),
    17: P(head=(24, -12, 0)),
    19: P(neck=(-4, 0, 0), head=(-6, 14, 0), jaw=(10, 0, 0)),
    24: P(STAND, hips=((10, 0, 0), (0, 0, -.05)), head=(-2, 18, 0), thigh__L=(-22, 0, 4), shin__L=(36, 0, 0), thigh__R=(-18, 0, -4), shin__R=(34, 0, 0), foot__L=(-12, 0, 0), foot__R=(-12, 0, 0))}, interp={17: "LINEAR"})

# four flinches: contact pose on frame 1 (no ease-in), settle by frame 8
BENT = P(LR("thigh", (-22, 0, 4)), LR("shin", (36, 0, 0)), LR("foot", (-12, 0, 0)))
def flinch(name, hit, over):
    C.add(name, {0: P(STAND, BENT, hit), 2: P(over), 8: P(STAND, BENT)}, interp={0: "LINEAR"})
flinch("flinch_front", P(LR("uarm", (-58, -30, 0)), LR("farm", (-30, 0, 0)), SPLAY, hips=((-12, 0, 0), (0, .06, -.06)), spine=(-16, 0, 0), chest=(-18, 0, 0), neck=(26, 0, 0), head=(24, 0, 0), jaw=(26, 0, 0), bib=(-34, 0, 0)), P(LR("uarm", (-70, -34, 0)), head=(-14, 8, 0), neck=(-12, 0, 0), bib=(-60, 0, 0)))
flinch("flinch_back", P(LR("uarm", (52, -34, 0)), LR("farm", (-40, 0, 0)), SPLAY, hips=((16, 0, 0), (0, -.07, -.08)), spine=(16, 0, 0), chest=(-26, 0, 0), neck=(-22, 0, 0), head=(-34, 0, 0), jaw=(32, 0, 0), bib=(-40, 0, 0)), P(chest=(10, 0, 0), head=(20, 0, 0), neck=(10, 0, 0)))
flinch("flinch_left", P(uarm__L=(-30, -80, 0), farm__L=(-60, 0, 0), uarm__R=(-10, 30, 0), farm__R=(-50, 0, 0), hips=((4, -10, -14), (-.05, 0, -.06)), spine=(4, -16, -14), chest=(2, -18, -18), neck=(0, 14, 0), head=(0, 34, 20), jaw=(22, 0, 0), bib=(-12, 24, 0)), P(head=(8, -22, -26), neck=(0, -8, 0), bib=(-12, -20, 0)))
flinch("flinch_right", P(uarm__R=(-30, 80, 0), farm__R=(-60, 0, 0), uarm__L=(-10, -30, 0), farm__L=(-50, 0, 0), hips=((4, 10, 14), (.05, 0, -.06)), spine=(4, 16, 14), chest=(2, 18, 18), neck=(0, -14, 0), head=(0, -34, -20), jaw=(22, 0, 0), bib=(-12, -24, 0)), P(head=(8, 22, 26), neck=(0, 8, 0), bib=(-12, 20, 0)))

# launcher pop: folded round the blow, then limbs trail and paddle uselessly while it hangs
C.add("launch", {
    0: P(LR("uarm", (-36, -20, 0)), LR("farm", (-50, 0, 0)), CURL(40), LR("thigh", (-86, -6, 0)), LR("shin", (40, 0, 0)), hips=((-18, 0, 0), (0, .1, 0)), spine=(30, 0, 0), chest=(26, 0, 0), neck=(24, 0, 0), head=(26, 0, 0), jaw=(40, 0, 0), bib=(-90, 0, 0)),
    6: P(LR("uarm", (-140, -40, 0)), LR("farm", (-20, 0, 0)), SPLAY, LR("thigh", (-24, -14, 0)), LR("shin", (60, 0, 0)), hips=((-46, 8, 0), (0, .1, 0)), spine=(-18, 0, 0), chest=(-22, 0, 0), neck=(-20, 0, 0), head=(-26, 12, 0), jaw=(34, 0, 0), bib=(-30, 14, 0)),
    14: P(uarm__L=(-100, -70, 0), uarm__R=(-160, 30, 0), thigh__L=(-60, -10, 0), thigh__R=(10, 10, 0), shin__L=(80, 0, 0), shin__R=(30, 0, 0), head=(-10, -18, 0), bib=(-60, -14, 0)),
    22: P(uarm__L=(-155, -40, 0), uarm__R=(-95, 70, 0), thigh__L=(6, -10, 0), thigh__R=(-56, 10, 0), shin__L=(34, 0, 0), shin__R=(82, 0, 0), head=(-24, 14, 0), bib=(-20, 10, 0)),
    30: P(uarm__L=(-110, -66, 0), uarm__R=(-150, 36, 0), thigh__L=(-50, -10, 0), thigh__R=(4, 10, 0), shin__L=(74, 0, 0), shin__R=(34, 0, 0), head=(-12, -14, 0))}, interp={0: "LINEAR"})

# stunned (parried): the whole body rings like a bell, head circling
st = {}
for i in range(0, 41, 5):
    a = i / 40 * 2 * math.pi; st[i] = P(BENT, LR("uarm", (8, -8, 0)), LR("farm", (-14, 0, 0)), CURL(12), hips=((8 + 4 * math.cos(a), 5 * math.sin(a), 0), (.03 * math.sin(a), 0, -.07)), spine=(8, 4 * math.sin(a + .6), 0), chest=(8, 4 * math.sin(a + 1), 0), neck=(12 * math.cos(a), 14 * math.sin(a), 0), head=(16 * math.cos(a + .5), 20 * math.sin(a + .5), 8 * math.sin(a)), jaw=(18, 6 * math.sin(a), 0), bib=(-20, 6 * math.sin(a + 2), 0))
C.add("stun-loop", st)

# death (what is left after the pieces come off): knees go, it folds politely onto them, then tips over
C.add("death", {
    0: P(STAND, BENT, SPLAY, LR("uarm", (-40, -40, 0)), hips=((-14, 0, 0), (0, .05, -.06)), spine=(-20, 0, 0), chest=(-20, 0, 0), neck=(-20, 0, 0), head=(-30, 0, 0), jaw=(44, 0, 0), bib=(-50, 0, 0)),
    6: P(LR("thigh", (-66, -4, 6)), LR("shin", (126, 0, 0)), LR("foot", (30, 0, 0)), LR("uarm", (-10, -14, 0)), hips=((6, 0, 0), (0, .06, -.50)), spine=(14, 0, 0), chest=(10, 0, 0), neck=(20, 0, 0), head=(24, 0, 0), jaw=(16, 0, 0), bib=(-30, 0, 0)),
    12: P(LR("thigh", (-62, -4, 6)), CURL(10), hips=((26, 6, 0), (0, 0, -.56)), spine=(26, 4, 0), chest=(20, 0, 0)),
    20: P(LR("uarm", (-70, -10, 0)), hips=((78, 14, 10), (.06, -.12, -.82)), spine=(14, 6, 0), chest=(8, 0, 0), thigh__L=(-40, -8, 6), thigh__R=(-70, 8, -6), shin__L=(80, 0, 0), shin__R=(96, 0, 0), neck=(4, 0, 0), head=(0, 10, 30), bib=(-20, 0, 0)),
    26: P(hips=((84, 14, 10), (.06, -.14, -.86)))}, interp={0: "LINEAR"})

# ================================================================== gore-chaos: the Crawler and the Whistle-Blower share this body
# CRAWLER: on all fours, elbows bent the WRONG way, the face turned upside down (and at runtime the forearms are stretched).
QUAD = P(hips=((78, 0, 0), (0, .10, -.52)), spine=(6, 0, 0), chest=(4, 0, 0), neck=(-48, 0, 0), head=(-30, 180, 0), jaw=(30, 0, 0), bib=(-70, 0, 0))
ck = {}
for fr in range(0, 13):
    ph = fr / 12 * 2 * math.pi; a = math.sin(ph); up = max(0.0, math.cos(ph)); up2 = max(0.0, -math.cos(ph))
    ck[fr] = P(QUAD, hips=((78 + 4 * a, 6 * a, 0), (0, .10, -.52 + .03 * abs(a))), chest=(4, -8 * a, 6 * a),
               thigh__L=(-74 + 22 * a, -6, 8), shin__L=(96 + 20 * up, 0, 0), foot__L=(-10, 0, 0), thigh__R=(-74 - 22 * a, 6, -8), shin__R=(96 + 20 * up2, 0, 0), foot__R=(-10, 0, 0),
               uarm__L=(-84 - 24 * a, -18, 0), farm__L=(38 + 18 * up2, 0, 0), hand__L=(-40, 0, 0), uarm__R=(-84 + 24 * a, 18, 0), farm__R=(38 + 18 * up, 0, 0), hand__R=(-40, 0, 0),
               finga__L=(0, -30, 0), fingb__L=(0, 40, 0), finga__R=(0, -30, 0), fingb__R=(0, 40, 0), head=(-30, 180, 10 * a))
C.add("crawl-loop", ck)
C.add("fall-loop", {0: P(STAND, LR("uarm", (-30, -100, 0)), LR("farm", (40, 0, 0)), SPLAY, LR("thigh", (-30, -30, 0)), LR("shin", (60, 0, 0)), hips=((-10, 0, 0), (0, 0, 0)), head=(-20, 180, 0), jaw=(50, 0, 0), bib=(-90, 0, 0)),
                    6: P(LR("uarm", (-40, -110, 0)), LR("thigh", (-40, -36, 0)), head=(-26, 180, 20), jaw=(56, 0, 0)), 12: P(LR("uarm", (-30, -100, 0)), LR("thigh", (-30, -30, 0)), head=(-20, 180, 0), jaw=(50, 0, 0))})
C.add("land", {0: P(QUAD, LR("thigh", (-100, -20, 10)), LR("shin", (140, 0, 0)), LR("uarm", (-60, -50, 0)), LR("farm", (60, 0, 0)), hips=((80, 0, 0), (0, .10, -.70))),
               5: P(QUAD, LR("thigh", (-74, -6, 8)), LR("shin", (96, 0, 0)), LR("uarm", (-84, -18, 0)), LR("farm", (38, 0, 0)))}, interp={0: "LINEAR"})
# WHISTLE-BLOWER: an adult clerk who sits far too upright, hands flat on his knees. INHALE swells him back, BLOW snaps forward.
SIT = P(LR("thigh", (-88, -4, 4)), LR("shin", (88, 0, 0)), LR("foot", (0, 0, 0)), LR("uarm", (-22, -6, 0)), LR("farm", (-58, 0, 0)), LR("hand", (10, 0, 0)), CURL(4),
        hips=((0, 0, 0), (0, .06, -.46)), spine=(-3, 0, 0), chest=(-2, 0, 0), neck=(4, 0, 0), head=(4, 0, 0), jaw=(0, 0, 0), bib=(4, 0, 0))
C.add("sit-loop", {0: SIT, 30: P(chest=(-4, 0, 0), head=(3, 4, 0)), 60: P(chest=(-2, 0, 0), head=(4, 0, 0))})
C.add("inhale", {0: SIT, 18: P(SIT, LR("clav", (0, 0, -16)), LR("uarm", (-34, -28, 0)), LR("farm", (-70, 0, 0)), spine=(-10, 0, 0), chest=(-18, 0, 0), neck=(-10, 0, 0), head=(-22, 0, 0), jaw=(-4, 0, 0), bib=(-16, 0, 0))})
C.add("blow", {0: P(SIT, chest=(-18, 0, 0), head=(-22, 0, 0)), 2: P(SIT, LR("uarm", (-50, -8, 0)), LR("farm", (-30, 0, 0)), SPLAY, spine=(16, 0, 0), chest=(22, 0, 0), neck=(6, 0, 0), head=(12, 0, 0), jaw=(-6, 0, 0), bib=(-40, 0, 0)),
               14: P(SIT, spine=(10, 0, 0), chest=(14, 0, 0), head=(8, 0, 0))}, interp={0: "LINEAR"})
C.add("slump", {0: SIT, 8: P(SIT, LR("uarm", (8, -4, 0)), LR("farm", (-10, 0, 0)), CURL(20), spine=(20, 0, 0), chest=(24, 0, 0), neck=(30, 0, 0), head=(34, 10, 12), jaw=(18, 0, 0), bib=(10, 0, 0))})

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ml.ROOT, "assets", "models", "src", "queue_jumper.blend")) if os.path.isdir(os.path.join(ml.ROOT, "assets", "models", "src")) else None
ml.export(os.path.join(ml.ROOT, "assets", "models", "queue_jumper.glb"))
