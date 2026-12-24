"""THE SHIFT meeting attendees -> assets/models/attendees.glb: six seated office workers (attendee_cast.py), one armature
each with the SAME bone names (one Godot controller animates them all). Built seated: hips on a 0.50 m seat, forearms on a
0.74 m table, facing -Y (Godot +Z), the chair's origin at (0, 0, 0).
Bones: root hips spine chest neck head · eye.L/R lid.L/R (gaze and blinks) · clav uarm farm hand .L/.R · thigh shin foot .L/.R
Meshes: body_<id> (attendee_body atlas: clothes, hands) and head_<id> (face_<id>: skin, eyes, lids, hair, ears).
usage: .engine/Blender.app/Contents/MacOS/Blender -b --factory-startup -P tools/art/build_attendees.py"""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from mathutils import Vector, Matrix
import meshlib as ml, handlib as hl, facelib as F
from meshlib import Part, wmix
import attendee_cast as AC

AC.register()
ml.reset()
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)); FRONT = -Y
MB = ml.material("attendee_body")


def side(v, s): return Vector((v.x * s, v.y, v.z))


def cell(name, pad=.02):
    x, y = AC.BODY_CELLS[name]; return (x / 4 + pad / 4, 1 - (y + 1) / 4 + pad / 4, (x + 1) / 4 - pad / 4, 1 - y / 4 - pad / 4)


def misc(name, pad=.03):
    x, y = AC.BODY_CELLS["misc"]; qx, qy = AC.MISC[name]
    u0 = x / 4 + qx / 8; v1 = 1 - y / 4 - qy / 8
    return (u0 + pad / 8, v1 - 1 / 8 + pad / 8, u0 + 1 / 8 - pad / 8, v1 - pad / 8)


def sw(i): k = 1 / 8; e = .008; return (i * k + e, 1 - k + e, (i + 1) * k - e, 1 - e)       # face strip cells


HC = Vector((0, .012, 1.295))                    # head centre (seated)
SH = Vector((.168, .045, 1.065))
HIP, KN, AN, TOE = Vector((.092, .035, .525)), Vector((.105, -.385, .535)), Vector((.105, -.42, .095)), Vector((.105, -.56, .02))
POSES = {   # elbow, wrist, hand forward direction (per side, +x = the character's left)
    "flat": dict(L=((.215, -.13, .80), (.165, -.42, .768), (-.15, -1, 0)), R=((-.215, -.13, .80), (-.165, -.42, .768), (.15, -1, 0))),
    "pen": dict(L=((.215, -.13, .80), (.165, -.42, .768), (-.15, -1, 0)), R=((-.20, -.12, .80), (-.10, -.40, .772), (.55, -1, 0))),
    "folded": dict(L=((.20, -.11, .80), (.085, -.37, .770), (-1, -.45, 0)), R=((-.20, -.11, .80), (-.085, -.385, .790), (1, -.45, 0))),
}


def hand_frame(s, wr, fwd):
    """palm down on the table, fingers along fwd, thumb toward the body's centre (mirrored on the right)"""
    d = Vector(fwd).normalized(); up = Z
    thumb = Vector((-s, 0, 0)); thumb = (thumb - d * thumb.dot(d)).normalized()
    M = Matrix((d, thumb, up)).transposed().to_4x4(); M.translation = Vector(wr)
    return M


def sp(z):
    if z < .64: return {"hips": 1}
    if z < .72: return wmix({"hips": 1}, {"spine": 1}, (z - .64) / .08)
    if z < .80: return {"spine": 1}
    if z < .88: return wmix({"spine": 1}, {"chest": 1}, (z - .80) / .08)
    return {"chest": 1}


def build(k, c):
    pose = POSES[c["hands"]]
    bones = [("root", None, (0, 0, 0), (0, 0, .2)), ("hips", "root", (0, .06, .50), (0, .06, .66)), ("spine", "hips", (0, .06, .66), (0, .05, .82)),
             ("chest", "spine", (0, .05, .82), (0, .04, 1.05)), ("neck", "chest", (0, .035, 1.06), (0, .025, 1.17)), ("head", "neck", (0, .025, 1.17), (0, .025, 1.42))]
    st = "att_" + k; ea, ee, er = F.EYES[st]
    eyes = {}
    for s, n in ((1, "L"), (-1, "R")):
        x, y, z = [float(q[0]) for q in F.surface(st, np.array([s * ea]), np.array([ee]))]
        ce = HC + Vector((x * .97, y * .97 + er * .5, z)); eyes[n] = ce
        bones += [("eye." + n, "head", ce, ce + FRONT * .03), ("lid." + n, "head", ce + Vector((0, .0001, 0)), ce + FRONT * .03 + Vector((0, .0001, 0)))]
    hands = {}
    for s, n in ((1, "L"), (-1, "R")):
        el, wr, fwd = pose[n]; el, wr = Vector(el), Vector(wr); sh = side(SH, s)
        hands[n] = hand_frame(s, wr, fwd)
        bones += [("clav." + n, "chest", side(Vector((.03, .04, 1.045)), s), sh), ("uarm." + n, "clav." + n, sh, el), ("farm." + n, "uarm." + n, el, wr),
                  ("hand." + n, "farm." + n, wr, hands[n] @ Vector((.09, 0, 0))),
                  ("thigh." + n, "hips", side(HIP, s), side(KN, s)), ("shin." + n, "thigh." + n, side(KN, s), side(AN, s)), ("foot." + n, "shin." + n, side(AN, s), side(TOE, s))]
    arm = ml.armature("att_" + k, bones)
    skin = cell(c["skin_cell"]); shirt = cell(c["shirt"]); outer = cell(c["outer"]) if c["outer"] else None
    legs = cell(c["legs"]); skirt = c["legs"].startswith("skirt")
    b = Part("body_" + k)
    # ---- torso: shirt (and an outer layer over it, open at the front where a jacket would be)
    prof = [(.50, .175, .135, .06), (.56, .180, .140, .06), (.64, .168, .126, .055), (.72, .158, .114, .05), (.80, .160, .112, .045), (.88, .170, .114, .04),
            (.95, .182, .112, .035), (1.01, .198, .106, .038), (1.045, .192, .094, .04), (1.072, .150, .078, .038), (1.09, .085, .062, .032), (1.10, .062, .056, .03)]
    lay = outer if outer else shirt
    grow = 1.035 if outer else 1.0
    b.tube([dict(c=(0, y, z), u=X, v=FRONT, ru=a * grow, rv=bb * grow, w=sp(z), e=2.4, t=(z - .5) / .6, wr=1 if z < .98 else .3) for z, a, bb, y in prof], lay, segs=26, wrinkle=.012, seed=hash(k) % 7, caps=(lay, None))
    if outer:                                                                                           # the shirt front in the jacket's opening
        P, UV, W = [], [], []
        for i in range(6):
            z = .76 + i * .06; wdt = .018 + .065 * (i / 5) ** 1.2; row, ru, rw = [], [], []
            yb = [q for q in prof if q[0] >= z - .001][0]; yf = yb[3] - yb[2] * grow - .003
            for j in range(5):
                u = (j / 4 * 2 - 1); row.append(Vector((u * wdt, yf + .006 * (1 - u * u), z))); ru.append((ml.lerp(shirt[0], shirt[2], .3 + .4 * (j / 4)), ml.lerp(shirt[1], shirt[3], i / 5))); rw.append(sp(z))
            P.append(row); UV.append(ru); W.append(rw)
        b.grid(P, UV, W)
        for s in (-1, 1):                                                                               # lapel edges
            b.tube([dict(c=(s * (.018 + .065 * (i / 5) ** 1.2) * 1.05, [q for q in prof if q[0] >= .76 + i * .06 - .001][0][3] - [q for q in prof if q[0] >= .76 + i * .06 - .001][0][2] * grow - .004, .76 + i * .06), u=X, v=FRONT, ru=.006, rv=.004, w=sp(.76 + i * .06)) for i in range(6)], lay, segs=6)
    b.tube([dict(c=(0, .03, z), u=X, v=FRONT, ru=a, rv=a * .95, w={"chest": .5, "neck": .5}) for z, a in ((1.075, .062), (1.10, .060), (1.125, .055), (1.118, .046))], shirt, segs=18)       # collar
    b.tube([dict(c=(0, .03, z), u=X, v=FRONT, ru=a, rv=a, w=w) for z, a, w in ((1.06, .046, {"chest": 1}), (1.12, .044, {"neck": 1}), (1.19, .043, {"neck": .5, "head": .5}))], skin, segs=14)   # neck
    if c["tie"]:
        tie = misc("tie_dark" if c["tie"] == "tie_dark" else "tie"); loose = c["tie"] == "tie_loose"
        fy = lambda z: [q for q in prof if q[0] >= z - .001][0][3] - [q for q in prof if q[0] >= z - .001][0][2] * grow - .006
        top = 1.07 if not loose else 1.03
        b.box((.0 + (.006 if loose else 0), fy(top) - .002, top), (.032, .022, .03), tie, sp(1.0))
        b.tube([dict(c=(.004 * (i if loose else 0), fy(z) - .003, z), u=X, v=FRONT, ru=.015 + .008 * (top - z) / .3, rv=.003, w=sp(z)) for i, z in enumerate((top - .02, top - .12, top - .22, top - .30))], tie, segs=6, caps=(tie, tie))
    if c.get("lanyard"):
        lan = misc("lanyard")
        for s in (-1, 1):
            b.tube([dict(c=p, u=X, v=FRONT, ru=.0035, rv=.001, w={"chest": 1}) for p in ((s * .05, .06, 1.08), (s * .075, -.02, 1.06), (s * .05, -.085, .99), (s * .014, -.107, .90))], lan, segs=5)
        b.box((0, -.113, .855), (.054, .004, .086), misc("badge"), {"chest": 1})                         # the ID card (its text is a Label3D in Godot)
    # ---- arms: sleeves (outer or shirt), cuffs, hands
    sleeve = outer if outer else shirt
    for s, n in ((1, "L"), (-1, "R")):
        el, wr, fwd = pose[n]; el, wr = Vector(el), Vector(wr); sh = side(SH, s); rings = []
        rolled = c.get("rolled", False)
        for f, r in [(-.15, .03), (-.05, .047), (.05, .051), (.3, .048), (.6, .044), (.9, .042), (1.0, .042), (1.1, .040), (1.4, .037), (1.7, .033), (1.92, .032)]:
            if rolled and f > 1.15:
                break
            p0 = sh.lerp(el, f) if f <= 1 else el.lerp(wr, f - 1); d = (el - sh if f <= 1 else wr - el).normalized()
            u = (X - d * X.dot(d)).normalized(); v = (FRONT - d * FRONT.dot(d)).normalized() if abs(d.dot(FRONT)) < .95 else (Z - d * Z.dot(d)).normalized()
            w = {"uarm." + n: 1} if f < .85 else ({"farm." + n: 1} if f > 1.15 else wmix({"uarm." + n: 1}, {"farm." + n: 1}, (f - .85) / .3))
            if f < .05: w = wmix({"clav." + n: 1}, {"uarm." + n: 1}, max(0, (f + .15) / .2))
            rings.append(dict(c=p0, u=u, v=v, ru=r * (1.08 if outer else 1), rv=r * (1.08 if outer else 1), w=w))
        b.tube(rings, sleeve, segs=14, wrinkle=.03, seed=s * 3 + 1, caps=(None, sleeve))
        d = (wr - el).normalized(); u = (X - d * X.dot(d)).normalized(); v = (Z - d * Z.dot(d)).normalized()
        if rolled:                                                                                    # rolled-up sleeve and bare forearm
            c0 = el.lerp(wr, .18); b.tube([dict(c=c0 + d * a, u=u, v=v, ru=.05, rv=.05, w={"farm." + n: 1}) for a in (-.02, .03)], shirt, segs=12, caps=(shirt, shirt))
            b.tube([dict(c=el.lerp(wr, t), u=u, v=v, ru=r, rv=r * .9, w={"farm." + n: 1}) for t, r in ((.15, .040), (.6, .034), (.98, .031))], skin, segs=12)
        else:
            b.tube([dict(c=wr - d * a, u=u, v=v, ru=r, rv=r, w={"farm." + n: 1}) for a, r in ((.06, .036), (.0, .037), (-.004, .031))], shirt, segs=12)
        hl.build(b, hands[n], skin, lambda f, kk, n=n: "hand." + n, scale=1.0, long=1.08, segs=8, fat=1.04)
        if c["hands"] == "pen" and n == "R":                                                           # a pen in the right hand, paper under it
            M = hands[n]; b.tube([dict(c=M @ Vector(p), u=X, v=Y, ru=.0045, rv=.0045, w={"hand." + n: 1}) for p in ((.06, .03, .02), (.15, .05, -.025))], misc("tie_dark"), segs=6, caps=(misc("tie_dark"), misc("tie_dark")))
    # ---- legs
    for s, n in ((1, "L"), (-1, "R")):
        hp, kn, an, toe = side(HIP, s), side(KN, s), side(AN, s), side(TOE, s)
        if skirt:
            kn = Vector((kn.x * .75, kn.y, kn.z)); an = Vector((an.x * .78, an.y, an.z)); toe = Vector((toe.x * .78, toe.y, toe.z))
        rings = []
        for f, r in [(-.1, .085), (.0, .09), (.3, .08), (.7, .066), (.95, .060), (1.05, .058), (1.3, .052), (1.7, .045), (1.88, .042)]:
            p0 = hp.lerp(kn, f) if f <= 1 else kn.lerp(an, f - 1); d = (kn - hp if f <= 1 else an - kn).normalized()
            u = X; v = (Z - d * Z.dot(d)).normalized() if f <= 1 else FRONT
            w = {"thigh." + n: 1} if f < .85 else ({"shin." + n: 1} if f > 1.15 else wmix({"thigh." + n: 1}, {"shin." + n: 1}, (f - .85) / .3))
            if f < .05: w = wmix({"hips": 1}, {"thigh." + n: 1}, max(0, (f + .1) / .15))
            rings.append(dict(c=p0, u=u, v=v, ru=r, rv=r, w=w))
        b.tube(rings, skin if skirt else legs, segs=14, wrinkle=0 if skirt else .025, seed=s * 5, caps=(None, None))
        d = (toe - an); prof2 = [(-.04, .034, .03), (.02, .040, .036), (.09, .042, .028), (.14, .034, .02), (.16, .018, .012)]
        b.tube([dict(c=an + Vector((0, -.0, -.045)) + FRONT * yy, u=X, v=Z, ru=a, rv=hh, w={"foot." + n: 1}, e=2.6) for yy, a, hh in prof2], cell("shoes"), segs=12, caps=(cell("shoes"), cell("shoes")))
    if skirt:
        P = []
        b.tube([dict(c=(0, y, z), u=X, v=FRONT, ru=a, rv=bb, w=w, e=2.6) for z, a, bb, y, w in ((.60, .185, .14, .06, {"hips": 1}), (.55, .19, .15, .04, {"hips": 1}),
                (.52, .20, .24, -.08, wmix({"hips": 1}, {"thigh.L": .5, "thigh.R": .5}, .5)), (.515, .18, .26, -.20, {"thigh.L": .5, "thigh.R": .5}), (.51, .15, .24, -.27, {"thigh.L": .5, "thigh.R": .5}))],
               legs, segs=20, caps=(None, legs))
    else:
        b.tube([dict(c=(0, y, z), u=X, v=FRONT, ru=a, rv=bb, w={"hips": 1}, e=2.6) for z, a, bb, y in ((.60, .18, .14, .06), (.54, .19, .15, .05), (.50, .17, .14, .05))], legs, segs=20, caps=(None, legs))
    b.to_object(MB, arm)
    # ---- head
    head_part(k, c, st, eyes).to_object(ml.material("face_" + k), arm)
    return arm


def head_part(k, c, st, eyes):
    p = Part("head_" + k); NT, LO, HI = 48, 16, 26; q = F.STYLES[st]
    T = np.linspace(-math.pi, math.pi, NT + 1); az = F.az_of(T)

    def sheet(vs):
        P, UV, W = [], [], []
        for v in vs:
            el = F.el_of(st, az, np.full_like(az, v)); x, y, z = F.surface(st, az, el); row, ru, rw = [], [], []
            for j in range(NT + 1):
                row.append(HC + Vector((x[j], y[j], z[j]))); ru.append((min(.9985, max(.0015, j / NT)), max(.002, v * F.FACE_V - (.001 if v > .99 else 0)))); rw.append("head")
            P.append(row); UV.append(ru); W.append(rw)
        p.grid(P, UV, W)
    vlo = F.ROW_M * np.linspace(0, 1, LO + 1); vhi = F.ROW_M + (1 - F.ROW_M) * np.linspace(0, 1, HI + 1) ** 1.25
    sheet(vlo); sheet(vhi)
    ea, ee, er = F.EYES[st]
    for s, n in ((1, "L"), (-1, "R")):
        ce = eyes[n]
        p.ball(ce, er, sw(0), "eye." + n, 18, 12, (0, -1, 0), iris=True)
        P, UV, W = [], [], []                                                                           # the upper lid (closes over the eye)
        for i in range(5):
            ph = math.radians(28 + i * 17); row, ru, rw = [], [], []
            for j in range(11):
                a2 = (j / 10 * 2 - 1) * math.radians(82); r = er * 1.10
                row.append(ce + Vector((r * math.sin(a2) * math.cos(ph), -r * math.cos(a2) * math.cos(ph), r * math.sin(ph))))
                ru.append((ml.lerp(sw(4)[0], sw(4)[2], j / 10), ml.lerp(sw(4)[1], sw(4)[3], i / 4))); rw.append("lid." + n)
            P.append(row); UV.append(ru); W.append(rw)
        p.grid(P, UV, W, flip=True)
        p.tube([dict(c=ce + Vector((0, -er * .55, er * (.42 - .06 * t))), u=X, v=Vector((0, -.4, .9)), ru=er * (1.05 - .2 * abs(t)), rv=.0018, w="lid." + n) for t in (0,)], sw(5), segs=8) if False else None
    for s in (-1, 1):
        p.ball(HC + Vector((s * q["rx"] * 1.02, .010, -.006)), (.012, .026, .036), sw(4), "head", 12, 8)              # ears
    hair(p, k, c, st, q)
    return p


def hair(p, k, c, st, q):
    """a hair shell over the skull (sw(3)): styles by attendee_cast 'hair'"""
    style = c["hair"]; reg = sw(3)
    thick = {"side_part": .010, "messy": .018, "bob": .016, "short": .006, "short_brown": .009, "slick": .005}[style]
    NT, NE = 36, 12
    P, UV, W = [], [], []
    for i in range(NE + 1):
        row, ru, rw = [], [], []
        for j in range(NT + 1):
            t = (j / NT * 2 - 1) * math.pi; az = float(F.az_of(np.array([t]))[0]); a = abs(az)
            hl = AC.HAIRLINE + .10 * F.sstep(0.0, .5, a) - .75 * F.sstep(1.05, 1.6, a) + .015 * math.sin(az * 13)                         # the painted hairline
            if style == "bob":
                hl = min(hl, -.55 + .9 * float(F.sstep(1.6, .7, a))) if a > .7 else .70
            lo = float(hl) - .02
            el = lo + (math.pi / 2 - lo) * (i / NE)
            x, y, z = [float(v[0]) for v in F.surface(st, np.array([az]), np.array([el]))]
            g = 1 + (thick + (.004 * math.sin(az * 7 + el * 5) if style == "messy" else 0)) / max(.06, math.sqrt(x * x + y * y + z * z))
            if style == "side_part" and abs(az - .55) < .08 and el > .9:
                g -= .004 / .08
            row.append(HC + Vector((x * g, y * g, z * g)))
            ru.append((ml.lerp(reg[0], reg[2], j / NT), ml.lerp(reg[1], reg[3], i / NE))); rw.append("head")
        P.append(row); UV.append(ru); W.append(rw)
    p.grid(P, UV, W)
    if style == "messy":                                                                              # a few strands out of place
        for kk in range(6):
            a0 = -.5 + kk * .2
            pts = [F.surface(st, np.array([a0 + i * .05]), np.array([1.15 - i * .12])) for i in range(4)]
            p.tube([dict(c=HC + Vector([float(v[0]) * (1.09 + .01 * i) for v in q3]), u=X, v=Z, ru=.006, rv=.003, w="head") for i, q3 in enumerate(pts)], reg, segs=5)


arms = [build(k, c) for k, c in AC.CAST.items()]
for i, a in enumerate(arms):
    a.location = (i * 1.2, 0, 0)        # side by side in the .glb (Godot resets each to its chair)
ml.export(os.path.join(ml.ROOT, "assets", "models", "attendees.glb"))
